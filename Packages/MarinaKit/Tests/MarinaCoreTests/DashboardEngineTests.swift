import Foundation
import Testing

@testable import MarinaCore

@Suite("Dashboard engine")
struct DashboardEngineTests {
  @Test("publishes attention-ordered sessions with usage in one snapshot")
  func publishesCombinedSnapshot() async throws {
    let observedAt = Date(timeIntervalSince1970: 1_786_838_400)
    let workingSession = AgentSessionSnapshot(
      id: "codex-working",
      agent: .codexCLI,
      projectName: "Marina",
      state: .working,
      focusTarget: nil,
      observedAt: observedAt,
      source: .init(name: "test")
    )
    let approvalSession = AgentSessionSnapshot(
      id: "claude-approval",
      agent: .claudeCode,
      projectName: "Website",
      state: .needsApproval,
      focusTarget: nil,
      observedAt: observedAt.addingTimeInterval(1),
      source: .init(name: "test")
    )
    let usage = UsageSnapshot(
      provider: .codex,
      accountLabel: "Personal",
      windows: [
        UsageWindow(
          kind: .rollingWindow,
          usedFraction: 0.32,
          resetsAt: observedAt.addingTimeInterval(3_600)
        )
      ],
      observedAt: observedAt,
      source: .init(name: "test")
    )
    let inputs = DashboardInputs(
      agentSources: [
        StaticAgentSource(observations: [workingSession, approvalSession])
      ],
      usageSources: [StaticUsageSource(observation: usage)]
    )
    let engine = DashboardEngine(inputs: inputs)

    let stream = await engine.run()
    let snapshot = try await firstSnapshot(from: stream) {
      $0.sessions.count == 2 && $0.usage.count == 1
    }

    #expect(snapshot.sessions.map(\.id) == ["claude-approval", "codex-working"])
    #expect(snapshot.usage == [usage])
    #expect(
      snapshot.providerUsage == [
        ProviderUsage(
          provider: .codex,
          snapshot: usage,
          state: .available(observedAt: observedAt)
        )
      ])
    await engine.shutdown()
  }

  @Test("publishes a typed usage failure instead of hiding it")
  func publishesUsageFailure() async throws {
    let engine = DashboardEngine(
      inputs: DashboardInputs(
        agentSources: [],
        usageSources: [FailingUsageSource()]
      )
    )

    let stream = await engine.run()
    let snapshot = try await firstSnapshot(from: stream) {
      $0.providerUsage.contains {
        $0.provider == .codex && $0.state == .unavailable(.authenticationRequired)
      }
    }

    #expect(snapshot.usage.isEmpty)
    #expect(
      snapshot.providerUsage == [
        ProviderUsage(
          provider: .codex,
          state: .unavailable(.authenticationRequired)
        )
      ])
    await engine.shutdown()
  }

  @Test("retains the last successful usage when a later refresh fails")
  func retainsStaleUsage() async throws {
    let observedAt = Date(timeIntervalSince1970: 1_786_838_400)
    let usage = UsageSnapshot(
      provider: .codex,
      accountLabel: "Plus",
      windows: [
        UsageWindow(kind: .weekly, usedFraction: 0.4, resetsAt: nil)
      ],
      observedAt: observedAt,
      source: .init(name: "test")
    )
    let engine = DashboardEngine(
      inputs: DashboardInputs(
        agentSources: [],
        usageSources: [SucceedsThenFailsUsageSource(observation: usage)],
        usageRefreshInterval: .milliseconds(10)
      )
    )

    let stream = await engine.run()
    let snapshot = try await firstSnapshot(from: stream) {
      $0.providerUsage.contains {
        $0.state == .stale(lastObservedAt: observedAt, reason: .timedOut)
      }
    }

    #expect(snapshot.usage == [usage])
    await engine.shutdown()
  }

  @Test("clears cached usage when authentication expires")
  func clearsCachedUsageAfterAuthenticationFailure() async throws {
    let observedAt = Date(timeIntervalSince1970: 1_786_838_400)
    let usage = UsageSnapshot(
      provider: .codex,
      accountLabel: "Plus",
      windows: [
        UsageWindow(kind: .weekly, usedFraction: 0.4, resetsAt: nil)
      ],
      observedAt: observedAt,
      source: .init(name: "test")
    )
    let engine = DashboardEngine(
      inputs: DashboardInputs(
        agentSources: [],
        usageSources: [SucceedsThenLosesAuthenticationUsageSource(observation: usage)],
        usageRefreshInterval: .milliseconds(10)
      )
    )

    let stream = await engine.run()
    let snapshot = try await firstSnapshot(from: stream) {
      $0.providerUsage.contains {
        $0.state == .unavailable(.authenticationRequired)
      }
    }

    #expect(snapshot.usage.isEmpty)
    await engine.shutdown()
  }
}

private struct StaticAgentSource: AgentEventSource {
  let observations: [AgentObservation]

  func events() -> AsyncThrowingStream<AgentObservation, Error> {
    AsyncThrowingStream { continuation in
      for observation in observations {
        continuation.yield(observation)
      }
      continuation.finish()
    }
  }
}

private struct StaticUsageSource: UsageSource {
  let observation: UsageObservation
  var provider: ProviderKind { observation.provider }

  func refresh() async throws -> UsageObservation {
    observation
  }
}

private struct FailingUsageSource: UsageSource {
  let provider = ProviderKind.codex

  func refresh() async throws -> UsageObservation {
    throw TestUsageError()
  }
}

private struct TestUsageError: UsageFailureProviding {
  let usageFailureReason = UsageFailureReason.authenticationRequired
}

private actor SucceedsThenFailsUsageSource: UsageSource {
  nonisolated let provider = ProviderKind.codex
  private let observation: UsageObservation
  private var refreshCount = 0

  init(observation: UsageObservation) {
    self.observation = observation
  }

  func refresh() async throws -> UsageObservation {
    defer { refreshCount += 1 }
    if refreshCount == 0 {
      return observation
    }
    throw TimeoutUsageError()
  }
}

private struct TimeoutUsageError: UsageFailureProviding {
  let usageFailureReason = UsageFailureReason.timedOut
}

private actor SucceedsThenLosesAuthenticationUsageSource: UsageSource {
  nonisolated let provider = ProviderKind.codex
  private let observation: UsageObservation
  private var refreshCount = 0

  init(observation: UsageObservation) {
    self.observation = observation
  }

  func refresh() async throws -> UsageObservation {
    defer { refreshCount += 1 }
    if refreshCount == 0 {
      return observation
    }
    throw TestUsageError()
  }
}

private enum SnapshotTimeout: Error {
  case elapsed
}

private func firstSnapshot(
  from stream: AsyncStream<DashboardSnapshot>,
  matching predicate: @escaping @Sendable (DashboardSnapshot) -> Bool
) async throws -> DashboardSnapshot {
  try await withThrowingTaskGroup(of: DashboardSnapshot.self) { group in
    group.addTask {
      for await snapshot in stream where predicate(snapshot) {
        return snapshot
      }
      throw SnapshotTimeout.elapsed
    }
    group.addTask {
      try await Task.sleep(for: .seconds(2))
      throw SnapshotTimeout.elapsed
    }

    let snapshot = try await group.next() ?? { throw SnapshotTimeout.elapsed }()
    group.cancelAll()
    return snapshot
  }
}
