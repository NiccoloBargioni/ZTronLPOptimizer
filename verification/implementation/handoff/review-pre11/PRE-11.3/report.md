# Review of step PRE-11.3 (Opus 5.5 at high effort, 2026-12-12)

The reviewer's final message, saved by the session as it came. Brief: `../brief.md`.

## Review of PRE-11.3 (free column singleton postsolve: the value and the directions)

**Findings: 0 critical, 0 high, 1 medium, 0 low.** The step can stand as it is. The medium finding is a documented edge case that needs constructed data. There are also two small gaps in the tests.

### Finding F1 (medium): a value that overflows comes back as +∞ in the point
- **Where:** `Presolve.freeSingletonValue(activity:coefficient:rhs:)` in `Sources/ZTronLPCore/Model/Presolve.swift`. The rule `freeColumnSingletons()` checks q, c0 and the new costs for being finite, but nothing checks the postsolve value.
- **Smallest example:** `x + 1e-300·t = 1e9`, x in [0, 1] with cost 1, t free with cost 0.
  - q = 0 is finite, so P6 fires and the reduced problem is `min x`.
  - At the reduced optimum x = 0, t = 1e9 / 1e-300, which is +∞ in doubles.
  - Measured: `expandPrimal` returns `[0.0, inf]` and `maxViolation(...).rows = inf`.
- **Why medium:** the real-number optimum exists but cannot be written as a double. The author's comments say this happens ("a quotient that overflows is that infinity"), but nothing refuses or reports it. An engine gets back "optimal" with a point holding an infinity.
- **Test:** `findings/PresolveTestsPRE113Findings.swift`, `aFreeSingletonValueThatOverflowsIsNotReturnedAsAPoint`. It asserts the expanded point is finite and closes its row, and it fails on the code as it stands (`findings/run-original.log`).
- **The other reading:** decline a column whose |a| is so small that the value could overflow. Its cost is that it depends on the point, which the rule does not have.

### Gaps in the tests
1. **Mutant M5 survives the whole `PresolveTests` filter** (`mutants/M5.diff`, `mutants/run-M5.log`: 179 pass). It changes `(b − r)/a` to `b/a − r/a`.
   - Every check on the family and the hand cases uses a bound on the row or numbers that do not round, and the mutant stays inside those bounds.
   - Killing test: `mutants/PresolveTestsPRE113Gaps.swift`, `theValueIsTheQuotientRoundedOnce`, on `x + 3t = 1` from x = 1 − 2⁻⁵².
   - The code gives `0x1.5555555555555p-54` (the right quotient, rounded once). The mutant gives `0x1p-54`, 25% off, and the row still reads exactly 1.
   - Green on the code (`run-gaps-original.log`), red on M5 (`run-gaps-M5.log`). This is low impact: it pins the arithmetic, not a wrong answer.
2. **The objective check is looser than the row asks.** `freeSingletonsExpandToSatisfyTheirRow` checks the objective to 1e-9·(1 + |obj|); the row says "to 1e-9". |obj| reaches 261 on the family, so an error up to about 2.6e-7 would pass. The probe measured a worst absolute difference of 5.7e-14 (`mutants/run-probe.log`), so the row's absolute claim holds and the test could say so.

### Mutants that the suite already kills
These show the walk's bookkeeping is covered (diffs and logs in `mutants/`):
- **M1:** a column removed later by the empty-column rule is not marked present. Killed by the family test and by P5's review-gap tests. I also pinned it by hand in `aRowMateRemovedLaterAsAnEmptyColumnIsInTheSum`; with the code, x + t = 5 expands to [10, −5].
- **M2:** forced columns are not marked present. Killed by P5's gap test and the dual test, not by any P6 test.
- **M3:** fixed columns are not marked present. 26 failures.
- **M7:** `.freeColumnSingleton` is dropped from the `hasOne` guard. Killed by the chain test and the family test.

### Confirmations
- **Lean:** `FreeColumnSingletons.lean` compiles with core Lean 4. Every cited theorem exists and depends only on propext, Classical.choice and Quot.sound, with no sorry: `expand_satisfies_row`, `row_defines_column`, `ray_keeps_row`, `ray_is_forced`, `ray_objective`, `ray_improves_iff`. Run: `lean.log`.
- **The row's test** is green, and the full `PresolveTests` filter passes (179 tests) after I restored pkg (`mutants/run-suite-restored.log`).
- **The author's measurements, run:** 1,227 firings; worst miss of a removed row 1.004e-16 of the row's magnitudes; largest |x_j| 11.34.
- **The test's 16·ulp(1)·M bound** is the right arithmetic for n ≤ 13 (32·2⁻⁵³). Read.
- **The walk (read):**
  - The P6 arm sums the original row over the present columns, so it skips the singleton itself and the columns that left earlier, whose products are in `rhs`.
  - It writes the value and marks the column present.
  - The switch covers every `Step` case.
  - Every `deactivate(column:)` caller records a step that the walk marks.
  - Doing P5 and P6 in one reverse walk is right in both orders the doc comment describes.
- **The ray (read and run through the author's tests):** `−rho/a` matches the proof, and the hand ray values in the test comments check out.
- **The doc comments** of `expandPrimal`, `undoRowDefinedColumns`, `freeSingletonValue`, `freeSingletonRay` and the file header are true of the code. The hand arithmetic in the four new tests' comments is right, including the Sterbenz claim for 8 − (5 + 1e-9). Read.
- **What notes.md says a later rule must keep:** this step writes no row or column bound and adds no step case. P6's arm sits in the shared walk, and its other switches belong to later rows. Read.
- **−0.0 and NaN:** harmless here. A NaN in the point comes back as a NaN, as the comment says. Read.

### One line on an earlier step
PRE-11.2's own header reports that 12 of 300 runs record a column as improving forever on a problem that has an optimum (costs that should be 0 come out as rounding). If an engine answers "unbounded" from that record, that is a wrong status. It is PRE-11.2's open question, not this step's.

### Not checked
- The dual and basis postsolve (PRE-11.4 and 11.5).
- `reducePrimal` with P6 (PRE-11.6).
- Engine runs end to end.
- Closure accuracy under heavy cancellation (terms around 1e16) beyond the bound reading.
- Rays from a real engine through `expandPrimalRay` with P5 and P6 mixed; only the author's hand cases were run.
