#!/bin/zsh
# snap.sh <lane> <step-id> <path>...   (paths relative to the lane's package root)
# Saves the named files of the lane's scratch copy as the state of a finished step:
#   <heu>/steps/<step-id>/files/<path>   and   <heu>/steps/<step-id>/sha256
# The session applies a step to the checkout from these files, never from the copy itself.
set -u
HEU=/private/tmp/claude-501/s/225754098142/scratchpad/heu
if [ $# -lt 3 ]; then echo "usage: snap.sh <lane> <step-id> <path>..." >&2; exit 2; fi
LANE="$1"; STEP="$2"; shift 2
ROOT="$HEU/$LANE"
OUT="$HEU/steps/$STEP"
[ -d "$ROOT" ] || { echo "snap: no lane $ROOT" >&2; exit 2; }
rm -rf "$OUT/files"
mkdir -p "$OUT/files"
: > "$OUT/sha256"
for P in "$@"; do
  # A path written with a leading '?' is optional (a findings suite that may not exist yet).
  if [ "${P#\?}" != "$P" ]; then
    P="${P#\?}"
    [ -f "$ROOT/$P" ] || { echo "snap: optional $P not there, skipped"; continue; }
  fi
  [ -f "$ROOT/$P" ] || { echo "snap: missing $ROOT/$P" >&2; exit 1; }
  mkdir -p "$OUT/files/$(dirname "$P")"
  cp "$ROOT/$P" "$OUT/files/$P"
  (cd "$OUT/files" && shasum -a 256 "$P") >> "$OUT/sha256"
done
date -u +"%Y-%m-%dT%H:%M:%SZ" > "$OUT/time"
echo "snap: $STEP saved ($# files) in $OUT"
