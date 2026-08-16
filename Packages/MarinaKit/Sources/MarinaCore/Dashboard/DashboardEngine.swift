import Foundation

public struct DashboardSnapshot: Hashable, Sendable {
  public let sessions: [AgentSessionSnapshot]
  public let providerUsage: [ProviderUsage]
  public let updatedAt: Date?

  public var usage: [UsageSnapshot] {
    providerUsage.compactMap(\.snapshot)
  }

  public init(
    sessions: [AgentSessionSnapshot],
    providerUsage: [ProviderUsage],
    updatedAt: Date?
  ) {
    self.sessions = sessions
    self.providerUsage = providerUsage
    self.updatedAt = updatedAt
  }

  public static let empty = DashboardSnapshot(
    sessions: [],
    providerUsage: [],
    updatedAt: nil
  )
}

public enum DashboardAction: Hashable, Sendable {
  case focusSession(id: String)
}

public enum DashboardActionResult: Hashable, Sendable {
  case completed
  case unavailable
  case failed(message: String)
}

public struct DashboardInputs: Sendable {
  let agentSources: [any AgentEventSource]
  let usageSources: [any UsageSource]
  let usageRefreshInterval: Duration?
  let focusRouter: (any SessionFocusRouting)?

  public init(
    agentSources: [any AgentEventSource],
    usageSources: [any UsageSource],
    usageRefreshInterval: Duration? = nil,
    focusRouter: (any SessionFocusRouting)? = nil
  ) {
    self.agentSources = agentSources
    self.usageSources = usageSources
    self.usageRefreshInterval = usageRefreshInterval
    self.focusRouter = focusRouter
  }
}

public actor DashboardEngine {
  private enum Lifecycle {
    case idle
    case running
    case shutDown
  }

  private let inputs: DashboardInputs
  private var lifecycle = Lifecycle.idle
  private var sessionsByID: [String: AgentSessionSnapshot] = [:]
  private var usageByProvider: [ProviderKind: ProviderUsage]
  private var subscribers: [UUID: AsyncStream<DashboardSnapshot>.Continuation] = [:]
  private var collectionTasks: [Task<Void, Never>] = []

  public init(inputs: DashboardInputs) {
    self.inputs = inputs
    var providerUsage: [ProviderKind: ProviderUsage] = [:]
    for source in inputs.usageSources {
      providerUsage[source.provider] = ProviderUsage(provider: source.provider, state: .loading)
    }
    self.usageByProvider = providerUsage
  }

  public func run() -> AsyncStream<DashboardSnapshot> {
    let subscription = AsyncStream<DashboardSnapshot>.makeStream()

    guard lifecycle != .shutDown else {
      subscription.continuation.yield(makeSnapshot())
      subscription.continuation.finish()
      return subscription.stream
    }

    let subscriberID = UUID()
    subscribers[subscriberID] = subscription.continuation
    subscription.continuation.onTermination = { [weak self] _ in
      Task {
        await self?.removeSubscriber(subscriberID)
      }
    }
    subscription.continuation.yield(makeSnapshot())
    startCollectionIfNeeded()
    return subscription.stream
  }

  public func perform(_ action: DashboardAction) async -> DashboardActionResult {
    switch action {
    case .focusSession(let id):
      guard
        let target = sessionsByID[id]?.focusTarget,
        let focusRouter = inputs.focusRouter
      else {
        return .unavailable
      }

      do {
        try await focusRouter.focus(target)
        return .completed
      } catch {
        return .failed(message: String(describing: error))
      }
    }
  }

  public func shutdown() {
    guard lifecycle != .shutDown else { return }

    lifecycle = .shutDown
    for task in collectionTasks {
      task.cancel()
    }
    collectionTasks.removeAll()
    for subscriber in subscribers.values {
      subscriber.finish()
    }
    subscribers.removeAll()
  }

  private func startCollectionIfNeeded() {
    guard lifecycle == .idle else { return }
    lifecycle = .running

    for source in inputs.agentSources {
      collectionTasks.append(
        Task { [weak self] in
          do {
            for try await observation in source.events() {
              guard !Task.isCancelled else { return }
              await self?.receive(observation)
            }
          } catch {
            // A source failure is isolated; other sources and subscribers remain active.
          }
        })
    }

    for source in inputs.usageSources {
      let refreshInterval = inputs.usageRefreshInterval
      collectionTasks.append(
        Task { [weak self] in
          while !Task.isCancelled {
            do {
              let observation = try await source.refresh()
              guard !Task.isCancelled else { return }
              await self?.receive(observation)
            } catch is CancellationError {
              return
            } catch {
              await self?.receiveUsageFailure(from: source.provider, error: error)
            }

            guard let refreshInterval else { return }
            do {
              try await Task.sleep(for: refreshInterval)
            } catch {
              return
            }
          }
        })
    }
  }

  private func receive(_ observation: AgentObservation) {
    sessionsByID[observation.id] = observation
    publish()
  }

  private func receive(_ observation: UsageObservation) {
    usageByProvider[observation.provider] = ProviderUsage(
      provider: observation.provider,
      snapshot: observation,
      state: .available(observedAt: observation.observedAt)
    )
    publish()
  }

  private func receiveUsageFailure(from provider: ProviderKind, error: any Error) {
    let reason = (error as? any UsageFailureProviding)?.usageFailureReason ?? .unavailable
    let existing = usageByProvider[provider]?.snapshot
    let providerUsage: ProviderUsage
    if reason == .authenticationRequired {
      providerUsage = ProviderUsage(provider: provider, state: .unavailable(reason))
    } else if let existing {
      providerUsage = ProviderUsage(
        provider: provider,
        snapshot: existing,
        state: .stale(lastObservedAt: existing.observedAt, reason: reason)
      )
    } else {
      providerUsage = ProviderUsage(provider: provider, state: .unavailable(reason))
    }
    usageByProvider[provider] = providerUsage
    publish()
  }

  private func publish() {
    let snapshot = makeSnapshot()
    for subscriber in subscribers.values {
      subscriber.yield(snapshot)
    }
  }

  private func makeSnapshot() -> DashboardSnapshot {
    let sessions = AttentionOrdering.sort(sessionsByID.values)
    let providerUsage = usageByProvider.values.sorted {
      $0.provider.rawValue < $1.provider.rawValue
    }
    let observedAt = providerUsage.compactMap(\.snapshot?.observedAt)
    let updatedAt = (sessions.map(\.observedAt) + observedAt).max()

    return DashboardSnapshot(
      sessions: sessions,
      providerUsage: providerUsage,
      updatedAt: updatedAt
    )
  }

  private func removeSubscriber(_ id: UUID) {
    subscribers.removeValue(forKey: id)
  }
}
