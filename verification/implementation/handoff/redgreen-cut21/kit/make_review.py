#!/usr/bin/env python3
"""make_review.py <k>: the frozen files, the diff and the brief of the review of step CUT-21.<k>
(k = 6: the closing review of the whole group, from the files before CUT-21.1 to those after
CUT-21.6), under review/21.<k>/ (review/group/ for k = 6). The files are the step's own cut
(kit/steps), which is what the step applies to the checkout byte for byte."""
import os, shutil, subprocess, sys

S = '/private/tmp/claude-501/s/522799068946/scratchpad'
R = '/Users/admin/Documents/ZTronLPOptimizer'
k = int(sys.argv[1])
group = k == 6
D = f'{S}/review/' + ('group' if group else f'21.{k}')

ROWS = {
    1: "`startRows(lp:x:) -> [(row: Int, base: MIRBase)]`: bases tight at x* (slack ≤ 1e-6·max(1, abs(rhs)); both sides of an equality) that hold an integer column with a fractional x*, most fractional column first, ties to the lower row. Done when: `startRowsAreTightAndFractional` (filter `MIRCutTests`): a slack row and a row whose integer columns are all integral are left out; fractions 0.4, 0.5, 0.9 order as 0.5, 0.4, 0.9.",
    2: "`columnToCancel(_ base:x:lp:) -> Int32?`: among the base's continuous columns whose x* is more than 1e-6 from both bounds, the one farthest from its nearer bound (an infinite distance first), ties to the lower column. Done when: `theFarthestContinuousColumnIsChosen`: distances 0.2, 1.5 and a free column choose the free one; without it, the 1.5 one; every column at a bound gives `nil`.",
    3: "`partner(for:in:used:x:lp:) -> (row: Int, multiplier: Double)?`: a row not in `used` that holds the column and has a side, tight at x*, whose multiplier `−a_base / a_row` (row in ≤ form) is positive; fewest entries first. Done when: `aTightUnusedRowIsFound`: of three rows holding the column, the used one and the slack one are skipped; an equality always qualifies, by one of its two sides.",
    4: "`aggregate(_ base:row:multiplier:cancelling:lp:) -> MIRBase`: the base plus multiplier times the row's ≤ form, supports merged in column order, the cancelled column removed exactly. Done when: `aggregationCancelsTheColumn`: the column is absent from the result; on 100 random pairs the result's slack equals `slack(base) + multiplier × slack(row)` to 1e-9 at random points.",
    5: "`aggregatedMIRCuts(start:x:lp:vubs:) -> [Cut]`: `mirCut` on the start base; then at most `maxAggregation` = 4 times: `columnToCancel`, `partner`, `aggregate`, `mirCut`; every cut violated at x* by more than 1e-6 is returned. Done when: `aggregationFindsWhatOneRowCannot`: on 100 three-period lot-sizing models built in the test (debug 20), a cut that needs at least one aggregation is found on at least 10 (debug 2); the test prints the count.",
    6: "Test only: 100 small mixed models (debug 20; at most 5 integer columns of at most 4 values, at most 4 continuous ones), every start row, cuts separated from the LP optimum. Done when: `aggregatedCutsAreValidByMixedEnumeration`: `worstCutViolation` of every cut is at most 1e-7; two runs return equal cuts.",
}

