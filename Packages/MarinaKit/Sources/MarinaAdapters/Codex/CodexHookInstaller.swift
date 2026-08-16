import Foundation

public struct CodexHookConfigMutation: Sendable {
  public let data: Data?
  public let changed: Bool
  public let hasRemainingHooks: Bool

  public init(data: Data?, changed: Bool, hasRemainingHooks: Bool) {
    self.data = data
    self.changed = changed
    self.hasRemainingHooks = hasRemainingHooks
  }
}

public enum CodexHookInstallerError: Error, Equatable, LocalizedError, Sendable {
  case invalidHooksJSON

  public var errorDescription: String? {
    switch self {
    case .invalidHooksJSON:
      "The existing Codex hooks file is not valid supported JSON."
    }
  }
}

public enum CodexHookInstaller {
  private struct EventSpec {
    let name: String
    let isAsynchronous: Bool
    let timeout: Int
  }

  private static let eventSpecs = [
    EventSpec(name: "SessionStart", isAsynchronous: true, timeout: 2),
    EventSpec(name: "UserPromptSubmit", isAsynchronous: true, timeout: 2),
    EventSpec(name: "PermissionRequest", isAsynchronous: true, timeout: 2),
    EventSpec(name: "PostToolUse", isAsynchronous: true, timeout: 2),
    EventSpec(name: "Stop", isAsynchronous: true, timeout: 2),
    EventSpec(name: "SessionEnd", isAsynchronous: false, timeout: 1),
  ]

  public static func command(forExecutablePath path: String) -> String {
    "'\(path.replacingOccurrences(of: "'", with: "'\\''"))'"
  }

  public static func install(
    existingData: Data?,
    command: String
  ) throws -> CodexHookConfigMutation {
    var root = try loadRoot(from: existingData)
    var hooks = try hooksObject(from: root)

    for spec in eventSpecs {
      let existingGroups = try groups(for: spec.name, in: hooks)
      let cleanedGroups = try removingManagedCommand(command, from: existingGroups)
      hooks[spec.name] = cleanedGroups + [managedGroup(for: spec, command: command)]
    }

    root["hooks"] = hooks
    let data = try serialize(root)
    return CodexHookConfigMutation(
      data: data,
      changed: data != existingData,
      hasRemainingHooks: true
    )
  }

  public static func uninstall(
    existingData: Data?,
    command: String
  ) throws -> CodexHookConfigMutation {
    guard let existingData else {
      return CodexHookConfigMutation(data: nil, changed: false, hasRemainingHooks: false)
    }

    var root = try loadRoot(from: existingData)
    var hooks = try hooksObject(from: root)
    var removedManagedHandler = false
    for eventName in Array(hooks.keys) {
      let existingGroups = try groups(for: eventName, in: hooks)
      if try containsManagedCommand(command, in: existingGroups) {
        removedManagedHandler = true
      }
      let cleanedGroups = try removingManagedCommand(command, from: existingGroups)
      if cleanedGroups.isEmpty {
        hooks.removeValue(forKey: eventName)
      } else {
        hooks[eventName] = cleanedGroups
      }
    }

    guard removedManagedHandler else {
      return CodexHookConfigMutation(
        data: existingData,
        changed: false,
        hasRemainingHooks: !hooks.isEmpty
      )
    }

    if hooks.isEmpty {
      root.removeValue(forKey: "hooks")
    } else {
      root["hooks"] = hooks
    }

    if root.isEmpty {
      return CodexHookConfigMutation(data: nil, changed: true, hasRemainingHooks: false)
    }

    let data = try serialize(root)
    return CodexHookConfigMutation(
      data: data,
      changed: data != existingData,
      hasRemainingHooks: !hooks.isEmpty
    )
  }

  private static func loadRoot(from data: Data?) throws -> [String: Any] {
    guard let data else { return [:] }
    guard
      let object = try? JSONSerialization.jsonObject(with: data),
      let root = object as? [String: Any]
    else {
      throw CodexHookInstallerError.invalidHooksJSON
    }
    return root
  }

  private static func hooksObject(from root: [String: Any]) throws -> [String: Any] {
    guard let value = root["hooks"] else { return [:] }
    guard let hooks = value as? [String: Any] else {
      throw CodexHookInstallerError.invalidHooksJSON
    }
    return hooks
  }

  private static func groups(
    for eventName: String,
    in hooks: [String: Any]
  ) throws -> [[String: Any]] {
    guard let value = hooks[eventName] else { return [] }
    guard
      let rawGroups = value as? [Any],
      rawGroups.allSatisfy({ $0 is [String: Any] })
    else {
      throw CodexHookInstallerError.invalidHooksJSON
    }
    return rawGroups.compactMap { $0 as? [String: Any] }
  }

  private static func removingManagedCommand(
    _ command: String,
    from groups: [[String: Any]]
  ) throws -> [[String: Any]] {
    try groups.compactMap { group in
      guard let rawHandlers = group["hooks"] as? [Any] else {
        throw CodexHookInstallerError.invalidHooksJSON
      }
      guard rawHandlers.allSatisfy({ $0 is [String: Any] }) else {
        throw CodexHookInstallerError.invalidHooksJSON
      }

      let handlers = rawHandlers.compactMap { $0 as? [String: Any] }.filter {
        $0["command"] as? String != command
      }
      guard !handlers.isEmpty else { return nil }

      var updatedGroup = group
      updatedGroup["hooks"] = handlers
      return updatedGroup
    }
  }

  private static func containsManagedCommand(
    _ command: String,
    in groups: [[String: Any]]
  ) throws -> Bool {
    try groups.contains { group in
      guard let rawHandlers = group["hooks"] as? [Any] else {
        throw CodexHookInstallerError.invalidHooksJSON
      }
      guard rawHandlers.allSatisfy({ $0 is [String: Any] }) else {
        throw CodexHookInstallerError.invalidHooksJSON
      }
      return rawHandlers.contains {
        ($0 as? [String: Any])?["command"] as? String == command
      }
    }
  }

  private static func managedGroup(
    for spec: EventSpec,
    command: String
  ) -> [String: Any] {
    var handler: [String: Any] = [
      "type": "command",
      "command": command,
      "timeout": spec.timeout,
    ]
    if spec.isAsynchronous {
      handler["async"] = true
    }
    return ["hooks": [handler]]
  }

  private static func serialize(_ root: [String: Any]) throws -> Data {
    guard JSONSerialization.isValidJSONObject(root) else {
      throw CodexHookInstallerError.invalidHooksJSON
    }
    return try JSONSerialization.data(
      withJSONObject: root,
      options: [.prettyPrinted, .sortedKeys]
    )
  }
}
