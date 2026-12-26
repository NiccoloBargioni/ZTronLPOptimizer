#!/bin/zsh
# mkreview.sh <lane> <name> <rows-pattern> <step-id-of-the-state> [<before-dir>]
# Makes the review copy  <heu>/rev-<name>  (the lane as it stands now, without its build) and the
# review folder  <heu>/review/<name>  with after/ (the files of the snapshot), before/ (the
# same paths from <before-dir>, when given and present there), step.diff and rows.md.
set -eu
HEU=/private/tmp/claude-501/s/225754098142/scratchpad/heu
REPO=/Users/admin/Documents/ZTronLPOptimizer
LANE="$1"; NAME="$2"; ROWS="$3"; STEP="$4"; BEFORE="${5:-}"
COPY="$HEU/rev-$NAME"; R="$HEU/review/$NAME"
[ -e "$COPY" ] && { echo "mkreview: $COPY exists" >&2; exit 1; }
mkdir -p "$COPY/.build" "$R/before" "$R/after"
cd "$HEU/$LANE"
cp -Rc Sources Tests Package.swift Package.resolved Scripts SPECIFICATION-v0.2.md "$COPY/"
cp -Rc .build/checkouts .build/repositories .build/workspace-state.json "$COPY/.build/"
ln -s "$REPO/.corpora" "$COPY/.corpora"
cp -R "$HEU/steps/$STEP/files/." "$R/after/"
for f in $(cd "$R/after" && find . -type f | sed 's|^\./||'); do
  cmp -s "$R/after/$f" "$COPY/$f" || { echo "mkreview: the lane's $f is not the snapshot's" >&2; exit 1; }
  if [ -n "$BEFORE" ] && [ -f "$BEFORE/$f" ]; then mkdir -p "$R/before/$(dirname $f)"; cp "$BEFORE/$f" "$R/before/$f"; fi
done
(cd "$R" && diff -ruN before after > step.diff || true)
grep "$ROWS" "$COPY/SPECIFICATION-v0.2.md" > "$R/rows.md" || true
echo "mkreview: $COPY and $R ready; diff $(wc -l < "$R/step.diff") lines; rows $(wc -l < "$R/rows.md")"
