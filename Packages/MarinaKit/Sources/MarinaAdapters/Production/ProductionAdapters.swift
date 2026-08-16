import Foundation
import MarinaCore

public enum ProductionAdapters {
  public static func makeDashboardInputs() -> DashboardInputs {
    let agentSources: [any AgentEventSource]
    if let codexHookSource = try? CodexHookEventSource() {
      agentSources = [codexHookSource]
    } else {
      agentSources = []
    }

    return DashboardInputs(
      agentSources: agentSources,
      usageSources: [CodexUsageSource()],
      usageRefreshInterval: .seconds(5 * 60)
    )
  }
}
