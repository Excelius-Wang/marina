import Foundation

public struct CodexHookInstallationReceipt: Sendable {
  public let helperURL: URL
  public let hooksURL: URL
  public let configurationChanged: Bool

  public init(helperURL: URL, hooksURL: URL, configurationChanged: Bool) {
    self.helperURL = helperURL
    self.hooksURL = hooksURL
    self.configurationChanged = configurationChanged
  }
}

public enum CodexHookInstallationError: Error, LocalizedError, Sendable {
  case unsafeHelperPath
  case unsafeHooksPath

  public var errorDescription: String? {
    switch self {
    case .unsafeHelperPath:
      "The existing Marina Hook path is not a regular file or symbolic link."
    case .unsafeHooksPath:
      "The Codex hooks path is not a regular file."
    }
  }
}

public enum CodexHookInstallation {
  public static let activationInstructions =
    "In your current Codex session, run /hooks. Review and trust Marina’s six handlers, then send your next message. Marina never bypasses Codex’s trust prompt."

  public static var defaultCodexDirectoryURL: URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appending(path: ".codex", directoryHint: .isDirectory)
  }

  public static var defaultMarinaSupportURL: URL {
    let applicationSupport =
      FileManager.default.urls(
        for: .applicationSupportDirectory,
        in: .userDomainMask
      ).first
      ?? FileManager.default.homeDirectoryForCurrentUser
      .appending(path: "Library/Application Support", directoryHint: .isDirectory)
    return applicationSupport.appending(path: "Marina", directoryHint: .isDirectory)
  }

  public static func install(
    bundledHelperURL: URL,
    codexDirectoryURL: URL = defaultCodexDirectoryURL,
    marinaSupportURL: URL = defaultMarinaSupportURL
  ) throws -> CodexHookInstallationReceipt {
    let fileManager = FileManager.default
    let hooksURL = codexDirectoryURL.appending(path: "hooks.json")
    let helperDirectoryURL = marinaSupportURL.appending(path: "bin", directoryHint: .isDirectory)
    let helperURL = helperDirectoryURL.appending(path: "marina-hook")
    try validateHooksFileIfPresent(hooksURL, fileManager: fileManager)
    let existingData =
      fileManager.fileExists(atPath: hooksURL.path)
      ? try Data(contentsOf: hooksURL)
      : nil
    let command = CodexHookInstaller.command(forExecutablePath: helperURL.path)
    let mutation = try CodexHookInstaller.install(existingData: existingData, command: command)

    try createOwnerOnlyDirectory(helperDirectoryURL, fileManager: fileManager)
    try replaceHelper(
      from: bundledHelperURL,
      at: helperURL,
      fileManager: fileManager
    )

    if mutation.changed, let data = mutation.data {
      try createOwnerOnlyDirectory(codexDirectoryURL, fileManager: fileManager)
      let existingPermissions = try existingPermissions(at: hooksURL, fileManager: fileManager)
      try data.write(to: hooksURL, options: .atomic)
      try fileManager.setAttributes(
        [.posixPermissions: existingPermissions ?? 0o600],
        ofItemAtPath: hooksURL.path
      )
    }

    return CodexHookInstallationReceipt(
      helperURL: helperURL,
      hooksURL: hooksURL,
      configurationChanged: mutation.changed
    )
  }

  public static func uninstall(
    codexDirectoryURL: URL = defaultCodexDirectoryURL,
    marinaSupportURL: URL = defaultMarinaSupportURL
  ) throws -> CodexHookInstallationReceipt {
    let fileManager = FileManager.default
    let hooksURL = codexDirectoryURL.appending(path: "hooks.json")
    let helperURL =
      marinaSupportURL
      .appending(path: "bin", directoryHint: .isDirectory)
      .appending(path: "marina-hook")
    try validateHooksFileIfPresent(hooksURL, fileManager: fileManager)
    try validateHelperIfPresent(helperURL, fileManager: fileManager)
    let existingData =
      fileManager.fileExists(atPath: hooksURL.path)
      ? try Data(contentsOf: hooksURL)
      : nil
    let command = CodexHookInstaller.command(forExecutablePath: helperURL.path)
    let mutation = try CodexHookInstaller.uninstall(existingData: existingData, command: command)

    if mutation.changed {
      if let data = mutation.data {
        let existingPermissions = try existingPermissions(at: hooksURL, fileManager: fileManager)
        try data.write(to: hooksURL, options: .atomic)
        try fileManager.setAttributes(
          [.posixPermissions: existingPermissions ?? 0o600],
          ofItemAtPath: hooksURL.path
        )
      } else if fileManager.fileExists(atPath: hooksURL.path) {
        try fileManager.removeItem(at: hooksURL)
      }
    }

    if fileManager.fileExists(atPath: helperURL.path) {
      try fileManager.removeItem(at: helperURL)
    }

    return CodexHookInstallationReceipt(
      helperURL: helperURL,
      hooksURL: hooksURL,
      configurationChanged: mutation.changed
    )
  }
}

private func createOwnerOnlyDirectory(
  _ url: URL,
  fileManager: FileManager
) throws {
  guard !fileManager.fileExists(atPath: url.path) else { return }
  try fileManager.createDirectory(
    at: url,
    withIntermediateDirectories: true,
    attributes: [.posixPermissions: 0o700]
  )
}

private func replaceHelper(
  from sourceURL: URL,
  at destinationURL: URL,
  fileManager: FileManager
) throws {
  let sourceValues = try sourceURL.resourceValues(forKeys: [.isRegularFileKey])
  guard sourceValues.isRegularFile == true else {
    throw CodexHookInstallationError.unsafeHelperPath
  }
  try validateHelperIfPresent(destinationURL, fileManager: fileManager)

  let temporaryURL = destinationURL.deletingLastPathComponent()
    .appending(path: ".marina-hook-\(UUID().uuidString).tmp")
  defer { try? fileManager.removeItem(at: temporaryURL) }

  try fileManager.copyItem(at: sourceURL, to: temporaryURL)
  try fileManager.setAttributes(
    [.posixPermissions: 0o700],
    ofItemAtPath: temporaryURL.path
  )

  if fileManager.fileExists(atPath: destinationURL.path) {
    _ = try fileManager.replaceItemAt(destinationURL, withItemAt: temporaryURL)
  } else {
    try fileManager.moveItem(at: temporaryURL, to: destinationURL)
  }
}

private func validateHelperIfPresent(
  _ url: URL,
  fileManager: FileManager
) throws {
  guard fileManager.fileExists(atPath: url.path) else { return }
  let values = try url.resourceValues(
    forKeys: [.isRegularFileKey, .isSymbolicLinkKey]
  )
  guard values.isRegularFile == true || values.isSymbolicLink == true else {
    throw CodexHookInstallationError.unsafeHelperPath
  }
}

private func validateHooksFileIfPresent(
  _ url: URL,
  fileManager: FileManager
) throws {
  guard fileManager.fileExists(atPath: url.path) else { return }
  let values = try url.resourceValues(
    forKeys: [.isRegularFileKey, .isSymbolicLinkKey]
  )
  guard values.isRegularFile == true, values.isSymbolicLink != true else {
    throw CodexHookInstallationError.unsafeHooksPath
  }
}

private func existingPermissions(
  at url: URL,
  fileManager: FileManager
) throws -> Int? {
  guard fileManager.fileExists(atPath: url.path) else { return nil }
  let attributes = try fileManager.attributesOfItem(atPath: url.path)
  return (attributes[.posixPermissions] as? NSNumber)?.intValue
}
