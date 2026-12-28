#!/bin/zsh
# hold 9 (inside the hold taken at 16:23:17): the two filters of the pass rep-reduce21b, whose kit is part of my base, on build 5 (the kit as it
# is): the searches behind presolve and 26 suites of the search and presolve targets. Their runs of before are that pass's filter-after.log and
# searches-after.log.
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-claims23; cd $PKG || exit 2
one() {
  { date -u; uptime; swift test --skip-build --filter "$2" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/$1.log
  zsh $N/tools/names.sh $S/logs/$1.log | sort -u > $S/logs/$1-names.txt
  echo "$1: red $(grep -c . $S/logs/$1-names.txt) $(date -u +%H:%M:%S)"; grep -h 'Test run with' $S/logs/$1.log
  echo "gone: $(comm -23 <(sort -u $N/rep-reduce21b/logs/$3) $S/logs/$1-names.txt | tr '\n' ' ')"
  echo "new: $(comm -13 <(sort -u $N/rep-reduce21b/logs/$3) $S/logs/$1-names.txt | tr '\n' ' ')"
}
one search-searches 'AdmittedOptimum|CliqueCut|FinalCheckRepairFinding|PresolveGrowthRepairFindingSearch|ReducedRootAskedAgain|ReducedSearch|ReviewCUT23|ReviewDEF00Group|ReviewDEF04Step9|ReviewMPR02|ReviewPRE23|ReviewTRE01|ReviewTRE02|SearchRepair[345]|SideReadingSearch|UnboundedRelaxationTests|WholeRowsRepair|WholeRowsRule|DoubletonRepair|LargeSidesRepair|PresolveActivity|ReviewPRB02|ReviewDEF01Step7|BeyondTheLimit|PlainJudge' searches-names-after.txt
one search-filter 'ReducedEnds|PlainEnds|ReviewMPR03|ReviewMPR04|PresolveMILP|HandedOnEnds|KnownEnds|OpenEnds|ReviewUNB01' filter-names-after.txt
echo DONE
