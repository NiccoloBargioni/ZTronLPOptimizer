# Brief: step PRE-21.6 (`.boundTightening` joins the default rules)

You build the last step of group PRE-21 in a scratch copy of a Swift 6 package (an LP/MILP
solver; Swift Testing). You are the author the specification's row names (Fable 5.2 at
high effort). Steps 21.1 to 21.5 are built in the copy already; read
`S/pkg/Sources/ZTronLPCore/Model/PresolveRules+MILP.swift` and
`S/pkg/Tests/ZTronLPCoreTests/PresolveMILPTests.swift` first.

## Rules

- S = `/private/tmp/claude-501/s/665872153694/scratchpad/pre21`; the package is `S/pkg`.
- **Write only under `S/pkg/Sources` and `S/pkg/Tests`.** Never write into
  `/Users/admin/Documents/ZTronLPOptimizer`. No git commands that change anything, no
  downloads, do not call `lean`.
- A step is a 5-minute package; **8 minutes is a hard stop**: if it is not green then,
  stop, make no kit, report where it stands. Note the clock at start and end.
- Test first, seen red (before `.all` changes), then green.
- Commands: `cd S/pkg && caffeinate -i swift test --filter PresolveMILPTests 2>&1 | tail -40`;
  then once `--filter "ZTronLPCoreTests|ReviewPRE18SimplexGapTests"`. Do not run the whole
  suite: the session does, right after you.
- Lint: `cd S/pkg && bash Scripts/lint.sh . 2>&1 | grep "^lint:"` (two older lines about
  `UnscaledResolveTests.swift` are known; nothing new).
- When green: `bash S/snap.sh PRE-21.6`.
- Where the row does not hold on the code, do not bend the test: report it. Add nothing
  the row does not ask for.
- You cannot write a report file: your final message is the report.

## The row

| Step | Do | Done when |
|---|---|---|
| PRE-21.6 | `.boundTightening` joins `.all`. | `tighteningFindsSomethingOnMostInstances`: at least one bound tightens on more than half of the 200 instances; filter `PresolveMILPTests`. |

## The reading (build exactly this)

- `Presolve.Options.Rules.all` (`Sources/ZTronLPCore/Model/Presolve.swift`) gains
  `.boundTightening`; its doc comment and the doc comments of `Rules.boundTightening` and
  `Mode.boundsOnly` say what is true now: the rule (M1, §7.3) is among the default rules
  since PRE-21.6 and runs in mode `.boundsOnly` only, so the default presolve of an LP
  (mode `.full`) does what it did, and branch and bound's root presolve
  (`BranchAndBound.swift`: `Presolve.run(problem, tolerances:, mode: .boundsOnly)`)
  tightens bounds by M1 from now on.
- Test `tighteningFindsSomethingOnMostInstances` in the suite `PresolveMILPTests`: on the
  instances of step 21.5 (`tighteningInstance(_:)`, `tighteningCount`; 200 in a release
  build, 40 in debug) the **default** run `Presolve.run(lp, mode: .boundsOnly)` has
  `statistics.fired(.boundTightening) > 0` on more than half. Print the count. Red before
  `.all` changes (0 instances).
- A second small test: the default run in mode `.full` on a few of the instances reports
  `statistics.fired(.boundTightening) == 0` and the same reduced problem as a run whose
  rules leave the member out.
- **An older test that this step makes false on purpose:**
  `Tests/ZTronLPSimplexTests/ReviewPRE18SimplexGapTests.swift`,
  `theInfeasiblePlantSurvivesOnlyWithoutBoundTightening`. Its first expectation is
  `!Presolve.Options.Rules.all.contains(.boundTightening)`, written to turn red the day
  the rule joins `.all`, and its comment says the plant of PRE-18.1 survives only because
  the rule is reserved. What is true now: the rule is among `.all`, and the plant still
  survives the LP presolve because M1 does nothing in mode `.full`; in mode `.boundsOnly`
  the presolve does decide it. Bring the test up to date and say so in its comment (what
  changed, when: PRE-21.6, 2026-12-14): expect `.all.contains(.boundTightening)`, keep the
  hand computation, keep `Presolve.run(lp).outcome == .reduced`, and add what
  `Presolve.run(lp, mode: .boundsOnly).outcome` is (measure it; if it is not infeasible,
  report that and assert what it is). Rename the test to
  `theInfeasiblePlantSurvivesTheLPPresolveBecauseM1RunsOnlyWhereRowsStay`. Change nothing
  else in that file.
- **Two doc comments the earlier steps left stale** (doc only, no code): the comment of
  `record(_:rule:boundsTightened:)` in `PresolveWorkspace.swift` lists what one firing is
  per rule and has no entry for `.boundTightening` (one entry, row and column, at which at
  least one bound was replaced; mode `.boundsOnly`; no step); the comment of
  `Statistics.boundsTightened` in `Presolve.swift` says "by a singleton row, by integer
  rounding" and M1 adds to it too. Bring both up to date.
- Any other test of the Core target or of that suite that fails after the change and
  passed before: do not repair it; report its name and what it expects.

## The report (your final message)

Start and end time; the files changed; what the red run showed; what the green run printed
(the count on 40; also on 200 with the count set to 200 and set back, in a debug build);
the result lines of the two filters and any failing name that is not in
`/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/redgreen-pre20/whole-suite-checkout-final.red-both.txt`;
the lint's lines; the kit; anything that did not hold; decisions of your own; what you did
not check.
