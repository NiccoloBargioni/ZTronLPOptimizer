# Group PRE-14, steps 1 to 5: duplicate rows, merge and postsolve (rule P7 of specification v0.2 §7.2)

The owner's word (2026-12-13): "PRE-14". You are the author the rows name for steps
PRE-14.1 to PRE-14.5 (Fable 5.2 at xhigh effort). Each of your steps is reviewed on its
own afterwards by another agent; step 6 (the rule joins the default rules) is **not**
yours now and comes after those reviews. Group PRE-13 built the detection
(`duplicateRowPairs()` in `PresolveRules+DuplicateRows.swift`); you build what removes
the second row of a pair and what brings it back.

**The rule stays off by default.** `Presolve.Options.Rules.duplicateRows` exists already
(bit 10) and is not in `.all`: leave `.all` as it is. Every test of yours asks for the
rule by name (`rules:` with `.duplicateRows`). The default presolve must behave exactly as
before: the pinned tests and every other suite print what they printed.

## Where you work

Only in `/private/tmp/claude-501/s/917492272677/scratchpad/pre14`.

- `pkg/` is a full copy of the package at the checkout's state of now, with a build
  folder. Never write into `/Users/admin/Documents/ZTronLPOptimizer`. No network, no
  downloads, no sub-agents, no git command that changes anything.
