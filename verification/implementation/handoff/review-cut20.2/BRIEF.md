# Review of step CUT-20.2

You are the code reviewer that the specification names for this step: one read, read-only on
the project. The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group CUT-20 of
`SPECIFICATION-v0.2.md` builds the mixed-integer rounding (MIR) cut of one base inequality,
§6.10 steps 2 to 5, on top of group CUT-19 (the base inequality of a row and its bound
substitution: `MIRBase`, `ContinuousSubstitution`, `SubstitutedRow` in the same file). Nothing
is called from the search yet (the aggregation of rows is CUT-21, the separator CUT-22).

## The row

**CUT-20.2**: `mirRow(_ r: RelaxedRow, delta:) -> MIRRow?` (step 3): β = b′/δ, f its fraction, `nil` unless 0.05 ≤ f ≤ 0.95; integer coefficient `⌊ā⌋ + max(0, f_j − f)/(1 − f)`; each s-term gets `−weight/(δ·(1 − f))`; right-hand side ⌊β⌋. Done when: `theFormulaMatchesTheWorkedExample`: `1.9x̄₁ + 2.25x̄₂ − s ≤ 3.75` with δ = 1 gives `1.6x̄₁ + 2x̄₂ − 4s ≤ 3` to 1e-12; b′ = 3.99 gives `nil`.

Design: §6.10 of the specification, lines 1831 to 1872 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (read
it). A substituted row is `Σ a′_j·x̄_j + Σ c′_j·t_j ≤ b′` with every x̄ an integer ≥ 0 and
every t ≥ 0 at the points of the problem.

## Where things are

- **The diff**: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.2/step.diff` (this step alone).
- **The files after the step**: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.2/after/` (frozen copies, same relative paths), and before
  it in `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.2/before/`. Read these, not the project checkout, which moves on. What is under review: the block `// MARK: - CUT-20.2` of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, what the diff changes elsewhere, and the section `// MARK: CUT-20.2` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`.
- **The proofs** the code cites: `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.2/MIRRounding.lean` (Lean 4, core only, compiled clean by
  me with no `sorry` and the three standard axioms: sections R relaxation, M the rounding, D
  the divisor and directed rounding, K complementation, U the way back, T tolerances) and
  `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.2/MIRSubstitution.lean` (CUT-19). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `quotientUpward`, `addProduct`, `renormalized`), `Cut.swift`, `Cuts.swift`,
  `CutPool.swift`, `Sources/ZTronLPBranchAndBound/Constants.swift`, and
  `verification/implementation/NOTES.md` from line 7029 (what CUT-19 hands over).
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `/private/tmp/claude-501/s/600476338267/scratchpad/review/20.2/scratch/`.

## What was built (the claims to check)

- `struct MIRRow`: the relaxed row's terms one for one, `integerTerms[p].coefficient = G_p`, `slackTerms[q].weight = ω_q` (the row holds `−ω·t`), `rhs = ⌊β⌋`. A coefficient of 0 stays a term.
- `MIRCuts.mirRow`. **Not the formula to nearest: every number is rounded to the side on which the stored row is implied by the relaxed row** (`D5_stored_cut_implied` of the Lean file): β̂ = b′/δ upward, `k = ⌊β̂⌋`, `f = β̂ − k` upward; per term â = a′/δ downward, `n = ⌊â⌋`, `g = â − n` downward; `G = n` where `g ≤ f`, else `n + (g − f)/(1 − f)` with the difference downward, `1 − f` upward, the quotient downward, the sum downward; a weight is `(w/δ)/(1 − f)` with both quotients upward and `1 − f` downward; `rhs = k`. The window 0.05 ≤ f ≤ 0.95 is read on the computed f.
- New helper `MIRCuts.quotientDownward(_:_:)` (mirror of `Tableau.quotientUpward`, in `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`, which you should read with `sumUpward`), and two private signed variants.
- Registry entries `mirMinFraction`, `mirMaxFraction` in `Constants.swift`.
- Tests under `// MARK: CUT-20.2`: the row's test; exact dyadic rows; the window and the refusals; `theStoredRowIsNotStrongerThanTheFormula` (seven witnesses whose expected numbers were computed in exact fractions of the doubles: on each the formula to nearest is on the wrong side); a fraction that is no double; `quotientDownward` on 2,000 pairs.

## What I want from you

- **The directions.** For each of the roundings listed above: is the stored number on the side `D5_stored_cut_implied` needs (`b/δ ≤ k + f`; `n + g ≤ a/δ`, `0 ≤ g < 1`; `G′ ≤ G(n, g, f)`; `ω′ ≥ (w/δ)/(1 − f)`)? Check in exact fractions on inputs of your own, including: a′ below 0; a′/δ an integer after rounding but not exactly; â in (−1, 0) and tiny; β̂ below 0; f at the ends of the window; δ very small or very large (overflow, underflow, subnormals); `−0.0`. Could `g` come out ≥ 1 or below 0, `f` below the exact fraction, `n` not an integer?
- **`quotientDownward`**: never above the exact quotient for every x ≥ 0, y > 0 (subnormal quotients, underflow to 0, the `smallestCertifiedProduct` rule, infinite and NaN operands)? Compare with `Tableau.quotientUpward`.
- **Does D5 say what the code needs?** Read its statement and those of D1 to D4 and M3. Anything the code relies on that no theorem covers (e.g. that `k = ⌊β̂⌋` rather than ⌊b′/δ⌋ is still sound; that x̄ are integers ≥ 0 is the caller's promise)?
- **The window on the computed f**, and what is refused that the row's letter would accept (3.95). The refusals: are any of them healthy rows?
- **What is given away**: is the doc's sentence on it true?
- The tests: which mutants survive (one direction flipped: f downward, g upward, a quotient to nearest, `1 − f` on the wrong side; `>=` for `>` in `g > f`; the window's ends exclusive)?

Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about 10 minutes. Return the report as your final message.
