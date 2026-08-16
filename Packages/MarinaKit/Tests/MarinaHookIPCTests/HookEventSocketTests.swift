import Foundation
import Testing

@testable import MarinaHookIPC

@Suite("Hook event socket")
struct HookEventSocketTests {
  @Test(
    "delivers one versioned event over a local Unix socket",
    .enabled(
      if: ProcessInfo.processInfo.environment["CODEX_SANDBOX"] == nil,
      "The managed Codex sandbox denies bind(AF_UNIX); run this test in a normal macOS shell."
    )
  )
  func deliversEvent() async throws {
    let socketURL = URL(fileURLWithPath: "/private/tmp")
      .appending(path: "marina-\(UUID().uuidString).sock")
    let server = try HookEventSocketServer(socketURL: socketURL)
    defer { server.stop() }

    let expected = HookEnvelope(
      event: HookEvent(
        agent: .codex,
        kind: .turnStarted,
        occurredAt: Date(timeIntervalSince1970: 1_787_155_200),
        sessionID: "session-42",
        workingDirectory: "/tmp/marina",
        turnID: "turn-7"
      )
    )

    try HookEventSocketClient.send(expected, to: socketURL)
    var iterator = server.events().makeAsyncIterator()
    let received = try await iterator.next()

    #expect(received == expected)
  }
}
