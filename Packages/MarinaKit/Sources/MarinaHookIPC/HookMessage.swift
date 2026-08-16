import Foundation

public enum HookEventKind: String, Codable, Sendable {
  case sessionStarted
  case sessionUpdated
  case turnStarted
  case approvalRequested
  case toolCompleted
  case turnCompleted
  case sessionEnded
}

public enum HookAgent: String, Codable, Sendable {
  case claude
  case codex
}

public enum HookSessionStartSource: String, Codable, Sendable {
  case startup
  case resume
  case clear
  case compact
}

public struct HookEvent: Codable, Hashable, Sendable {
  public let agent: HookAgent
  public let kind: HookEventKind
  public let occurredAt: Date
  public let sessionID: String
  public let workingDirectory: String?
  public let turnID: String?
  public let sessionStartSource: HookSessionStartSource?

  public init(
    agent: HookAgent,
    kind: HookEventKind,
    occurredAt: Date,
    sessionID: String,
    workingDirectory: String?,
    turnID: String? = nil,
    sessionStartSource: HookSessionStartSource? = nil
  ) {
    self.agent = agent
    self.kind = kind
    self.occurredAt = occurredAt
    self.sessionID = sessionID
    self.workingDirectory = workingDirectory
    self.turnID = turnID
    self.sessionStartSource = sessionStartSource
  }
}

public struct HookEnvelope: Codable, Hashable, Sendable {
  public let schemaVersion: Int
  public let event: HookEvent

  public init(
    schemaVersion: Int = HookMessageCodec.currentSchemaVersion,
    event: HookEvent
  ) {
    self.schemaVersion = schemaVersion
    self.event = event
  }
}
