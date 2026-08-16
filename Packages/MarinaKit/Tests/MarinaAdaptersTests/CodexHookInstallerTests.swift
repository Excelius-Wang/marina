import Foundation
import Testing

@testable import MarinaAdapters

@Suite("Codex Hook installer")
struct CodexHookInstallerTests {
  @Test("activation continues in the current Codex session")
  func describesCurrentSessionActivation() {
    let instructions = CodexHookInstallation.activationInstructions

    #expect(
      instructions
        == "In your current Codex session, run /hooks. Review and trust Marina’s six handlers, then send your next message. Marina never bypasses Codex’s trust prompt."
    )
    #expect(!instructions.localizedCaseInsensitiveContains("restart"))
  }

  @Test("installation preserves other tools and adds the observational lifecycle")
  func preservesExistingConfiguration() throws {
    let existing = Data(
      #"{"description":"keep me","custom":{"enabled":true},"hooks":{"Stop":[{"hooks":[{"type":"command","command":"/usr/local/bin/other-hook","timeout":30}]}]}}"#
        .utf8
    )

    let mutation = try CodexHookInstaller.install(
      existingData: existing,
      command: "/Users/example/Library/Application Support/Marina/bin/marina-hook"
    )
    let decodedRoot = try jsonObject(mutation.data)
    let root = try #require(decodedRoot)
    let hooks = try #require(root["hooks"] as? [String: Any])

    #expect(root["description"] as? String == "keep me")
    #expect((root["custom"] as? [String: Any])?["enabled"] as? Bool == true)
    #expect(mutation.changed)
    #expect(
      hooks.keys.sorted() == [
        "PermissionRequest",
        "PostToolUse",
        "SessionEnd",
        "SessionStart",
        "Stop",
        "UserPromptSubmit",
      ])
    #expect(
      commandHandlers(in: hooks, event: "Stop").contains {
        $0["command"] as? String == "/usr/local/bin/other-hook"
      })

    for event in ["SessionStart", "UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop"] {
      let marina = commandHandlers(in: hooks, event: event).filter {
        $0["command"] as? String
          == "/Users/example/Library/Application Support/Marina/bin/marina-hook"
      }
      #expect(marina.count == 1)
      let isAsynchronous = marina.first?["async"] as? Bool
      let timeout = marina.first?["timeout"] as? Int
      #expect(isAsynchronous == true)
      #expect(timeout == 2)
    }

    let sessionEnd = commandHandlers(in: hooks, event: "SessionEnd").filter {
      $0["command"] as? String
        == "/Users/example/Library/Application Support/Marina/bin/marina-hook"
    }
    #expect(sessionEnd.count == 1)
    #expect(sessionEnd.first?["async"] == nil)
    let sessionEndTimeout = sessionEnd.first?["timeout"] as? Int
    #expect(sessionEndTimeout == 1)
  }

  @Test("repeated or irrelevant mutations do not rewrite the file")
  func avoidsUnownedRewrites() throws {
    let command = "/Applications/Marina.app/Contents/Helpers/marina-hook"
    let installed = try CodexHookInstaller.install(existingData: nil, command: command)
    let reinstalled = try CodexHookInstaller.install(
      existingData: installed.data,
      command: command
    )

    #expect(!reinstalled.changed)
    #expect(reinstalled.data == installed.data)

    let otherOnly = Data(
      #"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"other-hook"}]}]}}"#.utf8
    )
    let irrelevantUninstall = try CodexHookInstaller.uninstall(
      existingData: otherOnly,
      command: command
    )

    #expect(!irrelevantUninstall.changed)
    #expect(irrelevantUninstall.data == otherOnly)
  }

  @Test("explicit installation copies the helper and safely merges Codex configuration")
  func installsHelperAndConfiguration() throws {
    let root = FileManager.default.temporaryDirectory
      .appending(path: "marina-install-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

    let bundledHelper = root.appending(path: "bundled-marina-hook")
    try Data("signed helper fixture".utf8).write(to: bundledHelper)
    let codexDirectory = root.appending(path: ".codex", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: codexDirectory,
      withIntermediateDirectories: true
    )
    let hooksURL = codexDirectory.appending(path: "hooks.json")
    try Data(
      #"{"description":"keep me","hooks":{"Stop":[{"hooks":[{"type":"command","command":"other-hook"}]}]}}"#
        .utf8
    ).write(to: hooksURL)
    let marinaSupport = root.appending(path: "Marina", directoryHint: .isDirectory)

    let receipt = try CodexHookInstallation.install(
      bundledHelperURL: bundledHelper,
      codexDirectoryURL: codexDirectory,
      marinaSupportURL: marinaSupport
    )

    #expect(try Data(contentsOf: receipt.helperURL) == Data("signed helper fixture".utf8))
    let attributes = try FileManager.default.attributesOfItem(atPath: receipt.helperURL.path)
    let permissions = (attributes[FileAttributeKey.posixPermissions] as? NSNumber)?.intValue
    #expect(permissions == 0o700)

    let decodedInstalledRoot = try jsonObject(Data(contentsOf: receipt.hooksURL))
    let installedRoot = try #require(decodedInstalledRoot)
    #expect(installedRoot["description"] as? String == "keep me")
    let installedHooks = try #require(installedRoot["hooks"] as? [String: Any])
    let managedCommand = CodexHookInstaller.command(forExecutablePath: receipt.helperURL.path)
    #expect(
      commandHandlers(in: installedHooks, event: "SessionStart").contains {
        $0["command"] as? String == managedCommand
      })
    #expect(
      commandHandlers(in: installedHooks, event: "Stop").contains {
        $0["command"] as? String == "other-hook"
      })
  }

  @Test("explicit uninstall removes only Marina-owned files and handlers")
  func uninstallsOwnedConfiguration() throws {
    let root = FileManager.default.temporaryDirectory
      .appending(path: "marina-uninstall-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let bundledHelper = root.appending(path: "bundled-marina-hook")
    try Data("signed helper fixture".utf8).write(to: bundledHelper)
    let codexDirectory = root.appending(path: ".codex", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: codexDirectory,
      withIntermediateDirectories: true
    )
    let hooksURL = codexDirectory.appending(path: "hooks.json")
    try Data(
      #"{"description":"keep me","hooks":{"Stop":[{"hooks":[{"type":"command","command":"other-hook"}]}]}}"#
        .utf8
    ).write(to: hooksURL)
    let marinaSupport = root.appending(path: "Marina", directoryHint: .isDirectory)
    let installation = try CodexHookInstallation.install(
      bundledHelperURL: bundledHelper,
      codexDirectoryURL: codexDirectory,
      marinaSupportURL: marinaSupport
    )

    let removal = try CodexHookInstallation.uninstall(
      codexDirectoryURL: codexDirectory,
      marinaSupportURL: marinaSupport
    )

    #expect(removal.configurationChanged)
    #expect(!FileManager.default.fileExists(atPath: installation.helperURL.path))
    let decodedRemainingRoot = try jsonObject(Data(contentsOf: hooksURL))
    let remainingRoot = try #require(decodedRemainingRoot)
    #expect(remainingRoot["description"] as? String == "keep me")
    let remainingHooks = try #require(remainingRoot["hooks"] as? [String: Any])
    #expect(commandHandlers(in: remainingHooks, event: "Stop").count == 1)
    #expect(
      commandHandlers(in: remainingHooks, event: "Stop").first?["command"] as? String
        == "other-hook")
  }
}

private func jsonObject(_ data: Data?) throws -> [String: Any]? {
  guard let data else { return nil }
  return try JSONSerialization.jsonObject(with: data) as? [String: Any]
}

private func commandHandlers(
  in hooks: [String: Any],
  event: String
) -> [[String: Any]] {
  let groups = hooks[event] as? [[String: Any]] ?? []
  return groups.flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
}
