import Foundation

public enum CodexHookAdapter {
  public static func envelope(
    from data: Data,
    occurredAt: Date = Date()
  ) throws -> HookEnvelope? {
    let input = try JSONDecoder().decode(Input.self, from: data)

    let kind: HookEventKind
    switch input.hookEventName {
    case "SessionStart":
      kind = .sessionStarted
    case "UserPromptSubmit":
      kind = .turnStarted
    case "PermissionRequest":
      kind = .approvalRequested
    case "PostToolUse":
      kind = .toolCompleted
    case "Stop":
      kind = .turnCompleted
    case "SessionEnd":
      kind = .sessionEnded
    default:
      return nil
    }

    return HookEnvelope(
      event: HookEvent(
        agent: .codex,
        kind: kind,
        occurredAt: occurredAt,
        sessionID: input.sessionID,
        workingDirectory: input.workingDirectory,
        turnID: input.turnID,
        sessionStartSource: input.sessionStartSource.flatMap(HookSessionStartSource.init(rawValue:))
      )
    )
  }
}

private struct Input: Decodable {
  let sessionID: String
  let workingDirectory: String?
  let hookEventName: String
  let turnID: String?
  let sessionStartSource: String?

  private enum CodingKeys: String, CodingKey {
    case sessionID = "session_id"
    case workingDirectory = "cwd"
    case hookEventName = "hook_event_name"
    case turnID = "turn_id"
    case sessionStartSource = "source"
  }
}
