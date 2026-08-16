import Foundation
import Testing

@testable import MarinaHookIPC

@Suite("Hook message codec")
struct HookMessageCodecTests {
  @Test("decodes the version-one wire format")
  func decodesVersionOneMessage() throws {
    let payload = Data(
      #"{"event":{"agent":"codex","kind":"sessionStarted","occurredAt":"2026-08-16T00:00:00Z","sessionID":"session-42","workingDirectory":"/tmp/marina"},"schemaVersion":1}"#
        .utf8
    )

    let envelope = try HookMessageCodec.decode(payload)

    #expect(envelope.schemaVersion == 1)
    #expect(envelope.event.agent == .codex)
    #expect(envelope.event.kind == .sessionStarted)
    #expect(envelope.event.sessionID == "session-42")
    #expect(envelope.event.workingDirectory == "/tmp/marina")
    #expect(envelope.event.occurredAt == Date(timeIntervalSince1970: 1_786_838_400))
  }

  @Test("rejects an unknown agent at the IPC boundary")
  func rejectsUnknownAgent() {
    let payload = Data(
      #"{"event":{"agent":"unknown-agent","kind":"sessionStarted","occurredAt":"2026-08-16T00:00:00Z","sessionID":"session-42","workingDirectory":null},"schemaVersion":1}"#
        .utf8
    )

    #expect(throws: DecodingError.self) {
      try HookMessageCodec.decode(payload)
    }
  }

  @Test("round trips subsecond occurrence time for async ordering")
  func preservesSubsecondOccurrenceTime() throws {
    let occurredAt = Date(timeIntervalSince1970: 1_787_155_200.123)
    let envelope = HookEnvelope(
      event: HookEvent(
        agent: .codex,
        kind: .turnStarted,
        occurredAt: occurredAt,
        sessionID: "session-42",
        workingDirectory: nil,
        turnID: "turn-7"
      )
    )

    let decoded = try HookMessageCodec.decode(HookMessageCodec.encode(envelope))

    #expect(abs(decoded.event.occurredAt.timeIntervalSince(occurredAt)) < 0.001)
  }
}
