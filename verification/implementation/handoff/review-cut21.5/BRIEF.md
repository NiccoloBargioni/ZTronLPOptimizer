# Review of step CUT-21.5

You are the code reviewer that the specification names for this step: one read, read-only on
the project. The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group CUT-21 of
`SPECIFICATION-v0.2.md` builds the aggregation of rows for mixed-integer rounding (MIR) cuts,
§6.10 "Aggregation", on top of groups CUT-19 (the base inequality of a row, `MIRBase`, and its
bound substitution) and CUT-20 (the rounding, the divisors, complementation and
`mirCut(base:x:lp:vubs:)`), all in the same file. Nothing is called from the search yet (the
separator of the cut loop is CUT-22).

## The row

**CUT-21.5**: `aggregatedMIRCuts(start:x:lp:vubs:) -> [Cut]`: `mirCut` on the start base; then at most `maxAggregation` = 4 times: `columnToCancel`, `partner`, `aggregate`, `mirCut`; every cut violated at x* by more than 1e-6 is returned. Done when: `aggregationFindsWhatOneRowCannot`: on 100 three-period lot-sizing models built in the test (debug 20), a cut that needs at least one aggregation is found on at least 10 (debug 2); the test prints the count.

Design: §6.10 of the specification, lines 1831 to 1872 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (read
it; the paragraph "Aggregation" is the group's).

## Where things are

- **The diff**: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.5/step.diff` (this step alone).
- **The files after the step**: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.5/after/` (frozen copies, same relative paths), and before
  it in `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.5/before/`. Read these, not the project checkout, which moves on. What is under review: the block `// MARK: - CUT-21.5` at the end of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, what the diff changes elsewhere, and the section `// MARK: CUT-21.5` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`.
- **The proofs** the code cites: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.5/MIRAggregation.lean` (Lean 4, core only, compiled clean
  by me with no `sorry` and the three standard axioms: section A the aggregate in exact
  arithmetic, S the stored base in doubles, E the lot-sizing example), and CUT-19's and
  CUT-20's `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.5/MIRSubstitution.lean`, `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.5/MIRRounding.lean`. Read the statements you rely
  on; do not recompile.
- **The exact model** written before the code: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.5/aggregate-model.py` (fractions; it models
  `partner`'s multiplier and `aggregate`, and checks that the stored base is implied).
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `productUpward`, `quotientUpward`, `addProduct`, `renormalized`,
  `smallestCertifiedProduct`), `Cut.swift`, `GomorySeparation.swift` (the precedent for "most
  fractional first"), `Sources/ZTronLPCore/Model/CompiledLP.swift`, and
  `verification/implementation/NOTES.md` (what CUT-19 and CUT-20 hand over; search for "CUT-20").
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.5/scratch/`.

## What was built (the claims to check)

- `MIRCuts.aggregatedMIRCuts(start:x:lp:vubs:integer:)`: `start` is one element of `startRows` (`(row:, base:)`). Loop: `mirCut` on the base, kept if `cut.violation(at: x) > 1e-6` (`mirMinViolation`); then, while fewer than 4 rows were added: `columnToCancel`, `partner` (with `used` = the start row and every row added), `aggregate`; any of the three giving nothing ends the aggregation.
- My readings: (a) where the farthest column has no partner the next farthest is not tried (the row's letter; recorded as an open choice); (b) the cuts are returned as `mirCut` gives them (not cleaned, efficacy 0), in the order found, and one cut can appear twice; (c) "violated by more than 1e-6" is the absolute violation on the structural columns.
- Registry entries `mirMaxAggregation` (4), `mirMinViolation` (1e-6).
- Tests under `// MARK: CUT-21.5`: the row's test (a cut "needs an aggregation" when it comes from an aggregated base, holds on the model by the mixed enumeration, and is violated somewhere on each of the six models that keep one row alone); two hand-worked lot-sizing cases; a chain that pins the limit of 4 from both sides and `used`; the threshold; the next-farthest case.

## What I want from you

- Is the loop the row's and §6.10's ("up to maxAggregation = 4 further rows are added one at a time … After each addition steps 1–5 are applied and any violated cut is kept")? Count the `mirCut` calls and the rows added on the paths: nothing to cancel, no partner, no aggregate, the limit reached. Off-by-one in either direction?
- Validity: is every cut returned valid for the problem, given that each base is implied by rows and bounds (step 4) and `mirCut` is valid for a base that holds (CUT-20)? Anything about `vubs`, the `integer` flags or `used` that could make a base not implied (e.g. a row used twice is still valid: so `used` is efficiency only? what does it protect)?
- The three readings (a) to (c). For (a): what would trying the next column cost and gain; what do HiGHS / SCIP do, if you know for certain?
- "A cut that needs at least one aggregation" as the row's test defines it: is the definition honest, and can the test fail (e.g. with step 5's stub, which returns the start row's own cut alone; with an `aggregate` that returns the base unchanged)? Are the hand-worked cuts right (check `theLotSizingCutOfOneAggregation`, `twoAggregationsThroughTheStock`, `atMostFourRowsAreAdded`, `whenTheFarthestColumnHasNoRowTheAggregationEnds` in exact fractions, including CUT-20's window 0.05 ≤ f ≤ 0.95 and its choice of divisor)?
- The tests: which mutants survive (the limit 3 or 5, `>=` for `>` in the violation, the start row's cut dropped, the loop not stopping on a `nil`, `used` not updated, the start row not in `used`)?

Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about 10 minutes. Return the report as your final message.
