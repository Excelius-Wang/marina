import CoreGraphics
import Testing

@testable import MarinaCore

@Suite("Island layout")
struct IslandLayoutTests {
  @Test("compact presentation attaches to a physical notch")
  func compactPresentationAttachesToPhysicalNotch() {
    let screen = IslandScreenGeometry(
      frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
      notchSize: CGSize(width: 180, height: 38)
    )

    let layout = IslandLayout.resolve(for: screen, state: .compact)

    #expect(layout.style == .attachedToNotch)
    #expect(layout.frame == CGRect(x: 574, y: 944, width: 364, height: 38))
    #expect(layout.notchSize == CGSize(width: 180, height: 38))
  }

  @Test("compact presentation floats when notch metrics are empty")
  func compactPresentationFloatsWithoutValidNotchMetrics() {
    let screen = IslandScreenGeometry(
      frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
      notchSize: .zero
    )

    let layout = IslandLayout.resolve(for: screen, state: .compact)

    #expect(layout.style == .floating)
    #expect(layout.frame == CGRect(x: 616, y: 930, width: 280, height: 44))
    #expect(layout.notchSize == nil)
  }

  @Test("expanded presentation stays inside a narrow screen")
  func expandedPresentationStaysInsideNarrowScreen() {
    let screen = IslandScreenGeometry(
      frame: CGRect(x: 0, y: 0, width: 420, height: 900),
      notchSize: nil
    )

    let layout = IslandLayout.resolve(for: screen, state: .expanded)

    #expect(layout.style == .floating)
    #expect(layout.frame == CGRect(x: 16, y: 566, width: 388, height: 326))
  }

  @Test("hover opens the island and ignores an exit from its old compact bounds")
  func hoverKeepsExpandedPresentationInsideResizedPanel() {
    let expanded = IslandInteraction.nextState(
      from: .compact,
      after: .pointerEntered
    )
    let afterStaleExit = IslandInteraction.nextState(
      from: expanded,
      after: .pointerExited(pointerIsInsidePanel: true)
    )

    #expect(expanded == .expanded)
    #expect(afterStaleExit == .expanded)
  }

  @Test("island collapses after the pointer leaves the expanded panel")
  func pointerExitCollapsesExpandedPresentation() {
    let state = IslandInteraction.nextState(
      from: .expanded,
      after: .pointerExited(pointerIsInsidePanel: false)
    )

    #expect(state == .compact)
  }
}
