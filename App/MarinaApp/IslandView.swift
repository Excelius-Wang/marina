import MarinaCore
import Observation
import SwiftUI

enum IslandAnimation {
  static let transitionDuration = 0.28
}

@MainActor
final class IslandPresentationModel: Observable {
  var state: IslandPresentationState {
    observationRegistrar.access(self, keyPath: \.state)
    return stateStorage
  }

  var layout: IslandLayout {
    observationRegistrar.access(self, keyPath: \.layout)
    return layoutStorage
  }

  var onStateChange: ((IslandPresentationState) -> Void)?

  private let observationRegistrar = ObservationRegistrar()
  private var stateStorage: IslandPresentationState
  private var layoutStorage: IslandLayout

  init(state: IslandPresentationState = .compact, layout: IslandLayout) {
    stateStorage = state
    layoutStorage = layout
  }

  func expand() {
    transition(to: .expanded)
  }

  func collapse() {
    transition(to: .compact)
  }

  func updateLayout(_ layout: IslandLayout) {
    observationRegistrar.withMutation(of: self, keyPath: \.layout) {
      layoutStorage = layout
    }
  }

  private func transition(to state: IslandPresentationState) {
    guard stateStorage != state else { return }

    observationRegistrar.withMutation(of: self, keyPath: \.state) {
      stateStorage = state
    }
    onStateChange?(state)
  }
}

struct IslandView: View {
  let model: AppModel
  let presentation: IslandPresentationModel

  var body: some View {
    Group {
      switch presentation.state {
      case .compact:
        CompactIslandView(model: model, layout: presentation.layout)
          .contentShape(islandShape)
          .accessibilityLabel("Marina")
          .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
      case .expanded:
        DashboardView(model: model)
          .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.black.opacity(0.96))
    .clipShape(islandShape)
    .overlay {
      islandShape
        .stroke(.white.opacity(presentation.layout.style == .floating ? 0.12 : 0.06))
    }
    .contentShape(islandShape)
    .environment(\.colorScheme, .dark)
    .animation(
      .snappy(duration: IslandAnimation.transitionDuration, extraBounce: 0.08),
      value: presentation.state
    )
  }

  private var islandShape: IslandShape {
    IslandShape(style: presentation.layout.style, state: presentation.state)
  }
}

private struct CompactIslandView: View {
  let model: AppModel
  let layout: IslandLayout

  var body: some View {
    if layout.style == .attachedToNotch, let notchSize = layout.notchSize {
      let sideWidth = max(0, (layout.frame.width - notchSize.width) / 2)
      HStack(spacing: 0) {
        sessionSummary
          .frame(width: sideWidth)
        Color.clear
          .frame(width: notchSize.width)
        usageSummary
          .frame(width: sideWidth)
      }
    } else {
      HStack(spacing: 12) {
        sessionSummary
        Spacer(minLength: 8)
        usageSummary
      }
      .padding(.horizontal, 14)
    }
  }

  private var sessionSummary: some View {
    HStack(spacing: 6) {
      if let session = model.primarySession {
        Image(systemName: session.state.presentation.symbolName)
          .foregroundStyle(session.state.presentation.tint)
        Text(session.projectName ?? session.agent.displayName)
          .lineLimit(1)
      } else {
        Image(systemName: "moon.stars")
          .foregroundStyle(.secondary)
        Text("Idle")
      }
    }
    .font(.caption.weight(.semibold))
    .minimumScaleFactor(0.75)
  }

  private var usageSummary: some View {
    Group {
      if let window = model.primaryUsageWindow {
        Text("\(Int((1 - window.usedFraction) * 100))%")
          .monospacedDigit()
          .foregroundStyle(primaryUsageTint)
      } else if case .unavailable = model.primaryProviderUsage?.state {
        Image(systemName: "exclamationmark.triangle.fill")
          .foregroundStyle(.yellow)
      } else {
        Image(systemName: "gauge.with.dots.needle.0percent")
          .foregroundStyle(.secondary)
      }
    }
    .font(.caption.weight(.semibold))
  }

  private var primaryUsageTint: Color {
    guard let providerUsage = model.primaryProviderUsage else { return .primary }
    return providerUsage.state.presentation(for: providerUsage.provider).tint
  }
}

private struct IslandShape: Shape {
  let style: IslandDisplayStyle
  let state: IslandPresentationState

  func path(in rect: CGRect) -> Path {
    if style == .floating {
      let radius = state == .compact ? rect.height / 2 : 24
      return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect)
    }

    let radius: CGFloat = state == .compact ? 14 : 24
    return Path { path in
      path.move(to: CGPoint(x: rect.minX, y: rect.minY))
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
      path.addQuadCurve(
        to: CGPoint(x: rect.maxX - radius, y: rect.maxY),
        control: CGPoint(x: rect.maxX, y: rect.maxY)
      )
      path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
      path.addQuadCurve(
        to: CGPoint(x: rect.minX, y: rect.maxY - radius),
        control: CGPoint(x: rect.minX, y: rect.maxY)
      )
      path.closeSubpath()
    }
  }
}
