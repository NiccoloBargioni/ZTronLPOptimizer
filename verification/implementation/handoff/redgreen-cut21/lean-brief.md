# Lean round for group CUT-21: the aggregation of rows for the MIR cuts

You write one Lean 4 file that proves or refutes the statements below, in exact arithmetic
over `Rat`. Nothing else: no Swift, no review, no edits outside your work folder.

## Rules

- Work folder (write only here): `/private/tmp/claude-501/s/522799068946/scratchpad/lean-cut21/`.
  The file is `MIRAggregation.lean`, namespace `MIRAggregation`.
- The repository `/Users/admin/Documents/ZTronLPOptimizer` is read-only for you. Models of the
  house style to read first: `verification/lean/MIRRounding.lean` (the group before this one:
  lists and `lsum`, copied helpers, a header that states the setting, sections named by a
  letter, one doc comment a theorem) and `verification/lean/MIRSubstitution.lean`. Copy the
  helpers you need (`lsum` and its lemmas, `div_mul_cancel'`, `div_le_iff'`, …); do not import
  another file.
- Core Lean only. **Mathlib is not installed; do not import it and do not download anything.**
- Compile with this binary and no other:
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean MIRAggregation.lean`
  **Do not call `lean`, `lake` or `elan`** (the launcher downloads a toolchain).
- End the file with `#print axioms` for every theorem; only `propext`, `Classical.choice`,
  `Quot.sound` are acceptable. No `sorry`, no `axiom`.
- **Prove or refute, never weaken silently.** If a statement is false as worded, prove its
  negation or a counterexample under the same name with the suffix `_refuted`, and then prove
  the nearest true statement under a new name. If you change a hypothesis or state a quotient
  in multiplied form, say so in the theorem's doc comment and in your report.
- Budget: about 15 minutes. If a statement resists after two attempts, leave it out, and list
  it in the report as "not proved" with what you tried. Do not spend the budget on one item.
  The order of importance is S, A, E.
