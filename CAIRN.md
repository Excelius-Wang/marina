# CAIRN

## Goal

Determine why Marina's Codex onboarding has more friction than TokenRemain, CodexBar, and
Island tools, and identify the smallest safe production flow without weakening Marina's
privacy or Codex's trust boundary.

## Current state

- HEAD `5894c89` contains the first Marina macOS Island, live Codex usage, the six-event Codex
  session pipeline, and the safe user-level Hook installer. That implementation and its tests
  were verified before publication.
- The user enabled Marina's handlers and reported that they are visible in the current Codex
  `/hooks` browser. This research did not modify the user's Codex configuration.
- The primary-source comparison is in ignored internal documentation at
  `docs/research/onboarding-friction-comparison.md`; it is not part of the public repository.
- TokenRemain's core path is quota/cost collection and needs no live lifecycle Hooks. CodexBar's
  optional Agent Sessions use process and bounded rollout/transcript metadata, trading exact
  waiting/approval states and a wider privacy surface for lower setup friction.
- Open Vibe Island also installs Codex Hooks and explicitly requires the upstream `/hooks` trust
  review. It reduces perceived friction by restoring cached/rollout-derived sessions before the
  precise Hook path is active. Vibe Island advertises zero config, but its App implementation is
  closed and its trust/data-source behavior cannot be verified.
- Official Codex behavior is the irreducible boundary: non-managed command Hooks are skipped
  until the user reviews their exact definitions. Plugins use the same review flow; silently
  writing trust records or using the dangerous bypass flag is not a Marina product option.
- Product direction: usage remains ready immediately; precise live sessions are an optional
  enhancement. Keep one explicit install confirmation and one Codex `/hooks` review, then mark
  the connection active from the first valid event. Restart and “send a test message” are not
  production onboarding steps.
- The only tracked working-tree change is a pre-existing `.gitignore` addition for `screenshots/`;
  this research did not create or modify it.

### Decisions

- Do not bypass Codex Hook trust or pretend that another Hook-based tool can safely remove it.
- Improve the onboarding presentation before adding process/rollout fallback discovery.
- Any future approximate session preview must be a separate opt-in with an explicit privacy
  explanation; Marina must not silently scan transcripts.

## Next action

None — complete

## Verification

```sh
git check-ignore -v docs/research/onboarding-friction-comparison.md
rg -n 'OpenAI Codex Hooks|TokenRemain|CodexBar|Open Vibe Island|Vibe Island' \
  docs/research/onboarding-friction-comparison.md
git status --short --ignored
```

Success: the comparison cites primary sources, the report is ignored under `docs/`, public code
and documentation are unchanged, and no user configuration was modified by the research.
