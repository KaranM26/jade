#!/bin/sh
# Jade Co. restore point: tags every local branch and snapshots uncommitted work
# (without touching the working tree). Usage: company/bin/checkpoint.sh [label]
set -e
cd "$(git rev-parse --show-toplevel)"
ts=$(date +%Y%m%d-%H%M); label=${1:-cycle}; tag="co/pre-$ts-$label"
git for-each-ref --format='%(refname:short)' refs/heads | while read -r b; do
  git tag -f "$tag/$b" "$b" >/dev/null
done
# Snapshot the working tree, untracked files included (respects .gitignore), via a
# throwaway index so neither the real index nor any file is touched.
idx=$(mktemp); cp "$(git rev-parse --git-path index)" "$idx" 2>/dev/null || true
tree=$(GIT_INDEX_FILE=$idx sh -c 'git add -A >/dev/null 2>&1 && git write-tree'); rm -f "$idx"
if [ "$tree" != "$(git rev-parse 'HEAD^{tree}')" ]; then
  snap=$(echo "jade-co checkpoint $tag" | git commit-tree "$tree" -p HEAD)
  git tag -f "$tag/_uncommitted" "$snap" >/dev/null
fi
echo "$tag" >> company/reports/checkpoints.log
echo "$tag"