BUILT = {
    1: """- `MIRCuts.slack(of:at:)` (`rhs − Σ a·x`, to nearest), `MIRCuts.isTight(_:at:)` (slack ≤ `rowTightness·max(1, |rhs|)`, one-sided: a violated side is tight), `MIRCuts.fractionality(_:)`, and `MIRCuts.startRows(lp:x:integer:)`.
- My readings, say where you read the row or §6.10 otherwise: (a) "fractional" is more than 1e-6 from the nearest integer (`mirMinFractionality`, the default of `Tolerances.integrality`; the row gives no number); (b) a base counts by its most fractional integer column; (c) "most fractional first, ties to the lower row" is decided on the distance counted in whole multiples of 1e-9 (`GomoryCuts.fractionSlack`, the precedent of the Gomory round in `GomorySeparation.swift`), so that 1.4 − 1 and 0.4 tie; of one row the upper side comes before the lower; (d) an extra parameter `integer:` (the flags, `nil` for the problem's), as `mirCut` has.
- Registry entries `mirRowTightness`, `mirMinFractionality` in `Sources/ZTronLPBranchAndBound/Constants.swift` (a file the group's line does not name).
- Tests under `// MARK: CUT-21.1`: the row's test and five more.""",
    2: """- `MIRCuts.columnToCancel(_:x:lp:integer:)`: columns of the base not flagged integer, coefficient not 0, `x − xl > 1e-6` and `xu − x > 1e-6` (absolute); the largest `min(x − xl, xu − x)`, strict comparison in ascending column order (so a tie keeps the lower column, and two free columns too).
- My reading: the bounds are the simple bounds of `lp` only. A column on its variable upper bound `u·y` (which `mirCut`'s substitution measures it from) is cancelled all the same; recorded as an open choice.
- Registry entry `mirBoundDistance`.
- Tests under `// MARK: CUT-21.2`: the row's test and five more.""",
    3: """- `MIRCuts.side(ofRow:upper:lp:)` (one side of a row as a base, from `mirBases`), `MIRCuts.coefficient(of:in:)` (binary search), and `MIRCuts.partner(for:in:used:x:lp:)`.
- A row qualifies by the one side in whose `≤` form the column's coefficient has the sign opposite to the base's: the upper side where the row's entry has the other sign than `a_base`, the lower side where it has the same. That side must exist and be tight (`isTight`). Fewest stored nonzero entries first; among equal counts the lower row.
- **The multiplier is not the quotient to nearest.** It is `|a_base| / |a_row|` rounded to a side: with the stored multiplier the column keeps a residue `δ = a_base + multiplier·a_side`, which `aggregate` (step 4, not yet built in this step's files) drops for a price taken from a bound of the column: the lower bound pays for δ ≥ 0, the upper for δ ≤ 0. So the quotient is rounded so that δ has the sign of a bound the column has, the lower one where it has both: `downward = (a_base > 0) == hasLower` with `MIRCuts.quotientDownward` / `Tableau.quotientUpward`; to nearest on a free column. Theorems `S5a_residue_sign` to `S5d_residue_sign`, `A3_positive_iff`, `A4_one_side`.
- A multiplier that is not finite or not above 0 gives no partner for that row.
- Tests under `// MARK: CUT-21.3`: the row's test and three more.""",
    4: """- `MIRCuts.aggregate(_:row:multiplier:cancelling:lp:) -> MIRBase?`. **Not the row's signature: it returns an optional**, and it is **not the sum to nearest**. Every number is stored on the side on which the stored base is implied by the base, the row's side and the bounds of the columns, in doubles (the house rule of this file since CUT-19; theorems `S1` to `S8` of `MIRAggregation.lean`, the main one `S6_stored_base_implied`, the whole step `S7_whole_step`):
  - each `c_j = a_j + multiplier·r_j` is held to second order (`Tableau.addProduct`, `Tableau.renormalized`); exact → stored as is; else on a column with a finite lower bound the double not above it (private `storedDownward`) for the price `gap·max(0, −xl_j)` on the right-hand side, `gap` = the distance between the doubles on its two sides, rounded upward; else with a finite upper bound the double not below it for `gap·max(0, xu_j)`; else `nil`;
  - the cancelled column's residue δ: exactly 0 → dropped for nothing; `δ ≥ 0` and a finite lower bound → price `δ_above·max(0, −xl)`; `δ ≤ 0` and a finite upper bound → `|δ|_above·max(0, xu)`; sign not known (possible only where the accounting carries an error, i.e. products below 2⁻⁹⁶⁸) and both bounds → `max|δ|·max(|xl|, |xu|)`; else `nil`;
  - the right-hand side `b + multiplier·ρ + prices` stored not below its exact value.
- `nil` also for a multiplier not above 0 or not finite, a base or row without the column, a row without the cancelling side.
- Before the code: an exact model in fractions (`{S}/model/aggregate.py`; 30,000 random cases: 20,240 aggregated, of which 0 not implied by the exact aggregate and the bounds; 9,760 refused, every one with a free column involved; with the multiplier to nearest 13,795 would be refused).
- Tests under `// MARK: CUT-21.4`: the row's test (with `partner`'s row and multiplier), and seven more with numbers worked in units of 2⁻⁵⁶.""",
    5: """- `MIRCuts.aggregatedMIRCuts(start:x:lp:vubs:integer:)`: `start` is one element of `startRows` (`(row:, base:)`). Loop: `mirCut` on the base, kept if `cut.violation(at: x) > 1e-6` (`mirMinViolation`); then, while fewer than 4 rows were added: `columnToCancel`, `partner` (with `used` = the start row and every row added), `aggregate`; any of the three giving nothing ends the aggregation.
- My readings: (a) where the farthest column has no partner the next farthest is not tried (the row's letter; recorded as an open choice); (b) the cuts are returned as `mirCut` gives them (not cleaned, efficacy 0), in the order found, and one cut can appear twice; (c) "violated by more than 1e-6" is the absolute violation on the structural columns.
- Registry entries `mirMaxAggregation` (4), `mirMinViolation` (1e-6).
- Tests under `// MARK: CUT-21.5`: the row's test (a cut "needs an aggregation" when it comes from an aggregated base, holds on the model by the mixed enumeration, and is violated somewhere on each of the six models that keep one row alone); two hand-worked lot-sizing cases; a chain that pins the limit of 4 from both sides and `used`; the threshold; the next-farthest case.""",
    6: """- A test alone: `aggregationModel(k)` (2 to 5 integer columns, the first binary, at most 128 assignments; 2 to 4 continuous columns of mixed bound kinds, on two models of three a variable upper bound on the binary; 2 to 4 rows built around a mixed point, entries on the continuous columns mostly ±1, ±2, ±0.5), `aggregatedCuts(of:at:)`, and the row's test.
- Measured (debug, 20 models): 34 start rows, 31 cuts, 19 of them of aggregated bases on 9 models, 24 tight at a point of the model, the largest violation 2.2e-16.
- The step's red run is against step 4's `aggregate` without the row's right-hand side (one line left out).""",
}

