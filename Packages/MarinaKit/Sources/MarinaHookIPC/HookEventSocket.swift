import Darwin
import Foundation

public enum HookSocketLocation {
  public static var defaultURL: URL {
    let applicationSupport =
      FileManager.default.urls(
        for: .applicationSupportDirectory,
        in: .userDomainMask
      ).first
      ?? URL(fileURLWithPath: NSHomeDirectory()).appending(path: "Library/Application Support")
    return
      applicationSupport
      .appending(path: "Marina", directoryHint: .isDirectory)
      .appending(path: "hook.sock")
  }

  public static func currentURL(
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) -> URL {
    if let override = environment["MARINA_HOOK_SOCKET_PATH"], !override.isEmpty {
      return URL(fileURLWithPath: override)
    }

    return defaultURL
  }
}

public enum HookSocketTransportError: Error, Equatable, Sendable {
  case socketPathTooLong
  case socketAlreadyInUse
  case timedOut
  case unsafeExistingPath
  case systemCallFailed(name: String, code: Int32)
}

public enum HookEventSocketClient {
  public static func send(
    _ envelope: HookEnvelope,
    to socketURL: URL = HookSocketLocation.currentURL(),
    timeoutMilliseconds: Int32 = 100
  ) throws {
    let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    guard descriptor >= 0 else {
      throw systemCallError("socket")
    }
    defer { Darwin.close(descriptor) }

    try disableSIGPIPE(on: descriptor)
    try makeNonBlocking(descriptor)
    let deadline = Date().addingTimeInterval(Double(timeoutMilliseconds) / 1_000)
    try withUnixSocketAddress(path: socketURL.path) { address, length in
      let result = Darwin.connect(descriptor, address, length)
      if result == 0 { return }
      guard errno == EINPROGRESS else {
        throw systemCallError("connect")
      }
      try waitUntilWritable(descriptor, deadline: deadline)
      var pendingError: Int32 = 0
      var pendingErrorSize = socklen_t(MemoryLayout<Int32>.size)
      guard
        Darwin.getsockopt(
          descriptor,
          SOL_SOCKET,
          SO_ERROR,
          &pendingError,
          &pendingErrorSize
        ) == 0
      else {
        throw systemCallError("getsockopt(SO_ERROR)")
      }
      guard pendingError == 0 else {
        throw HookSocketTransportError.systemCallFailed(
          name: "connect",
          code: pendingError
        )
      }
    }

    var message = try HookMessageCodec.encode(envelope)
    message.append(UInt8(ascii: "\n"))
    try writeAll(message, to: descriptor, deadline: deadline)
  }
}

public final class HookEventSocketServer: @unchecked Sendable {
  private struct Client {
    let source: DispatchSourceRead
    var buffer = Data()
  }

  private let socketURL: URL
  private let queue = DispatchQueue(label: "dev.marina.hook-ipc")
  private let queueKey = DispatchSpecificKey<Void>()
  private let stream: AsyncThrowingStream<HookEnvelope, Error>
  private let continuation: AsyncThrowingStream<HookEnvelope, Error>.Continuation
  private var listenerSource: DispatchSourceRead?
  private var clients: [Int32: Client] = [:]
  private var isStopped = false
  private var socketIdentity: ino_t?

  public init(socketURL: URL = HookSocketLocation.currentURL()) throws {
    self.socketURL = socketURL
    let eventStream = AsyncThrowingStream<HookEnvelope, Error>.makeStream()
    self.stream = eventStream.stream
    self.continuation = eventStream.continuation
    queue.setSpecific(key: queueKey, value: ())

    try prepareParentDirectory(for: socketURL)
    try removeStaleSocket(at: socketURL)

    let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    guard descriptor >= 0 else {
      throw systemCallError("socket")
    }

    do {
      try disableSIGPIPE(on: descriptor)
      try makeNonBlocking(descriptor)
      try withUnixSocketAddress(path: socketURL.path) { address, length in
        guard Darwin.bind(descriptor, address, length) == 0 else {
          throw systemCallError("bind")
        }
      }
      guard Darwin.chmod(socketURL.path, 0o600) == 0 else {
        throw systemCallError("chmod")
      }
      guard Darwin.listen(descriptor, 16) == 0 else {
        throw systemCallError("listen")
      }
      var information = stat()
      guard Darwin.lstat(socketURL.path, &information) == 0 else {
        throw systemCallError("lstat")
      }
      socketIdentity = information.st_ino
    } catch {
      Darwin.close(descriptor)
      throw error
    }

    let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
    source.setEventHandler { [weak self] in
      self?.acceptAvailableClients(from: descriptor)
    }
    source.setCancelHandler {
      Darwin.close(descriptor)
    }
    listenerSource = source
    source.resume()
  }

