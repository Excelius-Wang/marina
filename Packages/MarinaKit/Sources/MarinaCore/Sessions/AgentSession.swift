import Foundation

public enum AgentKind: String, CaseIterable, Sendable {
  case claudeCode
  case codexCLI
}

public enum AgentSessionState: String, Sendable {
  case working
  case waitingForInput
  case needsApproval
  case finished
  case unknown
}

public struct ObservationSource: Hashable, Sendable {
  public let name: String

  public init(name: String) {
    self.name = name
  }
}

public struct FocusTarget: Hashable, Sendable {
  public let applicationBundleIdentifier: String
  public let sessionIdentifier: String?

  public init(
    applicationBundleIdentifier: String,
    sessionIdentifier: String? = nil
  ) {
    self.applicationBundleIdentifier = applicationBundleIdentifier
    self.sessionIdentifier = sessionIdentifier
  }
}

public struct AgentSessionSnapshot: Identifiable, Hashable, Sendable {
  public let id: String
  public let agent: AgentKind
  public let projectName: String?
  public let state: AgentSessionState
  public let focusTarget: FocusTarget?
  public let observedAt: Date
  public let source: ObservationSource

  public init(
    id: String,
    agent: AgentKind,
    projectName: String?,
    state: AgentSessionState,
    focusTarget: FocusTarget?,
    observedAt: Date,
    source: ObservationSource
  ) {
    self.id = id
    self.agent = agent
    self.projectName = projectName
    self.state = state
    self.focusTarget = focusTarget
    self.observedAt = observedAt
    self.source = source
  }
}

public typealias AgentObservation = AgentSessionSnapshot

public protocol AgentEventSource: Sendable {
  func events() -> AsyncThrowingStream<AgentObservation, Error>
}

public protocol SessionFocusRouting: Sendable {
  func focus(_ target: FocusTarget) async throws
}
