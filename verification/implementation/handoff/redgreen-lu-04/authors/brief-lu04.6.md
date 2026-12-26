# Brief: step LU-04.6 (test only): `denseProduct()` and the random family of the suite

You write one step of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. State your exact model id in the first line of your final message.

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/lu04`,
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (built in debug; steps
  LU-04.1 to 04.5 are in it: `SparseLU.Workspace` in
  `Sources/ZTronLPNumerics/SparseLU.swift` with `eliminate`, `factorize`, `fillRatio`).
- **Write only** in `PKG/Tests/ZTronLPNumericsTests/SparseLUTests.swift` (add an extension
  at the end, `// MARK: - LU-04.6: the factors reconstruct the basis`), in `S/logs` and
  `S/authors` (scratch probes in `S/authors/scratch6/`). No source file changes: the step is
  a test helper and a test. Never write into `/Users/admin/Documents/ZTronLPOptimizer`
  (read it freely). No git command that changes anything, no download, no sub-agent, no
  background job, nothing in `/tmp`. Do not call `lean`, `lake` or `elan`.
- The row: "**Test helper `denseProduct()` (etas and U rows expanded and multiplied) and
  the random family of the suite.** Done when `theFactorsReconstructTheBasis`: 40 random
  sparse matrices, m from 4 to 160, densities as in `randomBasesMatchDenseSolve`; product
  equals B to 1e-10 relative; `fillRatio` ≥ 1 and finite."
- Read first: `S/authors/report-lu04.md` (the author of steps 1 to 5: what `factorize`
  returns, how the etas and U rows are laid out, `recoveredRows`, the open choices, and
  **finding F1: `fillRatio` can be below 1** when an entry cancels: 6/7 on E7's second
  example; a red test for it is in `SparseLUFindingTests.swift`), the helpers of
  `SparseLUTests.swift` (`mixedBasisCases()`, `handBuilt`, `expectConsistent`,
  `recoveredRows`), `randomBasesMatchDenseSolve` in
  `Tests/ZTronLPNumericsTests/BasisFactorizationTests.swift` (its sizes and densities), and
  the rows of LU-05 in `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md`
  (under "##### LU-05": its tests will call your helper; build none of LU-05).
- What to build: a test helper `denseProduct()` (on the workspace, in the test file) that
  expands the etas and the U rows into dense L and U (with the pivot order: say exactly
  which product it forms, P·B·Q = L·U or the rows of B in their own order) and multiplies
  them, written apart from `recoveredRows` (do not call it: the two must be able to
  disagree); and the family: 40 seeded random sparse matrices, m from 4 to 160, the
  densities of `randomBasesMatchDenseSolve`, each factored with `factorize` at the
  constants' defaults; expectations: m pivots (if a matrix of the family is singular by
  the rule, say which seed and how you chose the family so that the row's claim is about
  nonsingular matrices, without bending it), the product equals B to 1e-10 relative (say
  relative to what: the largest magnitude of B, per entry), `fillRatio` finite.
- **`fillRatio` ≥ 1 is false in general (F1).** Assert it as the row words it on your 40
  matrices if it holds there, and say in the test's comment that it is a property of the
  family, not of the type; if it fails on a matrix of the family, do NOT bend the family:
  keep the row's assertion red in a second, bare test in
  `SparseLUFindingTests.swift`? No: that file is not yours. Instead leave the row's
  `fillRatio ≥ 1` line out of `theFactorsReconstructTheBasis`, add a test
  `theFillRatioOfTheFamilyIsAtLeastOne` that asserts it and is red, and report the seed
  and the ratio.
- **Do not bend the test to pass.** If the product misses B beyond 1e-10 on a matrix,
  report the matrix (seed, m, density), the largest miss and where; no repair (no source
  file is yours).
- See the test fail once for the right reason: against a `denseProduct()` stub that
  returns the zero matrix (keep the output as `S/logs/LU-04.6-red.log`), then the helper,
  then green: `cd PKG && swift test --filter ZTronLPNumericsTests.SparseLUTests >
  S/logs/LU-04.6-green.log 2>&1`; read its last line (74 tests before yours). Under 10 s
  in debug for your test.
- Clock: 5 minutes is the package, 8 a hard stop, from the first file you write to the kit
  (read and plan before the clock): if not green by then, stop, make no kit, report.
  Other agents build other copies at the same time; a slow build is noted and does not
  count.
- When green: `zsh S/snap.sh LU-04.6` (not chained after the test run with `;`).
- **Your final message: at most 30 lines** (model id, the clock, what `denseProduct()`
  forms, the family and what it showed, the largest relative miss seen, the smallest and
  largest `fillRatio` of the family, test counts, what you did not check). Anything longer
  in `S/authors/report-lu04.6.md`.
