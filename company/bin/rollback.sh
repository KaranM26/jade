#!/bin/sh
# Restore branches to a checkpoint made by checkpoint.sh. Dry run unless --apply.
# Usage: company/bin/rollback.sh co/pre-YYYYMMDD-HHMM-label [--apply]
set -e
cd "$(git rev-parse --show-toplevel)"
tag=$1; [ -z "$tag" ] && { tail -5 company/reports/checkpoints.log; exit 1; }
git tag -l "$tag/*" | while read -r t; do
  b=${t#$tag/}
  [ "$b" = "_uncommitted" ] && { echo "uncommitted snapshot: git checkout $t -- <path>   (or: git diff HEAD $t --stat)"; continue; }
  now=$(git rev-parse "refs/heads/$b" 2>/dev/null || echo none); was=$(git rev-parse "$t^{commit}")
  [ "$now" = "$was" ] && continue
  echo "$b: $now -> $was"
  if [ "$2" = "--apply" ]; then
    git branch -f "$b" "$t^{commit}" 2>/dev/null || echo "  skipped: $b is checked out in a worktree (there: git reset --hard $t)"
  fi
done
[ "$2" = "--apply" ] || echo "(dry run; add --apply)"
