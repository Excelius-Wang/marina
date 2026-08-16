import Foundation

public enum HookCommandResult: Equatable, Sendable {
  case forwarded
  case ignored
  case failedOpen
}

public enum HookCommand {
  public static let maximumInputSize = 4 * 1_024 * 1_024

  public static func process(
    input: Data,
    occurredAt: Date = Date(),
    send: (HookEnvelope) throws -> Void
  ) -> HookCommandResult {
    guard input.count <= maximumInputSize else {
      return .failedOpen
    }

    do {
      guard let envelope = try CodexHookAdapter.envelope(from: input, occurredAt: occurredAt) else {
        return .ignored
      }
      try send(envelope)
      return .forwarded
    } catch {
      return .failedOpen
    }
  }
}
