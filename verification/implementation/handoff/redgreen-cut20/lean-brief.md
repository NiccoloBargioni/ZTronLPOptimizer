# Lean round for group CUT-20: the rounding formula, the divisor and complementation of the MIR cuts

You write one Lean 4 file that proves or refutes the statements below, in exact arithmetic
over `Rat`. Nothing else: no Swift, no review, no edits outside your work folder.

## Rules

- Work folder (write only here): `/private/tmp/claude-501/s/600476338267/scratchpad/lean-cut20/`.
  The file is `MIRRounding.lean`, namespace `MIRRounding`.
- The repository `/Users/admin/Documents/ZTronLPOptimizer` is read-only for you. Models of the
  house style to read first: `verification/lean/MIRSubstitution.lean` (the group before this
  one: lists and `lsum`, copied helpers, a header that states the setting, sections named by a
  letter) and `verification/lean/KnapsackRow.lean`. Copy the helpers you need (`lsum` and its
  lemmas); do not import another file.
- Core Lean only. **Mathlib is not installed; do not import it and do not download anything.**
- Compile with this binary and no other:
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean MIRRounding.lean`
  **Do not call `lean`, `lake` or `elan`** (the launcher downloads a toolchain).
- End the file with `#print axioms` for every theorem; only `propext`, `Classical.choice`,
  `Quot.sound` are acceptable. No `sorry`, no `axiom`.
- **Prove or refute, never weaken silently.** If a statement is false as worded, prove its
  negation or a counterexample under the same name with the suffix `_refuted`, and then prove
  the nearest true statement under a new name. If you change a hypothesis or state a quotient
  in multiplied form, say so in the theorem's doc comment and in your report.
- Division: where a statement divides by `1 − f` or by `δ` you may state it with the division
  (preferred) or multiplied out, whichever you can prove; say which.
- Budget: about 15 minutes. If a statement resists after two attempts, leave it out, and list
  it in the report as "not proved" with what you tried. Do not spend the budget on one item.
  The order of importance is M, D, U, K, R, T.
