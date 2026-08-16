import Foundation
import MarinaCore
import Observation

@MainActor
final class AppModel: Observable {
  var snapshot: DashboardSnapshot {
    observationRegistrar.access(self, keyPath: \.snapshot)
    return snapshotStorage
  }

  var primarySession: AgentSessionSnapshot? {
    snapshot.sessions.first
  }

  var primaryUsageWindow: UsageWindow? {
    snapshot.providerUsage.first?.snapshot?.windows.first
  }

  var primaryProviderUsage: ProviderUsage? {
    snapshot.providerUsage.first
  }

  private let engine: DashboardEngine
  private let observationRegistrar = ObservationRegistrar()
  private var observationTask: Task<Void, Never>?
  private var snapshotStorage = DashboardSnapshot.empty

  init(engine: DashboardEngine) {
    self.engine = engine
  }

  func start() {
    guard observationTask == nil else { return }

    observationTask = Task { [weak self, engine] in
      let stream = await engine.run()
      for await snapshot in stream {
        guard !Task.isCancelled else { return }
        self?.updateSnapshot(snapshot)
      }
    }
  }

  func stop() {
    observationTask?.cancel()
    observationTask = nil
    Task { [engine] in
      await engine.shutdown()
    }
  }

  private func updateSnapshot(_ snapshot: DashboardSnapshot) {
    observationRegistrar.withMutation(of: self, keyPath: \.snapshot) {
      snapshotStorage = snapshot
    }
  }
}
