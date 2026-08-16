import Foundation
import MarinaCore
import MarinaHookIPC
import Testing

@testable import MarinaAdapters

@Suite("Codex Hook event source")
struct CodexHookEventSourceTests {
  @Test("publishes the complete Codex session lifecycle")
  func publishesLifecycle() async throws {
    let envelopes = AsyncThrowingStream<HookEnvelope, Error> { continuation in
      continuation.yield(envelope(.sessionStarted, at: 1, source: .startup))
      continuation.yield(envelope(.turnStarted, at: 2, turnID: "turn-7"))
      continuation.yield(envelope(.approvalRequested, at: 3, turnID: "turn-7"))
      continuation.yield(envelope(.toolCompleted, at: 4, turnID: "turn-7"))
      continuation.yield(envelope(.turnCompleted, at: 5, turnID: "turn-7"))
      continuation.yield(envelope(.sessionEnded, at: 6))
      continuation.finish()
    }
    let source = CodexHookEventSource(envelopes: envelopes)

    var observations: [AgentObservation] = []
    for try await observation in source.events() {
      observations.append(observation)
    }

    #expect(
      observations.map(\.state) == [
        .waitingForInput,
        .working,
        .needsApproval,
        .working,
        .waitingForInput,
        .finished,
      ])
    #expect(observations.allSatisfy { $0.id == "session-42" })
    #expect(observations.allSatisfy { $0.agent == .codexCLI })
    #expect(observations.allSatisfy { $0.projectName == "marina" })
    #expect(observations.allSatisfy { $0.source == ObservationSource(name: "codex-hook") })
  }

  @Test("a completed turn cannot return to approval when an async hook arrives late")
  func ignoresLateApprovalForCompletedTurn() async throws {
    let envelopes = AsyncThrowingStream<HookEnvelope, Error> { continuation in
      continuation.yield(envelope(.turnStarted, at: 1, turnID: "turn-7"))
      continuation.yield(envelope(.turnCompleted, at: 2, turnID: "turn-7"))
      continuation.yield(envelope(.approvalRequested, at: 3, turnID: "turn-7"))
      continuation.finish()
    }
    let source = CodexHookEventSource(envelopes: envelopes)

    var states: [AgentSessionState] = []
    for try await observation in source.events() {
      states.append(observation.state)
    }

    #expect(states == [.working, .waitingForInput])
  }
}

private func envelope(
  _ kind: HookEventKind,
  at seconds: TimeInterval,
  turnID: String? = nil,
  source: HookSessionStartSource? = nil
) -> HookEnvelope {
  HookEnvelope(
    event: HookEvent(
      agent: .codex,
      kind: kind,
      occurredAt: Date(timeIntervalSince1970: seconds),
      sessionID: "session-42",
      workingDirectory: "/tmp/marina",
      turnID: turnID,
      sessionStartSource: source
    )
  )
}
