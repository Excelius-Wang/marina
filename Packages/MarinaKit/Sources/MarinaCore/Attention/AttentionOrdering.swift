import Foundation

enum AttentionOrdering {
  static func sort(_ sessions: some Sequence<AgentSessionSnapshot>) -> [AgentSessionSnapshot] {
    sessions.sorted { lhs, rhs in
      let lhsRank = rank(of: lhs.state)
      let rhsRank = rank(of: rhs.state)

      if lhsRank != rhsRank {
        return lhsRank < rhsRank
      }
      if lhs.observedAt != rhs.observedAt {
        return lhs.observedAt > rhs.observedAt
      }
      return lhs.id < rhs.id
    }
  }

  private static func rank(of state: AgentSessionState) -> Int {
    switch state {
    case .needsApproval:
      0
    case .waitingForInput:
      1
    case .working:
      2
    case .unknown:
      3
    case .finished:
      4
    }
  }
}
