import Foundation

public enum ProviderKind: String, CaseIterable, Sendable {
  case claude
  case codex
}

public enum UsageWindowKind: String, Sendable {
  case rollingWindow
  case weekly
}

public struct UsageWindow: Hashable, Sendable {
  public let kind: UsageWindowKind
  public let usedFraction: Double
  public let resetsAt: Date?

  public init(
    kind: UsageWindowKind,
    usedFraction: Double,
    resetsAt: Date?
  ) {
    self.kind = kind
    self.usedFraction = min(max(usedFraction, 0), 1)
    self.resetsAt = resetsAt
  }
}

public struct UsageSnapshot: Hashable, Sendable {
  public let provider: ProviderKind
  public let accountLabel: String?
  public let windows: [UsageWindow]
  public let observedAt: Date
  public let source: ObservationSource

  public init(
    provider: ProviderKind,
    accountLabel: String?,
    windows: [UsageWindow],
    observedAt: Date,
    source: ObservationSource
  ) {
    self.provider = provider
    self.accountLabel = accountLabel
    self.windows = windows
    self.observedAt = observedAt
    self.source = source
  }
}

public typealias UsageObservation = UsageSnapshot

public protocol UsageSource: Sendable {
  var provider: ProviderKind { get }

  func refresh() async throws -> UsageObservation
}
