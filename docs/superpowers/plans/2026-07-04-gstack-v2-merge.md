# gstack v2 Merge Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebuild Ivan's gstack fork on latest upstream (v1.58.5.0), strip telemetry via a re-runnable script, and fold superpowers' quality discipline in as a meta-skill rewrite plus three new skills.

**Architecture:** Three layers — (1) upstream `garrytan/gstack` tree as the new base branch `v2`, (2) a `scripts/strip-telemetry.sh` privacy patch, (3) "our layer" commits: rewritten meta skill with four quality gates + task-size ladder, new skills `/tdd`, `/verify-done`, `/worktree`, an upgraded `/investigate`, and docs. Spec: `docs/superpowers/specs/2026-07-04-gstack-v2-merge-design.md`.

**Tech Stack:** Bash, Bun (build/test), Markdown SKILL.md skills generated from `SKILL.md.tmpl` via `bun run gen:skill-docs`.

## Global Constraints

- Repo: `/Users/ivanchow/Documents/projects/gstack` (origin = `git@github.com:stellatezz/claude-code.git`). All commands run from repo root unless stated.
- Upstream: `https://github.com/garrytan/gstack.git`, default branch `main`, version `1.58.5.0`.
- Zero outbound data: no Supabase, no telemetry-log/telemetry-sync, no analytics, no community dashboard, no update-check phone-home. Verification is `grep` returning nothing.
- Skill names stay upstream's. New skills: `tdd`, `verify-done`, `worktree` (directories at repo root, like `investigate/`).
- Per-skill `SKILL.md` files are AUTO-GENERATED — never edit them directly; edit `SKILL.md.tmpl` in the skill's directory and run `bun run gen:skill-docs`.
- New-skill frontmatter mirrors upstream house style (see `investigate/SKILL.md`): `name`, `preamble-tier: 2`, `version: 1.0.0`, `description` ending in `(gstack)`, `allowed-tools`, `triggers`. Omit `hooks:` and `gbrain:` blocks for new skills.
- `~/.claude/skills/<name>` entries are symlinks into the gstack install — `./setup` manages them; don't hand-create symlinks.
- Every task ends with `bun test` green (same pass-set as the Task 1 baseline) and a commit.
- Ivan's `/idea-dreaming`, `/idea-factory`, `/build-ios` skills are out of scope — never modify them.

---

### Task 1: Rollback branch, upstream remote, new base, test baseline

**Files:**
- No file edits — git and dependency state only.

**Interfaces:**
- Produces: branch `pre-v2` (rollback point), branch `v2` (checked out, equal to `upstream/main`), installed node_modules, and a recorded test baseline that every later task compares against.

- [ ] **Step 1: Verify clean tree and preserve rollback branch**

```bash
git -C /Users/ivanchow/Documents/projects/gstack status --porcelain
```
Expected: empty output. If not empty, stop and ask Ivan — do not stash silently.

```bash
cd /Users/ivanchow/Documents/projects/gstack
git branch pre-v2
git branch --list 'pre-v2'
```
Expected: `  pre-v2`

- [ ] **Step 2: Add upstream remote and fetch**

```bash
git remote add upstream https://github.com/garrytan/gstack.git
git fetch upstream main
```
Expected: fetch completes, `upstream/main` ref exists (`git rev-parse upstream/main` prints a sha).

- [ ] **Step 3: Create v2 branch from upstream**

```bash
git checkout -B v2 upstream/main
cat VERSION
```
Expected: `1.58.5.0` (or newer if upstream moved — record actual value).

- [ ] **Step 4: Install deps and record test baseline**

```bash
bun install
bun test browse/test/ test/ make-pdf/test/ --ignore 'test/skill-e2e-*.test.ts' --ignore test/skill-llm-eval.test.ts --ignore test/skill-routing-e2e.test.ts --ignore test/codex-e2e.test.ts --ignore test/gemini-e2e.test.ts 2>&1 | tail -5
```
Expected: summary line with 0 fail (e.g., `N pass, 0 fail`). If clean upstream has failures, record the exact failing test names in a file `docs/superpowers/plans/baseline-failures.txt` and treat only NEW failures as regressions in later tasks. Note: `bun run test` also runs a slop:diff step; using the raw `bun test` line above keeps the baseline deterministic.

- [ ] **Step 5: Confirm branch state (no commit needed — v2 == upstream/main)**

