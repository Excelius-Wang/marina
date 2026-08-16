import Foundation

public enum UsageFailureReason: String, Hashable, Sendable {
  case executableNotFound
  case authenticationRequired
  case unsupportedVersion
  case timedOut
  case invalidData
  case noData
  case unavailable
}

public protocol UsageFailureProviding: Error, Sendable {
  var usageFailureReason: UsageFailureReason { get }
}

public enum UsageState: Hashable, Sendable {
  case loading
  case available(observedAt: Date)
  case unavailable(UsageFailureReason)
  case stale(lastObservedAt: Date, reason: UsageFailureReason)
}

public struct ProviderUsage: Hashable, Sendable {
  public let provider: ProviderKind
  public let snapshot: UsageSnapshot?
  public let state: UsageState

  public init(
    provider: ProviderKind,
    snapshot: UsageSnapshot? = nil,
    state: UsageState
  ) {
    precondition(snapshot == nil || snapshot?.provider == provider)
    self.provider = provider
    self.snapshot = snapshot
    self.state = state
  }
}
