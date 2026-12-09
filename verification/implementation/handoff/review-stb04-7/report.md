# Review of STB-04.7 (Opus 5.5 · high, 2026-12-09)

Saved by the session from the reviewer's last message, as it came (the reviewer cannot write
files in the checkout). Read-only, no Swift. One agent: 226k tokens, 47 tool calls, 11.0
minutes. Started without asking, at the owner's word ("Run reviews without asking I'm afk").
What it was given: scratchpad copies of `refs/steps/STB-04.7` (`after/`), the three changed
files as they were at `refs/steps/STB-04.7.start-3845865285df` (`before/`), the three diffs, the
row, §4.3, the red and green runs, the traps of the notes of STB-04.6's review, and the two
probe files. Its two Python models are in `models/` beside this file. Paths in the report are
under `after/`; "Driver" is `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`.

What the session checked afterwards is in `NOTES.md`, "The review of STB-04.7".

---

Review of STB-04.7 (read-only; no swift run). Paths below are under `…/review-stb04-7/after/`; "Driver" means `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`. My two Python models are `models/c_example.py` and `models/c_kappa.py`.

## Findings, most serious first

**1. The loop moves basic values after `refine` has measured the vertex, and nothing measures them again. A degenerate basic value can end outside its bound by more than the tolerance.** Defect in the step's code (where the loop is placed); the placement itself is a question for the owner.
- Where: Driver:782 (E3), :770 (E2), :860 (end).
- Traced: at E3 the vertex is judged at strict tolerances (`primalInfeasibility` at about 1e-10), then `tol = entry` (:781) and `refineResidual()` (:782) runs. After that only `warnIfIllConditioned`, `conclude` and `makeOutcome` follow, and none of them reads x against bounds. `conclude` sets `primalFeasible = true` for `.optimal` without measuring (:1239).
- Computed, from the probe file (orders 6 to 14, variant p2m0): the loop moved x by more than 1e-7 (the default primal tolerance) in 40 of 72 runs. The largest moves were 7.43e-6 (order 13, equalityFree, dual), 6.42e-6 (order 14, equality, dual) and 3.29e-6 (order 10, equalityFree, dual). No basic value crossed only because none sat that close to a bound (pinf=0, boundExcess after the loop at most 2.86e-8).
- Computed, a 2×2 model (`c_kappa.py`; partial-pivoting LU in doubles, exact residual; not the engine's factorization):
  - B = [[1.3113825612459489, 0.7653535352582266], [1.3162673499331454, 0.7682044167338918]], κ∞ = 9.19e8.
  - b = [4.023735783078056, 4.0387238659979525].
  - x̂ = [1.9389661052972291, 1.935065793149577], residual 5.7e-16.
  - The exact vertex has x2 = 1.9350656648379854.
  - Make x2 degenerate with lower bound l2 = x̂2: the method and E3 see excess 0.
  - The calls return 5.7e-16 and 1.8e-16 (two calls). x2 ends at l2 − 1.283e-7, which is above the 1e-7 tolerance.
- What the caller gets in that case:
  - `Simplex.unscaledViolation` allows 1e-7·max(1,|x|) = 1.94e-7, so it is not caught.
  - The answer is "optimal" with `violation.bounds` going from 0 to 1.28e-7. There is no column-bound warning (only rows above 1e-6 are warned); there is only the ill-conditioning warning (κ·ε·10 > 1e-7).
  - With a larger κ (`c_example.py`) the move is 4.8e-4. Then `Simplex.swift:318` triggers the unscaled second run, which loops again, and `resolved` may return that run's answer or a numerical failure where the solve used to say "optimal".
- When it cannot happen: a value crosses only if |δ_k| > tol − excess_k for some basic k. Since |δ_k| ≤ ‖e_kᵀB⁻¹‖₁·‖r‖∞ and ‖r‖ is about ε·(row terms), none exists when κ·ε·|x| is below the margin (roughly κ < 4.5e8 at unit scale).
- What I would do: put to the owner the not-built p1m0 placement (correct before the vertex is measured) or a bound measurement after the loop, and add the 2×2 as a red test.

**2. The record measure gets worse even in the step's own model, and the infeasible model loses its only warning.** Question for the owner.
- Where: `Tests/ZTronLPSimplexTests/RefinementTests.swift:678`; `RoundingFloorWarningTests.swift:528-552`.
- Computed: the model asks x − y ≥ 1e-15 with x ≤ 1 ≤ y; no point satisfies it. `Violation` goes from (bounds 8.9e-16, rows 1.5e-4) to (1.1e-15, 0).
  - By the larger of the two numbers this is better: rows improve by 1.5e-4.
  - The bound excess is 1 ulp worse: the loop pushed a basic column further outside its bound, which is finding 1 at ulp scale.
  - The model has no feasible point, and the row warning was the only sign of that. After the step it is "optimal" with no warning at all.

**3. The finding test reports a change of one ulp, below the floor.** Test gap / question for the owner.
- Where: RefinementTests.swift:720-738.
- Computed: 6.492584248007915e-13 − 6.490363801958665e-13 = 2.22e-16 = 2^-52, which is 0.125 of the floor (1.78e-15). In the engine, the probe shows a basic logical's excess going from 5.19140e-12 to 5.19318e-12: +1.78e-15, one ulp of a value in [8,16).
- The comment says "the rounding floor apart", but the check is `≤ max(unrefined, floor)`. Read as `≤ unrefined + floor`, the test passes.
- What is real behind it is finding 1; the 2×2 shows it at a size that matters.
- "The two runs differ by the loop alone" is true for this run because of what was measured (probe: E3, updates=0), not by construction: if `refine` refactors at entry (:739-752), x is recomputed too.
- Separately, the row's own deciding test `theResidualIsRefinedToTheFloor` passes on the stub (red log line 633), so it does not decide the step.

**4. After an accepted pass, the loop can run on a factorization that carries updates.** Defect the step exposes in older code.
- Where: Driver:860 and :686.
- Traced:
  - E2 and E3 always have a fresh factorization: `refine` refactors when `updatesSinceRefactor > 0` (:739).
  - The end exit after the pass gives up is fresh too (refactor at :851).
  - The end exit after an accepted pass is fresh only while the method's check counter is below 8: `Dual.swift:214` (`updates > 0 && verifications < 8`), `Primal.swift:686`. After the 8th check, `.optimal` can return on updated factors.
- `refineResidual` checks only `hasFactor`, while `warnIfIllConditioned` (:1024) also requires `updates == 0`.
- The probe's updates=0 everywhere is the usual behaviour of those methods, not a guarantee. It is the eta-drop case of the STB-04.6 notes (item 7): a solve with another matrix, which can raise the residual (T6). No test reaches it.

**5. Mutants (expected, not run).**
- Killed:
  - 2 passes; 4 passes; factor 2 (order 6 equality primal: ratio 3.55); factor 8 (order 8 equality primal: ratio 4.32); `previous` never updated. All by RefinementTests.swift:570 (each needs the extra or missing correction to change bits, which a correction of κ·1e-16 does).
  - E3 call removed: :645 and :650.
  - End call removed: :669 and :671.
  - 1 pass: :587 for orders with κ ≳ 1e10, and :570.
- Survive:
  - (a) The E2 call (:770) removed: no test reaches the E2 exit that runs the loop. `RefinementUnprovedVertexTests` reach only the E2 exit that stands on the method's iterates; the large-term row is scaled to about 1 and goes through E3 or the end.
  - (b) The end call kept only on the gave-up branch: the accepted branch is untested.
  - (c) Loop moved before the `moved` warning: only the warning's number changes, and it can cross 1e-6, since the loop moves up to 7e-6.
  - (d) `<=` to `<`: differs only on ties (0 after 0); equivalent except for signed zeros.
  - (e) `isFinite` removed: inf ≤ inf/4 makes up to 3 calls that each correct nothing; equivalent on x, costs two passes.
  - (f) `hasFactor` guard removed: the calls return the norm uncorrected and the second breaks; equivalent on x, costs one more pass.
  - (g) Loop moved before `tol = entry`: equivalent, since `residualCorrection` does not read `tol`.
- Wrong-reason passes: `theCorrectionIsRepeated…` mirrors the code's own logic, so it checks consistency, not the row. `aLargeTermRowIsMetAfterThePass` compares no pass at all against pass plus loop; that the loop is the cause rests on the red log (:136, :142), not on the test.

**6. A finite residual can still write a non-finite value into x.** Defect in the step's code, low.
- Where: Driver:664 and :692.
- If `ftran` overflows on a finite residual (only with a nearly singular accepted factor, or values near 1e308), x becomes non-finite, the next call returns ∞, and the loop breaks with x non-finite.
- Downstream: `unscaledViolation` gives ∞ and a second run follows when scaling is on. With `.none` scaling the answer is "optimal" with ∞ in the record.
- The doc comments promise protection only for a residual that is not finite, so this is unguarded rather than misdocumented.

**7. Sentences that are too wide or false.**
- Driver:677, "The first call corrects": not when its residual is not finite. Driver:679, "Every call that is made corrects": a call that returns ∞ corrects nothing, as the inline comment at :690 says.
- Driver:710, "The pass can only replace an optimal answer by a better one" (older): the step makes it false (findings 1–3). It is now "the pivots of the pass can only…; the final residual correction is not measured".
- Driver:724-731:
  - "whose factorization the engine holds": after an accepted pass it may carry updates (finding 4).
  - "before the run measures the answer": `run` measures nothing; `Simplex.solve` (`unscaledViolation`) and `postsolved` do.
  - "already at `refinedTolerance`": the guard leaves only when both tolerances are ≤ 1e-10, or when m = 0.
- RefinementTests.swift:475, "Compared as plain numbers the two are the rounding of different sums": the finding run differs because a basic value moved one ulp, not because of a different sum.
- RefinementTests.swift:722-723, "the rounding floor apart": the check is max, not plus (finding 3). "differ by the loop alone": true only where `refine` did not refactor at entry.
- RefinementTests.swift:548-549 ("as the runs leave them") and :597-600: these are the runs without the pass; "no more than" is checked with a 1e-6 relative slack.
- `aLargeTermRowIsMetAfterThePass` ("x is moved until the row is met") and RoundingFloorWarningTests.swift:531 ("moves x until the row is met"): the loop makes at most 3 calls aimed at the residual; meeting the row is a consequence. Neither says the model has no feasible point and now carries no warning.
- Row/§4.3 doc `residualRefinementPasses` (Driver:668-670): accurate; §4.9 lists it.

**8. A run whose tolerances are both ≤ 1e-10, or m = 0, gets no correction.** Question for the owner. Driver:735. The users who ask for the tightest answers get none. This is consistent with §4.3 ("the existing refinement pass is extended"), but it is a choice.

**9. Evidence gap.** The green log covers only `ResidualRefinementTests`, `RoundingFloorWarningTests` and the finding suite. The row's "`RefinementTests` passes" is not in the files I had. The STEPS note cites a whole-target run, which I could not see. `RefinementTests.swift:58-71` compares a run whose pass gave up (it now loops) with the unrefined run at 1e-9 relative, which is where the loop could bite.

## A–H in brief

- **A (traced).** The first comparison is always true for a finite residual (inf/4 = inf), so there are 2 calls unless the first is not finite. There are 3 calls iff r1 ≤ r0/4 and both are finite. The non-finite case: 1 call, no correction. The `hasFactor` guard means 0 calls (equivalent to calls that correct nothing). A residual of exactly 0 makes 3 calls that correct by zero. The loop is bounded, does not trap, and touches only basic positions (:664). Non-finite x: finding 6.
- **B (traced).** Every way `refine` returns or throws:
  - First guard (:735): no loop. Correct per the row.
  - `refactorize` throws (:742): numerical failure, no loop.
  - Basis swapped (:743-750): `standOnUpdatedAnswer`, no loop. Correct, no factor.
  - E2, not optimal (:766-768): no loop. Correct: the factor is fresh, but the recomputed vertex was judged not optimal.
  - E2, otherwise (:770): loop, fresh factor.
  - E3 (:782): loop, fresh factor.
  - Accepted (:860): loop; the factor is fresh except after 8 checks (finding 4).
  - Gave up, not optimal (:844-848): no loop, `hasFactor` false.
  - Stopped (:850): no loop. Correct; `aStopInside…` stays bit-equal.
  - Gave up, otherwise (:851, :860): loop after a fresh refactor.
  - `standOnUpdatedAnswer` throws: numerical failure.
- **B, later readers.** The perturbation flags are all false at the three loop sites: `drive` returns `.optimal` only after removing them, the dual phase-1 bounds are removed in `runDualFromAnyStart`, and the gave-up path calls `restoreTrueData`. So `conclude` does not call `computePrimals`, and the correction survives into `makeOutcome`. The objective is taken from the corrected x (consistent). y, d and the checked dual bound do not change, and in exact terms they do not depend on x_B, so they stay consistent. `lastOutcome` is post-loop. A later warm or hot start of the same engine recomputes x_B (`runPrimal` :631, `runDualFromAnyStart` :1050), so nothing carries over.
- **C.** Finding 1 (yes, with the 2×2), finding 2 (the large-term row is better by max, worse by 1 ulp on bounds, and has lost its warning).
- **D (traced). Callers with no cutoff and no iteration limit, which now get the loop:**
  - `Simplex.solve` (`Simplex.swift:313`).
  - The unscaled second run (:360).
  - `runCrossover` (`InteriorPoint.swift:411`, on the final pass on the real bounds); STB-04.8 may have nothing left to add.
  - Branch and bound's root with simplex (`NodeLPStrategy.swift:200`).
  - Branch and bound's root with the interior point (:283); that solve loops twice, on two engines.
- **D, callers without the loop:** nodes (iteration limit set), probes, and CP-SAT (`LPRelaxation.swift:308`, iteration limit). No caller relies on `computePrimals`' exact x. The cut `Tableau` takes the root's x (now corrected) with a fresh factorization, which is consistent.
- **E.** Finding 5 and finding 3.
- **F.** Finding 7.
- **G (traced).** `call`, `accepts`, `loop` and `keepLoop` match the Swift loop and the T8 sketch. A correction that produces a non-finite point is covered by `fin (c p) = false` (T2 returns p1 or p2). The `hasFactor` guard is not modelled, which is harmless because it comes before the loop. The citations are correct: `result_residual_not_determined_by_measurements` says exactly what the test comment uses it for, and the doc's "last correction applied, also when the one before left more" is T2/T3 plus T6.
- **H (traced; nothing measured).** Per unlimited solve, in the usual case 2 calls (25 of 40 runs on the family) or 3 (15 of 40):
  - each call heap-allocates an array of m `CompensatedSum` (16·m bytes);
  - each call makes one pass over the nonzeros of the columns with x ≠ 0, at about 3–4 times the cost of a plain matrix–vector product (a fused multiply-add per product, a two-sum, one extra add);
  - each call makes one `ftran` and two passes of length m.
  That is roughly the size of `refine`'s existing fixed cost (`refinementScales` plus the condition estimate). It is negligible against the iterations except on LPs that solve in a few pivots. A zero residual always pays for 3 calls.

## Found sound

- The loop's logic and its bound on the number of calls.
- The infinity comparison at the first call.
- No call at the two exits that stand on the method's own iterates, or after a stop.
- The three sites where the loop runs have the factorization of the current basis.
- `conclude` cannot wipe the correction.
- Duals and the checked dual bound stay consistent with the corrected x.
- CP-SAT, nodes and probes are untouched.
- The red/green logs match the claims for the 10 tests and the demonstration.
- The 2.2e-4-per-ulp arithmetic in the large-term comment, and the 1.5e-4 → 0 row record.
- The Lean model is faithful and its citations are correct.
- `skipRefinement` skips the loop, since `refine` is not called.
