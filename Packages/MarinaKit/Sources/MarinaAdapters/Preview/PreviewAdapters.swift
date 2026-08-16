import Foundation
import MarinaCore

public enum PreviewAdapters {
  public static func makeDashboardInputs(now: Date = Date()) -> DashboardInputs {
    let usage = UsageSnapshot(
      provider: .codex,
      accountLabel: "Personal",
      windows: [
        UsageWindow(
          kind: .rollingWindow,
          usedFraction: 0.32,
          resetsAt: now.addingTimeInterval(2 * 60 * 60)
        )
      ],
      observedAt: now,
      source: ObservationSource(name: "preview")
    )

    return DashboardInputs(
      agentSources: [PreviewAgentAdapters.makeSource(now: now)],
      usageSources: [PreviewUsageSource(usage: usage)]
    )
  }
}

enum PreviewAgentAdapters {
  static func makeSource(now: Date) -> any AgentEventSource {
    let session = AgentSessionSnapshot(
      id: "preview-codex-session",
      agent: .codexCLI,
      projectName: "Marina",
      state: .working,
      focusTarget: nil,
      observedAt: now,
      source: ObservationSource(name: "preview")
    )
    return PreviewAgentSource(session: session)
  }
}

private struct PreviewAgentSource: AgentEventSource {
  let session: AgentSessionSnapshot

  func events() -> AsyncThrowingStream<AgentObservation, Error> {
    AsyncThrowingStream { continuation in
      continuation.yield(session)
      continuation.finish()
    }
  }
}

private struct PreviewUsageSource: UsageSource {
  let usage: UsageSnapshot
  var provider: ProviderKind { usage.provider }

  func refresh() async throws -> UsageObservation {
    usage
  }
}
