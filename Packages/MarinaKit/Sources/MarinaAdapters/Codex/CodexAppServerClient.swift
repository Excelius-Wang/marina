@preconcurrency import Foundation

final class CodexAppServerClient: @unchecked Sendable {
  private static let maximumLineBytes = 1_048_576

  private let process = Process()
  private let standardInput = Pipe()
  private let standardOutput = Pipe()
  private let standardError = Pipe()
  private let outputStream: AsyncStream<Data>
  private let outputContinuation: AsyncStream<Data>.Continuation
  private let shutdownLock = NSLock()
  private var didShutDown = false
  private var isInitialized = false
  private var nextRequestID = 1

  init(
    executableURL: URL,
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) throws {
    let output = AsyncStream<Data>.makeStream()
    outputStream = output.stream
    outputContinuation = output.continuation

    process.executableURL = executableURL
    process.arguments = ["app-server", "--stdio"]
    process.environment = environment
    process.standardInput = standardInput
    process.standardOutput = standardOutput
    process.standardError = standardError

    let accumulator = JSONLineAccumulator(maximumBytes: Self.maximumLineBytes)
    let outputContinuation = output.continuation
    standardOutput.fileHandleForReading.readabilityHandler = { [weak process] handle in
      let data = handle.availableData
      guard !data.isEmpty else {
        handle.readabilityHandler = nil
        outputContinuation.finish()
        return
      }

      let result = accumulator.append(data)
      if result.exceededLimit {
        handle.readabilityHandler = nil
        process?.terminate()
        outputContinuation.finish()
        return
      }
      for line in result.lines {
        outputContinuation.yield(line)
      }
    }
    standardError.fileHandleForReading.readabilityHandler = { handle in
      if handle.availableData.isEmpty {
        handle.readabilityHandler = nil
      }
    }
    process.terminationHandler = { _ in
      outputContinuation.finish()
    }

    do {
      try process.run()
    } catch {
      shutdown()
      throw CodexUsageSourceError.processExited
    }
  }

  func fetchSnapshot() async throws -> CodexAppServerSnapshot {
    try await initializeIfNeeded()

    let account = try await request(
      method: "account/read",
      params: ["refreshToken": false],
      timeout: 3
    )
    try validateChatGPTAccount(account)

    let rateLimits = try await request(
      method: "account/rateLimits/read",
      params: [:],
      timeout: 3
    )
    return CodexAppServerSnapshot(account: account, rateLimits: rateLimits)
  }

  deinit {
    shutdown()
  }

  private func initializeIfNeeded() async throws {
    guard !isInitialized else { return }

    _ = try await request(
      method: "initialize",
      params: [
        "clientInfo": [
          "name": "marina",
          "title": "Marina",
          "version": "0.1.0",
        ]
      ],
      timeout: 8
    )
    try send(method: "initialized", params: [:])
    isInitialized = true
  }

  private func validateChatGPTAccount(_ data: Data) throws {
    struct AccountEnvelope: Decodable {
      struct Account: Decodable {
        let type: String
      }

      let account: Account?
    }

    let envelope: AccountEnvelope
    do {
      envelope = try JSONDecoder().decode(AccountEnvelope.self, from: data)
    } catch {
      throw CodexUsageSourceError.invalidPayload
    }

    switch envelope.account?.type {
    case "chatgpt":
      return
    case "apiKey":
      throw CodexUsageSourceError.chatGPTAuthenticationRequired
    default:
      throw CodexUsageSourceError.notAuthenticated
    }
  }

  private func request(
    method: String,
    params: [String: Any],
    timeout: TimeInterval
  ) async throws -> Data {
    let requestID = nextRequestID
    nextRequestID += 1
    try send(id: requestID, method: method, params: params)

    return try await withThrowingTaskGroup(of: Data.self) { group in
      group.addTask { [weak self] in
        guard let self else { throw CodexUsageSourceError.processExited }
        return try await self.readResponse(for: requestID)
      }
      group.addTask { [weak self] in
        try await Task.sleep(for: .seconds(timeout))
        self?.shutdown()
        throw CodexUsageSourceError.timedOut
      }

      do {
        guard let result = try await group.next() else {
          throw CodexUsageSourceError.processExited
        }
        group.cancelAll()
        return result
      } catch {
        group.cancelAll()
        throw error
      }
    }
  }

  private func readResponse(for requestID: Int) async throws -> Data {
    for await line in outputStream {
      guard !Task.isCancelled else { throw CancellationError() }

      let object: [String: Any]
      do {
        guard let decoded = try JSONSerialization.jsonObject(with: line) as? [String: Any] else {
          throw CodexUsageSourceError.invalidPayload
        }
        object = decoded
      } catch let error as CodexUsageSourceError {
        throw error
      } catch {
        throw CodexUsageSourceError.invalidPayload
      }

      guard object["id"] != nil else { continue }
      guard Self.integerID(object["id"]) == requestID else { continue }

      if let error = object["error"] as? [String: Any] {
        let code = Self.integerID(error["code"])
        if code == -32_601 {
          throw CodexUsageSourceError.unsupportedVersion
        }
        if code == -32_001 {
          throw CodexUsageSourceError.unavailable
        }
        throw CodexUsageSourceError.protocolError(code: code)
      }
      guard let result = object["result"] else {
        throw CodexUsageSourceError.invalidPayload
      }

      do {
        return try JSONSerialization.data(withJSONObject: result)
      } catch {
        throw CodexUsageSourceError.invalidPayload
      }
    }
    throw CodexUsageSourceError.processExited
  }

  private func send(id: Int? = nil, method: String, params: [String: Any]) throws {
    var payload: [String: Any] = [
      "method": method,
      "params": params,
    ]
    if let id {
      payload["id"] = id
    }

    do {
      let data = try JSONSerialization.data(withJSONObject: payload)
      try standardInput.fileHandleForWriting.write(contentsOf: data)
      try standardInput.fileHandleForWriting.write(contentsOf: Data([0x0A]))
    } catch {
      throw CodexUsageSourceError.processExited
    }
  }

  func shutdown() {
    shutdownLock.lock()
    guard !didShutDown else {
      shutdownLock.unlock()
      return
    }
    didShutDown = true
    shutdownLock.unlock()

    standardOutput.fileHandleForReading.readabilityHandler = nil
    standardError.fileHandleForReading.readabilityHandler = nil
    try? standardInput.fileHandleForWriting.close()
    if process.isRunning {
      process.terminate()
    }
    outputContinuation.finish()
  }

  private static func integerID(_ value: Any?) -> Int? {
    switch value {
    case let value as Int:
      value
    case let value as NSNumber:
      value.intValue
    default:
      nil
    }
  }
}

private final class JSONLineAccumulator: @unchecked Sendable {
  struct Result {
    let lines: [Data]
    let exceededLimit: Bool
  }

  private let maximumBytes: Int
  private let lock = NSLock()
  private var buffer = Data()

  init(maximumBytes: Int) {
    self.maximumBytes = maximumBytes
  }

  func append(_ data: Data) -> Result {
    lock.lock()
    defer { lock.unlock() }

    buffer.append(data)
    guard buffer.count <= maximumBytes else {
      buffer.removeAll(keepingCapacity: false)
      return Result(lines: [], exceededLimit: true)
    }

    var lines: [Data] = []
    while let newlineIndex = buffer.firstIndex(of: 0x0A) {
      lines.append(buffer[..<newlineIndex])
      buffer.removeSubrange(...newlineIndex)
    }
    return Result(lines: lines, exceededLimit: false)
  }
}
