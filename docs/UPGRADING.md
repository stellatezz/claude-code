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
5. `bun install && bun run gen:skill-docs --host all && bun run skill:check`
   (`--host all` matters: changes to the root SKILL.md.tmpl feed every host's
   generated files, and skill:check flags them stale if only the default
   claude host was regenerated).
6. Run the test suite (see package.json `test` script) — compare to
   `docs/superpowers/plans/baseline-failures.txt`; only NEW failures beyond
   that recorded baseline are regressions.
7. `./setup` to refresh ~/.claude/skills symlinks.
8. Merge: `git branch -f v2 v2-next && git checkout v2`
9. Rollback at any point: `git checkout pre-v2` (pre-merge state) or the
   previous `v2` sha.

## Invariants to re-verify after every upgrade

- `./scripts/strip-telemetry.sh` prints STRIP OK
- Meta SKILL.md contains "Quality gates" and the task-size ladder
- Meta SKILL.md has routing lines for /tdd, /verify-done, /worktree and no
  routing line for the removed /gstack-upgrade skill
- tdd/, verify-done/, worktree/ still generate and pass skill:check
- investigate/SKILL.md contains "3-strikes"
