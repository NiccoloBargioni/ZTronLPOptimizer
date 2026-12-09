# STB-08 (kits STB-08.1 to STB-08.4), Sonnet 5.5 · medium

Measured in the scratch copy `/private/tmp/claude-501/s/550132051203/scratchpad/pkg2`, synced from the checkout at
2026-12-09 05:25:38 CET (the tree before start perturbation and bound shifting; dual phase 1 is in it). Release
build, cold: 3:51 min for the first test run; every later run 10 to 100 s. Nothing of the checkout was touched.

## Commands in the checkout (in this order; each kit on top of the one before)
    for n in 1 2 3 4; do python3 -I <kits>/STB-08.$n/edit.py <checkout> check && for m in tests stub final; do python3 -I <kits>/STB-08.$n/edit.py <checkout> $m; done; done
    swift test -c release --filter MIPLIB2017StabilityTests          # green: 6 tests, about 30 s
    swift test -c release --filter MIPLIB2017StabilityFindingTests   # red on purpose: 4 tests (5 cases) fail, 9 issues, about 100 s
`check` of kit 1 passes on the checkout (read-only, verified); kits 2 to 4 fail their `check` there with a clear
message until the kit before is applied (verified), and pass on the chain (verified on a copy of the tree: the
final files equal those of the scratch copy, byte for byte). Files made: `Tests/ZTronLPIntegrationTests/`
`MIPLIB2017Corpus.swift`, `MIPLIB2017StabilityTests.swift`, and a third file `MIPLIB2017StabilityFindingTests.swift`
(kit 2 creates it; kits 3 and 4 append). Nothing under Sources/. All three files are wholly `#if !DEBUG`.
Run the release tests one `swift` command at a time; the suites are `.serialized` (the runs time themselves).

## Settled points (the brief's list)
1. Subprocess and package root: no other test runs a subprocess. The root is found as `ReadmeHilbertTableTests` does:
   `#filePath`, three `deletingLastPathComponent()` up. The panel finds the member by basename in the zip's listing
   (`os.path.basename(i.filename) == name + ".mps.gz"`); here `unzip -Z1` lists the members and the same basename match
   picks one (the collection has none under a folder, but the helper does not rely on that). `Process` with
   `/usr/bin/unzip -p <zip> <member>` piped into `/usr/bin/gunzip -c`, whose stdout is a file `<name>.mps` in a new
   `miplib2017-<UUID>` directory of the temporary directory; `defer` removes the directory after the read. The member
   argument is escaped for unzip's pattern characters. Lint: `Process.waitUntilExit()` is accepted (the C6 pattern is
   `waitUntil(Completed|Scheduled)`); `Scripts/lint.sh <scratch>` before and after is identical: only the old
   `UnscaledResolveTests.swift:1632-1633` complaint (diff empty).
2. Disabled without the zip: `@Suite(.serialized, .enabled(if: MIPLIB2017Corpus.isAvailable, "…not at .corpora/…"))` on both
   suites. Shown once for real: with the scratch `.corpora` symlink moved away, the run prints `➜ Suite … skipped: "the MIPLIB
   2017 collection is not at .corpora/miplib2017/collection.zip"` and each test skipped, nothing passes by return. The
   helper itself answers `nil` for a zip path that is not there (test `aPathWithoutTheZipGivesNil`, with a path to a folder
   that does not exist). With the zip there, a `nil` from the helper fails `theHelperReadsGt2` (shown red below).
3. Time limit: `var context = SolveContext(); context.timeLimit = 120` (60 s for the others), given to
   `solve(_:context:)` of `Simplex` and `InteriorPoint`. A run that stops at it ends with a `noSolution`/`feasible(stoppedBy:
   .timeLimit)` status, never `.optimal`: `supportcase35IsBounded` requires `.optimal`, so it fails; `ab67` (a negative row)
   gets a second expectation, `status.stopReason != .timeLimit`, so that a stop at the limit is not read as "not a numerical
   failure" (seen once: see 08.2); 08.3 fails on a run without a point; 08.4 only reads `bound` as the row says.
