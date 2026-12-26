# Brief: step TRE-01.7 (test only): propagation at the nodes keeps the optimum

You write one test-only step of a Swift 6 LP/MILP solver package in a scratch copy.
**State your exact model id in the first line of your final message.**

- S = `/private/tmp/claude-501/s/149215044765/scratchpad/tre01`,
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (built in debug;
  steps TRE-01.1 to 01.6 are in it: `SearchOptions(nodePropagation:)` on
  `BranchAndBound`, global bounds in the tree, root propagation, reduced-cost fixing into
  the global bounds, propagation at each node, inheritance of tightened bounds; the
  option is OFF by default).
- **Write only** in `PKG/Tests/ZTronLPBranchAndBoundTests/NodePropagationTests.swift`
  (suite `NodePropagationTests`, 27 tests; add under
  `// MARK: - TRE-01.7: propagation keeps the optimum`) and, only as point 3 below says,
  in `PKG/Tests/ZTronLPBranchAndBoundTests/NodePropagationFindingTests.swift`; logs in
  `S/logs`, your report `S/authors/report-tre01.7.md`, scratch in `S/authors/scratch7/`.
  **No source file changes.** Never write into `/Users/admin/Documents/ZTronLPOptimizer`
  (read it freely). No git command that changes anything, no download, no sub-agent, no
  review, no mutation run, no background job left, nothing in `/tmp`. Do not call `lean`,
  `lake` or `elan`.
- **The row:** "TRE-01.7 | Test only: 100 small MILPs (debug 25),
  `SearchOptions(nodePropagation: true)` against `.none`, deterministic. | Done when
  `propagationKeepsTheOptimum`: same status and objective to 1e-9; the node LPs, summed
  over the models, rise by at most 5% (the test prints both sums); twenty runs with
  propagation on are identical."
- **Read first:** `S/authors/report-tre01.md` (the author of steps 1 to 6: what each step
  built, its open choices, the measurements on 12 small models, the determinism test it
  already wrote, and **finding F1: with the option on, 4 of 40 small MIXED models (6 × 18,
  seeds 27, 35, 37, 57 of 21–60) end `.numericalFailure` at default settings, where all
  40 are `.optimal` without the option; cause measured: the continuous bounds handed to
  the node LP**; its red test is `NodePropagationFindingTests/
  noMixedModelEndsInANumericalFailureWithPropagation`), the existing tests of the suite
  (how they build small MILPs and compare two searches; which generators of
  `Sources/ZTronLPTestSupport` they use), and the rows of TRE-01 in
  `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (under "##### TRE-01").
- What to build:
  1. `propagationKeepsTheOptimum` as the row words it: 100 small MILPs in release, 25 in
     debug (`#if DEBUG`), seeded, from the package's generators (say which, with sizes;
     "small MILPs": integer and mixed models in the generator's own proportion: do not
     choose the family to avoid F1), each solved deterministic with
     `SearchOptions(nodePropagation: true)` and with `.none`, everything else default:
     the same status; objectives equal to 1e-9 (say relative to what; note that the
     default gap is 1e-4, so two searches may legitimately stop at different points
     inside the gap: the author of step 6 met exactly this: read how it compared, and if
     "to 1e-9" as worded needs a gap of zero or a comparison of proved optima, say what
     you did and why; do not loosen 1e-9 into the gap silently); the sum of node LPs over
     the models with the option on is at most 1.05 times the sum without (print both sums
     and both node counts); twenty runs with the option on are identical (status,
     objective bits, nodes, LP iterations, the event list if the suite compares it) on a
     subset you name (all 25 in debug if it fits in a minute).
  2. **See it fail once for the right reason** before it is green: against a stub in the
     TEST (for example the option left off in the "on" search plus an expectation that
     at least one node is closed by propagation over the family, or the 5 % line asked
     the wrong way round), output in `S/logs/TRE-01.7-red.log`; then the true test,
     `S/logs/TRE-01.7-green.log`.
  3. **If the row's test is red as worded because of F1** (a model of the family ends
     `.numericalFailure` with the option on): do NOT bend the family and do not repair.
     Then (a) the row's test, exactly as worded on the whole family, goes into
     `NodePropagationFindingTests` under the name
     `propagationKeepsTheOptimumOnTheWholeFamilyAsTheRowSays` (red; its comment gives the
     seeds, the statuses and that the cause is F1's); (b) `propagationKeepsTheOptimum` in
     the regular suite asserts on the same family: for every model, the option never
     changes a status into another DEFINITE answer (optimal against infeasible, a
     different optimum beyond 1e-9 where both are optimal: these would be new findings,
     far worse than F1: report them first); the only difference allowed is
     `.numericalFailure` with the option on, on exactly the seeds you measured (listed in
     the test, so a new one turns it red); the 5 % line and the twenty runs as the row
     says, over the models that are solved both ways. Say in the report that the row is
     met only in this form.
  4. Release: the row says "100 small MILPs (debug 25)": run the test once in release
     (`swift test -c release --filter ZTronLPBranchAndBoundTests.NodePropagationTests`;
     this lane has no warm release build: it can take 15 to 25 minutes on this machine:
     start it only after the debug run is green and the kit is made, note its minutes,
     log `S/logs/TRE-01.7-release.log`; if it is not done 30 minutes after you started
     it, stop it by its process id and say "release not run").
- Command: `cd PKG && swift test --filter ZTronLPBranchAndBoundTests.NodePropagationTests`
  (green at the kit). Kit, on the green tree only:
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh /private/tmp/claude-501/s/149215044765/scratchpad/tre01 /private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg TRE-01.7`
  (cumulative: it lists the five files of kit TRE-01.6, whose four source files must be
  byte for byte kit TRE-01.6's: check with `cmp`; and the finding file if you wrote in
  it).
- Clock: a 5-minute package, 8 minutes a hard stop from your first written line to the
  kit, the release run apart; a build that is slow because the machine is loaded (it is:
  load average 500 to 900, other builds and an iOS Simulator of the owner's) is noted
  with its seconds and does not count. **Do not bend a test to pass.** Report file: what
  the test pins, the family, the sums, the seeds that differ, red and green counts, the
  release result, what you did not check. **Final message: at most 25 lines**, model id
  first, anything worse than F1 first.
