# Review of step CUT-21.1

You are the code reviewer that the specification names for this step: one read, read-only on
the project. The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group CUT-21 of
`SPECIFICATION-v0.2.md` builds the aggregation of rows for mixed-integer rounding (MIR) cuts,
§6.10 "Aggregation", on top of groups CUT-19 (the base inequality of a row, `MIRBase`, and its
bound substitution) and CUT-20 (the rounding, the divisors, complementation and
`mirCut(base:x:lp:vubs:)`), all in the same file. Nothing is called from the search yet (the
separator of the cut loop is CUT-22).

## The row

**CUT-21.1**: `startRows(lp:x:) -> [(row: Int, base: MIRBase)]`: bases tight at x* (slack ≤ 1e-6·max(1, abs(rhs)); both sides of an equality) that hold an integer column with a fractional x*, most fractional column first, ties to the lower row. Done when: `startRowsAreTightAndFractional` (filter `MIRCutTests`): a slack row and a row whose integer columns are all integral are left out; fractions 0.4, 0.5, 0.9 order as 0.5, 0.4, 0.9.

Design: §6.10 of the specification, lines 1831 to 1872 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (read
it; the paragraph "Aggregation" is the group's).

## Where things are

- **The diff**: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.1/step.diff` (this step alone).
- **The files after the step**: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.1/after/` (frozen copies, same relative paths), and before
  it in `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.1/before/`. Read these, not the project checkout, which moves on. What is under review: the block `// MARK: - CUT-21.1` at the end of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, what the diff changes elsewhere, and the section `// MARK: CUT-21.1` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`. The later steps of the group (CUT-21.2 on) are not in these
  files and not under review; where a claim below leans on one, it says so.
- **The proofs** the code cites: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.1/MIRAggregation.lean` (Lean 4, core only, compiled clean
  by me with no `sorry` and the three standard axioms: section A the aggregate in exact
  arithmetic, S the stored base in doubles, E the lot-sizing example), and CUT-19's and
  CUT-20's `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.1/MIRSubstitution.lean`, `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.1/MIRRounding.lean`. Read the statements you rely
  on; do not recompile.
- **The exact model** written before the code: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.1/aggregate-model.py` (fractions; it models
  `partner`'s multiplier and `aggregate`, and checks that the stored base is implied).
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `productUpward`, `quotientUpward`, `addProduct`, `renormalized`,
  `smallestCertifiedProduct`), `Cut.swift`, `GomorySeparation.swift` (the precedent for "most
  fractional first"), `Sources/ZTronLPCore/Model/CompiledLP.swift`, and
  `verification/implementation/NOTES.md` (what CUT-19 and CUT-20 hand over; search for "CUT-20").
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.1/scratch/`.

## What was built (the claims to check)

- `MIRCuts.slack(of:at:)` (`rhs − Σ a·x`, to nearest), `MIRCuts.isTight(_:at:)` (slack ≤ `rowTightness·max(1, |rhs|)`, one-sided: a violated side is tight), `MIRCuts.fractionality(_:)`, and `MIRCuts.startRows(lp:x:integer:)`.
- My readings, say where you read the row or §6.10 otherwise: (a) "fractional" is more than 1e-6 from the nearest integer (`mirMinFractionality`, the default of `Tolerances.integrality`; the row gives no number); (b) a base counts by its most fractional integer column; (c) "most fractional first, ties to the lower row" is decided on the distance counted in whole multiples of 1e-9 (`GomoryCuts.fractionSlack`, the precedent of the Gomory round in `GomorySeparation.swift`), so that 1.4 − 1 and 0.4 tie; of one row the upper side comes before the lower; (d) an extra parameter `integer:` (the flags, `nil` for the problem's), as `mirCut` has.
- Registry entries `mirRowTightness`, `mirMinFractionality` in `Sources/ZTronLPBranchAndBound/Constants.swift` (a file the group's line does not name).
- Tests under `// MARK: CUT-21.1`: the row's test and five more.

## What I want from you

- The four readings (a) to (d): is each the row and §6.10 ("starts from a tight row holding an integer column with a fractional value")? Which is questionable, and what does HiGHS or SCIP do there if you know it for certain?
- Tightness: one-sided, relative to `max(1, |rhs|)` alone (a row with huge terms and a small side), computed to nearest. Can a row that is tight for the LP solver (feasibility 1e-7 relative to what?) fail this, or a row with real slack pass? NaN and infinite values in `x`; a row with an entry that is not finite; an empty row; `rhs` infinite cannot occur (why?).
- The order: is the comparator a strict weak order for every input (`Int(...)` of the count: can it trap? a NaN?) and is the result deterministic? Is the count in units of 1e-9 a sound reading of "ties", and does the doc's example hold in doubles?
- The tests: which mutants survive (`<` for `<=` in the tightness, the `max(1, …)` dropped, `abs` dropped, two-sided tightness, `>=` for `>` in the fractionality, ascending order, ties to the higher row, lower side before upper, the count dropped, the integer flags ignored)? Check the arithmetic in the comments.

Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about 10 minutes. Return the report as your final message.
