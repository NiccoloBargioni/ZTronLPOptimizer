#!/bin/zsh
# build 4: the mutants behind NODEBOUND_MUTANT, the new tests without and with each
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-nodebound; PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
L=/private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh
until zsh $L take search4; do [ $? = 3 ] || exit 1; done
cd $PKG
date -u; swift build --build-tests > $S/logs/build4-mutants.log 2>&1; r=$?; echo "build 4 exit $r"; grep -E "error:" $S/logs/build4-mutants.log | cut -c1-300 | sort -u | head; tail -1 $S/logs/build4-mutants.log | cut -c1-200
if [ $r = 0 ]; then
  F='NodeBoundExactTests/(theSum|theJudge|noPointOf|aPointBelow|aNodeEngine|aNodeThatIsStopped|noBoundOfAnOptimal)'
  date -u; swift test --skip-build --filter "$F" > $S/logs/mutant-none.log 2>&1; echo "none: exit $?"
  for m in early objective tolerance dropped; do NODEBOUND_MUTANT=$m swift test --skip-build --filter "$F" > $S/logs/mutant-$m.log 2>&1; echo "$m: exit $?"; done
  date -u; NODEBOUND_MUTANT=objective swift test --skip-build --filter 'NodeBoundExactTests/noBoundOfTheReviewsSearches' > $S/logs/mutant-objective-family.log 2>&1; echo "objective, family: exit $?"
fi
date -u; zsh $L release search4; echo DONE4
