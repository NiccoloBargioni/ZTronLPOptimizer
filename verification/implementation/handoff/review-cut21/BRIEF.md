# Closing review of group CUT-21: MIR, the aggregation of rows

You are the code reviewer that the specification names for this group: one read, read-only on
the project. The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group CUT-21 of
`SPECIFICATION-v0.2.md` builds the aggregation of rows for mixed-integer rounding (MIR) cuts,
§6.10 "Aggregation", on top of groups CUT-19 (the base inequality of a row, `MIRBase`, and its
bound substitution) and CUT-20 (the rounding, the divisors, complementation and
`mirCut(base:x:lp:vubs:)`), all in the same file. Nothing is called from the search yet (the
separator of the cut loop is CUT-22).

## The rows

- **CUT-21.1**: `startRows(lp:x:) -> [(row: Int, base: MIRBase)]`: bases tight at x* (slack ≤ 1e-6·max(1, abs(rhs)); both sides of an equality) that hold an integer column with a fractional x*, most fractional column first, ties to the lower row. Done when: `startRowsAreTightAndFractional` (filter `MIRCutTests`): a slack row and a row whose integer columns are all integral are left out; fractions 0.4, 0.5, 0.9 order as 0.5, 0.4, 0.9.
- **CUT-21.2**: `columnToCancel(_ base:x:lp:) -> Int32?`: among the base's continuous columns whose x* is more than 1e-6 from both bounds, the one farthest from its nearer bound (an infinite distance first), ties to the lower column. Done when: `theFarthestContinuousColumnIsChosen`: distances 0.2, 1.5 and a free column choose the free one; without it, the 1.5 one; every column at a bound gives `nil`.
- **CUT-21.3**: `partner(for:in:used:x:lp:) -> (row: Int, multiplier: Double)?`: a row not in `used` that holds the column and has a side, tight at x*, whose multiplier `−a_base / a_row` (row in ≤ form) is positive; fewest entries first. Done when: `aTightUnusedRowIsFound`: of three rows holding the column, the used one and the slack one are skipped; an equality always qualifies, by one of its two sides.
- **CUT-21.4**: `aggregate(_ base:row:multiplier:cancelling:lp:) -> MIRBase`: the base plus multiplier times the row's ≤ form, supports merged in column order, the cancelled column removed exactly. Done when: `aggregationCancelsTheColumn`: the column is absent from the result; on 100 random pairs the result's slack equals `slack(base) + multiplier × slack(row)` to 1e-9 at random points.
- **CUT-21.5**: `aggregatedMIRCuts(start:x:lp:vubs:) -> [Cut]`: `mirCut` on the start base; then at most `maxAggregation` = 4 times: `columnToCancel`, `partner`, `aggregate`, `mirCut`; every cut violated at x* by more than 1e-6 is returned. Done when: `aggregationFindsWhatOneRowCannot`: on 100 three-period lot-sizing models built in the test (debug 20), a cut that needs at least one aggregation is found on at least 10 (debug 2); the test prints the count.
- **CUT-21.6**: Test only: 100 small mixed models (debug 20; at most 5 integer columns of at most 4 values, at most 4 continuous ones), every start row, cuts separated from the LP optimum. Done when: `aggregatedCutsAreValidByMixedEnumeration`: `worstCutViolation` of every cut is at most 1e-7; two runs return equal cuts.

