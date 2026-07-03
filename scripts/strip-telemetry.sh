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
# Excludes this script, docs, tests that merely mention names, CHANGELOG, and
# other historical/planning prose (TODOS.md, .superpowers/ SDD scratch — the
# latter is gitignored and never committed) that references removed binaries
# by name in past tense, not as live invocations.
residual=$(grep -rEl 'gstack-(telemetry-log|telemetry-sync|analytics|community-dashboard|update-check)' \
  --include='*.md' --include='*.tmpl' --include='*.ts' --include='*.sh' --include='*.json' \
  . 2>/dev/null | grep -vE '^\./(scripts/strip-telemetry\.sh|docs/|CHANGELOG\.md|TODOS\.md|node_modules/|test/|\.superpowers/)' || true)

if [ -n "$residual" ]; then
  echo "RESIDUAL TELEMETRY REFERENCES:"
  echo "$residual"
  echo "Fix these (usually scripts/gen-skill-docs.ts preamble templates), re-run gen:skill-docs, then re-run this script."
  exit 1
fi
echo "STRIP OK"