ASK = {
    1: """- The four readings (a) to (d): is each the row and §6.10 ("starts from a tight row holding an integer column with a fractional value")? Which is questionable, and what does HiGHS or SCIP do there if you know it for certain?
- Tightness: one-sided, relative to `max(1, |rhs|)` alone (a row with huge terms and a small side), computed to nearest. Can a row that is tight for the LP solver (feasibility 1e-7 relative to what?) fail this, or a row with real slack pass? NaN and infinite values in `x`; a row with an entry that is not finite; an empty row; `rhs` infinite cannot occur (why?).
- The order: is the comparator a strict weak order for every input (`Int(...)` of the count: can it trap? a NaN?) and is the result deterministic? Is the count in units of 1e-9 a sound reading of "ties", and does the doc's example hold in doubles?
- The tests: which mutants survive (`<` for `<=` in the tightness, the `max(1, …)` dropped, `abs` dropped, two-sided tightness, `>=` for `>` in the fractionality, ascending order, ties to the higher row, lower side before upper, the count dropped, the integer flags ignored)? Check the arithmetic in the comments.""",
    2: """- Is the choice the row's: "more than 1e-6 from both bounds", "farthest from its nearer bound (an infinite distance first)", "ties to the lower column"? A column with one infinite bound: is `min(below, above)` what the row means? Values outside the bounds, NaN values or bounds, fixed columns, a base with a coefficient of 0 (the type promises none).
- The simple-bounds reading: what does it cost (a column on its variable upper bound is cancelled although the substitution would treat it as at a bound)? What do HiGHS (`HighsCutGeneration` / `HighsTransformedLp`, bound distance) and SCIP (aggregation heuristic, "bounddist") use, if you know for certain?
- The tests: which mutants survive (`>=` for `>` in either distance test, `max` for `min`, only `below`, `>=` in the comparison of distances, integer columns not skipped, the zero coefficient not skipped)? Check the arithmetic of the comments.""",
    3: """- **The side.** For each combination of the sign of `a_base`, the sign of the row's entry and the kind of row (≤, ≥, =, ranged): is the side chosen the one whose `≤` form cancels with a multiplier above 0, and is `nil` returned where the row has no such side? `A3_positive_iff`, `A4_one_side`: do they say what the doc cites them for?
- **The rounding of the multiplier.** For each of the four cases (sign of `a_base` × which bound the column has) say in exact fractions which sign the residue `a_base + multiplier·a_side` has with the stored multiplier, and check it against `S5a` to `S5d` and against what step 4's doc (in the group's later files, not in this step's: the claim is "lower bound pays for δ ≥ 0, upper for δ ≤ 0") needs. Inputs of your own: quotients that are doubles, that round up, that round down, subnormal quotients, overflow, `quotientDownward` stepping down "without asking". Could the stored multiplier be 0 or negative and still be returned?
- "Fewest entries first": `side.columns.count` counts stored nonzero finite entries; ties to the lower row (my addition). The scan is over the column's entries in `lp.a`: can a row appear twice, can the row index be out of order, does `used` do what it says?
- Tightness of the candidate side at `x` uses step 1's `isTight` (one-sided): a candidate that `x` violates qualifies. Sound (validity does not depend on it)? Sensible?
- The tests: which mutants survive (the side chosen by the entry's sign alone, the lower side for both, `used` ignored, tightness ignored, most entries first, ties to the higher row, the multiplier to nearest, the rounding direction swapped for one sign of `a_base`, `hasLower` replaced by `hasUpper`)? Check the arithmetic of `theMultiplierIsRoundedToTheSideTheBoundPays` in exact fractions.""",
    4: """- **Validity.** Is the base returned implied, in exact arithmetic, by the base handed in, the row's side and the bounds `lp.xl ≤ x ≤ lp.xu`? Go through each stored number, name the side it is rounded to and the theorem that needs that side (`S1`/`S2`/`S3a`/`S3b` for a coefficient, `S4a` to `S4d` for the residue, `S6`/`S7` for the whole), and try to break it in exact fractions (`fractions.Fraction`, `math.nextafter`, `math.fma` if your Python has it, else emulate) with inputs of your own: mixed signs, negative lower bounds, positive and negative upper bounds, a coefficient that cancels to a tiny number, columns that are only in the base or only in the row, the cancelled column with both bounds / one / none, huge and tiny multipliers, subnormal products, overflow. Is `gap` really not below `c − below` and `above − c`? Is the price's sign right for `xl > 0` and for `xu < 0` (the code charges nothing there: is nothing owed)? Is the right-hand side's accumulation (`addProduct(price, 1)`) sound?
- **Do the theorems say what the code needs?** Read `S1` to `S8` and `A1`, `A5`, `A7`. Anything the code relies on that none covers?
- **The refusals** (`nil`): which healthy inputs are refused? The exact model says only those with a free column where something is rounded. Is that so in the code (e.g. the cancelled column with a lower bound alone and a residue below 0: when can `partner`'s multiplier produce that)? The owner's rule is that a defense must not refuse a healthy case where a weaker result would do: is there a weaker valid result available for a free column?
- **The merge**: order, a column in both that sums to exactly 0, a base with a 0 coefficient, the entry looked up in `lp.aT`, the side chosen consistently with `partner`.
- **The row's claim "removed exactly"** and the slack identity `A5_slack` to 1e-9: is the test's tolerance honest given the prices?
- The tests: which mutants survive (stored upward where downward is needed and the reverse, `gap` replaced by 0, a price dropped, `max(0, −xl)` replaced by `−xl` or `abs(xl)`, the residue's price dropped, the both-bounds branch removed, the right-hand side to nearest, the exact-zero column kept as a term)? Check the unit arithmetic (u = 2⁻⁵⁶) of the comments in exact fractions.""",
    5: """- Is the loop the row's and §6.10's ("up to maxAggregation = 4 further rows are added one at a time … After each addition steps 1–5 are applied and any violated cut is kept")? Count the `mirCut` calls and the rows added on the paths: nothing to cancel, no partner, no aggregate, the limit reached. Off-by-one in either direction?
- Validity: is every cut returned valid for the problem, given that each base is implied by rows and bounds (step 4) and `mirCut` is valid for a base that holds (CUT-20)? Anything about `vubs`, the `integer` flags or `used` that could make a base not implied (e.g. a row used twice is still valid: so `used` is efficiency only? what does it protect)?
- The three readings (a) to (c). For (a): what would trying the next column cost and gain; what do HiGHS / SCIP do, if you know for certain?
- "A cut that needs at least one aggregation" as the row's test defines it: is the definition honest, and can the test fail (e.g. with step 5's stub, which returns the start row's own cut alone; with an `aggregate` that returns the base unchanged)? Are the hand-worked cuts right (check `theLotSizingCutOfOneAggregation`, `twoAggregationsThroughTheStock`, `atMostFourRowsAreAdded`, `whenTheFarthestColumnHasNoRowTheAggregationEnds` in exact fractions, including CUT-20's window 0.05 ≤ f ≤ 0.95 and its choice of divisor)?
- The tests: which mutants survive (the limit 3 or 5, `>=` for `>` in the violation, the start row's cut dropped, the loop not stopping on a `nil`, `used` not updated, the start row not in `used`)?""",
    6: """See "The closing review" below: this brief is the group's.""",
}

