# Lean round for group CUT-19: the base inequality and bound substitution of the MIR cuts

You write one Lean 4 file that proves or refutes the statements below, in exact arithmetic
over `Rat`. Nothing else: no Swift, no review, no edits outside your work folder.

## Rules

- Work folder (write only here): `/private/tmp/claude-501/s/102467468737/scratchpad/lean-cut19/`.
  The file is `MIRSubstitution.lean`, namespace `MIRSubstitution`.
- The repository `/Users/admin/Documents/ZTronLPOptimizer` is read-only for you. Models of the
  house style to read first: `verification/lean/KnapsackRow.lean` (lists and `lsum`, copied
  helpers, a header that states the setting) and `verification/lean/GomorySubstitution.lean`.
- Core Lean only. **Mathlib is not installed; do not import it and do not download anything.**
- Compile with this binary and no other: 
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean MIRSubstitution.lean`
  **Do not call `lean`, `lake` or `elan`** (the launcher downloads a toolchain).
- End the file with `#print axioms` for every theorem (or one per section's last theorem and a
  list); only `propext`, `Classical.choice`, `Quot.sound` are acceptable. No `sorry`, no `axiom`.
- **Prove or refute, never weaken silently.** If a statement is false as worded, prove its
  negation or a counterexample under the same name with the suffix `_refuted`, and then prove
  the nearest true statement under a new name. If you change a hypothesis, say so in the
  theorem's doc comment and in your report.
- Budget: about 12 minutes. If a statement resists after two attempts, leave it out, and list
  it in the report as "not proved" with what you tried. Do not spend the budget on one item.
