import Foundation
import Testing

@testable import MarinaHookIPC

@Suite("Codex Hook adapter")
struct CodexHookAdapterTests {
  @Test("session start retains only the lifecycle source")
  func reducesSessionStart() throws {
    let input = Data(
      #"{"session_id":"session-42","cwd":"/tmp/marina","hook_event_name":"SessionStart","model":"gpt-5","permission_mode":"default","transcript_path":"/tmp/private.jsonl","source":"compact"}"#
        .utf8
    )

    let optionalEnvelope = try CodexHookAdapter.envelope(
      from: input,
      occurredAt: Date(timeIntervalSince1970: 1_787_155_200)
    )
    let envelope = try #require(optionalEnvelope)

    #expect(envelope.event.kind == .sessionStarted)
    #expect(envelope.event.sessionStartSource == .compact)
    #expect(envelope.event.turnID == nil)
  }

  @Test("an added upstream session source remains forward compatible")
  func acceptsUnknownSessionStartSource() throws {
    let input = Data(
      #"{"session_id":"session-42","cwd":"/tmp/marina","hook_event_name":"SessionStart","source":"future-source"}"#
        .utf8
    )

    let optionalEnvelope = try CodexHookAdapter.envelope(from: input)
    let envelope = try #require(optionalEnvelope)

    #expect(envelope.event.kind == .sessionStarted)
    #expect(envelope.event.sessionStartSource == nil)
  }

  @Test("turn submission becomes a privacy-reduced IPC event")
  func reducesUserPromptSubmission() throws {
    let input = Data(
      #"{"session_id":"session-42","cwd":"/Users/example/SecretProject","hook_event_name":"UserPromptSubmit","model":"gpt-5","permission_mode":"default","transcript_path":"/Users/example/.codex/secret.jsonl","turn_id":"turn-7","prompt":"DO NOT LEAK THIS PROMPT"}"#
        .utf8
    )
    let occurredAt = Date(timeIntervalSince1970: 1_787_155_200)

    let optionalEnvelope = try CodexHookAdapter.envelope(from: input, occurredAt: occurredAt)
    let envelope = try #require(optionalEnvelope)

    #expect(envelope.event.agent == .codex)
    #expect(envelope.event.kind == .turnStarted)
    #expect(envelope.event.sessionID == "session-42")
    #expect(envelope.event.workingDirectory == "/Users/example/SecretProject")
    #expect(envelope.event.turnID == "turn-7")
    #expect(envelope.event.occurredAt == occurredAt)

    let wireMessage = String(decoding: try HookMessageCodec.encode(envelope), as: UTF8.self)
    #expect(!wireMessage.contains("DO NOT LEAK THIS PROMPT"))
    #expect(!wireMessage.contains("secret.jsonl"))
    #expect(!wireMessage.contains("gpt-5"))
  }

  @Test("supported lifecycle hooks preserve their semantic transition")
  func mapsRemainingLifecycleEvents() throws {
    let payloads = [
      #"{"session_id":"session-42","cwd":"/tmp/marina","hook_event_name":"PermissionRequest","turn_id":"turn-7","tool_name":"shell","tool_input":{"command":"SECRET"}}"#,
      #"{"session_id":"session-42","cwd":"/tmp/marina","hook_event_name":"PostToolUse","turn_id":"turn-7","tool_name":"shell","tool_input":{"command":"SECRET"},"tool_response":{"output":"PRIVATE"}}"#,
      #"{"session_id":"session-42","cwd":"/tmp/marina","hook_event_name":"Stop","turn_id":"turn-7","stop_hook_active":false,"last_assistant_message":"PRIVATE"}"#,
      #"{"session_id":"session-42","cwd":"/tmp/marina","hook_event_name":"SessionEnd","reason":"other","transcript_path":"/tmp/private.jsonl"}"#,
    ]

    let events = try payloads.compactMap {
      try CodexHookAdapter.envelope(from: Data($0.utf8))?.event
    }

    #expect(
      events.map(\.kind) == [
        .approvalRequested,
        .toolCompleted,
        .turnCompleted,
        .sessionEnded,
      ])
    #expect(events.map(\.turnID) == ["turn-7", "turn-7", "turn-7", nil])
  }
}