GROUP = """## The closing review

This is the closing review of the whole group (rows CUT-21.1 to CUT-21.6), by the profile the
specification names. The five step reviews are done; their reports are in
`@D@/step-reviews/` with what became of each finding (`SETTLED.md`). Do not repeat a finding that is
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
3. **The choices** that the rows leave open and the step briefs name (`@D@/step-briefs/`):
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
"""

before = f'{S}/kit/base' if (group or k == 1) else None
after = f'{S}/kit/steps/21.{k}/final'
FILES = ['Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift', 'Sources/ZTronLPBranchAndBound/Constants.swift',
         'Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift']

def state(j, rel):
    """The file rel as step j leaves it (j = 0: the baseline)."""
    while j >= 1:
        p = f'{S}/kit/steps/21.{j}/final/{rel}'
        if os.path.exists(p): return p
        j -= 1
    return f'{S}/kit/base/{rel}'

shutil.rmtree(D, ignore_errors=True)
os.makedirs(f'{D}/scratch')
diff = ''
for rel in FILES:
    src_before, src_after = state(0 if group else k - 1, rel), state(k, rel)
    for src, side in ((src_before, 'before'), (src_after, 'after')):
        os.makedirs(os.path.dirname(f'{D}/{side}/{rel}'), exist_ok=True)
        shutil.copyfile(src, f'{D}/{side}/{rel}')
    diff += subprocess.run(['diff', '-u', '--label', f'a/{rel}', '--label', f'b/{rel}', f'{D}/before/{rel}', f'{D}/after/{rel}'],
                           capture_output=True, text=True).stdout
