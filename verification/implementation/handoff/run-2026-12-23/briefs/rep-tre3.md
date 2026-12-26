# Brief: the repair pass of group TRE-03 (cutoff rows from the duals of a node), after its five step reviews

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the tree in which
group TRE-03 was built and reviewed (the repository of 2026-12-23 morning with TRE-01,
TRE-02 and the six kits of TRE-03 on it, not yet in the repository).

- PKG = `/private/tmp/claude-501/s/149215044765/scratchpad/lanes/t2/pkg` (built, debug;
  its sources equal the group's kit 6; the five reviewers' test files are ALREADY in
  `Tests/ZTronLPBranchAndBoundTests/ReviewTRE03Step{1..5}Tests.swift`, so step (1) of the
  rules is: build, run them, keep the red names: 24 are expected, 6, 3, 4, 5, 6 per
  step). S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre3` (`S/base` = PKG
  now).
- Read: the author's report,
  `R/verification/implementation/handoff/run-2026-12-23/tre03/AUTHOR-REPORT.md` (the
  twelve open choices by number); the five reviews,
  `/private/tmp/claude-501/s/149215044765/scratchpad/tre03/review/step{1..5}/report.md`;
  `R/verification/lean/DualProofs.lean` and `DualBound.lean` (headers and the theorems
  the code cites: `R6_weak_duality`, `R8_any_subset`); `R/SPECIFICATION-v0.2.md` §8.9 and
  the rows TRE-03.1 to TRE-03.6 (grep `TRE-03\.`), §13.17 item 79 (grep `^79\. `).
- **Every `swift` command goes through the build lock** (the owner wants fewer builds at
  once): `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take tre3`
  before it (it waits up to 9 minutes and prints `WAIT` while another holds it: call it
  again; Bash timeout 600000), `… release tre3` right after; one build and its runs per
  hold, at most 20 minutes; think and write code without it. Other repair passes share
  it, so plan each build and do not rebuild for small things. Lean and Python need no
  lock. No HiGHS run from outside your scratch folder.
- Whole targets for "what must not move": in `ZTronLPBranchAndBoundTests` the filter
  `TRE03|DualProof|CutoffProof|ReviewTRE02|ReviewTRE01Step|NodePropagationTests|SearchRepair`
  before and after (names that differ, each explained), and the group's own
  fingerprint/"off changes nothing by one bit" tests. The whole target is too long today.
- **Two other passes change `TreeSearch.swift` and `SearchTree.swift` in other copies
  (the search's third repair, already large); your work is merged with theirs line by
  line.** Small contiguous hunks; list the line ranges of every hunk per file in the
  report. Do not reformat, do not move code.

The option (`dualProofs`) is off by default, and no review found a wrong row, a wrong
bound or a lost answer. What is repaired here is the option doing far less than §8.9
says, and sentences that are false.

## A (high; steps 1 and 3 found it twice): healthy cutoff rows are lost to rounding

Tests, red, in PKG: `aRowThatProvesItsNodeIsNotLostToRoundingOnAColumnWithoutABound`
(step 1: 448 of 741 healthy rows refused, 39 of 100 models left with none),
`theRowOfANodeIsKeptWhereABasicColumnHasNoUpperBound`,
`searchesKeepTheRowsOfModelsWithColumnsWithoutABound` (step 3: 233 of 295, 79 %), and
the medium ones of the same cause: `aRowIsNotRefusedForTheSpanOfARoundingError` (a
bounded column of cost 1e6, refused in `cleaned`),
`theAllowanceOfUnboundedBasicColumnsLeavesAHealthyRowItsStrength` (step 1's M1: the
allowance of 4.4e-12·1e6 per unit takes 1.78 off a ρ of 1000).

The cause as both reviews measured it: a basic column's d_j = c_j − (Aᵀy)_j is 0 only up
to the rounding of y (about −1e-17, at most 3.0e-16 of the row's largest coefficient);
on a side where the column has no bound the term has no least value, `cleaned` returns
`nil` (`guard bound.isFinite`), and in step 3 the first kept test (`excludes` on the raw
row) is −∞ for the same term.

**The owner's rule decides the direction: a defense must not refuse a healthy case; it
is weakened by the measured error, not by a flat allowance, and a wrong row must not
leave as right.** The order of the repair, each part with its count on the reviewers'
two measurements (448 of 741; 233 of 295):

1. **A bound the model implies** where the column's own is missing: clean at
   `lp.impliedColumnBounds` (step 1 measured: 294 of the 448 rescued, and those still
   close their node). Sound as it stands: say which bounds those are (root or node) and
   that a row cleaned at them is valid wherever the pool reads it (a cutoff row cleaned
   at a NODE's bounds is valid only in that subtree: the reviewers' mutant "cleaning at
   the tree's global bounds" tells the two apart; keep what the group does).
2. **A bound the cutoff itself implies**, for what is left (step 1's idea under M1): the
   row is only ever used against points worth at most the cutoff U. State exactly, in
   Lean BEFORE the code (rule 6; new file `S/lean/CutoffRowRounding.lean`, compiled with
   the 4.36.0 binary as the rules say), which bound on x_j follows for such points, under
   which signs (where every c_k·x_k is bounded below on the bounds, c_j·x_j ≤ U − c0 −
   Σ_{k≠j} min c_k x_k), and that a row whose dropped term is paid for at that bound holds
   at every point worth at most U. A column of cost 0 gets nothing from this; say how
   many of the remaining rows it rescues.
3. **Only for what is still left**: the group's existing device for a column that
   cancels (`dualProofCancelledReach`, 1e6: drop the term, charge |d_j|·reach to
   `allowance`; the row is then promised for values up to the reach only), applied to a
   d_j that is within the measured rounding of its own terms (say the measure: |d_j|
   against u·(|c_j| + Σ|a_ij·y_i|) and the factor), never to a d_j that is larger. This
   one is NOT sound beyond the reach, so: its doc says so in one sentence at the constant
   and at `fromCutoff`; a test shows a term above the rounding measure is still refused;
   a test shows by how much a point with the column at 1e9 can be wrongly cut (the
   number, against the checker's 1e-6 relative objective tolerance); and it goes into
   your report under "choices for the owner" with the counts of rows that needed it. If
   parts 1 and 2 leave fewer than 2 % of the healthy rows refused, do NOT build part 3:
   leave those refused and say so.
4. M1's allowance: with part 2's bound in place of 1e6 where it exists, show the test's
   ρ = 1000 keeps its strength (the node 0.1 % above its cutoff closes).

For the session only, not to be cited as fact: my recollection of HiGHS's
`computeDualProof` is that it skips a coefficient of at most `small_matrix_value` (1e-9)
outright and gives up on a continuous column without the needed global bound. If a HiGHS
source tree is on this machine (do not download one), say what it does at this place in
one sentence; if not, say "not checked".

## B (medium, step 5): node ids are not a clock for the pool's ageing

Tests, red: `aRowOfUseAtTheNodeBeforeStaysInThePool`,
`aRowFoundAtAnEarlyIdIsReadByTheNextNode`, `aRowIdleForSixHundredNodesHasLeft`,
`inASearchNoRowLeavesWithinFiveHundredNodesOfItsUse` (12 of 369 rows left within 161
nodes of a use), `theDeterminismTestOfTheStepReachesAnAgeing`,
`aMarkOfANodeThatIsOutWaitsLikeItsRows`. The row's clause "an active row stays" is not
met in a search. Repair as the reviewer names it: uses are recorded and rows aged by the
tree's count of nodes handed out (`age(now: handedOut)` alone is not enough: it was
tried as a mutant; the marks must be in the same clock). TRE-02.4's eviction of a full
pool by the smallest `lastActive` has the same clock: repair it the same way if it is one
hunk, else a bare failing test. Determinism must hold: the three-runs-to-the-bit
confirmations of step 5 stay green, and a longer model joins the row's determinism test.

## C (medium, step 2): `InteriorPoint` does not hand out what its node engine has

Test, red: `interiorPointReportsTheDualsItsNodeEngineHas`. One forwarding method each for
the duals and the ray (§13.17 item 79 (c) names the ray's gap; its test from TRE-02's
review, if in PKG, goes green too: name it).

## D (false sentences; each has its red test: make the sentence true, do not touch the test)

`theCommentOfThePassDoesNotSayThatEveryPooledRowHoldsAtEveryFeasiblePoint`,
`theCommentsOfAClosedNodeNameBothCutoffs`, `theCommentsOfTheHandOverNameTheObjectiveStep`
(step 4); `thePairIsInTheUnitsOfTheProblemHandedOver` (step 2);
`theShareOfALongObjectivePassesTwoRoundoffsWhereTheCommentSays`,
`whatActivitySaysOfARowIsTrueOfACutoffRow` (step 1's M4, M5); and
`BranchAndBound.swift` line 101, which still says of `dualProofs` "No code stands behind
this flag yet" (no test: write one first).

## E (tests that hold too little: a twin beside each, the old test unedited)

`theStepsTestTellsTheRootsPairFromTheNodes` (a margin of 1e-9),
`theSearchesOfTheStepAssertThatACutoffRowClosedANode`, step 1's L1 (two parts of the code
held by none of the step's tests; the reviewer's confirmations hold them now: say so).

## Left open, as they are (red tests stay; one line each in the report)

Step 1's M2 and M3 (a long objective; a column that cancels with values above 1e6: the
session keeps them medium, they are the reach of part A.3 and go to the owner with it);
step 3's low (`aRowThatIsAddedClosesItsOwnNodeWhenItIsRead`: say in the comment what
happens, if that turns it green, else leave it); `aSearchAtAWideGapEndsWithAProof`
(older code of the search, another pass).

## Kits and the report

Kits `REP-rounding` (A), `REP-clock` (B), `REP-small` (C, D, E), `REP-final4` (everything;
the one the session applies). `S/authors/report.md` in the form of the rules; the final
message at most 60 lines: per part what was red and is green, the counts of A by part
(1, 2, 3), what is left refused and why, choices for the owner, the Lean file's theorem
names with one line each, what was not checked.
