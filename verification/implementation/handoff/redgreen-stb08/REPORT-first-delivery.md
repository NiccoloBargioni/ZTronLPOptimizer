*The STB-08 author's final message for its four kits, saved by the orchestrating session (each kit also holds the author's own long REPORT.md).*

---

STB-08: all four kits are ready. They are test-only (nothing under `Sources/`) and each sits on the one before. Four tests fail on the tree as synced, so I put them in a third file, `MIPLIB2017StabilityFindingTests`, to keep the row's filter green. The row's own filter (`--filter MIPLIB2017StabilityTests`) is green (6 tests, ~30 s).

## Kits
`/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-08.1/` to `STB-08.4/`. Each has `edit.py`, `red.txt`, `green.txt`, `target.txt`, `warnings-as-errors.txt` and `REPORT.md`. `REPORT.md` is the same long report in all four folders; the one in STB-08.1 is complete.

- **Files made** (all inside `#if !DEBUG`), in `Tests/ZTronLPIntegrationTests/`:
  - `MIPLIB2017Corpus.swift` (kit 1)
  - `MIPLIB2017StabilityTests.swift` (kit 1, then 2 and 3 append)
  - `MIPLIB2017StabilityFindingTests.swift` (kit 2 creates it; kits 3 and 4 append)
- **Measured on:** the scratch copy `/private/tmp/claude-501/s/550132051203/scratchpad/pkg2`, synced 2026-12-09 05:25:38 CET. Dual phase 1 is in that tree; start perturbation and bound shifting are not.
- **Applying them:** `check` on kit 1 passes on the checkout (read-only). Kits 2 to 4 fail `check` there with a clear message until the previous kit is applied, and pass on the chain. The chain gives files identical to my scratch copy.
- **Warnings and lint:** a release build with `-Xswiftc -warnings-as-errors` has no warning. `Scripts/lint.sh` output is identical before and after, still only the old `UnscaledResolveTests.swift:1632-1633` complaint.
- **Debug build:** I did not run it, because the new files compile to nothing in debug.

## Commands for the checkout
```
for n in 1 2 3 4; do python3 -I <kits>/STB-08.$n/edit.py <checkout> check && for m in tests stub final; do python3 -I <kits>/STB-08.$n/edit.py <checkout> $m; done; done
swift test -c release --filter MIPLIB2017StabilityTests          # green, ~30 s
swift test -c release --filter MIPLIB2017StabilityFindingTests   # red on purpose: 4 tests (5 cases), 9 issues, ~100 s
```
- **Run one `swift` command at a time.** The suites are `.serialized`.
- **Run the stability filter alone.** With the whole integration target running in parallel, `ab67` ran 5 times slower and stopped at its limit.

## Settled points
1. **Subprocess and package root.**
   - The root comes from `#filePath`, three directories up, as in `ReadmeHilbertTableTests`.
   - No other test runs a subprocess.
   - The helper lists the zip with `unzip -Z1` and picks the member by basename, as `run-panel.py` does.
   - `/usr/bin/unzip -p` is piped into `/usr/bin/gunzip -c`, writing into a new `miplib2017-<UUID>` temp directory, removed by `defer`.
   - The lint accepts `waitUntilExit()`.
2. **Disabled without the zip.**
   - Both suites carry `.enabled(if: MIPLIB2017Corpus.isAvailable, "…")`.
   - With the scratch `.corpora` symlink moved away, the run prints `➜ Suite … skipped` and every test is skipped.
   - The helper returns `nil` for a path without the zip (`aPathWithoutTheZipGivesNil`).
   - A zip without the member throws (`aNameThatIsNotAMemberThrows`).
3. **Time limits.**
   - `SolveContext.timeLimit` is 120 s or 60 s.
   - `supportcase35IsBounded` needs `.optimal`, so a stop at the limit fails it.
   - `ab67` has a second expectation, `stopReason != .timeLimit`. Without it a stop at the limit would pass as "not a numerical failure". That happened once under load.
4. **Rounding floor.**
   - The test takes the row with the largest excess, using `compensatedRowActivity` and `roundingFloors`.
   - It checks that `violation.rows` equals that excess exactly (it did on every run).
   - It then requires `excess <= max(1e-6, floor)`, or a warning containing `a bound of row <name> is exceeded by `.
   - A run that returns no point fails instead of passing vacuously. The other reading (pass such runs) is a one-line change, and `bley_xs1` is the case that depends on it.
   - A row above its floor that is not the worst row is not tested.

