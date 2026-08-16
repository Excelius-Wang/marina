import Foundation
import MarinaCore
import SwiftUI

struct DashboardView: View {
  let model: AppModel

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Label("Marina", systemImage: "water.waves")
          .font(.headline)
        Spacer()
        Text(headerStatus)
          .font(.caption)
          .foregroundStyle(.secondary)
      }

      if model.snapshot.sessions.isEmpty && model.snapshot.usage.isEmpty {
        ProgressView("Loading local data…")
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        sessionSection
        usageSection
      }
    }
    .padding(20)
  }

  private var sessionSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      sectionTitle("SESSION")
      ForEach(model.snapshot.sessions) { session in
        let presentation = session.state.presentation
        HStack(spacing: 10) {
          Image(systemName: presentation.symbolName)
            .foregroundStyle(presentation.tint)
          VStack(alignment: .leading, spacing: 2) {
            Text(session.projectName ?? session.agent.displayName)
              .font(.body.weight(.medium))
            Text("\(session.agent.displayName) · \(presentation.displayName)")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
          Spacer()
          Circle()
            .fill(presentation.tint)
            .frame(width: 8, height: 8)
        }
        .padding(10)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
      }
    }
  }

  private var usageSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      sectionTitle("USAGE")
      ForEach(model.snapshot.providerUsage, id: \.provider) { providerUsage in
        if let usage = providerUsage.snapshot {
          UsageCard(usage: usage, providerUsage: providerUsage)
        } else {
          UsageStatusCard(providerUsage: providerUsage)
        }
      }
    }
  }

  private var headerStatus: String {
    switch model.primaryProviderUsage?.state {
    case .available:
      "Sessions local · Usage live"
    case .stale:
      "Sessions local · Last known usage"
    case .unavailable:
      "Sessions local · Usage unavailable"
    case .loading, .none:
      "Sessions local · Connecting usage"
    }
  }

  private func sectionTitle(_ title: String) -> some View {
    Text(title)
      .font(.caption2.weight(.semibold))
      .foregroundStyle(.tertiary)
      .tracking(0.8)
  }
}

private struct UsageCard: View {
  let usage: UsageSnapshot
  let providerUsage: ProviderUsage

  var body: some View {
    let presentation = providerUsage.state.presentation(for: providerUsage.provider)
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 8) {
        Text(usage.provider.displayName)
          .font(.body.weight(.semibold))
        if let accountLabel = usage.accountLabel {
          Text(accountLabel)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.white.opacity(0.06), in: Capsule())
        }
        Spacer()
        UsageStateBadge(presentation: presentation)
      }

      ForEach(usage.windows, id: \.kind) { window in
        HStack(alignment: .top, spacing: 10) {
          Text(window.kind.shortName)
            .font(.caption2.monospaced().weight(.bold))
            .foregroundStyle(presentation.tint)
            .frame(width: 24, alignment: .leading)
          VStack(alignment: .leading, spacing: 4) {
            HStack {
              Text(window.kind.displayName)
              Spacer()
              Text("\(Int((1 - window.usedFraction) * 100))% left")
                .monospacedDigit()
            }
            .font(.caption.weight(.medium))
            ProgressView(value: 1 - window.usedFraction)
              .tint(presentation.tint)
            if let resetsAt = window.resetsAt {
              Text("Resets \(resetsAt.formatted(date: .abbreviated, time: .shortened))")
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
          }
        }
      }

      HStack(spacing: 3) {
        Text("Collected")
        Text(usage.observedAt, style: .relative)
      }
      .font(.caption2)
      .foregroundStyle(.tertiary)
    }
    .padding(10)
    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
  }
}

private struct UsageStatusCard: View {
  let providerUsage: ProviderUsage

  var body: some View {
    let presentation = providerUsage.state.presentation(for: providerUsage.provider)
    HStack(spacing: 10) {
      if providerUsage.state == .loading {
        ProgressView()
          .controlSize(.small)
      } else {
        Image(systemName: presentation.symbolName)
          .foregroundStyle(presentation.tint)
      }
      VStack(alignment: .leading, spacing: 2) {
        Text(presentation.title)
          .font(.caption.weight(.semibold))
        Text(presentation.guidance)
          .font(.caption2)
          .foregroundStyle(.secondary)
      }
      Spacer()
    }
    .padding(10)
    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
  }
}

private struct UsageStateBadge: View {
  let presentation: UsageStatePresentation

