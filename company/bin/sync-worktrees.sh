#!/bin/sh
# Worktree departments (engineering, design, security) cannot write to the main checkout, so
# they keep company/state/<dept>.md and company/reports/<dept>/ in their own worktree.
# This copies ONLY those two paths per department into the main checkout's company/.
# Run by Founder on every report from a worktree department, and at each checkpoint.
set -e
main=$(cd "$(dirname "$0")/../.." && pwd)
notes="/Users/karanmody/Library/Application Support/Claude/side-session-notes/local_83f98f1b-eef6-4e3f-bb91-d0e8725c63c2"
for dept in engineering design security; do
  # preferred route: the shared notes folder (worktree sessions may write there)
  if [ -f "$notes/$dept-state.md" ] && ! cmp -s "$notes/$dept-state.md" "$main/company/state/$dept.md"; then
    cp "$notes/$dept-state.md" "$main/company/state/$dept.md"; echo "$dept: state synced from notes"
  fi
  if [ -d "$notes/$dept-reports" ]; then
    mkdir -p "$main/company/reports/$dept"; rsync -a "$notes/$dept-reports/" "$main/company/reports/$dept/" && echo "$dept: reports synced from notes"
  fi
  # by folder, not `git worktree list` (it can hang on iCloud); newest wins
  wt=$(ls -dt "$main"/.claude/worktrees/co-"$dept"-* 2>/dev/null | head -1)
  [ -z "$wt" ] && { echo "$dept: no worktree"; continue; }
  src="$wt/company/state/$dept.md"
  # fallback route (worktree copy): only if it is newer than main's, never a stale stub
  if [ -f "$src" ] && [ "$src" -nt "$main/company/state/$dept.md" ] && ! grep -q "_Not yet booted._" "$src"; then
    cp "$src" "$main/company/state/$dept.md"; echo "$dept: state synced"
  fi
  if [ -d "$wt/company/reports/$dept" ]; then
    mkdir -p "$main/company/reports/$dept"
    rsync -a "$wt/company/reports/$dept/" "$main/company/reports/$dept/" && echo "$dept: reports synced"
  fi
done
