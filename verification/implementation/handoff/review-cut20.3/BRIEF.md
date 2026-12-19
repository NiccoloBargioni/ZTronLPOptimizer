# Review of step CUT-20.3

You are the code reviewer that the specification names for this step: one read, read-only on
the project. The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group CUT-20 of
`SPECIFICATION-v0.2.md` builds the mixed-integer rounding (MIR) cut of one base inequality,
§6.10 steps 2 to 5, on top of group CUT-19 (the base inequality of a row and its bound
substitution: `MIRBase`, `ContinuousSubstitution`, `SubstitutedRow` in the same file). Nothing
is called from the search yet (the aggregation of rows is CUT-21, the separator CUT-22).

## The row

**CUT-20.3**: `divisors(_ r:at:) -> [Double]`: the distinct `abs(a′_j)` (equal to 1e-9 relative) of integer terms whose x̄* is strictly between 0 and its upper bound, largest x̄* first, at most 6. Done when: `theDivisorListIsBoundedAndOrdered`: 9 distinct eligible coefficients give the 6 with the largest x̄*; a term at a bound contributes none; equal coefficients appear once.

Design: §6.10 of the specification, lines 1831 to 1872 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (read
it). A substituted row is `Σ a′_j·x̄_j + Σ c′_j·t_j ≤ b′` with every x̄ an integer ≥ 0 and
every t ≥ 0 at the points of the problem.

## Where things are

- **The diff**: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.3/step.diff` (this step alone).
- **The files after the step**: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.3/after/` (frozen copies, same relative paths), and before
  it in `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.3/before/`. Read these, not the project checkout, which moves on. What is under review: the block `// MARK: - CUT-20.3` of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, what the diff changes elsewhere, and the section `// MARK: CUT-20.3` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`.
- **The proofs** the code cites: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.3/MIRRounding.lean` (Lean 4, core only, compiled clean by
  me with no `sorry` and the three standard axioms: sections R relaxation, M the rounding, D
  the divisor and directed rounding, K complementation, U the way back, T tolerances) and
  `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.3/MIRSubstitution.lean` (CUT-19). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `quotientUpward`, `addProduct`, `renormalized`), `Cut.swift`, `Cuts.swift`,
  `CutPool.swift`, `Sources/ZTronLPBranchAndBound/Constants.swift`, and
  `verification/implementation/NOTES.md` from line 7029 (what CUT-19 hands over).
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.3/scratch/`.

## What was built (the claims to check)

- `struct MIRPoint` (`integer`: x̄* per integer term, `slack`: t* per slack term) and `MIRCuts.divisors(_:at:)`. Eligible: `0 < x̄* < upper` by exact comparisons of doubles (no tolerance; `upper = +∞` needs `x̄* > 0` alone; a NaN is not eligible), coefficient not 0 and finite. Order: x̄* descending, ties by position. Distinct: within `1e-9·max` of a divisor already taken, the first taken is the number returned. At most 6.
- Registry entries `mirMaxDivisors`, `mirDivisorTolerance`.
- Tests under `// MARK: CUT-20.3`.

## What I want from you

- "Strictly between" by exact comparisons, with no tolerance: at a point from an LP solver a value of 1e-12 is noise; say what that costs (the row's letter is what is built).
- The order and its ties; the distinctness rule (relative to the larger, first taken wins, not transitive: is the doc's example right?); the cap.
- Infinite `upper`, NaN values, negative `upper`, coefficients 0 / infinite / NaN / subnormal: anything that crashes (the `sorted` comparator must be a strict weak order: is it, given the filter before it?) or returns a divisor that `mirRow` cannot take?
- The tests: which mutants survive (ascending order, the cap at 5 or 7, absolute tolerance, `<=` for `<` at either bound, the last of a group returned instead of the first, `abs` dropped)?

Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about 10 minutes. Return the report as your final message.
