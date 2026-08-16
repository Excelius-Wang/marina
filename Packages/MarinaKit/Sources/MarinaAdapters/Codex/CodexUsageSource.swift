import Foundation
import MarinaCore

public enum CodexUsageSourceError: Error, Equatable, LocalizedError, Sendable,
  UsageFailureProviding
{
  case executableNotFound
  case unsupportedVersion
  case notAuthenticated
  case chatGPTAuthenticationRequired
  case timedOut
  case processExited
  case protocolError(code: Int?)
  case invalidPayload
  case noUsableWindows
  case unavailable

  public var errorDescription: String? {
    descriptor.message
  }

  public var usageFailureReason: UsageFailureReason {
    descriptor.reason
  }

  private var descriptor: CodexUsageErrorDescriptor {
    switch self {
    case .executableNotFound:
      CodexUsageErrorDescriptor(
        message: "Codex CLI was not found. Install or select Codex, then try again.",
        reason: .executableNotFound
      )
    case .unsupportedVersion:
      CodexUsageErrorDescriptor(
        message: "This Codex CLI does not support usage reporting. Update Codex, then try again.",
        reason: .unsupportedVersion
      )
    case .notAuthenticated:
      CodexUsageErrorDescriptor(
        message: "Sign in to Codex to see usage.",
        reason: .authenticationRequired
      )
    case .chatGPTAuthenticationRequired:
      CodexUsageErrorDescriptor(
        message: "Codex usage requires a ChatGPT sign-in.",
        reason: .authenticationRequired
      )
    case .timedOut:
      CodexUsageErrorDescriptor(
        message: "Codex did not respond in time.",
        reason: .timedOut
      )
    case .processExited:
      CodexUsageErrorDescriptor(
        message: "Codex stopped before returning usage.",
        reason: .unavailable
      )
    case .protocolError:
      CodexUsageErrorDescriptor(
        message: "Codex could not return usage right now.",
        reason: .unavailable
      )
    case .invalidPayload:
      CodexUsageErrorDescriptor(
        message: "Codex returned usage data Marina could not read.",
        reason: .invalidData
      )
    case .noUsableWindows:
      CodexUsageErrorDescriptor(
        message: "Codex did not return any supported usage windows.",
        reason: .noData
      )
    case .unavailable:
      CodexUsageErrorDescriptor(
        message: "Codex usage is temporarily unavailable.",
        reason: .unavailable
      )
    }
  }
}

private struct CodexUsageErrorDescriptor {
  let message: String
  let reason: UsageFailureReason
}

struct CodexAppServerSnapshot: Sendable {
  let account: Data
  let rateLimits: Data
}

public struct CodexUsageSource: UsageSource {
  public let provider = ProviderKind.codex

  private let now: @Sendable () -> Date
  private let fetchSnapshot: @Sendable () async throws -> CodexAppServerSnapshot

  public init() {
    let session = CodexClientSession {
      guard let executableURL = CodexExecutableResolver.resolve() else {
        throw CodexUsageSourceError.executableNotFound
      }
      return try CodexAppServerClient(executableURL: executableURL)
    }
    self.init(
      now: Date.init,
      fetchSnapshot: {
        try await session.fetchSnapshot()
      }
    )
  }

  init(
    executableURL: URL,
    now: @escaping @Sendable () -> Date = Date.init
  ) {
    let session = CodexClientSession {
      try CodexAppServerClient(executableURL: executableURL)
    }
    self.init(
      now: now,
      fetchSnapshot: {
        try await session.fetchSnapshot()
      }
    )
  }

  init(
    now: @escaping @Sendable () -> Date = Date.init,
    fetchSnapshot: @escaping @Sendable () async throws -> CodexAppServerSnapshot
  ) {
    self.now = now
    self.fetchSnapshot = fetchSnapshot
  }

  public func refresh() async throws -> UsageObservation {
    let snapshot: CodexAppServerSnapshot
    do {
      snapshot = try await fetchSnapshot()
    } catch let error as CodexUsageSourceError {
      throw error
    } catch {
      throw CodexUsageSourceError.unavailable
    }

    do {
      let account = try JSONDecoder().decode(AccountResponse.self, from: snapshot.account)
      let response = try JSONDecoder().decode(RateLimitsResponse.self, from: snapshot.rateLimits)
      let rateLimits = response.codexRateLimits()
      let windows = rateLimits.normalizedWindows()

      guard !windows.isEmpty else {
        throw CodexUsageSourceError.noUsableWindows
      }

      return UsageSnapshot(
        provider: .codex,
        accountLabel: account.accountLabel ?? rateLimits.planType?.displayName,
        windows: windows,
        observedAt: now(),
        source: ObservationSource(name: "codex-app-server")
      )
    } catch let error as CodexUsageSourceError {
      throw error
    } catch {
      throw CodexUsageSourceError.invalidPayload
    }
  }
}

