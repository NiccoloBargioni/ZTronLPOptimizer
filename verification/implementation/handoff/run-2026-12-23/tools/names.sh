#!/bin/zsh
# names.sh <log>: the test names of a swift test log that failed or recorded an issue, one per
# line, sorted. Both kinds of line are read ("failed after" and "recorded an issue"): in a
# long log the "failed after" line of a test can be missing. Known issues are not counted.
# (Recovered on 2026-12-28 from the session's transcript of 2026-12-24.)
sed 's/\x1b\[[0-9;]*m//g' "$1" | grep -E "^✘ Test .* (failed after|recorded an issue)" | grep -v "^✘ Test run with " \
  | sed -E 's/^✘ Test //; s/ (failed after|recorded an issue).*//; s/ with [0-9]+ test cases?$//' | sort -u
