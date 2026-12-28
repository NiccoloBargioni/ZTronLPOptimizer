#!/bin/zsh
# hold 11 (inside the hold taken at 16:23:17): suites of the simplex target that the filter of the brief leaves out and that solve whole LPs, and
# suites of the facade and of the interior point, on build 5 (the kit as it is). Their red names are held against the whole lists that the session
# made in the proof of item 119 (R/.../rep-lost22/prove/whole-*-names.txt).
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; PKG=$N/lane/pkg; S=$N/rep-claims23; cd $PKG || exit 2
W=/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/run-2026-12-23/rep-lost22/prove
one() {
  { date -u; uptime; swift test --skip-build --filter "$2" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; date -u; uptime } > $S/logs/$1.log
  zsh $N/tools/names.sh $S/logs/$1.log | sort -u > $S/logs/$1-names.txt
  echo "$1: red $(grep -c . $S/logs/$1-names.txt) $(date -u +%H:%M:%S) $(uptime | sed 's/.*averages: //')"; grep -h 'Test run with' $S/logs/$1.log
  echo "not in a whole list: $(comm -13 <(cat $W/whole-*-names.txt | sort -u) $S/logs/$1-names.txt | tr '\n' ' ')"
}
one more-simplex 'ZTronLPSimplexTests\.(Unscaled|SecondRun|ScaledInput|ScalingOptimality|NearMiss|InfeasibleWithAPoint|LeftOut|FalseInfeasibility|InfeasibilityCertificate|MappedCertificate|NoAcceptedPoint|Refinement|CarriedMiss|NetlibSimplex|ReviewDEF01Step|ReviewDEF00|ReviewSPX04|ReviewPRE18|ReviewMPR0|RowSideRounding|KeptAnswer|KeptFactors|SimplexAnswerCheck|SimplexOlder|SimplexViolation|SimplexPlanted|SimplexConstructed|SimplexTermination|SimplexStop|ThinFall|ForcingRowSlack|CheckedDualBound|CrossedBoundsEngine|LargeTermRow|RoundingFloor|PresolveRoundTrip|PresolvePointFinite|DefenseRecord|WarmStart|HotStart|SlackColumns)'
one more-others 'ZTronLP(OptimizerTests|InteriorPointTests|ConditioningTests|IntegrationTests)\..*(Automatic|Portfolio|Conditioned|Facade|Crossover|Postsolve|Certified|Netlib|Integration|Conditioning|EndToEnd|Finding)'
echo DONE
