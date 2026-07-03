# gstack v2 — Merge gstack + superpowers into one skill set

**Date:** 2026-07-04
**Status:** Approved design
**Owner:** Ivan Chow

## Goal

Replace the current two-system setup (old gstack fork v0.9.4.1 + superpowers plugin) with a single coherent skill set: latest upstream gstack as the base, superpowers' quality discipline folded in, exactly one obvious skill per situation.

## Decisions (from brainstorming)

| Decision | Choice |
|---|---|
| Goal | Merge into one coherent set |
| Backbone | Superpowers process gates + gstack personas/tooling |
| Ivan's agent teams (`/idea-dreaming`, `/idea-factory`, `/build-ios`) | Stay separate, untouched; meta skill is aware of them and avoids overlapping suggestions |
| Base | Latest upstream `garrytan/gstack`; old fork history not merged forward |
| Superpowers plugin | Retired (disabled); rules baked into merged set |
| Enforcement | Hard gates on quality, ceremony scales with task size |
| Name | Keep `gstack` |

## Architecture: three layers

The repo remains Ivan's fork (`stellatezz/claude-code`), rebuilt as:

1. **Upstream base** — latest `garrytan/gstack`, added as git remote `upstream`. Because the old fork is 30+ releases behind and SKILL.md files are auto-generated from templates, the new base is upstream's latest tree, not a history merge.
2. **Privacy patch** — telemetry strip (Supabase infra, `telemetry-log`/`telemetry-sync`, analytics, community dashboard, JSONL logging in preambles/epilogues/hooks, upgrade phone-home) implemented as a re-runnable script: `scripts/strip-telemetry.sh`. Re-run after every upstream sync. URLs repointed to `stellatezz/claude-code`.
3. **Our layer** — clearly-marked commits on top: one rewritten meta skill + three new skills (`/tdd`, `/verify-done`, `/worktree`) + an upgraded `/investigate`.

Superpowers plugin is disabled after the merge. Installation mechanism unchanged: `./setup` installs to `~/.claude/skills/`.

## Skill map after the merge

One skill per situation, organized as a pipeline. Names stay upstream's; ✨ = new in our layer.

| Stage | Skills |
|---|---|
| Ideate | `/office-hours` |
| Plan | `/spec`, `/autoplan` (CEO→design→eng chain), `/plan-ceo-review`, `/plan-eng-review`, `/plan-design-review`, `/plan-devex-review` |
| Build | `/tdd` ✨, `/worktree` ✨ |
| Debug | `/investigate` (upgraded) |
| Verify | `/qa`, `/qa-only` (web); `/ios-qa`, `/ios-fix` (iPhone via USB CoreDevice); `/verify-done` ✨ |
| Review | `/review`, `/codex`, `/cso`, `/design-review`, `/ios-design-review` |
| Ship | `/ship`, `/land-and-deploy`, `/canary` |
| Learn | `/retro`, `/learn`, `/document-release` |
| Safety | `/careful`, `/freeze`, `/guard`, `/unfreeze` |

All other upstream skills (`/browse`, `/design-shotgun`, `/design-html`, `/benchmark`, gbrain, context-save/restore, `/make-pdf`, `/diagram`, etc.) ship as-is from upstream.

## Meta skill: quality gates + task-size ladder

The always-loaded gstack meta skill (`SKILL.md` / `SKILL.md.tmpl`) is rewritten to carry:

### Hard gates — never skipped, any task size

1. **Verify before "done"** — never claim complete/fixed/passing without running the code and observing output (from superpowers `verification-before-completion`).
2. **Root cause before fix** — no symptom patches; bugs route through `/investigate`'s phases (from `systematic-debugging`'s Iron Law).
3. **Design before creative work** — new features/components require a stated design and user approval before code (from `brainstorming`'s HARD-GATE). Scaled: for small features this is a few sentences and a confirmation, not a ceremony.
4. **Honest review handling** — review feedback is verified against the code before implementing, never blindly applied (from `receiving-code-review`).

### Task-size ladder

- **Trivial** (typo, one-liner): gate 1 only.
- **Small** (bugfix, tweak): gates 1–2; TDD if a test suite exists.
- **Feature**: design OK → `/tdd` → `/verify-done` → offer `/review`.
- **Big / new product**: `/office-hours` → `/autoplan` → build → `/qa` or `/ios-qa` → `/review` → `/ship`.

### Routing and awareness

- Routing table: situation → exactly one skill (preserving upstream's proactive-suggestion list, updated for the new skills).
- Proactive suggestions honor the existing `gstack-config proactive` toggle.
- Awareness of Ivan's external agent-team skills: when `/idea-dreaming`, `/idea-factory`, or `/build-ios` is in use, do not suggest overlapping gstack skills.

## Superpowers retirement map

| Superpowers skill | Fate |
|---|---|
| using-superpowers | Replaced by rewritten meta skill |
| brainstorming | Gate 3 in meta; `/office-hours` for large scopes |
| writing-plans / executing-plans | `/spec` + `/autoplan`; port the checkable plan format (exact file paths, verify steps per task) |
| test-driven-development | ✨ New `/tdd` skill: RED-GREEN-REFACTOR loop in gstack house style |
| systematic-debugging | Merged into `/investigate`: four phases + Iron Law, keep gstack's interactive AskUserQuestion format |
| verification-before-completion | ✨ New `/verify-done` skill + gate 1 in meta |
| using-git-worktrees | ✨ New `/worktree` skill |
| requesting-code-review | Covered by `/review` + `/codex` |
| receiving-code-review | Gate 4 in meta |
| finishing-a-development-branch | Covered by `/ship` |
| dispatching-parallel-agents | Dropped — native Claude Code + Ivan's agent teams cover it |
| subagent-driven-development | Dropped — same reason |
| writing-skills | Slim maintenance guide kept at `docs/writing-skills.md` for maintaining our layer |

## Upgrade path, testing, rollback

- **Upgrade playbook** (documented as `docs/UPGRADING.md`): `git fetch upstream` → reset base to latest upstream → re-run `scripts/strip-telemetry.sh` → cherry-pick our-layer commits → run test suite → `./setup`.
- **Testing**: upstream's `test/` suite must pass post-merge. The three new skills follow upstream SKILL.md conventions and pass the same skill-loading/registration checks.
- **Rollback**: current fork state preserved on branch `pre-v2` before any changes. Superpowers plugin is disabled, not deleted, so it can be re-enabled instantly.

## Out of scope

- Rewriting `/idea-dreaming`, `/idea-factory`, `/build-ios`.
- Restructuring upstream skills beyond `/investigate` and the meta skill.
- Any new telemetry/upgrade infrastructure.
