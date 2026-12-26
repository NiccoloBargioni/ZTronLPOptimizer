#!/bin/zsh
# put.sh <folder with files/>: copies every file under it into the spx copy and compares.
set -u
FROM="$1"; ROOT=/private/tmp/claude-501/s/225754098142/scratchpad/heu/spx
(cd "$FROM" && find . -type f) | while read f; do cp "$FROM/$f" "$ROOT/$f"; cmp "$FROM/$f" "$ROOT/$f" && echo "put $f"; done
