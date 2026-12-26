#!/bin/zsh
# names.sh LOG: failing test names of a Swift Testing log, one per line, sorted.
grep -E "^✘ Test .* failed after" "$1" | grep -v "^✘ Test run with" | sed -E 's/^✘ Test "?//; s/"? (with [0-9]+ test cases? )?failed after.*$//' | sort -u