- `brief/spec.md`: rule P7 as it now stands (read "When a pair is merged, and when it is
  infeasible" twice), §13.17 items 31 to 33, the six rows of the group as amended.
- `brief/notes.md`: the notes of earlier groups. Read all of "`PresolveWorkspace`",
  "Planted rows" (the paragraph "Duplicates"), "Redundant rows" (how a row is removed and
  comes back), "the list every later rule keeps" (items 1, 5 and 6 are yours to meet: a
  row bound written by any other arithmetic adds its rounding to
  `rlRounding`/`ruRounding`; every row that returns brings exactly one basic column; a new
  step case goes into every exhaustive switch over `Step`), and the three sections on the
  detection.
- `brief/exact-merge.py`, `brief/exact-merge.out.txt`: the exact arithmetic run before
  this build. `brief/DuplicateRowsMerge.lean`, `brief/lean-report.md`: the statements
  proved over the rationals (compiled clean by the session).
- `brief/measure-before.log`: the measurement on the 600 planted duplicates
  (`Tests/ZTronLPCoreTests/PRE14MeasureTests.swift` in `pkg`: do not edit it).
- Sources you change: `pkg/Sources/ZTronLPCore/Model/PresolveRules+DuplicateRows.swift`
  (the merge: new functions below the detection, the file's header extended),
  `pkg/Sources/ZTronLPCore/Model/Presolve.swift` (the step case, the postsolve, the
  switches, the call in `runPasses`), `pkg/Sources/ZTronLPCore/Model/PresolveWorkspace.swift`
  for the one helper that is owed there (the row ends and their rounding records are
  `private(set)`, and the workspace has `substitute(row:coefficient:value:)` and
  `relax(row:side:)` but nothing that tightens a row end: add a small function beside
  `relax` that writes a tighter end and adds a given amount to that end's rounding
  record), `pkg/Sources/ZTronLPCore/Constants.swift` for named constants. Tests: `pkg/Tests/ZTronLPCoreTests/PresolveTests.swift`, at the end of the
  suite, one `// MARK: - PRE-14.<n>:` section per step.

## The steps (the rows as amended are in `brief/spec.md`; this is what is settled beyond them)

**PRE-14.1 — the intersection.** A function on the workspace that, for a pair
`(kept i, removed k, ratio λ)`, returns the merged ends of row i, for each end whether row
k supplied it, and the gap by which the ends cross (0 when they do not). It changes
nothing.
- `rl`, `ru` are read as stored (already shifted by the removed columns). Row k's ends in
  row i's units are `rl_k/λ` and `ru_k/λ`, swapped for λ < 0, the plain double quotient;
  an infinite end stays infinite with the right sign.
- A tie keeps the kept row's end (the flag says "kept").
- Test `theMergedRangeIsTheIntersection`: λ = 2; λ = −1; a pair where each row supplies
  one end; two equalities whose ends differ by the rounding of the quotient (find such a
  pair in doubles and assert in the test that the ends do differ).

**PRE-14.2 — the reduction.** `duplicateRows()` (or the name the file's style asks for),
called from `runPasses` behind `rules.contains(.duplicateRows)`, mode `.full` only (in
`.boundsOnly` it does nothing: item 7 of the list). For every pair of
`duplicateRowPairs()`, in the order returned:
1. *The merge test.* For every entry j of the common pattern: `r_j = fl(λ·a_ij − a_kj)`
   by a fused product (`addingProduct`). The pair is merged when **every**
   `|r_j| ≤ 4·2⁻⁵³·|a_kj|` (a rounded multiple), **or** when
   `E = Σ_j |r_j|·max(|xl_j|, |xu_j|) ≤ removalTolerance(row: k)`, where a term with
   `r_j == 0` counts 0 whatever the bound (never form `0·∞`). Any other pair is left:
   both rows stay, nothing is recorded. A row with an entry below 2⁻⁹⁶⁹ in magnitude is
   left (below it the fused product could underflow). Stored zeros and inactive columns
   are no entries, as in the detection.
2. *The verdict.* When the ends cross by a gap g > 0: with E finite and
   `g > (the row's verdict tolerance) + E/|λ|` the presolve is `.infeasible` (the reason
   names both rows); with g beyond the tolerance and E not finite the pair is left alone,
   neither merged nor infeasible; with g inside, the removed row's end is moved onto the
   kept row's end (an equality at the kept row's end) and the pair is merged. The verdict
   tolerance is the wide one the notes name for verdicts
   (`rowMagnitudeTolerance(row:)`, of the kept row); say in the report if you find that
   another of the workspace's tolerances is the right one, and why.
3. *The merge.* Row i gets the merged ends (any end written is the removed row's
   quotient: its rounding, the removed row's own rounding record divided by |λ|, and
   whatever a crossing end was moved by go into row i's `rlRounding`/`ruRounding`); row k
   is removed the way a redundant row is (counts of its columns, its activity not read
   again); the step
   `.duplicateRow(kept:removed:ratio:lowerFromRemoved:upperFromRemoved:)` is recorded
   through `record(_:rule:boundsTightened:)` with the rule bit `.duplicateRows`;
   `changed = true`.
- A pair whose kept row was itself changed by an earlier merge of this call is still
  merged (that is step 5); a pair whose kept or removed row is no longer active is skipped.
- Tests: `duplicateRowsWithDisjointRangesAreInfeasible` (an exact pair);
  `plantedDuplicateRowsAreMerged`: on the 100 planted instances
  (`duplicateInstance(seed)`, explicit `rules`), every planted duplicate is gone from the
  reduced problem and the count is asserted (600; with a row that an earlier rule of the
  same run removed first counted and printed, not judged);
  `aNearMultipleIsMergedOnlyInsideItsBox` (the rows `x1 + x2 ≤ 2000` and
  `x1 + (1 + 9e-11)·x2 ≤ 2000`: left alone on [0, 2000]², merged on [0, 1000]²);
  `aNearMultipleWithAGapIsNotCalledInfeasible` (a near pair whose gap is beyond τ and
  inside τ + E/|λ| is left alone; the same gap on an exact pair is infeasible).

**PRE-14.3 — the dual postsolve.** In `expandDual`: with y the merged row's dual, the
active end is the lower one for y > 0 and the upper one for y < 0 (the suite's sign
convention: check it against an existing rule's test). If that end came from row k:
`y_k = y/λ`, `y_i = 0`; otherwise `y_i = y`, `y_k = 0`. The same rule serves a dual ray
(`objective: false`).
- Test `theDualGoesToTheRowThatSuppliedTheBound`: a hand-built pair for each case, λ < 0
  among them, with the reduced problem's optimal dual worked out in the comment as the
  suite does; on the 100 planted instances the expanded duals are feasible and
  complementary (the planted duplicates never supply an end: say so, and do not assert
  which row supplied an end there).

**PRE-14.4 — the basis postsolve.** In `expandedBasis` (and the step's case in
`reduceBasis`): if the active end came from row k, logical k is nonbasic at the matching
bound of row k (the other side when λ < 0) and logical i is basic; otherwise logical k is
basic. "Active" is read off the merged row's status in the reduced basis (and the dual
where the suite's other rules do).
- Test `duplicateRowsPostsolveTheBasis`: m basic columns and statuses consistent with the
  row activities on the 100 instances; on the hand-built pairs of step 3 the expanded
  basis factors (`DenseLUBasis`, as the suite's other basis tests ask).

**PRE-14.5 — several duplicates of one row.** They merge into it one after another in
ascending order; statistics count each.
- The postsolve undoes the merges in reverse: a later merge that supplied the active end
  takes the dual; the earlier merge then sees dual 0 and a basic logical and gives its
  removed row dual 0 and a basic logical.
- Test `threeCopiesOfARowLeaveOne`: a row with two planted duplicates ends as one row
  whose range is the triple intersection; the dual and the basis come back for the case
  where the last copy supplies the active end and for the case where the first does.

## Rules for all five steps

- **One step at a time, and a kit after each.** When a step's tests and
  `swift test --filter 'ZTronLPCoreTests.PresolveTests'` are green in `pkg`, run
  `bash /private/tmp/claude-501/s/917492272677/scratchpad/pre14/snap.sh PRE-14.<n>` (once
  per step) and write the step's report to
  `/private/tmp/claude-501/s/917492272677/scratchpad/pre14/kits/PRE-14.<n>/report.md`
  (what you built, each test with what it measured, decisions the brief did not take,
  what you found, what you did not check, the minutes). Then go on to the next step.
- **The budget is a hard stop.** A step is a 5-minute package. If a step is not green 8
  minutes after you started it, stop the whole run there, snap nothing for that step, and
  report where it stands: the owner decides whether it is split or goes on. Note the
  clock (`date +%H:%M:%S`) at the start and the end of each step.
- **Constants.** A new number that is a tolerance or a threshold (the 4 rounding units,
  the smallest entry) is a named constant in `pkg/Sources/ZTronLPCore/Constants.swift`
  (`CoreConstants`, `static let`, a `/// Protects:` line as the others have). No decimal
  floating literal with a negative exponent in a source file outside `Constants.swift`
  (lint rule D14): check with
  `bash Scripts/lint.sh 2>&1 | grep -c "raw tolerance literal"` in `pkg`, before and after
  (the lint exits 1 on the tree for known reasons; the count must not grow).
- **Nothing else changes.** No existing test is edited, moved or deleted. Suites that are
  red on purpose stay as they are (`PRE13FindingTests` 3 issues,
  `ReviewPRE13GroupFindingTests` 1, `PRE12FindingTests` 2,
  `ReviewPRE12GroupCoreFindingTests` 3, `PresolveReviewFindingTests` 39). A test of
  another group that turns red is reported with the smallest change you would propose,
  not edited. Never run the whole `swift test`.
- **Tests state what should hold**, with the measured number in the failure message; a
  test on the 100 instances asserts its counts (never "on nothing"). No locks, no
  `Thread.sleep`, no `@unchecked Sendable`.
- **Comments are true of the code** and say what is proved and where
  (`DuplicateRowsMerge.lean`, by theorem name), what is measured, and what is neither.
- **What you find and do not repair**: say it in the step's report, with the smallest
  example. Do not repair the detection, the key, or any finding of an earlier review.
- Write files with the edit tools, not with a shell heredoc; run shell commands in the
  foreground with their output redirected to a file; leave no process running.

## What to hand back

Your final message is the report: per step, what you built (file and function), each test
with its result and what it measured, the minutes by your clock; every decision you took
that this brief did not; what you found; what you did not check. The kits are the
deliverable: `kits/PRE-14.1` to `kits/PRE-14.5`, each made by `snap.sh` right after its
step was green, each with its `report.md`.