- Your final message is the report (the harness refuses a sub-agent's report file): a table,
  one line per label below: proved as stated / proved in a changed form (the change) /
  refuted (the counterexample) / not proved. Then the exact compile command you ran and its
  output (it should print only the axioms).

## The setting (SPECIFICATION-v0.2.md §6.10 steps 2 to 5, rows CUT-20.1 to CUT-20.6)

Group CUT-19 turned one side of a problem row into `Σ_j a_j·x̄_j + Σ_k c_k·t_k ≤ b` with every
`x̄_j` an integer that is at least 0 and every `t_k` a rational that is at least 0. CUT-20:

1. *Relaxation.* Terms with `c_k ≥ 0` are dropped; the others form `s = Σ (−c_k)·t_k ≥ 0`:
   `Σ a_j·x̄_j − s ≤ b`.
2. *Rounding, for a divisor δ > 0.* With `β = b/δ`, `f = β − ⌊β⌋`, `ā_j = a_j/δ`,
   `f_j = ā_j − ⌊ā_j⌋`:  `Σ (⌊ā_j⌋ + max(0, f_j − f)/(1 − f))·x̄_j − s/(δ·(1 − f)) ≤ ⌊β⌋`.
3. *In doubles* each number is computed rounded to the side that keeps the inequality implied.
4. *Complementation the other way:* a term `x̄` with range `R` is replaced by `x̄′ = R − x̄`.
5. *Back:* `x̄ = x − L` or `U − x`, `t = x − l`, `u − x` or `B·y − x` are put back.

Floors are not computed in the statements: an integer part and a fraction are given with
their defining properties (`β = k + f`, `k : Int`, `0 ≤ f`, `f < 1`).

Throughout, `G n g f` is the cut's coefficient of an integer term whose scaled coefficient is
`n + g` (`n : Int`, `0 ≤ g < 1`):

    def G (n : Int) (g f : Rat) : Rat := (n : Rat) + (if g ≤ f then 0 else (g - f) / (1 - f))

## Statements

### R: the relaxation (CUT-20.1)
- **R1** `0 ≤ c → 0 ≤ t → I + c·t + rest ≤ b → I + rest ≤ b`.
- **R2** over lists of pairs `(c, t)`: `P` with every `0 ≤ c` and `0 ≤ t`, `N` with every
  `c < 0` and `0 ≤ t`:
  `I + lsum P (c·t) + lsum N (c·t) ≤ b → I − lsum N ((−c)·t) ≤ b`, and `0 ≤ lsum N ((−c)·t)`.
- **R3** the row's example: `0 ≤ t1 → 2·x + 3·t1 − 4·t2 ≤ 5 → 2·x − 4·t2 ≤ 5`.
- **R4** not conversely: there are `x`, `0 ≤ t1`, `0 ≤ t2` with `2·x − 4·t2 ≤ 5` and
  `¬ (2·x + 3·t1 − 4·t2 ≤ 5)`.

### M: the rounding, exact (CUT-20.2)
- **M1** the basic inequality: `z k : Int`, `w f : Rat`, `0 ≤ w`, `0 ≤ f`, `f < 1`,
  `(z : Rat) − w ≤ k + f` → `(z : Rat) − w/(1 − f) ≤ k`.
- **M2** the coefficient: for `0 ≤ g`, `g < 1`, `0 ≤ f`, `f < 1`:
  (a) `(n : Rat) ≤ G n g f`; (b) `G n g f ≤ n + g`; (c) `g ≤ f → G n g f = n`;
  (d) `f < g → G n g f = (n + 1) − (1 − g)/(1 − f)`.
- **M3** the cut. Terms `T : List (Int × Rat × Int)`, each `(n, g, x)` with `0 ≤ g`, `g < 1`,
  `0 ≤ x`; `0 ≤ s`; `0 ≤ f`, `f < 1`; `k : Int`:
  `lsum T ((n + g)·x) − s ≤ k + f → lsum T (G n g f · x) − s/(1 − f) ≤ k`.
- **M4** the row's worked example: for integers `x1 x2 ≥ 0` and `0 ≤ s`:
  `19/10·x1 + 9/4·x2 − s ≤ 15/4 → 8/5·x1 + 2·x2 − 4·s ≤ 3`; and the numbers
  `G 1 (9/10) (3/4) = 8/5`, `G 2 (1/4) (3/4) = 2`, `1/(1 − 3/4) = 4`.
- **M5** it needs integers: there are rationals `x1 x2 ≥ 0`, `s ≥ 0` with the row of M4 true
  and its cut false.
- **M6** it needs `0 ≤ x` and `0 ≤ s`: (a) integers `x1 x2` with one below 0, `s = 0`, the row of
  M4 true and its cut false; (b) `x1 = x2 = 0` and an `s < 0` with the row true and the cut false.
- **M7** the cut is attained: the point `x1 = 2`, `x2 = 0`, `s = 1/20` satisfies the row of M4
  with equality and its cut with equality; so for every `ε > 0`,
  `(8/5 + ε)·2 + 2·0 − 4·(1/20) > 3` (a coefficient above the exact one, by however little,
  cuts off a point of the row).

### D: the divisor, and every number rounded to its safe side (CUT-20.2)
- **D1** `0 < δ → (A − s ≤ b ↔ A/δ − s/δ ≤ b/δ)`.
- **D2** a weaker row is implied. Integer terms `(a, a', x)` with `a' ≤ a` and `0 ≤ x`; slack
  terms `(w, w', t)` with `w ≤ w'` and `0 ≤ t`; `b ≤ b'`:
  `lsum I (a·x) − lsum S (w·t) ≤ b → lsum I (a'·x) − lsum S (w'·t) ≤ b'`.
- **D3** the coefficient as it is computed, each operation to its side: `0 ≤ f`, `f < 1`,
  `0 ≤ d'`, `d' ≤ g − f`, `1 − f ≤ m'`, `q' ≤ d'/m'`, `G' ≤ n + q'` →
  `G' ≤ n + (g − f)/(1 − f)`.
- **D4** the slack coefficient as it is computed: `0 < δ`, `0 ≤ w`, `w/δ ≤ q1`, `0 < m''`,
  `m'' ≤ 1 − f`, `f < 1`, `q1/m'' ≤ ω'` → `w/(δ·(1 − f)) ≤ ω'`.
- **D5** the stored cut is implied by the row. Integer terms `(a, n, g, G', x)`, slack terms
  `(w, ω', t)`; hypotheses: `0 < δ`; `k : Int`, `0 ≤ f`, `f < 1`, `b/δ ≤ k + f`; for each
  integer term `(n : Rat) + g ≤ a/δ`, `0 ≤ g`, `g < 1`, `G' ≤ G n g f`, `x : Int`, `0 ≤ x`; for
  each slack term `(w/δ)/(1 − f) ≤ ω'`, `0 ≤ w`, `0 ≤ t`:
  `lsum I (a·x) − lsum S (w·t) ≤ b → lsum I (G'·x) − lsum S (ω'·t) ≤ k`.
  (D1, D2, M3 and D2 again. If the whole resists, prove it for one integer term and one slack
  term and say so.)

### K: complementing the other way (CUT-20.5)
- **K1** `a·x = (−a)·(R − x) + a·R`; hence `a·x + rest ≤ b ↔ (−a)·(R − x) + rest ≤ b − a·R`.
- **K2** `x R : Int`, `0 ≤ x`, `x ≤ R` → `0 ≤ R − x ∧ R − x ≤ R`, and the cast
  `(R : Rat) − (x : Rat) = ((R − x : Int) : Rat)`.
- **K3** a range stored below the true one loses: there are integers `R' < R` and `x` with
  `0 ≤ x`, `x ≤ R` and `R' − x < 0`.
- **K4** twice is the row: `R − (R − x) = x` and `(b − a·R) − (−a)·R = b`.
- **K5** a coefficient that is a multiple of δ gives the same cut either way: for `m R : Int`:
  `m·x + C ≤ k ↔ (−m)·(R − x) + C ≤ k − m·R`.

### U: back to the structural columns (CUT-20.6)
- **U1** `G·(x − L) = G·x − G·L` and `G·(U − x) = (−G)·x + G·U`.
- **U2** a slack term `(−ω)·t`: `(−ω)·(x − l) = (−ω)·x + ω·l`; `(−ω)·(u − x) = ω·x − ω·u`;
  `(−ω)·(B·y − x) = ω·x + (−(ω·B))·y`.
- **U3** the cut has the same violation in both spaces. Lists `Sh`, `Co` of `(G, bound, x)`,
  `Lo`, `Up` of `(ω, bound, x)`, `V` of `(ω, B, y, x)`, and `ρ`:
  `lsum Sh (G·(x − L)) + lsum Co (G·(U − x)) − lsum Lo (ω·(x − l)) − lsum Up (ω·(u − x)) − lsum V (ω·(B·y − x)) − ρ`
  `= lsum Sh (G·x) − lsum Co (G·x) − lsum Lo (ω·x) + lsum Up (ω·x) + lsum V (ω·x − (ω·B)·y) − ρs`
  with `ρs = ρ + lsum Sh (G·L) − lsum Co (G·U) − lsum Lo (ω·l) + lsum Up (ω·u)`.
- **U4** as stored: `lhs + g·y ≤ ρs`, `g' ≤ g`, `0 ≤ y`, `ρs ≤ ρ'` → `lhs + g'·y ≤ ρ'`.
- **U5** the row's fixed-charge example.
  (a) directly: integers `y1 y2 y3` with `0 ≤ y_i ≤ 1`, rationals `x_i ≤ 2·y_i`,
  `5 ≤ x1 + x2 + x3` → `3 ≤ y1 + y2 + y3`.
  (b) its derivation, for all rationals: with `ȳ_i = 1 − y_i` and `t_i = 2·y_i − x_i`,
  `−x1 − x2 − x3 ≤ −5 ↔ 2·ȳ1 + 2·ȳ2 + 2·ȳ3 + t1 + t2 + t3 ≤ 1`; and
  `ȳ1 + ȳ2 + ȳ3 ≤ 0 ↔ 3 ≤ y1 + y2 + y3`.
  (c) the rounding with δ = 2: for integers `ȳ_i ≥ 0`: `2·ȳ1 + 2·ȳ2 + 2·ȳ3 ≤ 1 → ȳ1 + ȳ2 + ȳ3 ≤ 0`.
  (d) at `y_i = 5/6`: `3 − (5/6 + 5/6 + 5/6) = 1/2` and `(1/6 + 1/6 + 1/6) − 0 = 1/2`.

### T: points admitted with a tolerance (prove or refute; these describe findings)
- **T1** `0 < ax → ax·x + ay·y ≤ τ → −(τ/ax) ≤ (−ay/ax)·y − x`.
- **T2** the cut where the integers are exact, the distances are short by `E` and the row is
  missed by `τ`: `z k : Int`, `0 ≤ E`, `0 ≤ τ`, `−E ≤ w`, `0 ≤ f`, `f < 1`,
  `(z : Rat) − w ≤ k + f + τ` → `(z : Rat) − w/(1 − f) ≤ k + (E + τ)/(1 − f)`.
- **T3** and the plain cut fails there: there are `z k : Int`, `f` with `0 ≤ f < 1`, `E > 0`,
  `w = −E` with `(z : Rat) − w ≤ k + f` and `(z : Rat) − w/(1 − f) > k`.
