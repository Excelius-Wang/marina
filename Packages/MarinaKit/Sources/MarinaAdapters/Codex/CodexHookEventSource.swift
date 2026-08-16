import Foundation
import MarinaCore
import MarinaHookIPC

public struct CodexHookEventSource: AgentEventSource {
  private let makeEnvelopes: @Sendable () -> AsyncThrowingStream<HookEnvelope, Error>

  public init(socketURL: URL = HookSocketLocation.currentURL()) throws {
    let server = try HookEventSocketServer(socketURL: socketURL)
    self.makeEnvelopes = { server.events() }
  }

  public init(envelopes: AsyncThrowingStream<HookEnvelope, Error>) {
    self.makeEnvelopes = { envelopes }
  }

  public func events() -> AsyncThrowingStream<AgentObservation, Error> {
    let upstream = makeEnvelopes()
    return AsyncThrowingStream { continuation in
      let collectionTask = Task {
        var reducer = CodexSessionReducer()
        do {
          for try await envelope in upstream {
            guard !Task.isCancelled else { return }
            if let observation = reducer.reduce(envelope.event) {
              continuation.yield(observation)
            }
          }
          continuation.finish()
        } catch is CancellationError {
          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }
      }
      continuation.onTermination = { _ in
        collectionTask.cancel()
      }
    }
  }
}

private struct CodexSessionReducer {
  private struct Session {
    var state: AgentSessionState
    var activeTurnID: String?
    var workingDirectory: String?
    var observedAt: Date
    var completedTurnID: String? = nil
  }

  private var sessions: [String: Session] = [:]

  mutating func reduce(_ event: HookEvent) -> AgentObservation? {
    guard event.agent == .codex else { return nil }
    let current = sessions[event.sessionID]
    if let current, event.occurredAt < current.observedAt {
      return nil
    }

    let updated: Session
    switch event.kind {
    case .sessionStarted:
      if event.sessionStartSource == .compact, var current {
        current.workingDirectory = event.workingDirectory ?? current.workingDirectory
        current.observedAt = event.occurredAt
        updated = current
      } else {
        updated = Session(
          state: .waitingForInput,
          activeTurnID: nil,
          workingDirectory: event.workingDirectory,
          observedAt: event.occurredAt
        )
      }

    case .turnStarted:
      updated = Session(
        state: .working,
        activeTurnID: event.turnID,
        workingDirectory: event.workingDirectory ?? current?.workingDirectory,
        observedAt: event.occurredAt
      )

    case .approvalRequested:
      guard
        let turnID = event.turnID,
        current?.completedTurnID != turnID,
        current?.activeTurnID == nil || current?.activeTurnID == turnID
      else {
        return nil
      }
      updated = Session(
        state: .needsApproval,
        activeTurnID: turnID,
        workingDirectory: event.workingDirectory ?? current?.workingDirectory,
        observedAt: event.occurredAt
      )

    case .toolCompleted:
      guard
        let current,
        let turnID = event.turnID,
        current.activeTurnID == turnID
      else {
        return nil
      }
      updated = Session(
        state: .working,
        activeTurnID: turnID,
        workingDirectory: event.workingDirectory ?? current.workingDirectory,
        observedAt: event.occurredAt
      )

    case .turnCompleted:
      guard
        let current,
        let turnID = event.turnID,
        current.activeTurnID == turnID
      else {
        return nil
      }
      updated = Session(
        state: .waitingForInput,
        activeTurnID: nil,
        workingDirectory: event.workingDirectory ?? current.workingDirectory,
        observedAt: event.occurredAt,
        completedTurnID: turnID
      )

    case .sessionEnded:
      updated = Session(
        state: .finished,
        activeTurnID: nil,
        workingDirectory: event.workingDirectory ?? current?.workingDirectory,
        observedAt: event.occurredAt
      )

    case .sessionUpdated:
      return nil
    }

    sessions[event.sessionID] = updated
    return AgentSessionSnapshot(
      id: event.sessionID,
      agent: .codexCLI,
      projectName: projectName(for: updated.workingDirectory),
      state: updated.state,
      focusTarget: nil,
      observedAt: updated.observedAt,
      source: ObservationSource(name: "codex-hook")
    )
  }

  private func projectName(for workingDirectory: String?) -> String? {
    guard let workingDirectory else { return nil }
    let name = URL(fileURLWithPath: workingDirectory).lastPathComponent
    return name.isEmpty ? nil : name
  }
}
