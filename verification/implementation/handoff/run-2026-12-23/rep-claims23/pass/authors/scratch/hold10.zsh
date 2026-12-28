#!/bin/zsh
# hold 10 (inside the hold taken at 16:23:17): the one name of hold 9 that is red and was green before reads a clock (a limit of 20 s for one
# search): asked again alone, with nothing else of mine running
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-claims23; cd $PKG || exit 2
until grep -q DONE $S/logs/hold9.out; do sleep 2; done
{ date -u; uptime; swift test --skip-build --filter 'propagationChangesNoAnswerOnTheReviewsFamily' 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/search-alone.log
grep -h -E 'Test run with|recorded an issue|uptime|load averages' $S/logs/search-alone.log
echo DONE
