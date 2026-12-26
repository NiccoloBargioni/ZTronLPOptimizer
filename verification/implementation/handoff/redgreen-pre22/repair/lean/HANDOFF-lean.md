# HANDOFF — Lean, PRE-22 repair (sections E and F), paused 2026-12-20 at the owner's word

## Files (folder /private/tmp/claude-501/s/894850763072/scratchpad/pre22/repair/lean)
- `BoundRulesAsBounds.lean` — the working file. **Unchanged** from the committed copy (1906 lines); nothing appended yet.
  Last compile actually run: on this unchanged file, `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean BoundRulesAsBounds.lean`, **exit 0**, 2.4 s. Axioms only propext / Classical.choice / Quot.sound.
- `BoundRulesAsBounds.orig.lean` — a byte copy of the file before any edit (backup; identical to the working file now).
- `base.out` — output of that baseline compile (the `#print axioms` lines).
- `sections_EF.stub.part` — a first stub only (qabs, LeastAt, GreatestAt, a broken `least_terms` with a placeholder). **Discard it.** The full draft of sections E and F was written out in the session but the write was interrupted by the stop; it is NOT on disk.
- `brief.md` — the brief.

## Status per theorem of the brief
None is in the file; none compiled. All are designed (below), not on disk:
- E1 `slack_below_step_forces_integer` — not started on disk (designed).
- E2 `slack_bounds_distance`, `negative_slack_no_point` (+ lower-side mirrors `_down`) — not started on disk.
- E3 `fixing_forced_integers_same_mfeasible` (+ `_keeps_opt`, "exactly those" form, lower mirror) — not started on disk.
- E4 `seen_plus_unseen_bounds_slack` — not started on disk.
- E5 `slack_equal_step_not_forced` — not started on disk.
- F1 `freed_sides_redundant_over_box_same_mfeasible` — not started on disk.
- F2 `dominated_fix_holds_with_freed_rows` (+ keeps-opt, sign form, mirror) — not started on disk.
- F3 `restoring_alone_is_not_enough` — not started on disk.
- F4 `point_within_tolerance_of_box_misses_freed_row` — not started on disk.

## Found false so far (by hand, not yet proved in Lean)
1. **E3 as worded is false** without a consistency hypothesis: the file's `badForcingLP` (row x ≤ 1, xl = 1 > xu = 0, x integer; β = 1, d = 0 < |1|) — P has no mixed-integer point, the problem fixed at β = 1 has x = 1. Same defect as B2. Correction: add `∀ j ∈ S, Within1 (xl j) (xu j) (β j)`. Planned counterexample theorem `fixing_forced_needs_consistent_bounds`.
2. **F2's conclusion (keeps the optimum) needs xl_j ≤ u_j**, not in the brief: the file's `badBoxLP` (no rows, xl = 1 > xu = 0, cost 0) with u = 0 meets every other hypothesis; P has no point, the problem fixed at 0 has the optimum x = 0. The per-point claim holds without it. Planned theorem `dominated_fix_needs_l_le_u`.
3. A gap to report (not a refutation): F2's hypothesis on F ("every point of B with x_j = u_j satisfies F") is over the box at the time of P4; the end check judges over the final box, which may be smaller. Planned extra theorem `end_check_keeps_opt` (KeepsOpt P (freeSides Q F) + every freed side redundant over Q's box ⇒ KeepsOpt P Q, via F1 + `keeps_opt_trans`), which is what makes the end check enough for an exact run.

## Design (to rewrite quickly)
- `qabs q := if q < 0 then -q else q`; lemmas `qabs_cases`, `qabs_neg`, `qabs_mul_of_nonneg`.
- `LeastAt P i β` = second conjunct of `ForcingUp`; `GreatestAt` = of `ForcingDown`. `least_terms`/`greatest_terms` = copies of `forcing_up_terms`/`forcing_down_terms` using only that conjunct (the originals take the whole `ForcingUp`).
- Vector cores: `core_term_le_slack` (sumN_ge_term + dot_sub_terms), `core_distance`, `core_slack_nonneg`, `core_forced_integer` (cases on sign of a; `nonneg_of_mul_nonneg_left` via `Rat.mul_eq_zero`; `lt_one_of_mul_lt_self`; `int_eq_zero_of_nonneg_lt_one` via `Rat.intCast_le_intCast` + omega). Lower side = negated row (`dot_neg_left`).
- `fixSet P S β` with `S : Fin n → Bool` (both bounds of S-columns set to β_j); `fix_set_same_mfeasible`; `SlackForced P I i β b j := I j ∧ A ≠ 0 ∧ β_j integer ∧ b − dot < qabs A`.
- E5: `stepLP a` (one integer column [0,1], row a·x ≤ a, cost −x), any a > 0; β = 0, d = a = |a|; x = 1 optimal (−1), fixed optimum 0, ¬KeepsOpt.
- F: `freeSides P FL FU` (Bool vectors), `relax_rows_free_sides` → `relax_same_mfeasible`. `RaiseSafe`/`LowerSafe` (row keeps holding when x_j moves), `raise_safe_of_signs`. F3: `f3LP l0 u0` (A = [10^6, 1], ru = 1000001, cost −x1, x0 ∈ [l0,u0], x1 ∈ [0,1]), final = `f3LP (1+5/10^8) (1+5/10^8)`, `noInt`; also (iv) original optimum (1,1) cost −1. F4: `tolLP` (A = 10^6, ru = 10^6, box [0,1]), point 1 + 9/10^8 violates by 9/100.

## Next step to resume
Write the sections from the design above into a part file, splice before `end BoundRulesAsBounds` (line 1764 of the working file), add `#print axioms` lines for each new theorem after the existing ones, compile with the 4.36.0 binary directly, fix, then write `compile.txt` and `REPORT-repair.md` (refutations 1 and 2 first).