with open(f'{D}/' + ('group.diff' if group else 'step.diff'), 'w') as f: f.write(diff)
shutil.copyfile(f'{S}/lean-cut21/MIRAggregation.lean', f'{D}/MIRAggregation.lean')
for lean in ('MIRRounding.lean', 'MIRSubstitution.lean'):
    shutil.copyfile(f'{R}/verification/lean/{lean}', f'{D}/{lean}')
shutil.copyfile(f'{S}/model/aggregate.py', f'{D}/aggregate-model.py')

title = 'Closing review of group CUT-21: MIR, the aggregation of rows' if group else f'Review of step CUT-21.{k}'
rows = '\n'.join(f'- **CUT-21.{j}**: {ROWS[j]}' for j in range(1, 7)) if group else f'**CUT-21.{k}**: {ROWS[k]}'
built = '\n\n'.join(f'**CUT-21.{j}**\n{BUILT[j]}' for j in range(1, 7)) if group else BUILT[k]
built = built.replace('{S}/model/aggregate.py', f'{D}/aggregate-model.py')
ask = GROUP.replace('@D@', D) if group else ASK[k]
later = '' if group or k == 5 else f""" The later steps of the group (CUT-21.{k + 1} on) are not in these
  files and not under review; where a claim below leans on one, it says so."""
