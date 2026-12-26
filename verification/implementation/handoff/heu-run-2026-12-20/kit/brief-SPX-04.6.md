# Brief: group SPX-04, steps SPX-04.6 to SPX-04.8 — a conclusion on kept factors

First read `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/COMMON.md` again and
follow it (scratch copy only; test first; the 8-minute hard stop; Lean for an assumption;
HiGHS for a doubt; a defect on the way gets a bare failing test and no repair).

## What was decided

Step 5 found that every hot child that pivots builds one factorization at its end, because
both loops refactor before they conclude whenever the factorization carries updates
(§13.17 item 55 (g) of `SPECIFICATION-v0.2.md`). The owner has decided: **"HiGHS as
default"**. Both ways are built behind an enumeration; HiGHS's way, a conclusion on kept
factors after a check of their solve error, is the default; the engine's way before these
steps stays selectable and is bit for bit what it was (item 55 (i)).

- **Rows:** `grep -n "^| SPX-04\.[6789]" SPECIFICATION-v0.2.md` in your copy (the copy's
  specification was brought up to date). Yours are 6, 7 and 8; step 9 is a test-only step
  for another agent, and one reviewer (Opus 5.5 · high) reads steps 6 to 9 together. So you
  build 6, snap, build 7, snap, build 8, snap, and report once at the end. Each step is a
  work package of 5 minutes of your own work with a hard stop at 8: if a step does not fit,
  stop, snap what is whole, and report where it stands.
- **Lane:** `spx`; your copy `/private/tmp/claude-501/s/225754098142/scratchpad/heu/spx` is
  the state of step 5 with every reviewer's hot-start test file added; its simplex sources
  equal the repository's.
- **Files (yours alone):** `Sources/ZTronLPSimplex/Simplex.swift`, `SimplexEngine.swift`,
  `SimplexEngine+Driver.swift`, `SimplexEngine+Dual.swift`, `SimplexEngine+Primal.swift`, a
  section of `Constants.swift` opened by `// MARK: - Conclusion on kept factors (§5.11)`;
  tests in a new file `Tests/ZTronLPSimplexTests/HotStartTests+KeptFactors.swift` (an
  extension of `HotStartTests`); your findings suite is `HotStartFindingTests.swift`. You
  change no caller and no other group's test or record.
- **Snap after each step** (k = 6, 7, 8):
  `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh spx SPX-04.k Sources/ZTronLPSimplex/Simplex.swift Sources/ZTronLPSimplex/SimplexEngine.swift Sources/ZTronLPSimplex/SimplexEngine+Driver.swift Sources/ZTronLPSimplex/SimplexEngine+Dual.swift Sources/ZTronLPSimplex/SimplexEngine+Primal.swift Sources/ZTronLPSimplex/Constants.swift Tests/ZTronLPSimplexTests/HotStartTests+KeptFactors.swift '?Tests/ZTronLPSimplexTests/HotStartFindingTests.swift'`
  Red and green logs go to `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/SPX-04.k/`.

## What HiGHS does (read it before step 6; cite file and line in the report)

Source: `/private/tmp/claude-501/s/225754098142/scratchpad/highs-src/HiGHS/highs/simplex/`.

- `HEkk::rebuildRefactor` (`HEkk.cpp` 1991–2030): no updates, no refactor; with
  `no_unnecessary_rebuild_refactor` (default true, `lp_data/HighsOptions.h` 1670–1672) and a
  rebuild reason among "possibly optimal", "possibly phase 1 feasible", "possibly primal
  unbounded", "possibly dual unbounded", "primal infeasible in primal simplex", it does not
  refactor unless `factorSolveError()` is above
  `rebuild_refactor_solution_error_tolerance` (default 1e-8, `HighsOptions.h` 1676–1679).
- `HEkk::factorSolveError` (`HEkk.cpp` 3855): the measure of row 6.
- Its callers: `HEkkDual.cpp` 685, 951, 1044 and `HEkkPrimal.cpp` 468, 564, 717. Read what a
  rebuild recomputes when it does not reinvert (primal values, duals, infeasibilities), and
  what makes the loop end after such a rebuild: that is what steps 7 and 8 follow.

## Where our code is

- The dual loop refactors before concluding at `SimplexEngine+Dual.swift` about 469–474
  (nothing to pivot on) and 534–538 (no usable entry); the primal loop at
  `SimplexEngine+Primal.swift` about 793–796 (nothing prices out) and 844–847 (unbounded).
  `verifications` counts those forced factorizations (8, then the conclusion is taken on
  updated iterates; in the primal loop only with `residualIsAcceptable()`).
- `residualIsAcceptable()` and `checkResidual()` (`SimplexEngine.swift` about 737 and 757),
  `refineResidual()` (`SimplexEngine+Driver.swift` about 844), and the driver's checks on an
  answer after the loop.
- Options are the nested enumerations of `Simplex` (`Simplex.swift`): follow their form and
  doc comments for the new one and for the tolerance. The run's options reach the engine as
  the others do.

## What must hold

1. **The old way is untouched.** With `.afterRefactoring` every run is bit for bit what it is
   today. Before you change the loops, record what the test of row 7 compares (outcomes and
   factorization counts of step 5's plunge, both methods).
2. **No check is dropped.** Under `.onKeptFactors` a conclusion is taken on an iterate
   recomputed through the kept factors, after the solve error was measured at or below the
   tolerance; whatever the engine checks today on a conclusion (the residual rule of §6.3,
   the driver's checks, a certificate for "infeasible") is still checked. Above the
   tolerance the loop refactors as today.
3. **The loop ends.** After a recomputation on kept factors each pass concludes, pivots or
   refactors; say in the report why it cannot repeat without one of the three, and pin it
   with a test if you can make one.
4. **Hot starts go on working across runs.** A child that concluded on kept factors hands
   its updates to the next child. Say what then bounds the updates a factorization carries
   over a plunge (the interval, the fill rule) and whether that limit is seen across runs or
   only inside one; if a plunge could carry updates without limit, that is a finding with
   its test.
5. **Determinism.** The measure's generator is seeded alike at every call and shares no
   state with any other generator; a run does not depend on timing. Say what the measure
   adds to the engine's work count, if the engine counts work.
6. **Comments say what the code does and where the rule comes from (HiGHS), not that it is
   safe.** "A solve error at or below 1e-8 gives the same answer" is not a theorem: it is
   measured in step 9, not asserted. A claim of your own that the code rests on and that is
   not a standard theorem: mark it "needs Lean" in the report and stop before building on it.

## Tests

Test first, as COMMON.md says. Where a test cannot compile before a declaration exists
(the enumeration, `factorSolveError`), write the declaration without its behaviour, then the
test, see it fail, then the behaviour; keep each red log. The row's test names are given;
add what the row's letter leaves open. For each step show mutants and what kills them, at
least: the measure ignored (factors always kept); the comparison with the tolerance turned
round; the recomputation through the kept factors left out; `.afterRefactoring` taking the
new path. Restore the code after each and check it with `cmp`.

## The report (once, after step 8)

Per step: seconds of your own work, snapped or not, the declarations as written (the public
ones word for word: they go into the specification's appendix), tests with red and green
counts. Then: every place the engine refactors before a conclusion, and what it does now
under each value of the switch; the HiGHS lines you followed and where you differ and why;
the mutants; factorizations over step 5's plunge under both values, both methods; what you
noticed on the way with its test; what step 9's agent and the reviewer should look at
first; your token and minute counts if you can see them.