  var body: some View {
    Label(presentation.badgeTitle, systemImage: presentation.symbolName)
      .font(.caption2.weight(.semibold))
      .foregroundStyle(presentation.tint)
      .padding(.horizontal, 7)
      .padding(.vertical, 3)
      .background(presentation.tint.opacity(0.12), in: Capsule())
  }
}

extension AgentKind {
  var displayName: String {
    switch self {
    case .claudeCode:
      "Claude Code"
    case .codexCLI:
      "Codex CLI"
    }
  }
}

extension AgentSessionState {
  var presentation: SessionStatePresentation {
    switch self {
    case .working:
      SessionStatePresentation(displayName: "Working", symbolName: "sparkles", tint: .cyan)
    case .waitingForInput:
      SessionStatePresentation(
        displayName: "Waiting for input",
        symbolName: "text.bubble",
        tint: .yellow
      )
    case .needsApproval:
      SessionStatePresentation(
        displayName: "Needs approval",
        symbolName: "exclamationmark.shield",
        tint: .orange
      )
    case .finished:
      SessionStatePresentation(
        displayName: "Finished",
        symbolName: "checkmark.circle",
        tint: .green
      )
    case .unknown:
      SessionStatePresentation(
        displayName: "Unknown",
        symbolName: "questionmark.circle",
        tint: .secondary
      )
    }
  }
}

struct SessionStatePresentation {
  let displayName: String
  let symbolName: String
  let tint: Color
}

extension ProviderKind {
  var displayName: String {
    switch self {
    case .claude:
      "Claude"
    case .codex:
      "Codex"
    }
  }
}

extension UsageWindowKind {
  var displayName: String {
    switch self {
    case .rollingWindow:
      "Five-hour window"
    case .weekly:
      "Weekly"
    }
  }

  var shortName: String {
    switch self {
    case .rollingWindow:
      "5H"
    case .weekly:
      "7D"
    }
  }
}

extension UsageState {
  func presentation(for provider: ProviderKind) -> UsageStatePresentation {
    switch self {
    case .loading:
      return UsageStatePresentation(
        tint: .cyan,
        badgeTitle: "Connecting",
        symbolName: "arrow.trianglehead.2.clockwise",
        title: "Connecting to \(provider.displayName)",
        guidance: "Reading your existing local sign-in."
      )
    case .available:
      return UsageStatePresentation(
        tint: .cyan,
        badgeTitle: "Live",
        symbolName: "dot.radiowaves.left.and.right",
        title: "\(provider.displayName) usage is live",
        guidance: "Usage refreshes automatically."
      )
    case .stale(_, let reason):
      let failure = reason.presentation(for: provider)
      return UsageStatePresentation(
        tint: .orange,
        badgeTitle: "Stale",
        symbolName: "clock.badge.exclamationmark",
        title: "Showing last known \(provider.displayName) usage",
        guidance: failure.guidance
      )
    case .unavailable(let reason):
      let failure = reason.presentation(for: provider)
      return UsageStatePresentation(
        tint: .yellow,
        badgeTitle: "Unavailable",
        symbolName: "exclamationmark.triangle",
        title: failure.title,
        guidance: failure.guidance
      )
    }
  }
}

struct UsageStatePresentation {
  let tint: Color
  let badgeTitle: String
  let symbolName: String
  let title: String
  let guidance: String
}

extension UsageFailureReason {
  fileprivate func presentation(for provider: ProviderKind) -> UsageFailurePresentation {
    switch self {
    case .executableNotFound:
      UsageFailurePresentation(
        title: "\(provider.displayName) CLI not found",
        guidance: "Install Codex or make it available on PATH."
      )
    case .authenticationRequired:
      UsageFailurePresentation(
        title: "Sign in to \(provider.displayName)",
        guidance: "Run codex login; Marina will retry automatically."
      )
    case .unsupportedVersion:
      UsageFailurePresentation(
        title: "Update \(provider.displayName) CLI",
        guidance: "Install a current Codex release, then keep Marina open."
      )
    case .timedOut:
      UsageFailurePresentation(
        title: "\(provider.displayName) took too long",
        guidance: "Marina will retry without interrupting your sessions."
      )
    case .invalidData:
      UsageFailurePresentation(
        title: "Usage data could not be read",
        guidance: "Update Codex; Marina will keep retrying safely."
      )
    case .noData:
      UsageFailurePresentation(
        title: "No supported usage windows",
        guidance: "Codex may currently expose only a different quota bucket."
      )
    case .unavailable:
      UsageFailurePresentation(
        title: "\(provider.displayName) usage is unavailable",
        guidance: "Marina will retry without interrupting your sessions."
      )
    }
  }
}

private struct UsageFailurePresentation {
  let title: String
  let guidance: String
}
