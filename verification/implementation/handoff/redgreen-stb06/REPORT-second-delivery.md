*The STB-06 author's report for its second delivery, saved by the orchestrating session from its final message.*

---

# Group STB-06, second delivery (`-r2`), on the checkout with the phase-1 budget

The five kits are re-based on the checkout as synced at 05:52 (with the phase-1 budget of STB-05.7), replayed in order, and green; apply the `-r2` series. Across the seven targets on the final state, the only differences from the new baseline are my two finding tests, which fail on purpose. The first-delivery folders are untouched.

## Kits

- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06.1-r2/`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06.2-r2/`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06.3-r2/`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06.4-r2/`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06.5-r2/`

Each is complete: `edit.py`, the test texts, `red.txt`, `green.txt`, `target.txt`, `warnings-as-errors.txt`, `baseline.txt` (the new baseline) and `check.txt`. Kit 5 also has `targets.txt` and `default-comparison.txt`.

**Checks**
- Each kit's `check` passes on a pristine copy of the tree the previous kit leaves (`kits/STB-06-work/r2/tree0` … `tree4`).
- Kit 1's `check` passes on the checkout itself (read-only, 06:19).
- All five in order on a throw-away copy of the checkout at 06:21 give the rehearsed final state, file for file. The checkout had not changed since my sync.
- The first delivery's five kits also still apply on the new base; only two of their tests fail there, the two planted-LP witnesses you named.

## What changed against the first delivery

| Kit | `edit.py` | Test text | Change |
|---|---|---|---|
| 1 | byte for byte | changed | one test rewritten |
| 2 | changed | changed | the cutoff rule moved to the run; two tests extended; one finding's doc |
| 3 | byte for byte | changed | one test's planted part rewritten |
| 4 | byte for byte | byte for byte | none (records re-measured) |
| 5 | byte for byte | — | none (records re-measured) |

### Kit 1 — new witness for the dual stall

`aDualStallIsAnsweredUnderAutomatic` now uses the stall outside phase 1 that the same planted LP has (seed 1356, dense LU, equilibration):
- Phase 1 stops at its budget of 114 and the start falls back. The dual method then stalls inside the ±1e6 boxes; I confirmed where by running the start's pieces.
- `.off` is still pivoting at the iteration limit of 8,000.
- `.onStall` reaches the planted optimum after 1,749 iterations.
- `.automatic` is the same run: same iterations, same basis.
- No cost of this LP is 0, so the start rule never perturbs it (count 0). The equality therefore holds on the whole run, in every step.

The test is red against the stub, as before.

### Kit 2 — the cutoff rule is the run's, and the fallback is a real start

- **Code**: `run` sets `dualStartPending = cutoff == nil`, with a comment; the `cutoff == nil` condition is gone from `runDual`. Two more lines than before (52, 25 of them comments). Decision 3 is unchanged in meaning. The change makes it hold in the fallback too, where the dual method is handed no cutoff.
- **Your question on rule 2**: yes, it is what I want there. The sequence is:
  1. The phase-1 entry is not perturbed and the wait goes on.
  2. At the budget the entered basis is put back, on the true costs.
  3. The dual method's entry inside the ±1e6 boxes is the run's start. It is perturbed once, if more than 30% of the reduced costs of the entered basis are zero, and never in a run with a cutoff.
  4. The existing lines take the perturbation off before the primal method follows.
- **Measured on real runs**:
  - israel without presolve and scaling: perturbed once at the fallback, boxes installed once, published optimum, 539 iterations. Under `.onStall` it is not perturbed and takes 544.
  - The planted LP (dense): not perturbed, its share is 0.
- **Tests**:
  - `theFallbackInsideTheBigBoxesIsTheStart` now also runs israel under both settings.
  - `aRunWithACutoffIsNotPerturbedAtItsStart` now also runs the fallback with a cutoff (count 0, boxes installed once, optimum −3).
  - The helper `run` gained a `cutoff` parameter.
- **Finding 1's doc** gained numbers. The assignment LP with every cost 1 at orders 20, 40, 60 and 80 takes 210, 820, 1,830 and 3,240 iterations under `.automatic`, `.onStall` and `.off` alike, and 35, 84, 126 and 157 under `.always`. At order 80 that is 14 s against 0.14 s.

### Kit 3 — the planted part of `aNodeStartFollowsOnStall`

It now states two facts, on the planted LP started as a node from the all-logical basis:
- **Dense LU, equilibration**: the stall is answered inside a node's run. It takes the 1,749 iterations of `.onStall`; `.off` ends at the iteration limit. This part is a guard on the tree of STB-06.2, because the LP's share is 0.
- **Sparse QR, unscaled**: a cold start is perturbed once at the start of phase 2 and takes 89 iterations. The node's start is not perturbed and takes the 187 of `.onStall`. This part is red on the tree of STB-06.2.

## What can no longer be shown, and what still cannot

- A stall inside phase 1 no longer exists to test: the budget ends it. My first report's observation that both known stalls sit inside phase 1 is obsolete. The planted LP's stall is now in the fallback's dual run.
- The start rule does not reach that stall (no zero cost). The stall rule answers it under `.automatic` as under `.onStall`: 1,749 iterations. `.always` takes 197.
- Still without a witness: the primal stall rule under `.automatic`, and which of the two dual stall rules answers.
- The witness depends on the stall inside the ±1e6 boxes staying. If that is repaired, the `.off` lines of the two tests need a new one. A scan of 1,500 seeds found four planted LPs of the same kind (354, 478, 702, 1226, `hard: true`, unscaled); none is used.

## Counts (replay from the new base)

**Rehearsals**

| Step | Tests in the suite | Red | Guards | Target after the step | Red / green seconds |
|---|---|---|---|---|---|
| 06.1 | 5 | 3 | 2 | 344 tests in 46 suites | 50 / 13 |
| 06.2 | 21 (+2 findings) | 13 of 16 new | 3 | 362 in 47 | 34 / 13 |
| 06.3 | 26 | 3 of 5 new | 2 | 367 in 47 | 13 / 15 |
| 06.4 | 32 | 3 of 6 new | 3 | 373 in 47 | 37 / 28 |
| 06.5 | 32 | 1 | — | 373 in 47 | 26 / 77 |

- After every step `ZTronLPSimplexTests` fails only where the new baseline fails (`CheckedDualBoundFindingTests`, `LargeTermRowFindingTests`) and, from 06.2 on, in my two findings.
- `L6SafeguardTests` passes after 06.4.
- The standing build exits 0 after each step. Tests were run with `-Xswiftc -warnings-as-errors`, as before.

**Seven targets on the final state, against the new baseline** (`STB-06.5-r2/targets.txt`)

| Target | Baseline | Final | Differs |
|---|---|---|---|
| `ZTronLPSimplexTests` | 339 tests | 373 tests | the two findings only |
| `ZTronLPBranchAndBoundTests` | 234 | 234 | nothing |
| `ZTronLPInteriorPointTests` | 86 | 86 | nothing |
| `ZTronLPOptimizerTests` | 55 | 55 | nothing |
| `ZTronLPIntegrationTests` | 23 | 23 | nothing |
| `ZTronLPCPSATTests` | 115 | 115 | nothing |
| `ZTronLPLivenessTests` | 26, pass | 26, pass (114 s) | nothing |

**Old default against new, dual method** (`STB-06.5-r2/default-comparison.txt`)
- Netlib: 7 of 26 runs change their iteration count. The six of the first delivery are unchanged; israel without presolve and scaling is new, 544 to 539. Objectives agree to 1.4e-16 relative; no new warning.
- Constructed suite and the STB-05.3 family: as in the first delivery.

**Lint**: the same two complaints as on the new base (`UnscaledResolveTests.swift:1632-1633`), none from the group.

## Commands for you to run in the checkout

For N = 1 … 5, in order:
```
python3 -I /private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06.N-r2/edit.py /Users/admin/Documents/ZTronLPOptimizer check
python3 -I …/STB-06.N-r2/edit.py /Users/admin/Documents/ZTronLPOptimizer tests
python3 -I …/STB-06.N-r2/edit.py /Users/admin/Documents/ZTronLPOptimizer stub     # nothing to do for N = 3 and 5
python3 -I …/STB-06.N-r2/edit.py /Users/admin/Documents/ZTronLPOptimizer final
```

Row checks, as before:
- STB-06.1: `swift test --filter SimplexTests`
- STB-06.2 to STB-06.4: `swift test --filter StartPerturbationTests`; for STB-06.4 also `swift test --filter L6SafeguardTests`
- STB-06.5: `swift test --filter ZTronLPSimplexTests` and `swift test --filter ZTronLPBranchAndBoundTests`
- After each: `swift build --build-tests -Xswiftc -warnings-as-errors`

Not run by me:
- `swift test -c release --filter NetlibSimplexTests`. The suite passes in debug on the final state.
- `Scripts/lint.sh` in the checkout itself.

The scratch copy `/private/tmp/claude-501/s/550132051203/scratchpad/pkg5` is on the rehearsed final state of the second delivery. Its trees per step and the replay outputs are in `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06-work/r2/`.
