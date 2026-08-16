import Foundation
import Testing

@testable import MarinaHookIPC

@Suite("Hook command")
struct HookCommandTests {
  @Test("socket failure is reported as fail-open instead of escaping")
  func failsOpenWhenAppIsUnavailable() {
    let input = Data(
      #"{"session_id":"session-42","cwd":"/tmp/marina","hook_event_name":"UserPromptSubmit","turn_id":"turn-7","prompt":"PRIVATE"}"#
        .utf8
    )

    let result = HookCommand.process(input: input) { _ in
      throw Unavailable()
    }

    #expect(result == .failedOpen)
  }
}

private struct Unavailable: Error {}
