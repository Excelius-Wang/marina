# Marina

**A marina for your coding agents.**

Your Claude Code and Codex sessions, docked in the MacBook notch — who's running, who's waiting on you, how much quota is left, and when you'll hit the wall at this burn rate.

*[demo GIF goes here]*

> **Status: pre-release.** Nothing to install yet. Star the repo if you want to know when v0.1 ships.

[简体中文](README.zh-CN.md)

---

## Why another one of these

There are already a dozen menu-bar tools that show agent status. Most of them share two problems, and Marina is built around fixing exactly those.

**They guess, and don't tell you they're guessing.** Agent state is usually inferred from log tailing and process heuristics, which is fine — until the inference is wrong and you've been staring at a "running" badge for twenty minutes on a session that died. Marina labels every state with how it was obtained and when it was last confirmed. When it doesn't know, it says *unknown* instead of dressing up a guess as a fact.

**They show you a number, not where the money went.** A single "78% of quota used" bar doesn't tell you that one runaway refactor in one repo ate half your week. Marina attributes token spend down to the project, session, and model, keeps 7- and 30-day history, and lets you set your own alert thresholds.

## What it does

- **Live session status in the notch** — collapsed state for ambient glance, expanded state for detail. Works on non-notch Macs as a top-edge capsule.
- **Attention first** — sessions waiting on your input or approval sort to the top. One click jumps to the exact terminal pane, not just the app.
- **Quota forecasting** — current window usage plus a projection of when you hit the limit at the current rate.
- **Cost attribution** — input / output / cache tokens broken down by project, session, provider, and model.
- **Local only** — no prompts, code, or session transcripts leave your machine. No plaintext credentials on disk.

## Supported agents

| Agent | Status |
|---|---|
| Claude Code | planned for v0.1 |
| Codex CLI | planned for v0.1 |
| Codex App | under evaluation |

## Building from source

Requires macOS 14+, Xcode 16+, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/Excelius-Wang/marina.git
cd marina
xcodegen generate
open Marina.xcodeproj
```

`Marina.xcodeproj` is generated and intentionally not committed.

## License

MIT