- Your final message is the report (the harness refuses a sub-agent's report file): a table,
  one line per label below: proved as stated / proved in a changed form (the change) /
  refuted (the counterexample) / not proved. Then the exact compile command you ran and its
  output (it should print only the axioms).

## The setting (SPECIFICATION-v0.2.md §6.10, rows CUT-19.1 to CUT-19.6)

A base inequality `Σ_j a_j·x_j ≤ b` is one side of a problem row `rl ≤ Σ a_j·x_j ≤ ru`.
Each continuous column is replaced by its distance `t ≥ 0` from a bound, each integer column
by `x̄ ≥ 0`, an integer; the result `Σ a′_j·x̄_j + Σ c′_j·t_j ≤ b′` is the same inequality.
A test oracle then checks cuts on small mixed models by listing the integer assignments and
solving an LP over the continuous columns for each.

## Statements

### B: the bases (CUT-19.3)
- **B1** `rl ≤ S → S ≤ ru → S ≤ ru ∧ −S ≤ −rl` (the two bases of a ranged row hold where the row does).
- **B2** conversely `S ≤ ru → −S ≤ −rl → rl ≤ S ∧ S ≤ ru`.
- **B3** the row's example, for all rationals x, y: `1 ≤ x + 2y ∧ x + 2y ≤ 4 ↔ x + 2y ≤ 4 ∧ −x − 2y ≤ −1`.

### V: variable upper bounds read from a two-entry row (CUT-19.4)
The row is `ax·x + ay·y` with a side at 0; the bound read is `x ≤ u·y`, `u = −ay/ax`.
- **V1** `0 < ax → ax·x + ay·y ≤ 0 → x ≤ (−ay/ax)·y`.
- **V2** `ax < 0 → 0 ≤ ax·x + ay·y → x ≤ (−ay/ax)·y`.
- **V3** a bound rounded upward is still a bound: `u ≤ u' → 0 ≤ y → x ≤ u·y → x ≤ u'·y`.
- **V4** a bound rounded downward is not: there are `ax > 0`, `ay`, `x`, `y ∈ {0, 1}` and
  `u' < −ay/ax` with `ax·x + ay·y ≤ 0` and `u'·y < x`.
- **V5** the examples: `x − 5y ≤ 0 → x ≤ 5y`; `0 ≤ −2x + 8y → x ≤ 4y`.
- **V6** a side that is not 0 gives no such bound: there are `x`, `y` with `x − 5y ≤ 1`, `y = 0`,
  and for every `u`, `¬ (x ≤ u·y)`.
- **V7** V3 needs `0 ≤ y`: there are `u ≤ u'`, `y < 0`, `x ≤ u·y` with `u'·y < x`.

### C: one continuous term `a·x` (CUT-19.5)
- **C1** lower bound, `t = x − l`: `a·x = a·t + a·l`, and `l ≤ x ↔ 0 ≤ t`.
- **C2** upper bound, `t = u − x`: `a·x = (−a)·t + a·u`, and `x ≤ u ↔ 0 ≤ t`.
- **C3** variable upper bound, `t = U·y − x`: `a·x = (a·U)·y + (−a)·t`, and `x ≤ U·y ↔ 0 ≤ t`.
- **C4** with a rounded-up bound `U' ≥ U`, `0 ≤ y`, `x ≤ U·y`: `t' = U'·y − x` has `0 ≤ t'` and
  `a·x = (a·U')·y + (−a)·t'`.

### I: one integer term `a·x` (CUT-19.6)
The code shifts by an integer `L` at or below the lower bound `l` (it uses `⌊l⌋`) and
complements at an integer `U` at or above the upper bound `u` (it uses `⌈u⌉`). State these
with `L U : Int` and hypotheses `(L : Rat) ≤ l`, `u ≤ (U : Rat)`; `x = (n : Int)` cast to `Rat`.
- **I1** shift, `x̄ = x − L`: `a·x = a·x̄ + a·L`.
- **I2** complement, `x̄ = U − x`: `a·x = (−a)·x̄ + a·U`.
- **I3** `x̄` is an integer in both: `∃ m : Int, (n : Rat) − (L : Rat) = (m : Rat)`, and for `U − n`.
- **I4** `x̄ ≥ 0` at every integer point within a tolerance below 1 of the bound:
  `0 ≤ ε → ε < 1 → (L : Rat) ≤ l → l − ε ≤ (n : Rat) → 0 ≤ (n : Rat) − (L : Rat)`; and
  `u ≤ (U : Rat) → (n : Rat) ≤ u + ε → 0 ≤ (U : Rat) − (n : Rat)`.
- **I5** the bound itself, when it is not an integer, does not give an integer: there are an
  integer `n` and a rational `l ≤ n` with `(n : Rat) − l` equal to no integer.
- **I6** rounding the bound inward loses a point the tolerance admits: with `l = 3 + 1/10^10`,
  `ε = 1/10^9`, `n = 3`: `l − ε ≤ n`, `l ≤ 4`, `3 < l` (so the least integer at or above `l` is 4),
  and `(n : Rat) − 4 < 0`.
- **I7** the range of `x̄`: `l ≤ x → x ≤ u → L ≤ l → u ≤ U → 0 ≤ x − L ∧ x − L ≤ U − L ∧ 0 ≤ U − x ∧ U − x ≤ U − L`.
- **I8** the row's example, for all rationals x, y: `3x + 2y − 25/2 = (−3)·(4 − x) + 2·(y − 0) − 1/2`;
  hence `3x + 2y ≤ 25/2 ↔ (−3)·(4 − x) + 2·(y − 0) ≤ 1/2`.

### S: the whole row keeps its slack (CUT-19.6, test `substitutionPreservesTheSlack`)
Model the row as lists of terms, one list per kind, summed with a list sum as in
`KnapsackRow.lean`:
continuous at the lower bound `(a, l, x)`, continuous at the upper bound `(a, u, x)`,
continuous at a variable upper bound `(a, U, y, x)` (its `y` is an integer column of the
problem, whose coefficient gains `a·U`), integer shifted `(a, L, x)`, integer complemented
`(a, U, x)`.
- **S1** after the continuous substitution: `Σ a·x − b` over all terms equals
  `Σ_int a·x + Σ_lower a·(x − l) + Σ_upper (−a)·(u − x) + Σ_vub ((a·U)·y + (−a)·(U·y − x)) − b₁`
  with `b₁ = b − Σ_lower a·l − Σ_upper a·u`.
- **S2** after the integer substitution of a row `Σ_shift a·x + Σ_compl a·x + R ≤ b₁`
  (`R` the continuous part, untouched): `Σ a·x + R − b₁ = Σ_shift a·(x − L) + Σ_compl (−a)·(U − x) + R − b′`
  with `b′ = b₁ − Σ_shift a·L − Σ_compl a·U`.
- **S3** hence the base holds exactly where the substituted row does (an `↔`), and the two
  slacks `b − Σ a·x` and `b′ − Σ a′·x̄ − Σ c′·t` are equal.

### O: the mixed oracle (CUT-19.1, CUT-19.2)
`Z` the integer assignments, `W` the continuous parts, `F : Z → W → Prop` feasibility,
`g : Z → W → Rat` a linear function's value (the cut's `a·x`, or the objective).
`IsMin z m := (∃ w, F z w ∧ g z w = m) ∧ (∀ w, F z w → m ≤ g z w)`.
`Attains := ∀ z, (∃ w, F z w) → ∃ m, IsMin z m` (each feasible assignment's LP has an optimum).
- **O1** `Attains → ((∀ z w, F z w → β ≤ g z w) ↔ (∀ z m, IsMin z m → β − m ≤ 0))`:
  a cut `g ≥ β` is valid exactly when no assignment's violation `β − minimum` is positive.
- **O2** without `Attains` the direction from right to left fails (an assignment whose LP is
  unbounded): give `Z`, `W`, `F`, `g`, `β` with the right side true and the left false.
- **O3** the optimum by assignments: `Attains → F zs ws → (∀ z m, IsMin z m → g zs ws ≤ m) → ∀ z w, F z w → g zs ws ≤ g z w`.
- **O4** the example of row CUT-19.2. Feasible: `x ∈ {0, 1, 2, 3}` (an `Int` or `Nat`), `t : Rat`,
  `0 ≤ t ≤ 1`, `x + t ≤ 5/2`.
  (a) every feasible point has `−2 ≤ −x`, and (2, 0) is feasible with `−2 − (−2) = 0`: the worst violation of `−x ≥ −2` is 0;
  (b) (2, 1/2) is feasible with `−12/5 − (−2 − 1/2) = 1/10`, and every feasible point has
  `−12/5 − (−x − t) ≤ 1/10`: the worst violation of `−x − t ≥ −12/5` is 1/10;
  (c) no `t` is feasible with `x = 3`.
