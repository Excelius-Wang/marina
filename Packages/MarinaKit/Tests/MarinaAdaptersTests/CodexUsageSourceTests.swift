import Foundation
import MarinaCore
import Testing

@testable import MarinaAdapters

@Suite("Codex usage source")
struct CodexUsageSourceTests {
  @Test("reads usage through the Codex app-server protocol")
  func readsUsageThroughAppServer() async throws {
    let executableURL = try executableFixture(named: "codex-app-server-stub")
    defer { try? FileManager.default.removeItem(at: executableURL.deletingLastPathComponent()) }

    let observedAt = Date(timeIntervalSince1970: 1_787_155_200)
    let source = CodexUsageSource(executableURL: executableURL, now: { observedAt })

    let observation = try await source.refresh()

    #expect(observation.provider == .codex)
    #expect(observation.windows.map(\.kind) == [.rollingWindow, .weekly])
    #expect(observation.windows.map(\.usedFraction) == [0.27, 0.41])
    #expect(observation.observedAt == observedAt)
  }

  @Test("reuses one app-server process across refreshes")
  func reusesAppServerProcess() async throws {
    let executableURL = try executableFixture(named: "codex-app-server-stub")
    defer { try? FileManager.default.removeItem(at: executableURL.deletingLastPathComponent()) }

    let source = CodexUsageSource(executableURL: executableURL)

    _ = try await source.refresh()
    _ = try await source.refresh()
  }

  @Test("normalizes the Codex bucket by window duration")
  func normalizesCodexBucket() async throws {
    let observedAt = Date(timeIntervalSince1970: 1_787_155_200)
    let source = CodexUsageSource(
      now: { observedAt },
      fetchSnapshot: {
        CodexAppServerSnapshot(
          account: try fixture(named: "account-chatgpt"),
          rateLimits: try fixture(named: "rate-limits-multiple-buckets")
        )
      }
    )

    let observation = try await source.refresh()

    #expect(observation.provider == .codex)
    #expect(observation.accountLabel == "Plus")
    #expect(observation.observedAt == observedAt)
    #expect(observation.source == ObservationSource(name: "codex-app-server"))
    #expect(
      observation.windows == [
        UsageWindow(
          kind: .rollingWindow,
          usedFraction: 0.27,
          resetsAt: Date(timeIntervalSince1970: 1_787_160_600)
        ),
        UsageWindow(
          kind: .weekly,
          usedFraction: 0.41,
          resetsAt: Date(timeIntervalSince1970: 1_787_673_600)
        ),
      ])
  }

  @Test("accepts a weekly window in the primary slot")
  func acceptsWeeklyOnlyPrimaryWindow() async throws {
    let source = CodexUsageSource(
      fetchSnapshot: {
        CodexAppServerSnapshot(
          account: try fixture(named: "account-chatgpt"),
          rateLimits: try fixture(named: "rate-limits-weekly-only")
        )
      }
    )

    let observation = try await source.refresh()

    #expect(observation.windows.count == 1)
    #expect(observation.windows.first?.kind == .weekly)
    #expect(observation.windows.first?.usedFraction == 0.18)
  }

  @Test("falls back to the legacy bucket when the bucket map has no Codex entry")
  func fallsBackToLegacyBucket() async throws {
    let source = CodexUsageSource(
      fetchSnapshot: {
        CodexAppServerSnapshot(
          account: try fixture(named: "account-chatgpt"),
          rateLimits: try fixture(named: "rate-limits-map-without-codex")
        )
      }
    )

    let observation = try await source.refresh()

    #expect(observation.windows.count == 1)
    #expect(observation.windows.first?.kind == .rollingWindow)
    #expect(observation.windows.first?.usedFraction == 0.23)
  }

  @Test("surfaces a typed failure when no supported window exists")
  func rejectsUnsupportedWindows() async throws {
    let source = CodexUsageSource(
      fetchSnapshot: {
        CodexAppServerSnapshot(
          account: try fixture(named: "account-chatgpt"),
          rateLimits: try fixture(named: "rate-limits-no-supported-windows")
        )
      }
    )

    await #expect(throws: CodexUsageSourceError.noUsableWindows) {
      try await source.refresh()
    }
  }
}

private enum FixtureError: Error {
  case missing(String)
}

private func fixture(named name: String) throws -> Data {
  guard
    let url = Bundle.module.url(
      forResource: name,
      withExtension: "json",
      subdirectory: "Fixtures"
    )
  else {
    throw FixtureError.missing(name)
  }
  return try Data(contentsOf: url)
}

private func executableFixture(named name: String) throws -> URL {
  guard
    let sourceURL = Bundle.module.url(
      forResource: name,
      withExtension: "py",
      subdirectory: "Fixtures"
    )
  else {
    throw FixtureError.missing(name)
  }

  let directoryURL = FileManager.default.temporaryDirectory
    .appending(path: "marina-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
  let executableURL = directoryURL.appending(path: "codex", directoryHint: .notDirectory)
  try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
  try FileManager.default.copyItem(at: sourceURL, to: executableURL)
  try FileManager.default.setAttributes(
    [.posixPermissions: 0o700],
    ofItemAtPath: executableURL.path
  )
  return executableURL
}