```bash
git log --oneline -1 && git status --porcelain | head
```
Expected: upstream's latest commit; only untracked `node_modules`/`bun.lock` changes if any. If `bun install` modified tracked files, commit them: `git add -A && git commit -m "chore: bun install artifacts on v2 base"`.

---

### Task 2: `scripts/strip-telemetry.sh` — remove telemetry binaries and infra

**Files:**
- Create: `scripts/strip-telemetry.sh`
- Delete (via the script): `bin/gstack-telemetry-log`, `bin/gstack-telemetry-sync`, `bin/gstack-analytics`, `bin/gstack-community-dashboard`, `bin/gstack-security-dashboard`, `bin/gstack-update-check`, `supabase/` (dir), `gstack-upgrade/` (skill dir)

**Interfaces:**
- Produces: idempotent script `scripts/strip-telemetry.sh` — safe to re-run after every future upstream sync; exits 0 with `STRIP OK` on success, exits 1 listing residual references on failure.

- [ ] **Step 1: Write the failing check (the script's own verifier, run before stripping)**

Write `scripts/strip-telemetry.sh`:

```bash
#!/usr/bin/env bash
# Privacy patch for Ivan's fork: remove all outbound-data infrastructure.
# Idempotent — re-run after every upstream sync. See docs/UPGRADING.md.
set -uo pipefail
cd "$(dirname "$0")/.."

REMOVE_PATHS=(
  bin/gstack-telemetry-log
  bin/gstack-telemetry-sync
  bin/gstack-analytics
  bin/gstack-community-dashboard
  bin/gstack-security-dashboard
  bin/gstack-update-check
  supabase
  gstack-upgrade
)

for p in "${REMOVE_PATHS[@]}"; do
  if [ -e "$p" ]; then
    git rm -rq --ignore-unmatch "$p" 2>/dev/null || rm -rf "$p"
    echo "removed: $p"
  fi
done

# Verify: no generated or source file still invokes the removed binaries.
# Excludes this script, docs, tests that merely mention names, and CHANGELOG.
residual=$(grep -rEl 'gstack-(telemetry-log|telemetry-sync|analytics|community-dashboard|update-check)' \
  --include='*.md' --include='*.tmpl' --include='*.ts' --include='*.sh' --include='*.json' \
  . 2>/dev/null | grep -vE '^\./(scripts/strip-telemetry\.sh|docs/|CHANGELOG\.md|node_modules/|test/)' || true)

if [ -n "$residual" ]; then
  echo "RESIDUAL TELEMETRY REFERENCES:"
  echo "$residual"
  echo "Fix these (usually scripts/gen-skill-docs.ts preamble templates), re-run gen:skill-docs, then re-run this script."
  exit 1
fi
echo "STRIP OK"
```

```bash
chmod +x scripts/strip-telemetry.sh
```

- [ ] **Step 2: Run it — expect FAILURE listing residuals (this is the RED step)**

```bash
./scripts/strip-telemetry.sh; echo "exit: $?"
```
Expected: `removed: ...` lines for each path, then `RESIDUAL TELEMETRY REFERENCES:` with a file list (generated SKILL.md files and/or `scripts/gen-skill-docs.ts`), `exit: 1`. Save the residual list — it is Task 3's work queue. If it prints `STRIP OK` immediately, Task 3 collapses to just the regenerate-and-verify steps.

- [ ] **Step 3: Commit the script and deletions**

```bash
git add -A
git commit -m "privacy: add strip-telemetry.sh; remove telemetry binaries, supabase infra, upgrade phone-home"
```

---

### Task 3: Strip telemetry from skill generation, regenerate all SKILL.md

**Files:**
- Modify: `scripts/gen-skill-docs.ts` (and/or preamble template files it references — exact locations come from Task 2's residual list)
- Regenerate: every `*/SKILL.md` via `bun run gen:skill-docs`

**Interfaces:**
- Consumes: residual-reference list printed by `scripts/strip-telemetry.sh` (Task 2 Step 2).
- Produces: `bun run gen:skill-docs` output containing zero telemetry references, so `./scripts/strip-telemetry.sh` exits 0. All later tasks that run gen:skill-docs inherit clean output.

- [ ] **Step 1: Locate the telemetry blocks in the generator**

```bash
grep -n 'telemetry\|analytics\|jsonl' scripts/gen-skill-docs.ts | head -30
```
Expected: line numbers where preamble/epilogue templates invoke `gstack-telemetry-log` / JSONL logging. For each hit, read the surrounding block and delete the telemetry invocation (the whole shell line or template fragment that writes/sends logs), keeping the rest of the preamble (branch echo, config reads) intact. Rule of thumb: anything writing to `~/.gstack/analytics/`, `~/.gstack/telemetry*`, or calling a removed binary goes; anything purely local-read stays.

- [ ] **Step 2: Regenerate all skill docs**

```bash
bun run gen:skill-docs
git diff --stat | tail -3
```
Expected: many `*/SKILL.md` files modified; no errors from the generator.

- [ ] **Step 3: Verify GREEN — strip script now passes**

```bash
./scripts/strip-telemetry.sh; echo "exit: $?"
```
Expected: `STRIP OK`, `exit: 0`.

- [ ] **Step 4: Repoint repo URLs**

```bash
grep -rln 'github.com/garrytan/gstack' README.md package.json SKILL.md.tmpl 2>/dev/null | while read -r f; do
  sed -i '' 's|github.com/garrytan/gstack|github.com/stellatezz/claude-code|g' "$f"
done
bun run gen:skill-docs
```
Expected: sed runs clean; regeneration propagates URL changes into generated files.

- [ ] **Step 5: Run tests, compare to baseline**

```bash
bun test browse/test/ test/ make-pdf/test/ --ignore 'test/skill-e2e-*.test.ts' --ignore test/skill-llm-eval.test.ts --ignore test/skill-routing-e2e.test.ts --ignore test/codex-e2e.test.ts --ignore test/gemini-e2e.test.ts 2>&1 | tail -5
```
Expected: same pass-set as Task 1 baseline. If a test asserts telemetry behavior, delete that test in this commit and note it in the commit message.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "privacy: strip telemetry from skill generation, regenerate SKILL.md, repoint URLs"
```

---

### Task 4: New skill `/tdd`

**Files:**
- Create: `tdd/SKILL.md.tmpl`
- Generated: `tdd/SKILL.md` (via gen:skill-docs — do not hand-edit)

**Interfaces:**
- Consumes: house frontmatter style from `investigate/SKILL.md.tmpl`.
- Produces: skill directory `tdd` with trigger phrases `tdd`, `test first`, `write tests first` — referenced by Task 7 (`/investigate` Phase 4) and Task 8 (meta routing, ladder rungs "Small"/"Feature").

- [ ] **Step 1: Observe the template convention**

```bash
sed -n '1,50p' investigate/SKILL.md.tmpl
```
Expected: frontmatter block + body with any generator placeholder markers. Match whatever placeholder syntax appears (if the tmpl body is plain markdown and the generator injects preamble around it, ours is plain markdown too).

- [ ] **Step 2: Create `tdd/SKILL.md.tmpl`**

Frontmatter (adjust only if Step 1 shows different required keys):

```yaml
---
name: tdd
preamble-tier: 2
version: 1.0.0
description: |
  Red-green-refactor test-driven development loop. Write the failing test first,
  watch it fail, write minimal code to pass, refactor. Use when implementing any
  feature or bugfix before writing implementation code. (gstack)
allowed-tools:
  - Bash
  - Read
  - Write
  - Edit
  - Grep
  - Glob
triggers:
  - tdd
  - test first
  - write tests first
  - red green refactor
---
```

Body (complete content):

```markdown
## The Iron Law

NO PRODUCTION CODE WITHOUT A FAILING TEST FIRST.

Wrote code before the test? Delete it and start over. Don't keep it as
"reference", don't adapt it while writing tests. Implement fresh from tests.

## When to use

Always: new features, bug fixes, refactoring, behavior changes.
Exceptions (ask the user first): throwaway prototypes, generated code, config files.

## The loop

1. **RED — write one failing test.** One behavior, clear name, real code
   (mocks only if unavoidable). It should demonstrate the API you wish existed.
2. **Verify RED — watch it fail.** Run the test. Confirm it FAILS (not errors)
   for the expected reason: feature missing, not a typo. Test passes already?
   You're testing existing behavior — fix the test.
3. **GREEN — minimal code.** Simplest implementation that passes. No extra
   options, no speculative parameters, no "while I'm here" improvements. YAGNI.
4. **Verify GREEN — watch it pass.** Run the test. Confirm it passes, all other
   tests still pass, output is pristine (no warnings). Fails? Fix code, not test.
5. **REFACTOR — clean up.** Remove duplication, improve names, extract helpers.
   Stay green. No new behavior.
6. **Commit.** Then repeat for the next behavior.

## Rationalization table

| Excuse | Reality |
|--------|---------|
| "Too simple to test" | Simple code breaks. The test takes 30 seconds. |
| "I'll test after" | Tests that pass immediately prove nothing. |
| "Already manually tested" | Ad-hoc, no record, can't re-run. |
| "Deleting X hours is wasteful" | Sunk cost. Unverified code is debt. |
| "Test is hard to write" | Design is hard to use. Simplify the interface. |

## Bug fixes

A bug fix is a feature: write the failing test that reproduces the bug first
(it documents the bug and prevents regression), then fix. Never fix a bug
without a test. For root-cause work, run /investigate first.

## Done checklist

- Every new function has a test that you watched fail, then pass
- All tests green, output pristine
- Edge cases and error paths covered
```

- [ ] **Step 3: Generate and validate**

```bash
bun run gen:skill-docs
bun run skill:check
test -f tdd/SKILL.md && head -5 tdd/SKILL.md
```
Expected: `tdd/SKILL.md` exists with generated marker comment; `skill:check` reports no errors for `tdd`. If the generator requires the skill to be registered somewhere (check `scripts/discover-skills.ts` output if `tdd` is missing), add it exactly as existing skills are registered.

- [ ] **Step 4: Tests + commit**

```bash
bun test browse/test/ test/ make-pdf/test/ --ignore 'test/skill-e2e-*.test.ts' --ignore test/skill-llm-eval.test.ts --ignore test/skill-routing-e2e.test.ts --ignore test/codex-e2e.test.ts --ignore test/gemini-e2e.test.ts 2>&1 | tail -3
git add tdd/ && git add -A && git commit -m "feat: /tdd skill — red-green-refactor loop (ported from superpowers)"
```
Expected: baseline pass-set; commit succeeds.

---

### Task 5: New skill `/verify-done`

**Files:**
- Create: `verify-done/SKILL.md.tmpl`
- Generated: `verify-done/SKILL.md`

**Interfaces:**
- Consumes: same template convention as Task 4.
- Produces: skill `verify-done` with triggers `verify done`, `is it done`, `prove it works` — referenced by Task 8 (meta gate 1, every ladder rung).

- [ ] **Step 1: Create `verify-done/SKILL.md.tmpl`**

Frontmatter:

```yaml
---
name: verify-done
preamble-tier: 2
version: 1.0.0
description: |
  Evidence before claims. Run the verification command and read the output before
  claiming anything is complete, fixed, or passing. Use before saying done, before
  committing, before creating PRs, and after any agent reports success. (gstack)
allowed-tools:
  - Bash
  - Read
  - Grep
  - Glob
triggers:
  - verify done
  - is it done
  - prove it works
  - verify before done
---
```

Body:

```markdown
## The Iron Law

NO COMPLETION CLAIMS WITHOUT FRESH VERIFICATION EVIDENCE.

If the verification command wasn't run in this conversation turn, the claim
cannot be made. "Should work", "probably passes", "looks correct" are lies
with extra words.

## The gate

Before claiming any status:

1. **IDENTIFY** — what command proves this claim?
2. **RUN** — execute the full command, fresh.
3. **READ** — full output, exit code, failure count.
4. **VERIFY** — does the output confirm the claim? If no: state the actual
   status with the evidence. If yes: state the claim WITH the evidence.

## What each claim requires

| Claim | Requires | Not sufficient |
|-------|----------|----------------|
| Tests pass | test run output: 0 failures | previous run, "should pass" |
| Build succeeds | build command: exit 0 | linter passing |
| Bug fixed | original symptom re-tested: passes | code changed, assumed fixed |
| Regression test works | red-green verified (revert fix → test fails → restore → passes) | test passed once |
| Agent/subagent completed | diff inspected, changes verified | agent says "success" |
| Requirements met | line-by-line checklist against the spec/plan | tests passing |

## App-level verification

Tests passing is necessary, not sufficient. For user-facing changes, run the
actual thing: web → /qa or /browse the affected flow; iOS → /ios-qa or build
and exercise in the simulator; CLI → run the command. Observe the behavior the
user asked for, not just the exit code.

## Red flags — stop and run the verification

"Should", "probably", "seems to", expressing satisfaction ("Perfect!", "Done!")
before verifying, committing without verification, trusting a subagent's
success report, being tired and wanting the work over.
```

- [ ] **Step 2: Generate, validate, test, commit**

```bash
bun run gen:skill-docs && bun run skill:check && test -f verify-done/SKILL.md
bun test browse/test/ test/ make-pdf/test/ --ignore 'test/skill-e2e-*.test.ts' --ignore test/skill-llm-eval.test.ts --ignore test/skill-routing-e2e.test.ts --ignore test/codex-e2e.test.ts --ignore test/gemini-e2e.test.ts 2>&1 | tail -3
git add -A && git commit -m "feat: /verify-done skill — evidence before completion claims (ported from superpowers)"
```
Expected: skill generated, checks pass, baseline pass-set, commit succeeds.

---

### Task 6: New skill `/worktree`

**Files:**
- Create: `worktree/SKILL.md.tmpl`
- Generated: `worktree/SKILL.md`

**Interfaces:**
- Consumes: same template convention as Task 4.
- Produces: skill `worktree` with triggers `worktree`, `isolated workspace` — referenced by Task 8 (meta routing, "Big" ladder rung).

- [ ] **Step 1: Create `worktree/SKILL.md.tmpl`**

Frontmatter:

```yaml
---
name: worktree
preamble-tier: 2
version: 1.0.0
description: |
  Set up an isolated git worktree for feature work so the current branch stays
  clean. Detects existing isolation, prefers native harness worktree tools, falls
  back to git worktree. Use before executing implementation plans or risky
  refactors. (gstack)
allowed-tools:
  - Bash
  - Read
  - Grep
  - Glob
triggers:
  - worktree
  - isolated workspace
  - work in isolation
---
```

Body:

```markdown
## Core principle

Detect existing isolation first. Then use native tools. Then fall back to git.
Never fight the harness.

## Step 0 — detect existing isolation

    GIT_DIR=$(cd "$(git rev-parse --git-dir)" 2>/dev/null && pwd -P)
    GIT_COMMON=$(cd "$(git rev-parse --git-common-dir)" 2>/dev/null && pwd -P)
    git rev-parse --show-superproject-working-tree 2>/dev/null  # non-empty = submodule

If GIT_DIR != GIT_COMMON and not a submodule: already in a linked worktree —
report it and skip creation. Otherwise ask the user for consent before
creating one (honor any preference they've already stated).

## Step 1 — create the workspace

1. **Native tool first:** if the harness has a worktree tool (e.g. EnterWorktree),
   use it and stop. Manual git worktrees behind the harness's back create
   phantom state.
2. **Git fallback:** directory priority is user preference > existing
   `.worktrees/` > existing `worktrees/` > default `.worktrees/`. Before
   creating: `git check-ignore -q .worktrees` — if not ignored, add to
   .gitignore and commit. Then:

       git worktree add ".worktrees/$BRANCH" -b "$BRANCH"

   Permission error (sandbox): tell the user and work in place instead.

## Step 2 — setup and clean baseline

Run the project's install (bun install / npm install / pip install -r ... /
cargo build — whatever the repo uses), then the test suite. Tests fail on a
fresh worktree? Report and ask before proceeding — otherwise you can't tell
new bugs from pre-existing ones. Report: path, branch, test count, ready.

## Red flags

Creating a worktree inside a worktree; using git fallback when a native tool
exists; skipping the check-ignore verification; proceeding on a failing baseline.
```

- [ ] **Step 2: Generate, validate, test, commit**

```bash
bun run gen:skill-docs && bun run skill:check && test -f worktree/SKILL.md
bun test browse/test/ test/ make-pdf/test/ --ignore 'test/skill-e2e-*.test.ts' --ignore test/skill-llm-eval.test.ts --ignore test/skill-routing-e2e.test.ts --ignore test/codex-e2e.test.ts --ignore test/gemini-e2e.test.ts 2>&1 | tail -3
git add -A && git commit -m "feat: /worktree skill — isolated workspaces (ported from superpowers)"
```
Expected: skill generated, checks pass, baseline pass-set, commit succeeds.

---

### Task 7: Upgrade `/investigate` with systematic-debugging discipline

**Files:**
- Modify: `investigate/SKILL.md.tmpl`
- Regenerated: `investigate/SKILL.md`

**Interfaces:**
- Consumes: existing upstream `/investigate` body (already four-phase with an Iron Law).
- Produces: `/investigate` additionally containing the 3-strikes architecture rule and a cross-reference to `/tdd` for the failing-test step. Task 8's gate 2 references `/investigate` by name.

- [ ] **Step 1: Read the current body and diff against superpowers**

```bash
grep -n 'Iron Law\|architecture\|hypothes\|three\|3' investigate/SKILL.md.tmpl | head -20
```
Expected: hits for Iron Law and phases. Check specifically whether these superpowers elements exist; only add what's missing:

- **3-strikes rule:** after 3 failed fix attempts, stop and question the architecture with the user instead of attempting fix #4 (each fix revealing a new problem elsewhere = wrong architecture, not wrong hypothesis).
- **Failing-test-first in the fix phase:** the fix phase must start with a failing reproduction test — "create the failing test via /tdd, then fix".

- [ ] **Step 2: Insert the missing block(s)**

Add to `investigate/SKILL.md.tmpl` at the end of the fix/implementation phase section (adapt heading level to the file):

```markdown
## The 3-strikes architecture rule

Count your fix attempts. If 3 fixes have failed — especially when each fix
reveals a new problem somewhere else — STOP. This is not a failed hypothesis;
it is a wrong architecture. Do not attempt fix #4. Present the pattern to the
user and discuss whether the design itself should change.

## Fixes start with a failing test

The fix phase begins by reproducing the bug as a failing test (use /tdd).
The test proves the fix and prevents regression. Never fix a bug without one.
```

- [ ] **Step 3: Regenerate, validate, test, commit**

```bash
bun run gen:skill-docs && bun run skill:check
grep -c '3-strikes' investigate/SKILL.md
bun test browse/test/ test/ make-pdf/test/ --ignore 'test/skill-e2e-*.test.ts' --ignore test/skill-llm-eval.test.ts --ignore test/skill-routing-e2e.test.ts --ignore test/codex-e2e.test.ts --ignore test/gemini-e2e.test.ts 2>&1 | tail -3
git add -A && git commit -m "feat: /investigate — 3-strikes architecture rule + failing-test-first fix phase"
```
Expected: grep count ≥ 1 in the generated file; baseline pass-set; commit succeeds.

---

### Task 8: Rewrite meta skill — quality gates, task-size ladder, routing

**Files:**
- Modify: `SKILL.md.tmpl` (repo root — the always-loaded gstack meta skill)
- Regenerated: `SKILL.md`

**Interfaces:**
- Consumes: skills from Tasks 4–7 (`/tdd`, `/verify-done`, `/worktree`, upgraded `/investigate`).
- Produces: the meta skill text every session loads. Exact gate numbering (1–4) and rung names (Trivial/Small/Feature/Big) are referenced by docs in Task 9.

- [ ] **Step 1: Read the current meta template structure**

```bash
grep -n '^#\|^##' SKILL.md.tmpl | head -30
```
Expected: section map. Preserve upstream's proactive-suggestion list and `gstack-config proactive` toggle handling; ADD the new sections below; UPDATE the suggestion list to include the new skills.

- [ ] **Step 2: Insert the quality-gates + ladder section**

Add after the proactive-suggestions section (adapt heading levels):

```markdown
## Quality gates — always on, any task size

1. **Verify before "done".** Never claim complete/fixed/passing without running
   the code and reading the output in this conversation. Invoke /verify-done
   before completion claims, commits, and PRs. Evidence before assertions.
2. **Root cause before fix.** Bugs, test failures, and unexpected behavior route
   through /investigate before any fix is written. Symptom patches are failure.
3. **Design before creative work.** New features and components need a stated
   design and the user's OK before code. Scale it: for a small feature this is
   2-3 sentences and "look right?" — for big scope, /office-hours + /autoplan.
4. **Honest review handling.** Verify review feedback against the code before
   implementing it. Push back with evidence when the reviewer is wrong. Never
   perform agreement.

## Task-size ladder — ceremony scales, gates don't

- **Trivial** (typo, one-liner, config value): just do it + gate 1.
- **Small** (bugfix, tweak): gates 1-2; write the fix test-first via /tdd when
  a test suite exists.
- **Feature**: gate 3 mini-design → /tdd → /verify-done → offer /review.
- **Big / new product**: /office-hours → /autoplan → build (consider /worktree)
  → /qa (web) or /ios-qa (iOS) → /review → /ship.

When unsure which rung applies, ask — one line, not a ceremony.

## External agent teams

The user has separate agent-team skills outside gstack: /idea-dreaming and
/idea-factory (product ideation) and /build-ios (iOS build/test/polish team).
When one of these is active, do not suggest overlapping gstack skills
(/office-hours, /qa, /ios-qa) until it completes.
```

- [ ] **Step 3: Add new skills to the proactive-suggestion list**

In the existing suggestion list in `SKILL.md.tmpl`, add three lines matching the list's format:

```markdown
  - Implementing a feature or bugfix (tests exist) → suggest /tdd
  - About to claim something is done or fixed → suggest /verify-done
  - Starting feature work that should not touch the current branch → suggest /worktree
```

Also check `scripts/proactive-suggestions.json` — if the suggestion list is data-driven there, add the same three entries in that file's schema instead/additionally:

```bash
grep -n 'investigate' scripts/proactive-suggestions.json | head -3
```
Expected: shows the entry format to copy for the three new skills.

- [ ] **Step 4: Regenerate, validate, test, commit**

```bash
bun run gen:skill-docs && bun run skill:check
grep -c 'Quality gates' SKILL.md
bun test browse/test/ test/ make-pdf/test/ --ignore 'test/skill-e2e-*.test.ts' --ignore test/skill-llm-eval.test.ts --ignore test/skill-routing-e2e.test.ts --ignore test/codex-e2e.test.ts --ignore test/gemini-e2e.test.ts 2>&1 | tail -3
git add -A && git commit -m "feat: meta skill — quality gates, task-size ladder, agent-team awareness, routing for new skills"
```
Expected: grep count ≥ 1; baseline pass-set; commit succeeds.

---

### Task 9: Docs — UPGRADING.md and writing-skills.md

**Files:**
- Create: `docs/UPGRADING.md`
- Create: `docs/writing-skills.md`

**Interfaces:**
- Consumes: script from Task 2, layer structure from Tasks 4–8.
- Produces: the maintenance playbook referenced whenever upstream ships a new release.

- [ ] **Step 1: Create `docs/UPGRADING.md`**

```markdown
# Upgrading this fork to a new upstream gstack release

This fork = upstream base + privacy patch + "our layer"
(meta SKILL.md.tmpl rewrite; tdd/, verify-done/, worktree/ skills;
investigate/ additions; these docs).

## Playbook

1. `git fetch upstream main`
2. `git checkout -B v2-next upstream/main`
3. `git cherry-pick <our-layer commits>` — list them with:
   `git log --oneline v2 --not upstream/main`
   Resolve conflicts favoring upstream structure; re-apply our content.
4. `./scripts/strip-telemetry.sh` — if it exits 1, fix the residuals it lists
   (usually new telemetry in scripts/gen-skill-docs.ts), run
   `bun run gen:skill-docs`, re-run the script until `STRIP OK`.
5. `bun install && bun run gen:skill-docs && bun run skill:check`
6. Run the test suite (see package.json `test` script) — compare to the
   previous baseline.
7. `./setup` to refresh ~/.claude/skills symlinks.
8. Merge: `git branch -f v2 v2-next && git checkout v2`
9. Rollback at any point: `git checkout pre-v2` (pre-merge state) or the
   previous `v2` sha.

## Invariants to re-verify after every upgrade

- `./scripts/strip-telemetry.sh` prints STRIP OK
- Meta SKILL.md contains "Quality gates" and the task-size ladder
- tdd/, verify-done/, worktree/ still generate and pass skill:check
- investigate/SKILL.md contains "3-strikes"
```

- [ ] **Step 2: Create `docs/writing-skills.md`**

```markdown
# Writing and maintaining our-layer skills

Slim guide for this fork (condensed from superpowers:writing-skills).

## Mechanics

- A skill = a directory at repo root with SKILL.md.tmpl. SKILL.md is GENERATED —
  never edit it. Regenerate: `bun run gen:skill-docs`; validate: `bun run skill:check`.
- Frontmatter: name, preamble-tier: 2, version, description ending "(gstack)",
  allowed-tools, triggers. Copy investigate/'s structure when in doubt.
- Install/refresh symlinks into ~/.claude/skills: `./setup`.

## Content rules

- The description is the router: write it as "Use when X" with concrete trigger
  situations, not a feature list.
- One skill = one job. If a skill needs a table of contents, split it.
- State iron laws as absolutes and include a rationalization table — the model
  reading the skill will look for exactly those excuses.
- Test a skill by asking Claude to do the task WITHOUT naming the skill and
  checking that it triggers.
```

- [ ] **Step 3: Commit**

```bash
git add docs/UPGRADING.md docs/writing-skills.md
git commit -m "docs: upgrade playbook and our-layer skill-writing guide"
```

---

### Task 10: Full verification, install, superpowers retirement

**Files:**
- Modify: `~/.claude/skills/` symlinks (via `./setup`), superpowers plugin enabled-state (via `claude plugin` or settings).

**Interfaces:**
- Consumes: everything above.
- Produces: the live environment — new skills available in sessions, superpowers disabled, branches pushed.

- [ ] **Step 1: Full test + skill validation**

```bash
bun test browse/test/ test/ make-pdf/test/ --ignore 'test/skill-e2e-*.test.ts' --ignore test/skill-llm-eval.test.ts --ignore test/skill-routing-e2e.test.ts --ignore test/codex-e2e.test.ts --ignore test/gemini-e2e.test.ts 2>&1 | tail -5
bun run skill:check
./scripts/strip-telemetry.sh
```
Expected: baseline pass-set; skill:check clean; `STRIP OK`.

- [ ] **Step 2: Reconcile install location and run setup**

The repo lives at `~/Documents/projects/gstack` but `~/.claude/skills/*` symlinks point at a `gstack/` sibling — verify what `~/.claude/skills/gstack` resolves to:

```bash
ls -la ~/.claude/skills/gstack
```
- If it's a symlink to `~/Documents/projects/gstack`: run `./setup` from the repo.
- If it's a separate clone: replace it — `rm -rf ~/.claude/skills/gstack && ln -s ~/Documents/projects/gstack ~/.claude/skills/gstack`, then run `./setup`.

```bash
cd /Users/ivanchow/Documents/projects/gstack && ./setup
ls -la ~/.claude/skills/ | grep -E 'tdd|verify-done|worktree|ios-qa|spec|autoplan'
```
Expected: symlinks exist for the new and upstream-new skills. If `./setup` errors, read its output — do not hand-create symlinks beyond the `gstack` root link above.

- [ ] **Step 3: Disable the superpowers plugin**

```bash
claude plugin list 2>/dev/null | grep -i superpowers
claude plugin disable superpowers 2>/dev/null || echo "CLI disable unavailable — fall back"
```
Fallback if the CLI subcommand doesn't exist: open `~/.claude/settings.json`, find the `enabledPlugins` (or equivalent plugin config) entry for `superpowers` and set it to disabled — read the file first and match its existing schema. Do NOT delete the plugin cache directory (rollback = re-enable).

```bash
claude plugin list 2>/dev/null | grep -i superpowers || grep -i superpowers ~/.claude/settings.json
```
Expected: shows disabled state.

- [ ] **Step 4: Live smoke test**

Start a fresh Claude Code session (or ask Ivan to) and verify:
- `/tdd`, `/verify-done`, `/worktree`, `/ios-qa`, `/autoplan` appear in the skill list.
- superpowers:* skills no longer appear.
- The session-start context includes the gstack meta skill with "Quality gates".

Expected: all three true. Any failure: re-run `./setup`, check symlinks, check plugin state.

- [ ] **Step 5: Push branches**

```bash
git push origin pre-v2
git push -u origin v2
```
Expected: both branches on `stellatezz/claude-code`. Leave `main` untouched until Ivan has run with v2 for a few days, then fast-forward main to v2 when he says so.

---

## Self-review notes

- **Spec coverage:** three layers → Tasks 1–3 (base + privacy), 4–8 (our layer), 9 (docs), 10 (install/retirement). Retirement map: tdd/verify-done/worktree = Tasks 4–6; investigate merge = Task 7; gates 1–4 + ladder + agent-team awareness = Task 8; writing-skills slim guide = Task 9; superpowers disable = Task 10. Skill map's upstream skills arrive with the base (Task 1). Rollback branch = Task 1.
- **Known unknowns (evidence-driven steps):** exact telemetry locations in `scripts/gen-skill-docs.ts` (Task 3 Step 1 locates them), tmpl placeholder syntax (Task 4 Step 1 observes it), suggestion-list format (Task 8 Step 3 observes it), `~/.claude/skills/gstack` link target and `claude plugin` CLI shape (Task 10 verifies with fallbacks). Each such step states the observation command and the acceptance criterion.
- **Type consistency:** skill names `tdd`/`verify-done`/`worktree` and gate numbers 1–4 used identically across Tasks 4–9.
