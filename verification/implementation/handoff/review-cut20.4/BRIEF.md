# Review of step CUT-20.4

You are the code reviewer that the specification names for this step: one read, read-only on
the project. The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group CUT-20 of
`SPECIFICATION-v0.2.md` builds the mixed-integer rounding (MIR) cut of one base inequality,
§6.10 steps 2 to 5, on top of group CUT-19 (the base inequality of a row and its bound
substitution: `MIRBase`, `ContinuousSubstitution`, `SubstitutedRow` in the same file). Nothing
is called from the search yet (the aggregation of rows is CUT-21, the separator CUT-22).

## The row

**CUT-20.4**: `bestMIRRow(_ r:at:) -> (row: MIRRow, delta: Double)?`: the efficacy (violation over norm, in the substituted space) for each divisor, then for the best one divided by 2, 4 and 8; the highest positive efficacy wins, ties to the larger δ. Done when: `halvingIsTried`: on a hand-built row where only δ/2 gives a violated cut, that cut is returned; a row with no violated cut returns `nil`.

Design: §6.10 of the specification, lines 1831 to 1872 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (read
it). A substituted row is `Σ a′_j·x̄_j + Σ c′_j·t_j ≤ b′` with every x̄ an integer ≥ 0 and
every t ≥ 0 at the points of the problem.

## Where things are

- **The diff**: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.4/step.diff` (this step alone).
- **The files after the step**: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.4/after/` (frozen copies, same relative paths), and before
  it in `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.4/before/`. Read these, not the project checkout, which moves on. What is under review: the block `// MARK: - CUT-20.4` of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, what the diff changes elsewhere, and the section `// MARK: CUT-20.4` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`.
- **The proofs** the code cites: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.4/MIRRounding.lean` (Lean 4, core only, compiled clean by
  me with no `sorry` and the three standard axioms: sections R relaxation, M the rounding, D
  the divisor and directed rounding, K complementation, U the way back, T tolerances) and
  `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.4/MIRSubstitution.lean` (CUT-19). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `quotientUpward`, `addProduct`, `renormalized`), `Cut.swift`, `Cuts.swift`,
  `CutPool.swift`, `Sources/ZTronLPBranchAndBound/Constants.swift`, and
  `verification/implementation/NOTES.md` from line 7029 (what CUT-19 hands over).
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.4/scratch/`.

## What was built (the claims to check)

- `MIRRow.violation(at:)` (`Σ G·x̄* − Σ ω·t* − rhs`) and `MIRRow.efficacy(at:)` (violation over `√(ΣG² + Σω²)`; `nil` where the norm is 0 or something is not finite), both to nearest: they choose among valid rows.
- `MIRCuts.bestMIRRow` (and `bestRounding`, the same with the efficacy). My readings, say if you read the row or §6.10 otherwise: (a) "the best one" of the list is the divisor whose row has the highest efficacy whatever its sign, among equal ones the larger δ; (b) its parts are `best/2`, `best/4`, `best/8` (each a division of the best divisor, not of each other's result), and a part replaces the holder only where strictly more efficacious; (c) the answer is returned only if its efficacy is above 0; (d) **where no divisor of the list gives a row, nothing is divided and the answer is `nil`**, though a part of a divisor could give a violated row (pinned by `whenNoDivisorGivesARowNothingIsHalved`).
- Registry entry `mirHalvings`.
- Tests under `// MARK: CUT-20.4`.

## What I want from you

- The four readings (a) to (d) above: is each the row and §6.10? Which is questionable?
- Ties: is "the larger δ" what the code does in the list and among the parts? Can a NaN efficacy, an efficacy of −0.0, or an infinite one slip through?
- `efficacy`: the norm (overflow, underflow of squares: a row with coefficients near 1e-170 has a norm of 0 and is refused; is that a healthy row lost?), the sign, the point's counts (preconditions: could a healthy caller trip one?).
- `first.delta / part`: exact but for underflow, as the doc says?
- The tests: do they pin each rule (a mutant that halves the wrong divisor, compounds the halvings, takes `>=` among the parts, returns a non-positive efficacy, skips the tie rule of the list)? Check the arithmetic of the comments of `halvingIsTried`, `theMostEfficaciousDivisorWins` and `amongEqualEfficaciesTheLargerDivisorWins` in exact fractions.

Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about 10 minutes. Return the report as your final message.