Design: §6.10 of the specification, lines 1831 to 1872 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (read
it; the paragraph "Aggregation" is the group's).

## Where things are

- **The diff**: `/private/tmp/claude-501/s/522799068946/scratchpad/review/group/group.diff` (the whole group).
- **The files after the group**: `/private/tmp/claude-501/s/522799068946/scratchpad/review/group/after/` (frozen copies, same relative paths), and before
  it in `/private/tmp/claude-501/s/522799068946/scratchpad/review/group/before/`. Read these, not the project checkout, which moves on.
- **The proofs** the code cites: `/private/tmp/claude-501/s/522799068946/scratchpad/review/group/MIRAggregation.lean` (Lean 4, core only, compiled clean
  by me with no `sorry` and the three standard axioms: section A the aggregate in exact
  arithmetic, S the stored base in doubles, E the lot-sizing example), and CUT-19's and
  CUT-20's `/private/tmp/claude-501/s/522799068946/scratchpad/review/group/MIRSubstitution.lean`, `/private/tmp/claude-501/s/522799068946/scratchpad/review/group/MIRRounding.lean`. Read the statements you rely
  on; do not recompile.
- **The exact model** written before the code: `/private/tmp/claude-501/s/522799068946/scratchpad/review/group/aggregate-model.py` (fractions; it models
  `partner`'s multiplier and `aggregate`, and checks that the stored base is implied).
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `productUpward`, `quotientUpward`, `addProduct`, `renormalized`,
  `smallestCertifiedProduct`), `Cut.swift`, `GomorySeparation.swift` (the precedent for "most
  fractional first"), `Sources/ZTronLPCore/Model/CompiledLP.swift`, and
  `verification/implementation/NOTES.md` (what CUT-19 and CUT-20 hand over; search for "CUT-20").
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `/private/tmp/claude-501/s/522799068946/scratchpad/review/group/scratch/`.

## What was built (the claims to check)

**CUT-21.1**
- `MIRCuts.slack(of:at:)` (`rhs − Σ a·x`, to nearest), `MIRCuts.isTight(_:at:)` (slack ≤ `rowTightness·max(1, |rhs|)`, one-sided: a violated side is tight), `MIRCuts.fractionality(_:)`, and `MIRCuts.startRows(lp:x:integer:)`.
- My readings, say where you read the row or §6.10 otherwise: (a) "fractional" is more than 1e-6 from the nearest integer (`mirMinFractionality`, the default of `Tolerances.integrality`; the row gives no number); (b) a base counts by its most fractional integer column; (c) "most fractional first, ties to the lower row" is decided on the distance counted in whole multiples of 1e-9 (`GomoryCuts.fractionSlack`, the precedent of the Gomory round in `GomorySeparation.swift`), so that 1.4 − 1 and 0.4 tie; of one row the upper side comes before the lower; (d) an extra parameter `integer:` (the flags, `nil` for the problem's), as `mirCut` has.
- Registry entries `mirRowTightness`, `mirMinFractionality` in `Sources/ZTronLPBranchAndBound/Constants.swift` (a file the group's line does not name).
- Tests under `// MARK: CUT-21.1`: the row's test and five more.

**CUT-21.2**
- `MIRCuts.columnToCancel(_:x:lp:integer:)`: columns of the base not flagged integer, coefficient not 0, `x − xl > 1e-6` and `xu − x > 1e-6` (absolute); the largest `min(x − xl, xu − x)`, strict comparison in ascending column order (so a tie keeps the lower column, and two free columns too).
- My reading: the bounds are the simple bounds of `lp` only. A column on its variable upper bound `u·y` (which `mirCut`'s substitution measures it from) is cancelled all the same; recorded as an open choice.
- Registry entry `mirBoundDistance`.
- Tests under `// MARK: CUT-21.2`: the row's test and five more.

**CUT-21.3**
- `MIRCuts.side(ofRow:upper:lp:)` (one side of a row as a base, from `mirBases`), `MIRCuts.coefficient(of:in:)` (binary search), and `MIRCuts.partner(for:in:used:x:lp:)`.
- A row qualifies by the one side in whose `≤` form the column's coefficient has the sign opposite to the base's: the upper side where the row's entry has the other sign than `a_base`, the lower side where it has the same. That side must exist and be tight (`isTight`). Fewest stored nonzero entries first; among equal counts the lower row.
- **The multiplier is not the quotient to nearest.** It is `|a_base| / |a_row|` rounded to a side: with the stored multiplier the column keeps a residue `δ = a_base + multiplier·a_side`, which `aggregate` (step 4, not yet built in this step's files) drops for a price taken from a bound of the column: the lower bound pays for δ ≥ 0, the upper for δ ≤ 0. So the quotient is rounded so that δ has the sign of a bound the column has, the lower one where it has both: `downward = (a_base > 0) == hasLower` with `MIRCuts.quotientDownward` / `Tableau.quotientUpward`; to nearest on a free column. Theorems `S5a_residue_sign` to `S5d_residue_sign`, `A3_positive_iff`, `A4_one_side`.
- A multiplier that is not finite or not above 0 gives no partner for that row.
- Tests under `// MARK: CUT-21.3`: the row's test and three more.

**CUT-21.4**
- `MIRCuts.aggregate(_:row:multiplier:cancelling:lp:) -> MIRBase?`. **Not the row's signature: it returns an optional**, and it is **not the sum to nearest**. Every number is stored on the side on which the stored base is implied by the base, the row's side and the bounds of the columns, in doubles (the house rule of this file since CUT-19; theorems `S1` to `S8` of `MIRAggregation.lean`, the main one `S6_stored_base_implied`, the whole step `S7_whole_step`):
  - each `c_j = a_j + multiplier·r_j` is held to second order (`Tableau.addProduct`, `Tableau.renormalized`); exact → stored as is; else on a column with a finite lower bound the double not above it (private `storedDownward`) for the price `gap·max(0, −xl_j)` on the right-hand side, `gap` = the distance between the doubles on its two sides, rounded upward; else with a finite upper bound the double not below it for `gap·max(0, xu_j)`; else `nil`;
  - the cancelled column's residue δ: exactly 0 → dropped for nothing; `δ ≥ 0` and a finite lower bound → price `δ_above·max(0, −xl)`; `δ ≤ 0` and a finite upper bound → `|δ|_above·max(0, xu)`; sign not known (possible only where the accounting carries an error, i.e. products below 2⁻⁹⁶⁸) and both bounds → `max|δ|·max(|xl|, |xu|)`; else `nil`;
  - the right-hand side `b + multiplier·ρ + prices` stored not below its exact value.
- `nil` also for a multiplier not above 0 or not finite, a base or row without the column, a row without the cancelling side.
- Before the code: an exact model in fractions (`/private/tmp/claude-501/s/522799068946/scratchpad/review/group/aggregate-model.py`; 30,000 random cases: 20,240 aggregated, of which 0 not implied by the exact aggregate and the bounds; 9,760 refused, every one with a free column involved; with the multiplier to nearest 13,795 would be refused).
- Tests under `// MARK: CUT-21.4`: the row's test (with `partner`'s row and multiplier), and seven more with numbers worked in units of 2⁻⁵⁶.

**CUT-21.5**
- `MIRCuts.aggregatedMIRCuts(start:x:lp:vubs:integer:)`: `start` is one element of `startRows` (`(row:, base:)`). Loop: `mirCut` on the base, kept if `cut.violation(at: x) > 1e-6` (`mirMinViolation`); then, while fewer than 4 rows were added: `columnToCancel`, `partner` (with `used` = the start row and every row added), `aggregate`; any of the three giving nothing ends the aggregation.
- My readings: (a) where the farthest column has no partner the next farthest is not tried (the row's letter; recorded as an open choice); (b) the cuts are returned as `mirCut` gives them (not cleaned, efficacy 0), in the order found, and one cut can appear twice; (c) "violated by more than 1e-6" is the absolute violation on the structural columns.
- Registry entries `mirMaxAggregation` (4), `mirMinViolation` (1e-6).
- Tests under `// MARK: CUT-21.5`: the row's test (a cut "needs an aggregation" when it comes from an aggregated base, holds on the model by the mixed enumeration, and is violated somewhere on each of the six models that keep one row alone); two hand-worked lot-sizing cases; a chain that pins the limit of 4 from both sides and `used`; the threshold; the next-farthest case.

**CUT-21.6**
- A test alone: `aggregationModel(k)` (2 to 5 integer columns, the first binary, at most 128 assignments; 2 to 4 continuous columns of mixed bound kinds, on two models of three a variable upper bound on the binary; 2 to 4 rows built around a mixed point, entries on the continuous columns mostly ±1, ±2, ±0.5), `aggregatedCuts(of:at:)`, and the row's test.
- Measured (debug, 20 models): 34 start rows, 31 cuts, 19 of them of aggregated bases on 9 models, 24 tight at a point of the model, the largest violation 2.2e-16.
- The step's red run is against step 4's `aggregate` without the row's right-hand side (one line left out).

## What I want from you

## The closing review

This is the closing review of the whole group (rows CUT-21.1 to CUT-21.6), by the profile the
specification names. The five step reviews are done; their reports are in
`/private/tmp/claude-501/s/522799068946/scratchpad/review/group/step-reviews/` with what became of each finding (`SETTLED.md`). Do not repeat a finding that is
recorded there unless you disagree with how it was settled; say so then.

What I want first, in this order:

1. **Validity end to end.** From a start row to the `Cut`s of `aggregatedMIRCuts`: is there a
   point of the problem (exact: rows and bounds satisfied exactly, integer columns at
   integers) that a returned cut removes? The chain is `startRows` → (`columnToCancel` →
   `partner` → `aggregate`) up to four times → `mirCut` (CUT-20, reviewed there) on each base.
   For `aggregate`, name for each stored number the side it is rounded to and the theorem of
   `MIRAggregation.lean` that needs that side, and try to break it in exact fractions with
   inputs of your own, over several aggregations in a row (the base of the second step is a
   stored, rounded base: does the induction go through? do prices accumulate soundly?).
2. **The interplay with `mirCut`.** An aggregated base can hold a column whose variable upper
   bound row is among the rows used, a binary that entered through a row added, coefficients
   that are the size of a rounding (a column that "almost" cancelled but is not the named
   one), and many more terms than a row. Does anything in CUT-20's code assume a base is a row
   of the problem (e.g. `MIRBase`'s promise of no zero coefficient, the divisors, the dynamism
   of the result)? A coefficient of 1e-17 left on an integer column: what does `mirCut` make
   of it, and is the cut still valid and sensible?
3. **The choices** that the rows leave open and the step briefs name (`/private/tmp/claude-501/s/522799068946/scratchpad/review/group/step-briefs/`):
   fractional = 1e-6, ties in units of 1e-9, simple bounds only in `columnToCancel`, the next
   farthest column not tried, one-sided tightness, ties in `partner` to the lower row, cuts
   possibly returned twice. For each: is it recorded where a reader of the code would look,
   and which of them could cost cuts on real models (lot-sizing, fixed-charge network flow)?
4. **Step 6's test** as a validity test: its models, what it can and cannot detect (it reads
   violations to 1e-7: a rounding the wrong way is invisible to it), whether its red run (the
   aggregate without the row's right-hand side) shows it has teeth, and the "two runs" claim.
5. **Mutants across the group** that survive all tests of `MIRCutTests` (only `// MARK: CUT-21.*`
   sections are new): name them with the line.
6. **The docs** of every declaration of the group, the registry entries in `Constants.swift`
   and the two file headers: sentences that are false or say more than the code does;
   references to Lean theorems that do not say what they are cited for (read the statements
   in `MIRAggregation.lean`).
7. **The specification**: anything in §6.10 ("Aggregation") or in the rows that the code
   contradicts beyond the readings named in the step briefs.


Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about 20 minutes. Return the report as your final message.

## The state under review (added after the step reviews were settled)

`after/` holds the checkout as it stands now: the six steps, then the settlement of the five
step reviews, in which no code line changed (ten comment passages corrected; 11 green tests
added at the end of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests+ReviewGaps.swift`, section
"Review of CUT-21.*"; 7 tests that fail on purpose at the end of
`Tests/ZTronLPBranchAndBoundTests/MIRCutReviewFindingTests.swift`, one per open finding).
`before/` is the state before CUT-21.1, and `group.diff` the difference. Runs on these bytes:
`MIRCutTests` 151 of 151 in a debug build; the seven finding tests fail, each on the one
expectation that states the finding; before the settlement, 140 of 140 in a release build
(100 models each in the two counted tests: a cut that needs an aggregation on 100 of 100
lot-sizing models; 180 cuts on the 100 mixed models of step 6, 106 of them of aggregated bases,
the largest violation at a point of a model 2.2e-16).

In `step-reviews/`: the five reports, `SETTLED.md` (what became of each of the 24 findings),
`mutants.tsv` (the 16 mutants run for the test gaps), and `highs-source.md` (what the source of
HiGHS does at each point where the group had to choose; read by an agent from the public
repository, quoted lines included). The seven open findings are the letters (a) to (g) of an
item 51 that §13.17 of the specification will get; do not report them again, but do say if one of
them is graded too low: if you can show that an open finding makes a returned cut remove a point
of the problem, or makes the function trap or hang, that is a critical or high finding of yours.

Two more questions, after the seven points above:

8. **The settlement itself.** Are the 11 new green tests sound (each fails on the mutant
   `SETTLED.md` names for it and for the reason given), and do the 7 failing tests state what
   should hold so that any sensible repair passes them (none pins one repair where another
   would be as good)? Is any of the ten corrected sentences still false?
9. **What CUT-22 must know** before it calls this from the cut loop (the separator): costs that
   grow with the model (the start rows of every round, `partner`'s scan, `mirCut`'s quadratic
   pass on a base as long as five rows together), anything that needs a `WorkGate`, cuts
   returned twice, local validity when node bounds are passed, and what must be cleaned.
