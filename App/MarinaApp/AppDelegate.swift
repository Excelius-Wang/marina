import AppKit
import MarinaAdapters
import MarinaCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private var appModel: AppModel?
  private var topPanelController: TopPanelController?
  private var statusItem: NSStatusItem?

  func applicationDidFinishLaunching(_ notification: Notification) {
    let engine = DashboardEngine(inputs: ProductionAdapters.makeDashboardInputs())
    let appModel = AppModel(engine: engine)
    let topPanelController = TopPanelController(model: appModel)

    self.appModel = appModel
    self.topPanelController = topPanelController
    configureStatusItem()

    topPanelController.show()
    appModel.start()
  }

  func applicationWillTerminate(_ notification: Notification) {
    topPanelController?.stop()
    appModel?.stop()
  }

  @objc
  private func showPanel() {
    topPanelController?.showExpanded()
  }

  @objc
  private func enableCodexSessions() {
    guard
      confirmCodexHookChange(
        message: "Enable Codex session monitoring?",
        detail:
          "Marina will copy its local helper and add six observational handlers to ~/.codex/hooks.json. Existing hooks are preserved."
      )
    else {
      return
    }

    guard let helperURL = bundledHookURL() else {
      showCodexHookResult(
        message: "Marina’s Hook helper is missing",
        detail: "Build or reinstall Marina, then try again.",
        style: .critical
      )
      return
    }

    do {
      _ = try CodexHookInstallation.install(bundledHelperURL: helperURL)
      showCodexHookResult(
        message: "Codex session monitoring is installed",
        detail: CodexHookInstallation.activationInstructions,
        style: .informational
      )
    } catch {
      showCodexHookResult(
        message: "Codex session monitoring could not be installed",
        detail:
          "Marina left malformed or unsupported configuration untouched. \(error.localizedDescription)",
        style: .critical
      )
    }
  }

  @objc
  private func disableCodexSessions() {
    guard
      confirmCodexHookChange(
        message: "Remove Marina’s Codex hooks?",
        detail:
          "Only Marina’s helper and matching handlers will be removed. Other Codex hooks are preserved."
      )
    else {
      return
    }

    do {
      _ = try CodexHookInstallation.uninstall()
      showCodexHookResult(
        message: "Marina’s Codex hooks were removed",
        detail: "Existing Codex sessions continue normally. Other tools’ hooks were not changed.",
        style: .informational
      )
    } catch {
      showCodexHookResult(
        message: "Marina’s Codex hooks could not be removed",
        detail: error.localizedDescription,
        style: .critical
      )
    }
  }

  @objc
  private func quit() {
    NSApplication.shared.terminate(nil)
  }

  private func configureStatusItem() {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    statusItem.button?.image = NSImage(
      systemSymbolName: "water.waves",
      accessibilityDescription: "Marina"
    )

    let menu = NSMenu()
    let showItem = NSMenuItem(title: "Show Marina", action: #selector(showPanel), keyEquivalent: "")
    showItem.target = self
    menu.addItem(showItem)
    menu.addItem(.separator())
    let enableCodexItem = NSMenuItem(
      title: "Enable Codex Sessions…",
      action: #selector(enableCodexSessions),
      keyEquivalent: ""
    )
    enableCodexItem.target = self
    menu.addItem(enableCodexItem)
    let disableCodexItem = NSMenuItem(
      title: "Remove Codex Session Hooks…",
      action: #selector(disableCodexSessions),
      keyEquivalent: ""
    )
    disableCodexItem.target = self
    menu.addItem(disableCodexItem)
    menu.addItem(.separator())
    let quitItem = NSMenuItem(title: "Quit Marina", action: #selector(quit), keyEquivalent: "q")
    quitItem.target = self
    menu.addItem(quitItem)
    statusItem.menu = menu
    self.statusItem = statusItem
  }

  private func bundledHookURL() -> URL? {
    if let url = Bundle.main.url(forAuxiliaryExecutable: "marina-hook") {
      return url
    }
    let fallback = Bundle.main.bundleURL
      .appending(path: "Contents/Helpers/marina-hook")
    return FileManager.default.fileExists(atPath: fallback.path) ? fallback : nil
  }

  private func confirmCodexHookChange(message: String, detail: String) -> Bool {
    let alert = NSAlert()
    alert.messageText = message
    alert.informativeText = detail
    alert.alertStyle = .warning
    alert.addButton(withTitle: "Continue")
    alert.addButton(withTitle: "Cancel")
    return alert.runModal() == .alertFirstButtonReturn
  }

  private func showCodexHookResult(
    message: String,
    detail: String,
    style: NSAlert.Style
  ) {
    let alert = NSAlert()
    alert.messageText = message
    alert.informativeText = detail
    alert.alertStyle = style
    alert.addButton(withTitle: "OK")
    alert.runModal()
  }
}
