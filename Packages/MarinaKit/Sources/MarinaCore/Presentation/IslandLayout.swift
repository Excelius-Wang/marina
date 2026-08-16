import CoreGraphics

public enum IslandPresentationState: Hashable, Sendable {
  case compact
  case expanded
}

public enum IslandPointerEvent: Hashable, Sendable {
  case pointerEntered
  case pointerExited(pointerIsInsidePanel: Bool)
}

public enum IslandInteraction {
  public static func nextState(
    from currentState: IslandPresentationState,
    after event: IslandPointerEvent
  ) -> IslandPresentationState {
    switch event {
    case .pointerEntered:
      .expanded
    case .pointerExited(let pointerIsInsidePanel):
      pointerIsInsidePanel ? currentState : .compact
    }
  }
}

public enum IslandDisplayStyle: Hashable, Sendable {
  case attachedToNotch
  case floating
}

public struct IslandScreenGeometry: Sendable {
  public let frame: CGRect
  public let notchSize: CGSize?

  public init(frame: CGRect, notchSize: CGSize?) {
    self.frame = frame
    self.notchSize = notchSize
  }
}

public struct IslandLayout: Sendable {
  public let style: IslandDisplayStyle
  public let frame: CGRect
  public let notchSize: CGSize?

  public static func resolve(
    for screen: IslandScreenGeometry,
    state: IslandPresentationState
  ) -> IslandLayout {
    let notchSize = screen.notchSize.flatMap { size in
      size.width > 0 && size.height > 0 ? size : nil
    }
    let style: IslandDisplayStyle = notchSize == nil ? .floating : .attachedToNotch
    let preferredSize: CGSize
    let topMargin: CGFloat

    switch (style, state) {
    case (.attachedToNotch, .compact):
      let notchSize = notchSize ?? .zero
      preferredSize = CGSize(
        width: max(notchSize.width + 184, 300),
        height: max(notchSize.height, 38)
      )
      topMargin = 0
    case (.attachedToNotch, .expanded):
      preferredSize = CGSize(width: 500, height: 326)
      topMargin = 0
    case (.floating, .compact):
      preferredSize = CGSize(width: 280, height: 44)
      topMargin = 8
    case (.floating, .expanded):
      preferredSize = CGSize(width: 500, height: 326)
      topMargin = 8
    }

    let size = CGSize(
      width: min(preferredSize.width, max(0, screen.frame.width - 32)),
      height: preferredSize.height
    )

    let frame = CGRect(
      x: screen.frame.midX - size.width / 2,
      y: screen.frame.maxY - size.height - topMargin,
      width: size.width,
      height: size.height
    )
    return IslandLayout(style: style, frame: frame, notchSize: notchSize)
  }
}
