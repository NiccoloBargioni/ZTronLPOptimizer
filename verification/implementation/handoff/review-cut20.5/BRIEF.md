# Review of step CUT-20.5

You are the code reviewer that the specification names for this step: one read, read-only on
the project. The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group CUT-20 of
`SPECIFICATION-v0.2.md` builds the mixed-integer rounding (MIR) cut of one base inequality,
§6.10 steps 2 to 5, on top of group CUT-19 (the base inequality of a row and its bound
substitution: `MIRBase`, `ContinuousSubstitution`, `SubstitutedRow` in the same file). Nothing
is called from the search yet (the aggregation of rows is CUT-21, the separator CUT-22).

## The row

**CUT-20.5**: Complementation pass (step 4): each integer term strictly between its bounds, in column order, is substituted the other way, and the change is kept when the efficacy of `bestMIRRow` rises by more than 1e-9. Done when: `complementingNeverLowersTheEfficacy` on 200 random rows (debug 50); on a hand-built row, flipping one named column raises the efficacy and is kept.

Design: §6.10 of the specification, lines 1831 to 1872 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (read
it). A substituted row is `Σ a′_j·x̄_j + Σ c′_j·t_j ≤ b′` with every x̄ an integer ≥ 0 and
every t ≥ 0 at the points of the problem.

## Where things are

- **The diff**: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.5/step.diff` (this step alone).
- **The files after the step**: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.5/after/` (frozen copies, same relative paths), and before
  it in `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.5/before/`. Read these, not the project checkout, which moves on. What is under review: the block `// MARK: - CUT-20.5` of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, what the diff changes elsewhere, and the section `// MARK: CUT-20.5` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`.
- **The proofs** the code cites: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.5/MIRRounding.lean` (Lean 4, core only, compiled clean by
  me with no `sorry` and the three standard axioms: sections R relaxation, M the rounding, D
  the divisor and directed rounding, K complementation, U the way back, T tolerances) and
  `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.5/MIRSubstitution.lean` (CUT-19). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `quotientUpward`, `addProduct`, `renormalized`), `Cut.swift`, `Cuts.swift`,
  `CutPool.swift`, `Sources/ZTronLPBranchAndBound/Constants.swift`, and
  `verification/implementation/NOTES.md` from line 7029 (what CUT-19 hands over).
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.5/scratch/`.

## What was built (the claims to check)

- `MIRCuts.complemented(_:term:at:)`: one integer term turned, `x̄ = R − x̄′` with R the term's `upper`: coefficient negated, `complemented` toggled, `rhs − a′·R` held with `Tableau.addProduct` and stored not below the exact value (the private `storedUpward` of CUT-19), the point's value `R − x̄*`. `nil` unless `0 ≤ upper < 2⁵³` (below 2⁵³ `upper` is the range `U − L` exactly; from there on it can be a double below the range, and x̄′ could be below 0: `K3_range_below_loses`).
- `MIRCuts.complementationPass(_:at:)`: terms in the row's order with `0 < x̄* < upper`; a change is kept when `bestRounding`'s efficacy rises by more than 1e-9 absolute over the one held (no rounding counts as 0); returns the row, the point and the best rounding after the pass.
- Registry entry `mirComplementationGain`.
- Tests under `// MARK: CUT-20.5`.

## What I want from you

- **Validity of a turned row**: K1, K2, K3 against the code. Is `upper < 2⁵³` enough for `upper` to be the exact range, given how CUT-19 computes it (`U − L` to nearest from integer-valued doubles)? `upper` of 0; a term whose `upper` is finite but whose problem bounds have moved; the right-hand side's rounding direction.
- **The pass**: the order ("column order" = the order of `integerTerms`); eligibility read on the current row and point; the comparison `candidate > held + 1e-9` with `nil` as 0 (so a row with no violated rounding can gain one: intended); termination and cost; can the efficacy returned be lower than `bestMIRRow`'s on the input (the row's property)?
- Is the result consistent: the row, the point and the rounding belong together; a term turned twice cannot happen?
- The tests: is `complementingNeverLowersTheEfficacy` able to fail (a pass that keeps every change, one that keeps changes that lower the efficacy, one that compares with `>=`, one that forgets to move the point)? Check the hand-built row's arithmetic in exact fractions.

Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about 10 minutes. Return the report as your final message.