brief = f"""# {title}

You are the code reviewer that the specification names for this {'group' if group else 'step'}: one read, read-only on
the project. The package is a Swift LP/MIP solver, `{R}`. Group CUT-21 of
`SPECIFICATION-v0.2.md` builds the aggregation of rows for mixed-integer rounding (MIR) cuts,
§6.10 "Aggregation", on top of groups CUT-19 (the base inequality of a row, `MIRBase`, and its
bound substitution) and CUT-20 (the rounding, the divisors, complementation and
`mirCut(base:x:lp:vubs:)`), all in the same file. Nothing is called from the search yet (the
separator of the cut loop is CUT-22).

## The row{'s' if group else ''}

{rows}

Design: §6.10 of the specification, lines 1831 to 1872 of `{R}/SPECIFICATION-v0.2.md` (read
it; the paragraph "Aggregation" is the group's).

## Where things are

- **The diff**: `{D}/{'group' if group else 'step'}.diff` ({'the whole group' if group else 'this step alone'}).
- **The files after the {'group' if group else 'step'}**: `{D}/after/` (frozen copies, same relative paths), and before
  it in `{D}/before/`. Read these, not the project checkout, which moves on.{'' if group else f" What is under review: the block `// MARK: - CUT-21.{k}` at the end of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, what the diff changes elsewhere, and the section `// MARK: CUT-21.{k}` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`."}{later}
- **The proofs** the code cites: `{D}/MIRAggregation.lean` (Lean 4, core only, compiled clean
  by me with no `sorry` and the three standard axioms: section A the aggregate in exact
  arithmetic, S the stored base in doubles, E the lot-sizing example), and CUT-19's and
  CUT-20's `{D}/MIRSubstitution.lean`, `{D}/MIRRounding.lean`. Read the statements you rely
  on; do not recompile.
- **The exact model** written before the code: `{D}/aggregate-model.py` (fractions; it models
  `partner`'s multiplier and `aggregate`, and checks that the stored base is implied).
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `productUpward`, `quotientUpward`, `addProduct`, `renormalized`,
  `smallestCertifiedProduct`), `Cut.swift`, `GomorySeparation.swift` (the precedent for "most
  fractional first"), `Sources/ZTronLPCore/Model/CompiledLP.swift`, and
  `verification/implementation/NOTES.md` (what CUT-19 and CUT-20 hand over; search for "CUT-20").
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `{D}/scratch/`.

## What was built (the claims to check)

{built}

## What I want from you

{ask}

Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about {'20' if group else '10'} minutes. Return the report as your final message.
"""
with open(f'{D}/BRIEF.md', 'w') as f: f.write(brief)
print(D, len(diff.splitlines()), 'diff lines')