4. Rounding floor: `CompiledLP.compensatedRowActivity(at:)` (package access, reachable from the test target) gives the
   activities of the record's measure, `roundingFloors(at:)` (public) the floors; the test takes the row with the largest
   excess `max(rl-a, a-ru)` (the row `violation.rows` is of), its floor, and checks (a) `violation.rows` equals that excess
   exactly (§4.3's "measured on the problem as given"; held on every run), (b) `excess <= max(1e-6, floor)` or the
   warnings hold `"a bound of row <name> is exceeded by "` for that row. I read "its row" as the worst row, as the
   warning names it. The reading misses a row that is above its floor but not the worst (a masked row); not tested.
   A run without a point, or a record without `violation`, fails: "each returned point" would otherwise pass vacuously for
   an instance that stopped returning points (`bley_xs1` now). Other reading: pass those; one line to change.
5, 6. Measurements follow, per step, with the tree's time of sync above.

## STB-08.1: the helper (`MIPLIB2017Corpus.swift`, 113 lines; `instance(_:zip:)` with `zip` defaulting to the corpus's, so `instance(_:)` is the row's signature)
Tests (main suite): `theHelperReadsGt2` (29 x 188), `aPathWithoutTheZipGivesNil`, `aNameThatIsNotAMemberThrows`
(a missing member is an error, not nil), `theTemporaryDirectoryIsRemoved`. Red against the stub (helper returns nil,
`Failure` declared): `theHelperReadsGt2` 3 issues (`lp != nil`, rows, columns: no `#require`, so seen in full),
`aNameThatIsNotAMemberThrows` 1 issue; guards, green against the stub: `aPathWithoutTheZipGivesNil`,
`theTemporaryDirectoryIsRemoved`. The second I proved with a mutation (the `defer` removal deleted): red, then
restored. Green: 4 tests in 0.4 s (gt2 read in 0.02 to 0.13 s). Not shown by a test: a member under a folder prefix
(the zip has none; the code takes the last path component).
A flake of mine, fixed: without `.serialized`, `theTemporaryDirectoryIsRemoved` saw the temporary directory of another
test's read and failed once.

## STB-08.2: `supportcase35IsBounded` (main suite), `ab67IsNotANumericalFailure` (finding suite)
Mutation for the first: expected optimum -76,801 instead of -76,800: red (`error <= 1e-6`). For the second the
expectation `failure == nil` going to `failure != nil` turns it green. Measured, dual simplex, limit 120 s:
- `supportcase35`: optimal, objective -76799.99999999997 (relative error 4e-16), 5,595 iterations, 17 to 26 s
  (17.0, 22.1, 16.98, 26.1 s over four runs); warnings: the integer-columns note and "optimal within the tolerances, but a
  violation of 8.94e-08 remains … ill-conditioned". Green. (The §2.3 regression, `unbounded`, is gone on this tree.)
- `ab67-40-100`: **finding**: `numericalFailure("the clean-up after cost perturbation exceeded 500 iterations")`, no
  objective, 3,140 iterations, 23 to 34 s (23.3, 29.3, 23.3, 34.2 s). §2.3 RC6's row "clean-up after cost perturbation exceeded
  500" (§4.6, start perturbation, not on this tree). Kept as written in `MIPLIB2017StabilityFindingTests`; to be moved into
  the main suite when it passes (replace `MIPLIB2017StabilityTests.dualLimit` by `Self.dualLimit`).
  Under the load of the whole integration target (359 % CPU) the same run is 5 times slower and ends at the 120 s limit with
  `feasible(stoppedBy: .timeLimit)`, objective -1.16e10: not a numerical failure, so the row's words alone would have
  passed; the second expectation catches it. Run the filter alone, as the row says.

## STB-08.3: `acceptedPointsAreAtTheFloor`
Shared body: `MIPLIB2017StabilityTests.checkAcceptedPoint(_:)` (main file); main suite runs `neos-585467` only; the
finding suite runs the rest. Mutation: the condition `excess > max(1e-6, floor)` replaced by `excess > 0`: red on
`neos-585467` (and on cinca), restored. Measured (limit 60 s, `Simplex(.dual)` / `InteriorPoint()`):
- `neos-585467`, dual: optimal, -1999711.7958687178, 2 to 6 s, `violation.rows` 5.82e-11 (row R2017, floor 1.86e-09):
  at the floor, no warning needed. Green, every run observed (about 10).
- `neos-3135526-osun`, IPM: optimal, objective 0.0, 0.3 to 1.1 s, `violation` bounds 1.07e-10, **rows 5.375e-05** at R1288,
  floor 2.7e-20; warnings: only the integer-columns note. **Finding**: above `max(1e-6, floor)` with no warning naming the row
  (the crossover record does not carry §4.3's warning here). Same on every run (every run observed, about 10).
- `bley_xs1`, IPM: **finding** (depends on the reading in 4 above): `numericalFailure("primal feasibility could not be
  maintained")`, no point, no violation, 4.7 to 10 s; the interior point did not converge (primal residual 1.2e14, 0
  iterations) and "the simplex decided from its last iterate". §4.7 is not on this tree. Under the literal row ("each returned
  point") there is no point to check and the case would pass vacuously.
- `neos-3421095-cinca`, IPM: **finding, intermittent**: optimal, objective 3.659035e7, 0.16 to 1.7 s. The point is not the
  same twice in one process: of 9 solo runs 5 left the worst row 1.3e-11 to 2.7e-11 above its bound (floor 4.7e-10: at the
  floor) and 4 left it **47 to 107** above (floor 6e-14 to 3e-11) with no warning naming the row (the warnings are the stall note
  and "the vertex of the optimal basis … not optimal at the run's tolerances … refinement could not repair it"; the
  record's `violation.rows` equals the measured excess each time). Within the five-run test: 4 of 5 bad (and 0 of 5 bad
  when the whole integration target ran alongside, 359 % CPU: timing dependent). A source of nondeterminism (thread
  timing in the interior point or its crossover), against §3's determinism rule: for the owner. Test:
  `acceptedPointsOfCincaAreAtTheFloorOnEveryRun` (five runs in one test, red on about 95 % of calls; a flaky
  green is possible, a red is real). It is not in the main suite so that the row's filter stays green.

## STB-08.4: `aStoppedRunClaimsNoBoundAboveTheOptimum` (finding suite)
`shiftreg5-1` is a minimization (`#expect(lp.sense == .minimize)` holds). Measured, `InteriorPoint()`, limit 60 s:
**finding**: status `optimal` (!), objective 520.8398881238 (to 12 digits, in four runs), `bound` the same number,
33 interior iterations, 60.02 to 60.6 s, warnings: "crossover-lite ended with noSolution(stoppedBy: timeLimit); returning the
interior solution". The bound 520.84 is above the optimum 520.2562364680399 by 0.584 (§2.3 RC6 reported the same 520.84): §4.4's
fix is not in effect for this run, and the status is `optimal` for a point that is 0.1 % above the optimum and a run that hit
its limit. Red as it stands; to turn it green the bound must be nil or <= 520.2562374680399.

## Seconds (this machine, release, solo)
Main suite 30 s: helper tests 0.4 s; supportcase35 17 to 26 s; neos-585467 2 to 6 s. Finding suite 100 s: ab67 23 to 34 s;
bley_xs1 5 to 10 s; osun 0.3 to 1.1 s; cinca five runs 1 to 8 s; shiftreg5-1 60 s. Builds: cold 3:51 min (the first test
run; 3:31 min more for `-Xswiftc -warnings-as-errors`, no warning); later runs 10 s. Whole `ZTronLPIntegrationTests` target:
3:31 min, passes except the finding suite (8 issues, 3 known issues of other tests) (`target.txt`, `baseline` not measured
before my edit: my files touch no other test, so every other result is the target's own).
