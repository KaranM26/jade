#!/bin/sh
# Worktree departments (engineering, design, security) cannot write to the main checkout, so
# they keep company/state/<dept>.md and company/reports/<dept>/ in their own worktree.
# This copies ONLY those two paths per department into the main checkout's company/.
# Run by Founder on every report from a worktree department, and at each checkpoint.
set -e
main=$(cd "$(dirname "$0")/../.." && pwd)
notes="$HOME/Library/Application Support/Claude/side-session-notes/local_e68f9558-7a29-419d-8091-95f439675e61"
for dept in engineering design security; do
  # preferred route: the shared notes folder (worktree sessions may write there)
  if [ -f "$notes/$dept-state.md" ] && ! cmp -s "$notes/$dept-state.md" "$main/company/state/$dept.md"; then
    cp "$notes/$dept-state.md" "$main/company/state/$dept.md"; echo "$dept: state synced from notes"
  fi
  if [ -d "$notes/$dept-reports" ]; then
    mkdir -p "$main/company/reports/$dept"; rsync -a --exclude build/ --exclude render/ --exclude .build/ --exclude .b/ --exclude DerivedData/ "$notes/$dept-reports/" "$main/company/reports/$dept/" && echo "$dept: reports synced from notes"
  fi
  # by BRANCH (claude/co-<dept>-*), not folder name: folder names can be crossed (seen 2026-12-20)
  wt=$(git -C "$main" worktree list --porcelain | awk -v d="refs/heads/claude/co-$dept-" '/^worktree /{w=substr($0,10)} /^branch /{if (index($2,d)==1) print w}' | tail -1)
  [ -z "$wt" ] && { echo "$dept: no worktree"; continue; }
  src="$wt/company/state/$dept.md"
  # fallback route (worktree copy): only if it is newer than main's, never a stale stub
  if [ -f "$src" ] && [ "$src" -nt "$main/company/state/$dept.md" ] && ! grep -q "_Not yet booted._" "$src"; then
    cp "$src" "$main/company/state/$dept.md"; echo "$dept: state synced"
  fi
  if [ -d "$wt/company/reports/$dept" ]; then
    mkdir -p "$main/company/reports/$dept"
    rsync -a --exclude build/ --exclude render/ --exclude .build/ --exclude .b/ --exclude DerivedData/ "$wt/company/reports/$dept/" "$main/company/reports/$dept/" && echo "$dept: reports synced"
  fi
done
# no home paths in the repo: scrub whatever was just copied (text files only)
grep -rlI "$HOME" "$main/company/reports" "$main/company/state" "$main/company/research" 2>/dev/null | while IFS= read -r f; do
  H="$HOME" perl -pi -e 's/\Q$ENV{H}\E/~/g' "$f"
done
