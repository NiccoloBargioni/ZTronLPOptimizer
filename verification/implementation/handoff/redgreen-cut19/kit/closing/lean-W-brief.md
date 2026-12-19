# Lean round 2 for group CUT-19: a stored row that is implied by its base (section W)

You add one section, `W`, to an existing Lean 4 file, proving or refuting the statements below in
exact arithmetic over `Rat`. Nothing else: no Swift, no review, no edits outside your work folder.

## Rules

- Work folder (write only here): `/private/tmp/claude-501/s/102467468737/scratchpad/lean2/`.
  The file is `MIRSubstitution.lean` there (a copy of the repository's
  `verification/lean/MIRSubstitution.lean`: 32 theorems, sections B, V, C, I, S, O, compiling
  clean). **Change nothing that is in it** except: add section `W` after section `S` and before
  section `O` (or at the end of the namespace, before the `#print axioms` lines), add one line
  to the "Sections:" sentence of the header, and add the new `#print axioms` lines at the end.
- The repository `/Users/admin/Documents/ZTronLPOptimizer` is read-only for you. For the house
  style of the accounting you may read `verification/lean/CutAccounting.lean` (`qabs`,
  `step_invariant`, `A1_entry`); do not import it, the file stays self-contained (copy a helper
  if you need one, and say so in a comment, as the file does for `lsum`).
- Core Lean only. **Mathlib is not installed; do not import it and do not download anything.**
- Compile with this binary and no other:
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean MIRSubstitution.lean`
  **Do not call `lean`, `lake` or `elan`** (the launcher downloads a toolchain).
- `#print axioms` for every new theorem; only `propext`, `Classical.choice`, `Quot.sound` are
  acceptable. No `sorry`, no `axiom`, no `native_decide` (concrete numbers by `decide +kernel`
  or by `grind`/`omega`-style arithmetic, as the file does).
- **Prove or refute, never weaken silently.** If a statement is false as worded, prove its
  negation or a counterexample under the same name with the suffix `_refuted`, and then prove
  the nearest true statement under a new name. If you change a hypothesis, say so in the
  theorem's doc comment and in your report.
- Budget: about 10 minutes. If a statement resists after two attempts, leave it out, and list
  it in the report as "not proved" with what you tried.
- Your final message is the report (do not write a report file): a table, one line per label
  below: proved as stated / proved in a changed form (the change) / refuted (the
  counterexample) / not proved. Then the exact compile command you ran and its full output.

## Why (the finding this answers)

The substituted row `Σ a′_j·x̄_j + Σ c′_j·t_j ≤ b′` is, in exact arithmetic, the base inequality
(theorem `S3_slack_kept`). The code computed `b′ = b − Σ a_j·bound_j` and the coefficient of a
binary `g = own + Σ a_j·U_j` in doubles, each operation rounded to nearest. A review found a row
where that makes the stored row **stronger** than the base. The repair: the stored right-hand
side is never below the exact one, and the stored coefficient of a binary is never above the
exact one (the binary is at least 0). Section W states why that is enough, and the example.

The repaired code holds each such sum to second order as `(high, low, error)` with the invariant
`|S − (high + low)| ≤ error` (proved elsewhere: `CutAccounting.lean`), and stores a number `r`
with `high + low + error ≤ r` for a right-hand side, `r ≤ high + low − error` for a coefficient.

## Statements (section W)

Use the names given. Where a statement is about lists, use the file's `lsum`.

- **W1_weaker_side.** `lhs ≤ b → b ≤ b' → lhs ≤ b'`.
- **W2_coefficient_down.** `g' ≤ g → 0 ≤ y → g' * y ≤ g * y`.
- **W2_needs_nonneg_y.** A counterexample: there are `g' ≤ g` and `y < 0` with `g' * y > g * y`
  (so the direction is right only for a variable that is at least 0).
- **W3_side_from_accounting.** For rationals `S high low err r`: from
  `S - (high + low) ≤ err`, `(high + low) - S ≤ err` and `high + low + err ≤ r` follows `S ≤ r`.
- **W3_coefficient_from_accounting.** With the same two hypotheses and `r ≤ high + low - err`
  follows `r ≤ S`.
- **W4_binaries_down.** For a list `ys` of binaries, each with an exact coefficient `g`, a stored
  one `g'` and a value `y`: if every element has `g' ≤ g` and `0 ≤ y`, then
  `lsum ys (fun k => k.g' * k.y) ≤ lsum ys (fun k => k.g * k.y)`. (Define a small structure.)
- **W5_stored_row_implied.** The row. Let `R` be the part of the left side that is stored
  exactly (the integer terms that gained nothing and every continuous term: a rational), `ys`
  as in W4, `b` the exact right-hand side and `b'` the stored one with `b ≤ b'`. If
  `R + lsum ys (fun k => k.g * k.y) ≤ b` then `R + lsum ys (fun k => k.g' * k.y) ≤ b'`.
  (With `S3_slack_kept` before it: where the base holds, the stored row holds.)
- **W6_complement_after.** Complementing a binary whose coefficient was stored, `ȳ = U − y`
  with the stored coefficient `g'`: `g' * y = g' * U - g' * ȳ`... state it as: for rationals
  `g' y U`, `g' * y - b = (-g') * (U - y) - (b - g' * U)` (the identity of `I2_complement` for
  the stored number: the second step starts from the stored row, not from the exact one), and
  hence, for `b ≤ b'` chosen at the second step with `b - g' * U ≤ b2'`:
  `g' * y + R ≤ b → (-g') * (U - y) + R ≤ b2'`.
- **W7_nearest_loses.** The review's example, in the exact values of the doubles. Let
  `a = 3602879701896397/36028797018963968` (the double 0.1),
  `b = 1351079888211149/4503599627370496` (the double 0.30000000000000004),
  `L = 6000000000000000`. The base is `a·z + a·x₁ − a·x₂ ≤ b`. With `x₁ = L + x̄₁`,
  `x₂ = L + x̄₂`, `z = z̄` the exact substituted row is `a·z̄ + a·x̄₁ − a·x̄₂ ≤ b` (the two products
  cancel). Prove: (i) the point `z = 3, x₁ = L, x₂ = L` satisfies the base; (ii) at
  `z̄ = 3, x̄₁ = 0, x̄₂ = 0` the row with the right-hand side `1/4` (what rounding to nearest
  stored) does **not** hold; (iii) with the right-hand side `b` it holds. So `1/4 < b` and the
  stored row removed a point of the base.
- **W8_cut_of_the_example.** The cut that §6.10 step 3 builds from the wrong side, as a concrete
  statement: with `δ = a`, `β = (1/4)/a` has floor 2 (prove `2 ≤ (1/4)/a` and `(1/4)/a < 3`),
  while `b/a` has floor 3 (prove `3 ≤ b/a` and `b/a < 4`). And the cut `z̄ + x̄₁ − x̄₂ ≤ 2` fails
  at the point of (i), which is `(3, 0, 0)`.

If a statement is ill-typed as I wrote it, state the nearest well-typed one and say what you
changed.