  deinit {
    stop()
  }

  public func events() -> AsyncThrowingStream<HookEnvelope, Error> {
    stream
  }

  public func stop() {
    if DispatchQueue.getSpecific(key: queueKey) != nil {
      stopOnQueue()
    } else {
      queue.sync {
        stopOnQueue()
      }
    }
  }

  private func stopOnQueue() {
    guard !isStopped else { return }
    isStopped = true
    listenerSource?.cancel()
    listenerSource = nil
    for descriptor in Array(clients.keys) {
      closeClient(descriptor)
    }
    continuation.finish()
    removeOwnedSocket(at: socketURL, matching: socketIdentity)
  }

  private func acceptAvailableClients(from listener: Int32) {
    while !isStopped {
      let descriptor = Darwin.accept(listener, nil, nil)
      if descriptor < 0 {
        if errno == EAGAIN || errno == EWOULDBLOCK {
          return
        }
        if errno == EINTR {
          continue
        }
        return
      }

      do {
        try validatePeer(descriptor)
        try makeNonBlocking(descriptor)
        let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        source.setEventHandler { [weak self] in
          self?.readAvailableBytes(from: descriptor)
        }
        source.setCancelHandler {
          Darwin.close(descriptor)
        }
        clients[descriptor] = Client(source: source)
        source.resume()
      } catch {
        Darwin.close(descriptor)
      }
    }
  }

  private func readAvailableBytes(from descriptor: Int32) {
    guard var client = clients[descriptor] else { return }
    var bytes = [UInt8](repeating: 0, count: 4_096)

    while true {
      let count = Darwin.read(descriptor, &bytes, bytes.count)
      if count > 0 {
        client.buffer.append(contentsOf: bytes.prefix(count))
        guard client.buffer.count <= HookMessageCodec.maximumEncodedSize + 1 else {
          closeClient(descriptor)
          return
        }

        if let newline = client.buffer.firstIndex(of: UInt8(ascii: "\n")) {
          let frame = Data(client.buffer[..<newline])
          if let envelope = try? HookMessageCodec.decode(frame) {
            continuation.yield(envelope)
          }
          closeClient(descriptor)
          return
        }
        clients[descriptor] = client
        continue
      }

      if count == 0 {
        closeClient(descriptor)
        return
      }
      if errno == EINTR {
        continue
      }
      if errno == EAGAIN || errno == EWOULDBLOCK {
        clients[descriptor] = client
        return
      }
      closeClient(descriptor)
      return
    }
  }

  private func closeClient(_ descriptor: Int32) {
    guard let client = clients.removeValue(forKey: descriptor) else { return }
    client.source.cancel()
  }
}

private func prepareParentDirectory(for socketURL: URL) throws {
  let parent = socketURL.deletingLastPathComponent()
  if !FileManager.default.fileExists(atPath: parent.path) {
    try FileManager.default.createDirectory(
      at: parent,
      withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700]
    )
  }
  if socketURL.standardizedFileURL == HookSocketLocation.defaultURL.standardizedFileURL {
    var information = stat()
    guard
      Darwin.lstat(parent.path, &information) == 0,
      information.st_uid == getuid(),
      information.st_mode & S_IFMT == S_IFDIR
    else {
      throw HookSocketTransportError.unsafeExistingPath
    }
    guard Darwin.chmod(parent.path, 0o700) == 0 else {
      throw systemCallError("chmod")
    }
  }
}

private func removeStaleSocket(at socketURL: URL) throws {
  var information = stat()
  guard Darwin.lstat(socketURL.path, &information) == 0 else {
    if errno == ENOENT { return }
    throw systemCallError("lstat")
  }

  guard
    information.st_uid == getuid(),
    information.st_mode & S_IFMT == S_IFSOCK
  else {
    throw HookSocketTransportError.unsafeExistingPath
  }

  let probe = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
  guard probe >= 0 else {
    throw systemCallError("socket")
  }
  defer { Darwin.close(probe) }
  try makeNonBlocking(probe)
  let connectionResult = try withUnixSocketAddress(path: socketURL.path) { address, length in
    Darwin.connect(probe, address, length)
  }
  if connectionResult == 0 || errno == EINPROGRESS || errno == EAGAIN {
    throw HookSocketTransportError.socketAlreadyInUse
  }
  guard errno == ECONNREFUSED || errno == ENOENT else {
    throw HookSocketTransportError.systemCallFailed(name: "connect", code: errno)
  }
  guard Darwin.unlink(socketURL.path) == 0 else {
    throw systemCallError("unlink")
  }
}

