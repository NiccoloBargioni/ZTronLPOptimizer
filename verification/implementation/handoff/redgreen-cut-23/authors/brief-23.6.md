# Brief: step CUT-23.6 (test only): clique cuts by enumeration

You write one step of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. It is a test-only step: you change no file under `Sources`.

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/cut23`,
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (built; steps
  CUT-23.1 to 23.5 are in it: `CutFamily.clique`, `Cuts.clique`, `cliqueCuts`, the loop).
- **Write only** in `PKG/Tests/ZTronLPBranchAndBoundTests/CliqueCutTests.swift` (add an
  extension at the end, `// MARK: - CUT-23.6: clique cuts by enumeration`), in `S/logs` and
  `S/authors`. Never write into `/Users/admin/Documents/ZTronLPOptimizer`. No git command
  that changes anything, no download, no sub-agent, no background job, nothing in `/tmp`.
- The row: "**Test only: 200 set-packing models (debug 40; at most 12 binaries), `Cuts`
  with only `clique` on.** Done when `cliqueCutsAreValidByEnumeration`: every cut holds to
  1e-7 at every point of `IntegerEnumeration.feasiblePoints`; the optimum equals
  `IntegerEnumeration.optimum` with `clique` on and off; twenty deterministic runs are
  identical."
- Read first: the author's report `S/authors/report-23.md` (what was built, its open
  choices, how a test reaches the cuts the loop made: the summary, the pool, a test seam),
  the tests already in `CliqueCutTests.swift` and their helpers, the same kind of test of
  the families before (`Tests/ZTronLPBranchAndBoundTests`: search for
  `ByEnumeration` in the MIR and knapsack cover tests, and reuse their way of building
  models, of reading the cuts and of printing a summary), and
  `Sources/ZTronLPTestSupport/Enumeration.swift`.
- The models: 200 in release, 40 in debug, seeded (`SeededGenerator` as the file's other
  tests), set packing: at most 12 binary columns, rows `Σ_{j ∈ S} x_j ≤ 1` over subsets of
  2 to 4 columns, a positive cost maximized (or its negative minimized), **built so that
  the LP optimum is fractional on most of them and a clique larger than every row exists
  on a good part** (pairwise rows over an odd cycle or over a K4/K5 give that); feasible
  always (0 is a point).
- For each model, with `Cuts` that has only `clique` on: (1) every cut the loop made
  (however the author's report says a test reads them) holds to 1e-7 at every point of
  `IntegerEnumeration.feasiblePoints(lp)`; (2) the search's answer is `.optimal` with the
  objective of `IntegerEnumeration.optimum(lp)` to 1e-7, with `clique` on and with every
  family off; (3) twenty runs with `deterministic: true` are identical (status, objective,
  primal, `nodesProcessed`, `lpIterations`, the cut summary) — do this on the first 10
  models in debug and on 20 in release if all 200 are too slow, and say so.
- Print one summary line (models, models with a fractional root, models where a clique cut
  was applied, cuts checked against how many points, optima compared), so a run that
  compares nothing is seen. If fewer than a third of the models get a clique cut applied,
  change the generator, not the test's claims.
- **Do not bend the test to pass.** If a model fails, the test stays as the row words it,
  and you report the seed, the model, the cut and the point (a finding about the code,
  not yours to repair).
- See it fail once for the right reason: run it against a deliberately wrong expectation
  of yours in a scratch edit (for instance asking that every cut holds with a right-hand
  side smaller by 1), keep that output as `S/logs/CUT-23.6-red.log`, restore, then the real
  run `cd PKG && swift test --filter ZTronLPBranchAndBoundTests.CliqueCutTests > S/logs/CUT-23.6-green.log 2>&1`
  and the same with `-c release` (`S/logs/CUT-23.6-release.log`). Read the last line of
  each ("Test run with N tests …").
- Clock: 5 minutes is the package, 8 a hard stop (not counting the release build): if the
  test is not written and run by then, stop and report where it stands.
- When green: `zsh S/snap.sh CUT-23.6`.
- **Your final message: at most 30 lines** (the clock, the summary lines of the debug and
  the release run, the test counts, anything that failed with its seed, what you did not
  check). Put anything longer in `S/authors/report-23.6.md`.