private struct AccountResponse: Decodable {
  let account: Account?

  var accountLabel: String? {
    switch account {
    case .chatGPT(_, let planType):
      planType.displayName
    case .apiKey, .other, .none:
      nil
    }
  }

}

private enum Account: Decodable {
  case apiKey
  case chatGPT(email: String?, planType: String)
  case other

  private enum CodingKeys: String, CodingKey {
    case type
    case email
    case planType
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let type = try container.decode(String.self, forKey: .type)
    switch type {
    case "apiKey":
      self = .apiKey
    case "chatgpt":
      self = .chatGPT(
        email: try container.decodeIfPresent(String.self, forKey: .email),
        planType: try container.decode(String.self, forKey: .planType)
      )
    default:
      self = .other
    }
  }
}

private struct RateLimitsResponse: Decodable {
  let rateLimits: RateLimitSnapshot
  let rateLimitsByLimitId: [String: RateLimitSnapshot]?

  func codexRateLimits() -> RateLimitSnapshot {
    rateLimitsByLimitId?["codex"] ?? rateLimits
  }
}

private actor CodexClientSession {
  private let makeClient: @Sendable () throws -> CodexAppServerClient
  private var client: CodexAppServerClient?

  init(makeClient: @escaping @Sendable () throws -> CodexAppServerClient) {
    self.makeClient = makeClient
  }

  func fetchSnapshot() async throws -> CodexAppServerSnapshot {
    let activeClient: CodexAppServerClient
    if let client {
      activeClient = client
    } else {
      let newClient = try makeClient()
      client = newClient
      activeClient = newClient
    }

    do {
      return try await activeClient.fetchSnapshot()
    } catch {
      activeClient.shutdown()
      client = nil
      throw error
    }
  }
}

private struct RateLimitSnapshot: Decodable {
  let planType: String?
  let primary: RateLimitWindow?
  let secondary: RateLimitWindow?

  func normalizedWindows() -> [UsageWindow] {
    [primary, secondary]
      .compactMap { $0?.usageWindow }
      .sorted { $0.kind.sortOrder < $1.kind.sortOrder }
  }
}

private struct RateLimitWindow: Decodable {
  let usedPercent: Double
  let windowDurationMins: Int?
  let resetsAt: Int64?

  var usageWindow: UsageWindow? {
    let kind: UsageWindowKind
    switch windowDurationMins {
    case 300:
      kind = .rollingWindow
    case 10_080:
      kind = .weekly
    default:
      return nil
    }

    return UsageWindow(
      kind: kind,
      usedFraction: usedPercent / 100,
      resetsAt: resetsAt.map { Date(timeIntervalSince1970: TimeInterval($0)) }
    )
  }
}

extension UsageWindowKind {
  fileprivate var sortOrder: Int {
    switch self {
    case .rollingWindow:
      0
    case .weekly:
      1
    }
  }
}

extension String {
  fileprivate var displayName: String {
    split(separator: "_")
      .map { $0.capitalized }
      .joined(separator: " ")
  }
}

private enum CodexExecutableResolver {
  static func resolve(
    environment: [String: String] = ProcessInfo.processInfo.environment,
    homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
  ) -> URL? {
    var candidates: [URL] = []
    if let path = environment["PATH"] {
      candidates +=
        path
        .split(separator: ":", omittingEmptySubsequences: true)
        .map { URL(fileURLWithPath: String($0), isDirectory: true).appending(path: "codex") }
    }
    candidates += [
      homeDirectory.appending(path: ".local/bin/codex"),
      URL(fileURLWithPath: "/opt/homebrew/bin/codex"),
      URL(fileURLWithPath: "/usr/local/bin/codex"),
    ]

    var visited = Set<String>()
    for candidate in candidates {
      let resolved = candidate.standardizedFileURL.resolvingSymlinksInPath()
      guard visited.insert(resolved.path).inserted else { continue }

      var isDirectory: ObjCBool = false
      guard
        FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDirectory),
        !isDirectory.boolValue,
        FileManager.default.isExecutableFile(atPath: resolved.path)
      else {
        continue
      }
      return resolved
    }
    return nil
  }
}
