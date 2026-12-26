# REPORT: MILPReduction.lean (group MPR-01, `Presolve.Mode.reduceMILP`)

File: /private/tmp/claude-501/s/642156962994/scratchpad/mpr01/lean/MILPReduction.lean
(1196 lines, no imports). Compiled only with
`~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean MILPReduction.lean`: exit code 0, no
errors, no warnings. No `sorry`, `axiom` or `native_decide`. All 26 `#print axioms` lines show
only propext, Classical.choice and Quot.sound (`set_continuous` shows only propext and Quot.sound).

## 1. What was refuted

None of G1 to G5 turned out false as worded. The three statements the brief predicted to be
false are false, each shown by a concrete problem proved in the file:

- **G2 (e), P6 on an integer column:** `p6_integer_counterexample`. The problem is
  `2·x₀ + x₁ = 1`, with x₀ a free integer column and x₁ integer in [0, 1], minimising x₁.
  Every hypothesis of P6 holds except j ∉ I.
  - The reduced problem's mixed-integer optimum is z = 0, at cost 0.
  - Its expansion sets x₀ = v(z) = 1/2, which is not a mixed-integer point of P.
  - P's true optimum is (0, 1), at cost 1.
  - Every mixed-integer point of P costs more than the reduced optimum plus K.
- **G3, P8 with both columns integer:** `p8_both_integer_counterexample`. Here x₀ and x₁ are
  integers in [0, 1] and λ = 3, with row `x₀ + 3x₁ ≤ 2` and objective min `−x₀ − 3x₁`.
  - P8's hypotheses hold (column, cost and range [0, 4]).
  - I chose the merged column as **integer** in [0, 4]. The merged optimum is w = 2, at cost −2.
  - No integral pair from the two boxes splits 2.
  - P's optimum is (1, 0), at cost −1, and every mixed-integer point of P costs more than −2.
- **G3, one integer and one continuous column:** `p8_mixed_counterexample`. Here x₀ is
  integer in [0, 1], x₁ is continuous in [0, 1/4], λ = 1, with row `x₀ + x₁ ≤ 1/2` and
  objective min `−x₀ − x₁`.
  - I chose the merged column as **continuous** in [0, 5/4]. The merged optimum is w = 1/2, at
    cost −1/2.
  - No pair with x₀ integral splits 1/2.
  - P's optimum is (0, 1/4), at cost −1/4, and every mixed-integer point of P costs more than
    −1/2.

Three hypotheses are carried into the theorems. None of them bends a statement:

- **Concrete P8 split (`p8_expands_pos`):** needs lj ≤ uj and lk ≤ uk, as
  `DuplicateColumnsMerge.hB_pos` does.
- **Integer sets:** P6 and P8 share one integer set I between P and the reduced problem. The
  counterexamples of G3 give the merged problem its own integer set, as the brief allows.
- **G2 (b):** needs no hypothesis on the bounds of column j.

## 2. Headline theorems

The modelling follows the brief. A removed row has both sides set to `none`. A removed column
has zero entries and zero cost, with bounds `none`. The expansion is `setv`.

**G1**
- `g1_same_relaxation`: if Feasible P and Feasible Q agree on every x and Q.c = P.c, then for
  every I, x: `MFeasible P I x ↔ MFeasible Q I x` and `MOptimal P I x ↔ MOptimal Q I x`.
- `g1_relax_rows`: applies G1 to sides that are redundant over P's box and get freed (P2 as
  removal, or an empty row whose sides hold 0), through `RelaxRows`.

**Workhorse**
- `expands_of_back_and_forth`: two conditions are assumed.
  - Back: E sends Q's mixed-integer points to P's, with `obj P (E z) = obj Q z + K`.
  - Forward: every mixed-integer point x of P has a mixed-integer point y of Q with
    `obj Q y + K ≤ obj P x`.

  Then:
  - `Expands P Q IP IQ E`, meaning E sends mixed-integer points to mixed-integer points and
    mixed-integer optima to mixed-integer optima.
  - P and Q have mixed-integer optima together, and mixed-integer points together.

**G2 (P6)**

The reduced problem is `elimP6 P i j`: row i freed; column j zeroed in every row and freed;
costs `c_k − c_j·A_ik/A_ij`, which is 0 at k = j (`elimP6_c_self`). The value given back is
`v6 P i j b z = (b − Σ_{k≠j} A_ik z_k)/A_ij`. The hypotheses `P6Hyp` are: row i is an
equality at b, A_ij ≠ 0, A_rj = 0 for r ≠ i, and j ∉ I.

- (a) `p6_back_free`: column j free and `MFeasible Q I z` ⇒ `MFeasible P I (setv z j (v6 z))`,
  with `obj P (…) = obj Q z + c_j·b/A_ij`. The general core, assuming only that v(z) lies in
  column j's bounds, is `p6_back`.
- (b) `p6_fwd`: `MFeasible P I x` ⇒ `MFeasible Q I x`, with `obj P x = obj Q x + c_j·b/A_ij`.
- (c) `p6_expands_free`: the expansion sends reduced mixed-integer optima (and points) to P's.
  P has a mixed-integer optimum iff Q has one, and a mixed-integer point iff Q has one.
