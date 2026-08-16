# Marina

**Coding agents and AI usage, together in your Mac's notch.**

Marina is an open-source, native macOS companion that combines two things developers currently check in separate tools:

- live coding-agent sessions, attention requests, and jump-back controls;
- Codex and Claude usage limits, remaining quota, and reset times.

The goal is a single glanceable surface for answering two questions: which agent needs you, and how much usage remains?

> **Status: pre-alpha.** The Island shell and live Codex quota path are working. Initial Codex CLI session monitoring is implemented through official Hooks and is ready for real-world testing. Claude integration and jump-back controls are not connected yet.

[简体中文](README.zh-CN.md)

## The experience

When collapsed, Marina shows the session that most needs your attention alongside a compact quota indicator.

When expanded, Marina gives you two connected views:

- **Sessions** shows which agents are working, waiting for input, asking for approval, finished, or unavailable. Jumping back to the related terminal or IDE is planned, but not available yet.
- **Usage** shows the current and longer usage windows for each supported provider, including remaining capacity and reset time.

The long-term direction also includes approving requests and answering agent questions from the island itself.

## Planned for v0.1

- Native macOS 14+ app built with Swift 6, SwiftUI, and AppKit
- MacBook notch panel, with a top-edge fallback for Macs without a notch
- Claude Code and Codex CLI session monitoring
- Attention-first session ordering and jump-back to the related terminal or IDE
- Codex and Claude usage windows, remaining quota, and reset times
- Visible refresh time and errors when data is stale or unavailable
- Local-only processing; prompts and source code stay on the Mac

The first release will not include in-island approvals, question answering, per-session cost attribution, usage forecasting, remote sessions, or broad provider support. These remain part of the product direction after the core experience works reliably.

## Building from source

Requirements: macOS 14 or newer and Xcode 16 or newer. Live Codex usage also requires a current Codex CLI with an existing ChatGPT sign-in. Session monitoring requires a Codex CLI release that supports Hooks.

```sh
xcodebuild -project Marina.xcodeproj -scheme Marina -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath .build/xcode build
open .build/xcode/Build/Products/Debug/Marina.app
```

Run the package tests with:

```sh
swift test --package-path Packages/MarinaKit
```

After launching Marina, session monitoring remains off until you explicitly enable it:

1. Open Marina's menu bar menu and choose **Enable Codex Sessions…**.
2. In your current Codex session, run `/hooks`, then review and trust Marina's six handlers.
3. Send your next message. Marina will follow the session's working, waiting, approval, and finished states.

The App reads quota through the official local `codex app-server` interface and observes sessions through user-level Codex Hooks. Marina does not read or store Codex credentials. Hook payloads are reduced to lifecycle metadata before local IPC; prompt text, responses, transcript paths, and tool input/output are discarded. Claude sessions and usage are not connected yet.

## Independent development

Marina is designed and implemented as an independent open-source project. Its integration boundaries and process-safety patterns are informed by established open-source tools, while Marina keeps its own domain model, product behavior, and visual identity. Relevant references and notices are recorded below.

## License

[GNU GPL v3.0 only (`GPL-3.0-only`)](LICENSE)

Open-source references and required notices are listed in
[Third-Party Notices](THIRD_PARTY_NOTICES.md).