- Your final message is the report (the harness refuses a sub-agent's report file): a table,
  one line per label below: proved as stated / proved in a changed form (the change) /
  refuted (the counterexample) / not proved. Then the exact compile command you ran and its
  output (it should print only the axioms).

## The setting (SPECIFICATION-v0.2.md §6.10, "Aggregation"; rows CUT-21.1 to CUT-21.6)

A **base inequality** is `Σ_j a_j·x_j ≤ b` over the columns of a problem. A **row's side** is
one side of a problem row in the same form, `Σ_j r_j·x_j ≤ ρ`. The aggregation picks a
continuous column c that the base holds (`a_c ≠ 0`), a row that holds it (`r_c ≠ 0`) on the
side where `r_c` has the sign opposite to `a_c`, the multiplier `λ = −a_c / r_c > 0`, and
forms the base plus λ times the side, in which the column c has the coefficient 0:

    Σ_j (a_j + λ·r_j)·x_j ≤ b + λ·ρ.

**In doubles** the multiplier is a quotient that rounds, so with the multiplier as it is
stored (call it λ again) the column c keeps a residue `δ = a_c + λ·r_c`, small and not 0; and
each coefficient `c_j = a_j + λ·r_j` is stored as a double `ĉ_j` that can differ from it. The
code stores a base **without the column c** and with the `ĉ_j`, and pays for both on the
right-hand side from the bounds `l_j ≤ x_j ≤ u_j` of the columns (either can be missing):

- a coefficient that is a double exactly is stored as it is, for nothing;
- else, on a column with a lower bound, `ĉ ≤ c` (rounded downward) and the side is raised by
  at least `(c − ĉ)·(−l)` where that is above 0 (nothing where `l ≥ 0`);
- else, on a column with an upper bound, `ĉ ≥ c` and the side is raised by at least
  `(ĉ − c)·u` where that is above 0;
- the residue `δ·x_c` is dropped: for `δ ≥ 0` on a column with a lower bound the side is
  raised by at least `δ·(−l_c)` where that is above 0; for `δ ≤ 0` on a column with an upper
  bound by at least `(−δ)·u_c` where that is above 0;
- a column without the bound that is needed (a free column with a coefficient that is no
  double, or with a residue that is not 0) gives no base at all.

The multiplier is rounded to the side that gives the residue the sign the column's bound can
pay for (S5).

`lsum` is the list sum of the house style (`lsum xs f = Σ_{x ∈ xs} f x`).

## Statements

### A: the aggregate, exact (CUT-21.3, CUT-21.4)
- **A1** a combination with a multiplier that is at least 0 holds:
  `A ≤ b → R ≤ ρ → 0 ≤ λ → A + λ·R ≤ b + λ·ρ`.
- **A2** the multiplier cancels the column: `r ≠ 0 → a + (−a / r)·r = 0`.
- **A3** the multiplier is above 0 exactly where the two coefficients have opposite signs:
  `r ≠ 0 → a ≠ 0 → (0 < −a / r ↔ a·r < 0)`.
- **A4** an equality always qualifies, by one of its two sides and not by both: for `a ≠ 0`,
  `r ≠ 0`: `(0 < −a / r ∨ 0 < −a / (−r)) ∧ ¬ (0 < −a / r ∧ 0 < −a / (−r))`.
- **A5** the slack of the aggregate, term by term. For a list `T` of triples `(a, r, x)`:
  `(b + λ·ρ) − lsum T ((a + λ·r)·x) = (b − lsum T (a·x)) + λ·(ρ − lsum T (r·x))`.
- **A6** tight parts give a tight aggregate: with the hypotheses of A5,
  `b − lsum T (a·x) = 0 → ρ − lsum T (r·x) = 0 → (b + λ·ρ) − lsum T ((a + λ·r)·x) = 0`; and
  for `0 ≤ λ`: `b − lsum T (a·x) ≤ e1 → ρ − lsum T (r·x) ≤ e2 →
  (b + λ·ρ) − lsum T ((a + λ·r)·x) ≤ e1 + λ·e2`.
- **A7** the aggregate over lists holds where its parts do: `T` as in A5, `0 ≤ λ`:
  `lsum T (a·x) ≤ b → lsum T (r·x) ≤ ρ → lsum T ((a + λ·r)·x) ≤ b + λ·ρ`.

### S: the base as it is stored (CUT-21.4)
- **S1** a coefficient rounded downward on a column with a lower bound:
  `ĉ ≤ c → l ≤ x → (c − ĉ)·(−l) ≤ k → ĉ·x ≤ c·x + k`.
- **S2** a coefficient rounded upward on a column with an upper bound:
  `c ≤ ĉ → x ≤ u → (ĉ − c)·u ≤ k → ĉ·x ≤ c·x + k`.
- **S3** the price as it is computed, from an interval that holds the exact coefficient:
  (a) `D ≤ c → c ≤ U → U − D ≤ g → 0 ≤ m → −l ≤ m → (c − D)·(−l) ≤ g·m`;
  (b) `D ≤ c → c ≤ U → U − D ≤ g → 0 ≤ m → u ≤ m → (U − c)·u ≤ g·m`.
- **S4** the residue dropped:
  (a) `0 ≤ δ → l ≤ x → δ·(−l) ≤ k → 0 ≤ δ·x + k`;
  (b) `δ ≤ 0 → x ≤ u → (−δ)·u ≤ k → 0 ≤ δ·x + k`;
  (c) as computed from an interval, the sign known: `D ≤ δ → δ ≤ U → 0 ≤ D → 0 ≤ m → −l ≤ m →
  l ≤ x → 0 ≤ δ·x + U·m`; and `D ≤ δ → δ ≤ U → U ≤ 0 → 0 ≤ m → u ≤ m → x ≤ u →
  0 ≤ δ·x + (−D)·m`;
  (d) the sign not known, both bounds: `D ≤ δ → δ ≤ U → −D ≤ e → U ≤ e → l ≤ x → x ≤ u →
  −l ≤ m → u ≤ m → 0 ≤ δ·x + e·m`. (Prove or refute as worded: note that `0 ≤ e` and
  `0 ≤ m` are not among the hypotheses; if it is false without one of them, give the
  counterexample and prove it with the missing hypothesis, saying which.)
- **S5** the sign of the residue from the side the multiplier is rounded to:
  (a) `0 < a → r < 0 → λ ≤ a / (−r) → 0 ≤ a + λ·r`;
  (b) `a < 0 → 0 < r → (−a) / r ≤ λ → 0 ≤ a + λ·r`;
  (c) `0 < a → r < 0 → a / (−r) ≤ λ → a + λ·r ≤ 0`;
  (d) `a < 0 → 0 < r → λ ≤ (−a) / r → a + λ·r ≤ 0`.
- **S6** the stored base is implied (the main claim). A list `T` of terms `(c, ĉ, x, k)` with
  `ĉ·x ≤ c·x + k` for each; the residue `0 ≤ δ·xc + kc`;
  `lsum T (c·x) + δ·xc ≤ B` (the exact aggregate with the multiplier as stored);
  `B + lsum T k + kc ≤ B̂`. Then `lsum T (ĉ·x) ≤ B̂`.
- **S7** the whole step from the two parts: terms `(a, r, ĉ, x, k)` with
  `ĉ·x ≤ (a + λ·r)·x + k` for each; `0 ≤ λ`; `lsum T (a·x) + ac·xc ≤ b` (the base, the column c
  apart); `lsum T (r·x) + rc·xc ≤ ρ` (the side); `0 ≤ (ac + λ·rc)·xc + kc`;
  `b + λ·ρ + lsum T k + kc ≤ B̂`. Then `lsum T (ĉ·x) ≤ B̂`.
- **S8** a free column cannot pay: (a) a residue that is not 0 on a column without bounds
  cannot be dropped for any price: `δ ≠ 0 → ∀ K, ∃ x, δ·x + K < 0`;
  (b) a coefficient stored above the exact one on a column without an upper bound has no
  price: `c < ĉ → ∀ l k, ∃ x, l ≤ x ∧ ¬ (ĉ·x ≤ c·x + k)`;
  (c) and stored below it on a column without a lower bound: `ĉ < c → ∀ u k, ∃ x, x ≤ u ∧
  ¬ (ĉ·x ≤ c·x + k)`.
- **S9** to nearest is not enough (a witness that a base stored without the prices can cut
  off a point): there are rationals `c`, `ĉ` with `c < ĉ`, and `x ≥ 0`, `B` with `c·x ≤ B`
  and `¬ (ĉ·x ≤ B)`.

### E: the lot-sizing example (CUT-21.5): a cut that one row cannot give
One period: production `x ≥ 0`, stock coming in `s0 ≥ 0` and going out `s1 ≥ 0`, a set-up `y`
that is an integer with `0 ≤ y`, a capacity `M`, a demand `d` with `0 < d` and `d < M`. The
rows: `x − M·y ≤ 0` (the variable upper bound) and `s0 + x − s1 = d` (the balance).
- **E1** the aggregate: `x − M·y ≤ 0 → −s0 − x + s1 ≤ −d → −M·y − s0 + s1 ≤ −d`
  (the multiplier is 1, by A1; also state that the column x has the coefficient
  `1 + 1·(−1) = 0`).
- **E2** the cut, directly: `y : Int`, `0 ≤ y`, `0 ≤ s0`, `0 ≤ s1`, `0 < d`,
  `−M·y − s0 + s1 ≤ −d`, `d ≤ M` → `d ≤ s0 + d·y`.
- **E3** the numbers of the rounding with the divisor `δ = M`: for `0 < d`, `d < M`:
  `(−d) / M = −1 + (1 − d / M)` with `0 ≤ 1 − d / M` and `1 − d / M < 1`;
  and `1 / (M·(1 − (1 − d / M))) = 1 / d`. (So the formula of §6.10 step 3 gives
  `−ȳ − s0/d ≤ −1` for the shifted `ȳ = y`: say in the doc comment that this is E2's cut
  divided by d.)
- **E4** it is violated at the point of the relaxation `y = d / M`, `x = d`, `s0 = 0`,
  `s1 = 0`: both rows hold there (the first with equality) and `s0 + d·y < d`; the violation
  is `d − d·(d / M) = d·(1 − d / M)`, above 0.
- **E5** neither row alone gives it (with integer y, the bounds, `0 < d < M`):
  (a) a point of the first row, the bounds and the integrality that violates the cut:
  `y = 0`, `x = 0`, `s0 = 0`, `s1 = 0` has `x − M·y ≤ 0` and `¬ (d ≤ s0 + d·y)`;
  (b) a point of the balance, the bounds and the integrality that violates the cut:
  `y = 0`, `x = d`, `s0 = 0`, `s1 = 0` has `s0 + x − s1 = d` and `¬ (d ≤ s0 + d·y)`.
- **E6** two periods, two aggregations (prove or refute): integers `y1 y2` with `0 ≤ y1`,
  `0 ≤ y2`; `0 ≤ s0`, `0 ≤ s1`, `0 ≤ s2`, `0 ≤ x1`, `0 ≤ x2`; demands `0 < d1`, `0 < d2`;
  `x1 ≤ M·y1`, `x2 ≤ M·y2`, `s0 + x1 − s1 = d1`, `s1 + x2 − s2 = d2`, `d1 + d2 ≤ M`. Then
  `d1 + d2 ≤ s0 + (d1 + d2)·y1 + d2·y2`. (The (l, S) inequality of the two periods.)
