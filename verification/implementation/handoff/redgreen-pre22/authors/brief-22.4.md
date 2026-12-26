# Brief: step PRE-22.4 (test only: the bound rules keep the optimum, by enumeration)

You write one test step of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in
a scratch copy. You are the author the specification's row names (Sonnet 5.5 at high
effort). Steps 22.1 to 22.3 are built (another author, just before you); step 22.5 comes
after you.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22`. The package is `S/pkg`
  (built; it holds steps 22.1 to 22.3). Do not touch `S/base` or `S/kits`.
- **Write only `S/pkg/Tests/ZTronLPCoreTests/PresolveMILPTests.swift`** (append under
  `// MARK: - PRE-22.4: validity by enumeration`) **and files under `S/logs`.** No change
  under `S/pkg/Sources`: this step has no code. Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely). No git command that changes
  anything. No downloads.
- **The step is a 5-minute package; 8 minutes is a hard stop.** Note the clock
  (`date +%H:%M:%S`) when you start writing and when the test is green. If it is not green
  8 minutes after you started, stop and report where it stands. Reading before you start is
  not on the clock: read first.
- Command: `cd S/pkg && caffeinate -i swift test --filter ZTronLPCoreTests.PresolveMILPTests 2>&1 | tail -40`.
  Read the last line ("Test run with N tests … passed/failed"). Keep the green output in
  `S/logs/PRE-22.4-green.log`. When green: `zsh S/snap.sh PRE-22.4`.
- **Seen red:** the step has no code, so show that the test can fail: make one of the
  three rules wrong for one run (for instance in `dominatedColumnsAsBounds()` take the other
  bound), run the test, keep the output in `S/logs/PRE-22.4-red.log`, say how many
  instances failed, and put the source back exactly (check with
  `cmp S/pkg/Sources/ZTronLPCore/Model/PresolveRules+MILP.swift S/kits/PRE-22.3/Sources/ZTronLPCore/Model/PresolveRules+MILP.swift`).
- Lint: `cd S/pkg && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`; lines about
  `UnscaledResolveTests.swift` are known; nothing new may appear.
- Do not bend the test to make it pass. If an instance's optimum differs, that is a
  finding: keep the test as the row says, report the seed, the model and the two objectives.
  Repair nothing.
- You cannot write a report file: your final message is the report.

## The row

| Step | Do | Done when |
|---|---|---|
| PRE-22.4 | Test only: validity by enumeration. | `boundRulesKeepTheOptimum`: on 200 small `randomMILP` instances (40 in debug) `IntegerEnumeration.optimum` has the same objective before and after, to 1e-9. |

## What exists (read these first)

- `S/pkg/Tests/ZTronLPCoreTests/PresolveMILPTests.swift`: the suite; PRE-21.5's
  `tighteningKeepsEveryIntegerPoint` is the model for this test (`tighteningCount`: 40 in a
  debug build, 200 else; `tighteningInstance(_:)`: the `seed`-th small pure-integer
  `randomMILP`; a missing list of the enumeration is an issue, not a pass; a summary line
  is printed). Use the same instances and the same count.
- `S/pkg/Sources/ZTronLPCore/Model/PresolveRules+MILP.swift`: the three rules of 22.1 to
  22.3, `redundantRowsAsBounds()`, `forcingRowsAsBounds()`, `dominatedColumnsAsBounds()`
  (mode `.boundsOnly`; not yet called from the presolve's pass: that is 22.5), and M1's
  `boundTightening()`.
- `IntegerEnumeration.optimum(of:)` and `feasiblePoints(of:)` in
  `S/pkg/Sources/ZTronLPTestSupport/Enumeration.swift`; `InstanceGenerator.randomMILP` in
  `Generators.swift` (a maximisation with nonnegative coefficients and `≤` rows).
- What is proved (`S/lean/BoundRulesAsBounds.lean`, exact arithmetic): P2 and P3 keep every
  mixed-integer feasible point; P4 keeps the optimum but **not** every point. So this test
  compares optima, not lists of points.

## The reading (the session's; build exactly this)

- The three rules are not in the pass yet, so the test drives them by hand on a workspace
  in mode `.boundsOnly` with the default rules: a helper
  `static func boundRulesByHand(_ ws: inout PresolveWorkspace) -> String?` that repeats a
  pass until `ws.changed` stays false (and at most 20 passes): set `ws.changed = false`,
  then `boundTightening()` (M1), `redundantRowsAsBounds()`, `forcingRowsAsBounds()`,
  `dominatedColumnsAsBounds()`, returning the first reason a rule gives. Then
  `ws.assemble()` gives the presolved problem (`.reduced`). Read how the existing tests
  build a workspace (`workspace(_:rules:)`) and check which members are internal
  (`@testable import ZTronLPCore`).
- `boundRulesKeepTheOptimum`: for each instance `IntegerEnumeration.optimum(of: lp)` and
  `IntegerEnumeration.optimum(of: presolved.reduced)`: both there, objectives equal to
  1e-9; a reason from a rule on a feasible instance is an issue; a `nil` on one side only is
  an issue; the row and column counts of the presolved problem are those of the model.
  Also: the optimal point of the presolved problem is feasible for the model as given
  (it is among `feasiblePoints(of: lp)`), which is what "the postsolve is the identity" says.
- Count and print in one summary line: instances, failed, on how many instances each of
  the three rules fired (`ws.statistics.fired(...)`), how many rows were freed and columns
  fixed in all.
- **A test that the rules never touch proves nothing.** If one of the three rules fires on
  fewer than 5 of the instances of the row's family (likely for P3 and P4: every cost
  there pushes its column against its rows), say so in the report and add a second test
  `boundRulesKeepTheOptimumWhereTheyFire` over a second family built from the same
  instances so that each rule fires on at least a quarter of them, compared the same way.
  For instance through `lp.with…`/`CompiledLP(...)` copies: flip the sign of the cost of
  some columns chosen from the seed (those columns are then dominated at their lower
  bound), and set the upper bound of one row chosen from the seed to 0 (with nonnegative
  coefficients and lower bounds 0 that row is forcing). Keep the models pure integer with
  integral data so the enumeration lists them. Print its own summary line.
- A release build reads 200 instances; you run the debug build (40). Do not run a release
  build: the session does.

## The report (your final message)

Start and end time; the summary lines the test printed; what the red run showed (which
rule was made wrong, how many instances failed); the last line of the green run; the kit;
the lint's lines; whether the second test was needed and why; any instance whose optimum
differs (seed, model, objectives); what did not hold in this brief on the code; what you
did not do or could not check. Plain words, numbers with what they count.
