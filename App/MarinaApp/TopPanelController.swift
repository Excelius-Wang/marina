import AppKit
import MarinaCore
import SwiftUI

@MainActor
final class TopPanelController {
  private let panel: NSPanel
  private let presentation: IslandPresentationModel
  private var screenChangeObserver: NSObjectProtocol?

  init(model: AppModel) {
    let screen = NSScreen.main ?? NSScreen.screens.first
    let initialLayout =
      screen.map {
        IslandLayout.resolve(for: Self.geometry(for: $0), state: .compact)
      }
      ?? IslandLayout.resolve(
        for: IslandScreenGeometry(
          frame: CGRect(x: 0, y: 0, width: 1_440, height: 900), notchSize: nil),
        state: .compact
      )
    presentation = IslandPresentationModel(layout: initialLayout)
    panel = NSPanel(
      contentRect: initialLayout.frame,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.backgroundColor = .clear
    panel.collectionBehavior = [
      .canJoinAllSpaces,
      .fullScreenAuxiliary,
      .stationary,
      .ignoresCycle,
    ]
    panel.hasShadow = initialLayout.style == .floating
    panel.isMovable = false
    panel.isOpaque = false
    panel.isReleasedWhenClosed = false
    panel.level = .statusBar

    let hostingView = IslandHostingView(
      rootView: IslandView(model: model, presentation: presentation)
    )
    hostingView.onPointerEvent = { [weak self] event in
      self?.handlePointerEvent(event)
    }
    hostingView.autoresizingMask = [.width, .height]
    panel.contentView = hostingView

    presentation.onStateChange = { [weak self] state in
      self?.applyLayout(for: state, animated: true)
    }
    observeScreenChanges()
  }

  func stop() {
    if let screenChangeObserver {
      NotificationCenter.default.removeObserver(screenChangeObserver)
      self.screenChangeObserver = nil
    }
    panel.orderOut(nil)
  }

  func show() {
    applyLayout(for: presentation.state, animated: false)
    panel.orderFrontRegardless()
  }

  func showExpanded() {
    presentation.expand()
    show()
  }

  private func handlePointerEvent(_ event: IslandPointerEvent) {
    let nextState = IslandInteraction.nextState(
      from: presentation.state,
      after: event
    )
    guard nextState != presentation.state else { return }

    switch nextState {
    case .compact:
      presentation.collapse()
    case .expanded:
      presentation.expand()
    }
  }

  private func observeScreenChanges() {
    screenChangeObserver = NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      Task { @MainActor in
        guard let self else { return }
        self.applyLayout(for: self.presentation.state, animated: false)
      }
    }
  }

  private func applyLayout(for state: IslandPresentationState, animated: Bool) {
    guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }

    let layout = IslandLayout.resolve(for: Self.geometry(for: screen), state: state)
    presentation.updateLayout(layout)
    panel.hasShadow = layout.style == .floating

    if animated, panel.isVisible {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = IslandAnimation.transitionDuration
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        panel.animator().setFrame(layout.frame, display: true)
      }
    } else {
      panel.setFrame(layout.frame, display: true)
    }
  }

  private static func geometry(for screen: NSScreen) -> IslandScreenGeometry {
    let notchSize: CGSize?
    if let leftArea = screen.auxiliaryTopLeftArea,
      let rightArea = screen.auxiliaryTopRightArea,
      screen.safeAreaInsets.top > 0
    {
      notchSize = CGSize(
        width: screen.frame.width - leftArea.width - rightArea.width,
        height: screen.safeAreaInsets.top
      )
    } else {
      notchSize = nil
    }

    return IslandScreenGeometry(frame: screen.frame, notchSize: notchSize)
  }
}

private final class IslandHostingView<Content: View>: NSHostingView<Content> {
  var onPointerEvent: ((IslandPointerEvent) -> Void)?

  private var pointerTrackingArea: NSTrackingArea?

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    true
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()

    if let pointerTrackingArea {
      removeTrackingArea(pointerTrackingArea)
    }

    let pointerTrackingArea = NSTrackingArea(
      rect: .zero,
      options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(pointerTrackingArea)
    self.pointerTrackingArea = pointerTrackingArea
  }

  override func mouseEntered(with event: NSEvent) {
    super.mouseEntered(with: event)
    onPointerEvent?(.pointerEntered)
  }

  override func mouseExited(with event: NSEvent) {
    super.mouseExited(with: event)
    let pointerIsInsidePanel = window?.frame.contains(NSEvent.mouseLocation) ?? false
    onPointerEvent?(.pointerExited(pointerIsInsidePanel: pointerIsInsidePanel))
  }
}
