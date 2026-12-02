#!/bin/bash
# Checks that every token one eng skill writes and another parses still
# appears in each skill on both sides. A pruned skill that drops one breaks
# a handoff silently, so this runs before every sync commit.
# Usage: check-contracts.sh [skills dir]   (default ~/.claude/skills)

DIR="${1:-$HOME/.claude/skills}"
FAIL=0

check() {
  local token="$1"; shift
  for skill in "$@"; do
    if ! grep -qF -- "$token" "$DIR/$skill/SKILL.md" 2>/dev/null; then
      echo "MISSING: '$token' in $skill"
      FAIL=1
    fi
  done
}

# spec file contract: eng-spec writes it, eng-build and eng-check read it
check 'specced'                 eng-spec eng-build
check 'building'                eng-spec eng-build
check 'parked'                  eng-spec eng-build
check 'replaced_by:'            eng-spec eng-build
check 'depends_on:'             eng-spec eng-build
check '## Stress-test verdict'  eng-spec eng-build
check '**ready to build**'      eng-spec eng-build
check 'Build-time items:'       eng-spec eng-build
check '#### Slice N:'           eng-spec eng-build eng-check
check '### Assumptions'         eng-spec eng-build
check '### Deviations'          eng-spec eng-build eng-check
check '## Current state'        eng-spec eng-build
check '### Design source'       eng-spec eng-build
check '### Outcome'             eng-spec eng-check

check '### Performance architecture' eng-spec eng-check
check '## Out of scope'         eng-build eng-check

# per-project facts: eng-init writes the Agent workflow block, the others read it
check 'PR review bot'           eng-init
check 'Safety-critical'         eng-init
check 'Actively running systems' eng-init

# review contract: eng-check writes it, eng-build and /loop read it
check 'STATUS: ship'            eng-check
check 'fix-then-ship'           eng-check
check 'STATUS: waiting'         eng-check
check 'eng-check: <verdict> @'  eng-build eng-check
check 'match-head-commit'       eng-check

# compound drafts: eng-check writes, eng-build promotes, eng-init's hook nags
check 'docs/solutions/.drafts'  eng-build eng-check eng-init
check 'pr:'                     eng-check eng-init

[ "$FAIL" = 0 ] && echo "contracts ok"
exit $FAIL
