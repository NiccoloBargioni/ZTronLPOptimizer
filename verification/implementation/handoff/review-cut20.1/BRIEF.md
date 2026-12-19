# Review of step CUT-20.1

You are the code reviewer that the specification names for this step: one read, read-only on
the project. The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group CUT-20 of
`SPECIFICATION-v0.2.md` builds the mixed-integer rounding (MIR) cut of one base inequality,
§6.10 steps 2 to 5, on top of group CUT-19 (the base inequality of a row and its bound
substitution: `MIRBase`, `ContinuousSubstitution`, `SubstitutedRow` in the same file). Nothing
is called from the search yet (the aggregation of rows is CUT-21, the separator CUT-22).

## The row

**CUT-20.1**: `relaxed(_ row: SubstitutedRow) -> RelaxedRow` (§6.10 step 2): continuous terms with c′ ≥ 0 are dropped; the others form s with weights −c′; integer terms and b′ are unchanged. Done when: `nonnegativeContinuousTermsAreDropped` (filter `MIRCutTests`): `2x̄ + 3t₁ − 4t₂ ≤ 5` keeps `2x̄` and the weight 4 on t₂; at 1,000 random nonnegative points the relaxed row holds wherever the row does.

Design: §6.10 of the specification, lines 1831 to 1872 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (read
it). A substituted row is `Σ a′_j·x̄_j + Σ c′_j·t_j ≤ b′` with every x̄ an integer ≥ 0 and
every t ≥ 0 at the points of the problem.

## Where things are

- **The diff**: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.1/step.diff` (this step alone).
- **The files after the step**: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.1/after/` (frozen copies, same relative paths), and before
  it in `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.1/before/`. Read these, not the project checkout, which moves on. What is under review: the block `// MARK: - CUT-20.1` of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, what the diff changes elsewhere, and the section `// MARK: CUT-20.1` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`.
- **The proofs** the code cites: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.1/MIRRounding.lean` (Lean 4, core only, compiled clean by
  me with no `sorry` and the three standard axioms: sections R relaxation, M the rounding, D
  the divisor and directed rounding, K complementation, U the way back, T tolerances) and
  `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.1/MIRSubstitution.lean` (CUT-19). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `quotientUpward`, `addProduct`, `renormalized`), `Cut.swift`, `Cuts.swift`,
  `CutPool.swift`, `Sources/ZTronLPBranchAndBound/Constants.swift`, and
  `verification/implementation/NOTES.md` from line 7029 (what CUT-19 hands over).
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.1/scratch/`.

## What was built (the claims to check)

- `struct RelaxedRow` (integer terms as the substituted row has them, `slackTerms` with `column`, `weight = −c′`, `kind`, and `rhs`) and `MIRCuts.relaxed`. A term stays when "not `c′ ≥ 0`": so a NaN coefficient stays as a NaN weight (the later rounding gives no row for it), and ±0 is dropped. Nothing is computed.
- Tests under `// MARK: CUT-20.1`: the row's test (the 1,000 points are multiples of 1/8 so that every sum is exact, and the test also counts points of the relaxed row alone) and `whatTheRelaxationKeeps`.

## What I want from you

- Is anything of validity lost or assumed (the sign test, NaN, ±0, infinite coefficients)? Is `R2_relax` the claim the code needs, and does the doc cite it truly?
- Does `RelaxedRow` carry what the later steps need (the kind of each slack term for the way back, the integer terms' `complemented` and `upper`)?
- The tests: which mutants survive (`>` for `>=`, the weight not negated, the order reversed, the kind lost, `rhs` changed)? Is the row's "1,000 random nonnegative points" honestly met by points on a grid of 1/8?

Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about 10 minutes. Return the report as your final message.