- (d) The same conclusions as (c) for the implied free column, under any of three hypotheses
  that v(z) lies in column j's bounds:
  - `p6_expands_of_implied`: for every mixed-integer point z of Q (the weakest form).
  - `p6_expands_implied_feasible`: for every z that satisfies Q's rows and box.
  - `p6_expands_implied_box`: for every z in Q's box alone. This is the exact (τ = 0) form
    that ImpliedFreeColumns.lean reads.
- (e) `p6_integer_counterexample`: see section 1.

**G3 (P8)**

The merged problem is `mergeP8 P j k lo hi`: column k zeroed (entries and cost) and freed;
column j gets the merged bounds `lo`, `hi`. The expansion `expandP8 j k sp` sets
`(x_j, x_k) = sp(z_j)`. The hypotheses `P8Hyp` are:
- j ≠ k, `A_rk = λ·A_rj`, `c_k = λ·c_j`, j ∉ I and k ∉ I;
- (A) the range condition: the merged bounds contain `a + λb` for every a, b in the two boxes;
- (B) the split condition: `sp` stays in both boxes and recomposes w.

Theorems:
- `p8_expands`: `Expands P Q I I (expandP8 j k sp)`, and P and Q have optima together and
  points together. The cost shift is K = 0. The other columns, integer or not, are untouched.
- `p8_expands_pos`: the same for λ > 0 with four finite bounds, merged bounds
  [lj + λlk, uj + λuk], and the split of `DuplicateColumnsMerge.hB_pos` (`splitPos`).
- `p8_both_integer_counterexample` and `p8_mixed_counterexample`: see section 1.

**G4**
- (a) `fixed_fractional_no_mfeasible`: j ∈ I, both bounds `some v`, and v not an integer ⇒
  `¬ ∃ x, MFeasible P I x`.
- (b) `snap_act_bound`: if `|v − w| ≤ τ` with w an integer, then
  `|act P (setv x j w) i − act P (setv x j v) i| ≤ |A_ij|·τ`.
- (b) `snap_obj_bound`: the same for the objective, with `|c_j|·τ`.
- (c) `snap_row_miss`: let x be feasible for `fixAt P j w` (P with column j fixed at w). Then
  `setv x j v` lies in the box of `fixAt P j v`, and on each row
  `rl_i − |A_ij|τ ≤ act ≤ ru_i + |A_ij|τ`.

**G5**
- `expands_trans`: `Expands P Q₁ E₁` and `Expands Q₁ Q₂ E₂` ⇒ `Expands P Q₂ (E₁ ∘ E₂)`.
- `opt_exists_trans`: the existence equivalences compose along the chain.
- `expands_refl`: the identity expansion.
- `expansion_integral`: suppose a reduced point is integral on I, the entries that are not
  removed are kept, and every removed column of I gets an integer value. Then the expanded
  point is integral on I.
- `set_continuous`: setting a column outside I keeps integrality. The integer case is
  `set_integral`, copied from the repository.

**Cited from the repository, not proved again:**
- `SlackColumns.lean`: P5 beside integer columns (`continuous_slack_mfeasible`,
  `continuous_slack_optimal_extends`, `integer_slack_counterexample`).
- `BoundRulesAsBounds.lean`: P2, P3 and P4 as bound changes keep the mixed-integer optimum,
  and where they stop.
- `DominatedColumns.lean`.

## 3. What is not proved

- **G1 rule instances:** G1 is proved in its general form, and for P2 and empty rows through
  `RelaxRows`. Its hypothesis ("same relaxation feasible set") is not proved here for:
  - P7 (duplicate rows);
  - a singleton row turned into a bound.

  For those two, the hypothesis rests on the LP proofs (`DuplicateRows.lean`).
- **G2 (d), the τ link:** not linked to the `minAct`/`maxAct` test with a tolerance τ > 0 in
  ImpliedFreeColumns.lean. The hypothesis is stated in its exact form, over the box or over
  the feasible set.
- **G3 for λ < 0:** no concrete corollary. `p8_expands` covers it, given any split that meets
  (A) and (B).
- **The merged bounds when one is absent:** they are parameters of `p8_expands` and not
  computed. `p8_expands_pos` covers only four finite bounds.
- **Duals and bases:** postsolve is primal only, and nothing is said about duals or bases.

## 4. compile.txt, last 15 lines

```
'MILPReduction.p6_expands_free' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.p6_expands_implied_feasible' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.p6_expands_implied_box' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.p6_integer_counterexample' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.fixed_fractional_no_mfeasible' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.snap_act_bound' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.snap_obj_bound' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.snap_row_miss' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.p8_back' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.p8_fwd' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.p8_expands' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.p8_expands_pos' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.p8_both_integer_counterexample' depends on axioms: [propext, Classical.choice, Quot.sound]
'MILPReduction.p8_mixed_counterexample' depends on axioms: [propext, Classical.choice, Quot.sound]
exit code: 0
```

## 5. Size and clock

- **Lines:** 1196 in MILPReduction.lean.
- **Clock:** started 01:48 CET and finished about 01:58 CET, roughly 10 minutes against the
  15-minute aim.
- **Writes:** nothing outside the lean folder, and no git command.
- **Other files:** PROGRESS.md and compile.txt are in the same folder.
