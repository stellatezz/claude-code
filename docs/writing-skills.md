# Writing and maintaining our-layer skills

Slim guide for this fork (condensed from superpowers:writing-skills).

## Mechanics

- A skill = a directory at repo root with SKILL.md.tmpl. SKILL.md is GENERATED —
  never edit it. Regenerate: `bun run gen:skill-docs`; validate: `bun run skill:check`.
  If you touched the root SKILL.md.tmpl, regenerate with `--host all`.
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