private func removeOwnedSocket(at socketURL: URL, matching identity: ino_t?) {
  guard let identity else { return }
  var information = stat()
  guard
    Darwin.lstat(socketURL.path, &information) == 0,
    information.st_uid == getuid(),
    information.st_ino == identity,
    information.st_mode & S_IFMT == S_IFSOCK
  else {
    return
  }
  _ = Darwin.unlink(socketURL.path)
}

private func validatePeer(_ descriptor: Int32) throws {
  var userID: uid_t = 0
  var groupID: gid_t = 0
  guard Darwin.getpeereid(descriptor, &userID, &groupID) == 0 else {
    throw systemCallError("getpeereid")
  }
  guard userID == getuid() else {
    throw HookSocketTransportError.unsafeExistingPath
  }
}

private func makeNonBlocking(_ descriptor: Int32) throws {
  let flags = Darwin.fcntl(descriptor, F_GETFL)
  guard flags >= 0 else {
    throw systemCallError("fcntl(F_GETFL)")
  }
  guard Darwin.fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) == 0 else {
    throw systemCallError("fcntl(F_SETFL)")
  }
}

private func disableSIGPIPE(on descriptor: Int32) throws {
  var enabled: Int32 = 1
  guard
    Darwin.setsockopt(
      descriptor,
      SOL_SOCKET,
      SO_NOSIGPIPE,
      &enabled,
      socklen_t(MemoryLayout<Int32>.size)
    ) == 0
  else {
    throw systemCallError("setsockopt(SO_NOSIGPIPE)")
  }
}

private func writeAll(
  _ data: Data,
  to descriptor: Int32,
  deadline: Date
) throws {
  try data.withUnsafeBytes { rawBuffer in
    guard let baseAddress = rawBuffer.baseAddress else { return }
    var offset = 0
    while offset < rawBuffer.count {
      let count = Darwin.write(
        descriptor,
        baseAddress.advanced(by: offset),
        rawBuffer.count - offset
      )
      if count > 0 {
        offset += count
      } else if count < 0, errno == EINTR {
        continue
      } else if count < 0, errno == EAGAIN || errno == EWOULDBLOCK {
        try waitUntilWritable(descriptor, deadline: deadline)
      } else {
        throw systemCallError("write")
      }
    }
  }
}

private func waitUntilWritable(_ descriptor: Int32, deadline: Date) throws {
  let remainingMilliseconds = max(0, Int32(deadline.timeIntervalSinceNow * 1_000))
  guard remainingMilliseconds > 0 else {
    throw HookSocketTransportError.timedOut
  }
  var descriptorState = pollfd(fd: descriptor, events: Int16(POLLOUT), revents: 0)
  let result = Darwin.poll(&descriptorState, 1, remainingMilliseconds)
  if result == 0 {
    throw HookSocketTransportError.timedOut
  }
  guard result > 0 else {
    if errno == EINTR {
      return try waitUntilWritable(descriptor, deadline: deadline)
    }
    throw systemCallError("poll")
  }
}

private func withUnixSocketAddress<Result>(
  path: String,
  _ body: (UnsafePointer<sockaddr>, socklen_t) throws -> Result
) throws -> Result {
  var address = sockaddr_un()
  address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
  address.sun_family = sa_family_t(AF_UNIX)
  let pathBytes = Array(path.utf8)
  let maximumPathLength = MemoryLayout.size(ofValue: address.sun_path)
  guard pathBytes.count < maximumPathLength else {
    throw HookSocketTransportError.socketPathTooLong
  }

  withUnsafeMutableBytes(of: &address.sun_path) { buffer in
    buffer.initializeMemory(as: UInt8.self, repeating: 0)
    for (index, byte) in pathBytes.enumerated() {
      buffer[index] = byte
    }
  }

  let length = socklen_t(
    MemoryLayout.size(ofValue: address.sun_len)
      + MemoryLayout.size(ofValue: address.sun_family)
      + pathBytes.count + 1
  )
  return try withUnsafePointer(to: &address) { pointer in
    try pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
      try body($0, length)
    }
  }
}

private func systemCallError(_ name: String) -> HookSocketTransportError {
  HookSocketTransportError.systemCallFailed(name: name, code: errno)
}
