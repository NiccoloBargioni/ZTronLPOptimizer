# Brief: two wrong answers of the reducing presolve (found while item 76 was repaired)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the lane copy in which
§13.17 items 76 (a), (b), (c) and 78 (b) were repaired today (the doubleton equations of
the MILP presolve: growth of an error along a chain, ends judged by the removed column's
miss, the order of two continuous columns), with that repair's tests in it.

- PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg`,
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre2` (`S/base` = PKG now).
  The two finding tests are ALREADY in PKG:
  `Tests/ZTronLPCoreTests/DoubletonRepairFindingTests.swift` (step (1) of the rules is
  then: build, run the filter `DoubletonRepairFinding`, keep the red names: both red).
- Read: the report of the repair before you,
  `/private/tmp/claude-501/s/149215044765/scratchpad/rep-mpr/authors/report.md` (its
  sections "New findings", "The growth limit", "What HiGHS 1.16.1 does"; its probes in
  `…/rep-mpr/authors/scratch/` (`ChainRulesProbeTests.swift`, `P6ProbeTests.swift`,
  `LimitProbeTests.swift`) and logs in `…/rep-mpr/logs/` (`chainrules-judged.txt`,
  `chain-rules.jsonl`, `limit1.log`, `seeds.log`): the 200 wild chains and the 1,600
  planted models are there, reuse them, do not rebuild them);
  `R/verification/lean/DoubletonErrors.lean` (27 theorems: `E2_step`, `E3_product`,
  `E3_no_growth`, `E3_each_ratio_refuted`, `E4_iff`, `E6_row`, `E6_end`, `E6_crossing`:
  cite by these names where they carry your repair; a new claim gets its own file);
  `R/SPECIFICATION-v0.2.md` §7.2 (rules P2, P4, P6), §7.3 (M1), §7.7, §7.8, and §13.17
  items 59 and 76 (grep `^59\. `, `^76\. `).
- HiGHS 1.16.1 is on this machine with its source (the report before you names the
  file and lines it read): **the owner's standing word is that HiGHS is the reference for
  a pick in this domain**: say what HiGHS does at each of your choices, from its source
  and from a run on the finding's model.
- Whole targets for "what must not move": `ZTronLPCoreTests`, `ZTronLPSimplexTests`, and
  of `ZTronLPBranchAndBoundTests` the suites that use `presolve: .reduce` (names before in
  `…/rep-mpr/logs/{ZTronLPCoreTests,ZTronLPSimplexTests,BranchAndBoundReduce}-names-after.txt`).
  Finding file for what you meet: `Tests/ZTronLPCoreTests/PresolveGrowthRepairFindingTests.swift`.
- **Other agents change `Presolve.swift` and `PresolveWorkspace.swift` (snapshots of
  group DEF-01, the audit of group DEF-05) in other copies; your work is merged with
  theirs line by line afterwards.** Small contiguous hunks in the shared files, new code in
  the rules' own files; list the line ranges of every hunk per shared file in the report.

**The owner's two rules decide the direction.** (1) A wrong answer must not leave as
right. (2) A safety fix must not refuse a healthy case: it is weakened by the measured
error instead; where a reduction has to be refused, show how many healthy reductions are
lost on the corpora, and choose the repair that loses fewest.

## Finding 1 (high; mode `.reduceMILP`, that is `BranchAndBound(presolve: .reduce)`, WITHOUT the doubleton rule)

`aChainOfFreeColumnSingletonsKeepsTheOptimum`: the chain `x_i − 10·x_{i+1} = d_i` of
twenty-one rows; the reduced problem answers 175.06 where the optimum is −2.4714 (HiGHS
agrees with −2.4714). What happens, by the report before you: bound tightening (M1)
carries x_0's box down the chain until the last boxes are 1e-9 wide and less; the rows
between them are then redundant to the tolerance (P2) and leave; the columns go to an end
of their boxes (P4); the free column singletons (P6) climb the chain from there, and x_0
is 10^15 times what x_15 is off by. On 13 of the reviewer's 200 wild chains these four
rules lose the exact optimum in the reduced problem, on 2 more in the postsolve.

It is the growth of item 76 (a) through two older rules: P2 judges a row by the
feasibility tolerance whatever stands behind its columns, and P6 has no memory of what
its columns stand for. The repair of 76 (a) gave every column the product of the ratios
behind it; the same measure is the natural one here (a row is redundant "to the
tolerance" only where the tolerance, multiplied by what the row's columns stand for,
is still one; or P6 does not climb where the product passes a limit), but **first find
out which rule is the one that is wrong**: run the finding's model with each of the four
rules off in turn, and with the tolerances of P2 at 0, and say which removal is the first
after which the reduced problem has lost the optimum (the escape check of
`R/verification/lean/PresolveAudit.lean` is that question in exact terms: a firing keeps
the points when every feasible point passes the check after it). Repair that rule.
State the claim your repair rests on in exact arithmetic, look for it in
`DoubletonErrors.lean` and `PresolveAudit.lean`, and prove what is new before the code.

What must hold after it: the finding green; the 200 chains: no optimum lost (state the
count before and after, and how many reductions the repair gives up on them); no
reduction lost on the 188 MIPLIB instances and netlib the report before you measured
(its counts: 4,129 substitutions as MILPs, 3,973 as LPs, 106 on netlib; give yours for
the rules you touch: rows removed by P2, columns by P4 and P6, before and after); mode
`.full` (the default LP presolve, where M1 does not run): bit for bit as before on the
201 corpus problems and 4,000 planted models of the report before you, or every
difference explained. **If the default LP presolve can lose an optimum the same way
(P2, P4, P6 without M1), say so first in the report, with the model.**

## Finding 2 (high by the letter; the doubleton rule only, which is in no default)

`aBoundHandedOnBehindASmallRatioDoesNotMakeAModelInfeasible`: a bound handed to the
kept column behind a small |q| is 1/|q| times as strict (4.6e-13 for x2 becomes 1.9e-5
for x0); then a singleton row says x0 ≤ 6669.384783 and the two ends are judged by the
1e-7 of x0: "infeasible", for a model with a point within 1e-14 in every row and bound
(the default rules and HiGHS answer 6643.6357690508). 6 of 1,600 planted models; none of
the six has an exact point; HiGHS with presolve calls 3 of the 6 infeasible too.

`E6_end` and `E6_crossing` are the claims: an end taken from a bound known to ±E is
known to ±E/|a_k|, and a crossing within that is no crossing. The end the rule hands on
must carry what it is known to (the allowance of the bound it came from, over |q|), and
every place that calls two ends crossed must read it: find all of them (the singleton
rows' rule, the bound check at the end of a pass, M1, the integer rounding), not only
the one of this model. Where the allowance cannot be carried, the end is not handed on
and the row stays (count how many substitutions that costs).

What must hold after it: the finding green in both its halves (it also runs the default
rules: they must not say infeasible either, as today); of the 1,600 planted models none
with a point within 1e-9 is called infeasible, and every model that is infeasible by
more than the tolerances is still called so (a test by name for each direction); the
tests of items 76 (b) and (c) stay green.

## Kits

`REP-chain` (finding 1), `REP-ends` (finding 2), then `REP-final` holding both. After
`REP-final`: the whole targets above against before; item 76 (e)'s rerun (800 small
mixed models, `.reduce` against `.boundsOnly` and enumeration: 0 differ today).
