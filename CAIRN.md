# CAIRN

## Goal

Make Codex session activation use one accurate flow everywhere: enable Marina's handlers, run
`/hooks` in the current Codex session, trust the six Marina handlers, and send the next message.
No normal activation step may tell the user to restart Codex.

## Current state

- The first Marina app, package, license, and README updates are being published from this
  working tree. Internal planning under `docs/` stays local via `.gitignore`.
- Hover-only Island interaction, Codex session pipeline, and the safe hook installer are in
  `App/` and `Packages/MarinaKit`.
- `CodexHookInstallation.activationInstructions` is the single source for App success guidance.
  It tells the user to run `/hooks` in the current Codex session, review and trust the six
  Marina handlers, and send the next message. README.md and README.zh-CN.md describe the same
  flow and contain no normal restart instruction.
- Marina adds six handlers while preserving other tools' hooks, installs a stable helper, and
  never bypasses Codex hook trust.
- Package tests, strict Swift formatting, Debug build, and signature verification last passed
  in this working tree. The AF_UNIX bind test is skipped only in the managed Codex sandbox.
- No Marina helper or `~/.codex/hooks.json` mutation has been performed by this development work.

### Decisions

- Test the public installation guidance value rather than AppKit `NSAlert` internals.
- Keep activation explicit: Marina installs handlers, while Codex remains responsible for review
  and trust through `/hooks`.

## Next action

None — complete

## Verification

```sh
git status --short
git log -1 --oneline
```

Success: the Marina app, package, license, and README updates are committed and pushed; the
working tree is clean except for ignored local `docs/`.
