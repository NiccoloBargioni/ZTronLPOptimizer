#!/bin/bash
# make_review.sh <k> [group]: the frozen files and the diff of step CUT-19.<k> for its reviewer
# (with "group": from the start of CUT-19.1 to the end of CUT-19.<k>).
set -euo pipefail
K="$1"; MODE="${2:-step}"
S=/private/tmp/claude-501/s/102467468737/scratchpad; R=/Users/admin/Documents/ZTronLPOptimizer
DONE="refs/steps/CUT-19.$K"
if [ "$MODE" = group ]; then
  D="$S/review/group"; FROM=1
else
  D="$S/review/19.$K"; FROM="$K"
fi
START=$(git -C "$R" for-each-ref --sort=creatordate --format='%(refname)' "refs/steps/CUT-19.$FROM.start-*" | head -1)
rm -rf "$D"; mkdir -p "$D/after" "$D/before"
git -C "$R" diff "$START" "$DONE" -- Sources Tests > "$D/$MODE.diff"
for f in $(git -C "$R" diff --name-only "$START" "$DONE" -- Sources Tests); do
  mkdir -p "$D/after/$(dirname "$f")" "$D/before/$(dirname "$f")"
  git -C "$R" show "$DONE:$f" > "$D/after/$f"
  git -C "$R" show "$START:$f" > "$D/before/$f" 2>/dev/null || rm -f "$D/before/$f"
done
cp "$R/verification/lean/MIRSubstitution.lean" "$D/"
echo "$START -> $DONE"; wc -l "$D/$MODE.diff"; (cd "$D" && find after before -type f | sort)