## STB-08.1: the helper
`MIPLIB2017Corpus.instance(_:zip:)` (113 lines); `instance(_:)` is the row's signature.
- **Tests:** `theHelperReadsGt2` (29 × 188), `aPathWithoutTheZipGivesNil`, `aNameThatIsNotAMemberThrows`, `theTemporaryDirectoryIsRemoved`.
- **Red against a stub that returns `nil`:** `theHelperReadsGt2` (3 issues) and `aNameThatIsNotAMemberThrows` (1 issue). The other two pass against the stub, so they are guards. I showed `theTemporaryDirectoryIsRemoved` red by deleting the `defer`.
- **Green:** 4 tests in 0.4 s.
- **Fixed flake:** without `.serialized`, the temp-directory test once saw another test's directory.
- **Not tested:** a member under a folder prefix; the zip has none.

## STB-08.2: dual simplex, 120 s
- `supportcase35IsBounded` is green. The status is `.optimal` and the objective is −76799.99999999997 (relative error 4e-16). It took 5,595 iterations and 17 to 26 s. The warnings are the integer-columns note and "violation 8.9e-08 remains … ill-conditioned". It goes red if I change the expected value to −76,801.
- **Finding:** `ab67IsNotANumericalFailure` fails. The status is `numericalFailure("the clean-up after cost perturbation exceeded 500 iterations")`, with no objective, after 3,140 iterations in 23 to 34 s. That is the §4.6 start perturbation, which is not on this tree. It is in the finding suite.

## STB-08.3: points at the rounding floor, 60 s
Main suite: `neos-585467` with `Simplex(.dual)` is green. The status is optimal and the objective −1999711.7958687178, in 2 to 6 s. `violation.rows` is 5.8e-11 against a floor of 1.9e-9. Replacing the condition with `excess > 0` makes it red.

Finding suite, with the other three instances:
- **`neos-3135526-osun`, `InteriorPoint()`** (every run): the status is optimal and the objective 0.0. `violation.rows` is 5.375e-05 at row R1288, floor 2.7e-20, and no warning names the row.
- **`bley_xs1`, `InteriorPoint()`:** the status is `numericalFailure("primal feasibility could not be maintained")`, with no point and no violation, in 5 to 10 s. §4.7 is not on this tree.
- **`neos-3421095-cinca`, `InteriorPoint()`: intermittent, for the owner.**
  - The point differs from run to run in one process. Of 9 solo runs, 5 were at the floor (excess about 1e-11, floor 4.7e-10). The other 4 missed a row by 47 to 107 against floors of 6e-14 to 3e-11, with no warning naming the row.
  - `acceptedPointsOfCincaAreAtTheFloorOnEveryRun` runs the check five times and went red in 4 of 5. It is flaky: a green is possible, a red is real. Under the load of the whole integration target all runs were at the floor.
  - This looks like thread timing in the interior point or its crossover, against the determinism rule.

## STB-08.4: `shiftreg5-1`, `InteriorPoint()`, 60 s
**Finding:** `aStoppedRunClaimsNoBoundAboveTheOptimum` fails. The problem is a minimization. The status is `optimal`, the objective is 520.8398881238, and `bound` is the same number. It took 33 interior iterations and 60.0 to 60.6 s. The warning says crossover-lite ended with `noSolution(stoppedBy: timeLimit)` and the interior solution was returned. The bound is 0.584 above 520.2562364680399, the same 520.84 that §2.3 reported, so the §4.4 fix does not take effect for this run.

## Seconds
- Main suite: about 30 s.
- Finding suite: about 100 s.
- First release test build: 3:51 min cold.
- Rebuild with `-Xswiftc -warnings-as-errors`: 3:31 min.
- Whole `ZTronLPIntegrationTests` target: 3:31 min. It passes except the finding suite (8 issues; the 3 known issues belong to other tests). I did not measure a baseline before my edit, but my files touch no other test.

When a finding is repaired, move its test into `MIPLIB2017StabilityTests` and replace `MIPLIB2017StabilityTests.` with `Self.`. The finding tests use the main suite's helpers, `dualLimit`, `AcceptedPointCase` and `checkAcceptedPoint`.
