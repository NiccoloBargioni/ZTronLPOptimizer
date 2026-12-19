# Review of step CUT-21.3

You are the code reviewer that the specification names for this step: one read, read-only on
the project. The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group CUT-21 of
`SPECIFICATION-v0.2.md` builds the aggregation of rows for mixed-integer rounding (MIR) cuts,
§6.10 "Aggregation", on top of groups CUT-19 (the base inequality of a row, `MIRBase`, and its
bound substitution) and CUT-20 (the rounding, the divisors, complementation and
`mirCut(base:x:lp:vubs:)`), all in the same file. Nothing is called from the search yet (the
separator of the cut loop is CUT-22).

## The row

**CUT-21.3**: `partner(for:in:used:x:lp:) -> (row: Int, multiplier: Double)?`: a row not in `used` that holds the column and has a side, tight at x*, whose multiplier `−a_base / a_row` (row in ≤ form) is positive; fewest entries first. Done when: `aTightUnusedRowIsFound`: of three rows holding the column, the used one and the slack one are skipped; an equality always qualifies, by one of its two sides.

Design: §6.10 of the specification, lines 1831 to 1872 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (read
it; the paragraph "Aggregation" is the group's).

## Where things are

- **The diff**: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.3/step.diff` (this step alone).
- **The files after the step**: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.3/after/` (frozen copies, same relative paths), and before
  it in `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.3/before/`. Read these, not the project checkout, which moves on. What is under review: the block `// MARK: - CUT-21.3` at the end of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, what the diff changes elsewhere, and the section `// MARK: CUT-21.3` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`. The later steps of the group (CUT-21.4 on) are not in these
  files and not under review; where a claim below leans on one, it says so.
- **The proofs** the code cites: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.3/MIRAggregation.lean` (Lean 4, core only, compiled clean
  by me with no `sorry` and the three standard axioms: section A the aggregate in exact
  arithmetic, S the stored base in doubles, E the lot-sizing example), and CUT-19's and
  CUT-20's `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.3/MIRSubstitution.lean`, `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.3/MIRRounding.lean`. Read the statements you rely
  on; do not recompile.
- **The exact model** written before the code: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.3/aggregate-model.py` (fractions; it models
  `partner`'s multiplier and `aggregate`, and checks that the stored base is implied).
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `productUpward`, `quotientUpward`, `addProduct`, `renormalized`,
  `smallestCertifiedProduct`), `Cut.swift`, `GomorySeparation.swift` (the precedent for "most
  fractional first"), `Sources/ZTronLPCore/Model/CompiledLP.swift`, and
  `verification/implementation/NOTES.md` (what CUT-19 and CUT-20 hand over; search for "CUT-20").
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.3/scratch/`.

## What was built (the claims to check)

- `MIRCuts.side(ofRow:upper:lp:)` (one side of a row as a base, from `mirBases`), `MIRCuts.coefficient(of:in:)` (binary search), and `MIRCuts.partner(for:in:used:x:lp:)`.
- A row qualifies by the one side in whose `≤` form the column's coefficient has the sign opposite to the base's: the upper side where the row's entry has the other sign than `a_base`, the lower side where it has the same. That side must exist and be tight (`isTight`). Fewest stored nonzero entries first; among equal counts the lower row.
- **The multiplier is not the quotient to nearest.** It is `|a_base| / |a_row|` rounded to a side: with the stored multiplier the column keeps a residue `δ = a_base + multiplier·a_side`, which `aggregate` (step 4, not yet built in this step's files) drops for a price taken from a bound of the column: the lower bound pays for δ ≥ 0, the upper for δ ≤ 0. So the quotient is rounded so that δ has the sign of a bound the column has, the lower one where it has both: `downward = (a_base > 0) == hasLower` with `MIRCuts.quotientDownward` / `Tableau.quotientUpward`; to nearest on a free column. Theorems `S5a_residue_sign` to `S5d_residue_sign`, `A3_positive_iff`, `A4_one_side`.
- A multiplier that is not finite or not above 0 gives no partner for that row.
- Tests under `// MARK: CUT-21.3`: the row's test and three more.

## What I want from you

- **The side.** For each combination of the sign of `a_base`, the sign of the row's entry and the kind of row (≤, ≥, =, ranged): is the side chosen the one whose `≤` form cancels with a multiplier above 0, and is `nil` returned where the row has no such side? `A3_positive_iff`, `A4_one_side`: do they say what the doc cites them for?
- **The rounding of the multiplier.** For each of the four cases (sign of `a_base` × which bound the column has) say in exact fractions which sign the residue `a_base + multiplier·a_side` has with the stored multiplier, and check it against `S5a` to `S5d` and against what step 4's doc (in the group's later files, not in this step's: the claim is "lower bound pays for δ ≥ 0, upper for δ ≤ 0") needs. Inputs of your own: quotients that are doubles, that round up, that round down, subnormal quotients, overflow, `quotientDownward` stepping down "without asking". Could the stored multiplier be 0 or negative and still be returned?
- "Fewest entries first": `side.columns.count` counts stored nonzero finite entries; ties to the lower row (my addition). The scan is over the column's entries in `lp.a`: can a row appear twice, can the row index be out of order, does `used` do what it says?
- Tightness of the candidate side at `x` uses step 1's `isTight` (one-sided): a candidate that `x` violates qualifies. Sound (validity does not depend on it)? Sensible?
- The tests: which mutants survive (the side chosen by the entry's sign alone, the lower side for both, `used` ignored, tightness ignored, most entries first, ties to the higher row, the multiplier to nearest, the rounding direction swapped for one sign of `a_base`, `hasLower` replaced by `hasUpper`)? Check the arithmetic of `theMultiplierIsRoundedToTheSideTheBoundPays` in exact fractions.

Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about 10 minutes. Return the report as your final message.
