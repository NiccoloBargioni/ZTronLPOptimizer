#!/bin/zsh
# more suites that go through the search's root, the facade and the interior point's certified solves (a filter by suite, beyond the brief's)
A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch; T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; L=/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/logs; P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
out=$(zsh $T/build_lock.sh take thin); echo "$out"; [[ "$out" == *"LOCK taken"* ]] || exit 3
{
  cd $P; date -u; uptime
  zsh $A/run18.sh > $A/run18.out 2>&1 & o=$!
  swift test --skip-build --filter 'ZTronLPBranchAndBoundTests\.(AcceptedBound|AdmittedOptimum|BeyondTheCheck|BranchAndBound|CheckedNodeBound|ClosedAtTheCutoff|DefenseRecord|Determinis|EvaluatorSeam|EventOrder|FinalCheck|HandedOnEnds|IncumbentRule|LPIterationCount|LargeSides|NodeBound|OptimalAnswer|PointReading|PlungingFinding|ReviewDEF|ReviewTRE|ReviewUNB|RootEnds|RootPoint|RootStop|RoundedLPPoint|RuleReading|SearchEnds|SearchExhausted|SideReading|SimplexOlder|StillCalled|Unresolved)|ZTronLPOptimizerTests\.(Automatic|BeyondTheCheck|Bound|CrossedBounds|InfeasibleModel|LargeInteger|LargeMagnitude|OneModel|Portfolio|Readme|Review|Unbounded|ViolationRecord|WorkedExample)|ZTronLPInteriorPointTests\.(Unbounded|CrossoverUnbounded|PresolveRayCheck|CertifiedPostsolve|WithinTheCheck|CarriedMiss|InteriorPointPresolve|GivenUpSlack)' > $L/wide-final.log 2>&1
  echo "wide exit $?"; zsh $T/names.sh $L/wide-final.log > $L/wide-final-names.txt; date -u; uptime
  wait $o; date -u; uptime
} always { zsh $T/build_lock.sh release thin }
