# Brief: group PRE-21 (bound tightening by activity, rule M1), steps 21.1 to 21.4

You build four steps of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. You are the author the specification's rows name (Fable 5.2 at high effort).
Steps 21.5 and 21.6 are not yours: other agents build them after you, on your result.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/665872153694/scratchpad/pre21`. The package is `S/pkg`
  (its `Sources` and `Tests` are the repository's as of now; `S/base` is the copy that
  `snap.sh` compares with: do not touch `S/base`).
- **Write only under `S/pkg/Sources` and `S/pkg/Tests`.** Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely). No git commands that change
  anything. No downloads. Do not call `lean` (its launcher downloads toolchains).
- **One kit per step:** right after a step is green, run `bash S/snap.sh PRE-21.1` (then
  `PRE-21.2`, …). A kit is a snapshot of every changed file, so finish a step before you
  start the next, and do not go back into an earlier step's code after its kit except to
  build the next step on it.
- **A step is a 5-minute package; 8 minutes is a hard stop.** If a step is not green 8
  minutes after you started it, stop, make no kit for it, and report where it stands.
  Note the clock (`date +%H:%M:%S`) at the start and end of each step.
- **Test first, seen red, then green.** For each step write its tests first and run them
  against a stub that compiles and does nothing (or against the code of the step before);
  say in the report what the red run showed; then the code; then green.
- Commands: `cd S/pkg && caffeinate -i swift test --filter PresolveMILPTests 2>&1 | tail -40`
  (the first build after a change in `ZTronLPCore` takes about 50 s). At the end of 21.4
  run the whole Core target once: `--filter ZTronLPCoreTests`. Do not run the whole suite:
  the session does.
- Lint: `cd S/pkg && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`. Two older lines about
  `UnscaledResolveTests.swift` are known; nothing new may appear. Rule D14: a literal like
  `1e-9` may stand only in a file named `Constants.swift`; add the two constants below to
  `Sources/ZTronLPCore/Constants.swift` (`CoreConstants`, each with its doc comment and a
  `Protects:` line, in that file's manner) and read them from a named static, the way
  `LinearPropagator.integerImprovement` reads `CoreConstants.integerImprovement`.
- Build what the rows say, as read below. Where a row or a reading does not hold on the
  code, do not bend the test or the rule to make it pass: report it. Add nothing the rows
  do not ask for (no new options, no switches, no extra rules).
- You cannot write a report file: your final message is the report.

## The rows (specification v0.2, §12; design §7.3)

§7.3, rule M1: "From row i and column j: for a_ij > 0, `x_j ≤ (ru − (L_i − a_ij·xl_j)) / a_ij`
and `x_j ≥ (rl − (U_i − a_ij·xu_j)) / a_ij` (mirrored for a_ij < 0), when the activities
involved are finite. Integer columns round inward. A bound is replaced only when it
improves by more than 1e-3·max(1, range) or becomes finite, to keep the passes finite."
This is a rule of mode `.boundsOnly`, the mode branch and bound uses: every row and column
stays, no step is recorded, the postsolve is the identity.

| Step | Do | Done when |
|---|---|---|
| PRE-21.1 | `tighten(row:column:)`: the two bounds of M1 (§7.3) from `impliedBounds(column:row:)`, applied through `setBounds` only when the activities involved are finite; gated by `.boundTightening`. | `aRowTightensAColumnBound`: `x + y ≤ 4` with y ≥ 1 and x in [0, 10] gives x ≤ 3; a row with an unbounded second column tightens nothing. |
| PRE-21.2 | Integer columns round inward: upper `floor(v + 1e-9)`, lower `ceil(v − 1e-9)`. | `integerBoundsRoundInward`: `2x ≤ 7` over an integer x gives x ≤ 3; a value of 3 − 1e-12 stays 3. |
| PRE-21.3 | The improvement threshold: a bound is replaced only when it improves by more than `1e-3·max(1, range)` or becomes finite. | `tighteningStopsOnSmallImprovements`: on `x ≤ y/2`, `y ≤ x/2 + 1` the passes end before `maxPasses` and the bounds are valid for the feasible set. |
| PRE-21.4 | `boundTightening()`: every active row and each of its columns, once per pass, in mode `.boundsOnly`; counts `boundsTightened`; crossed bounds beyond τ end as `.infeasible`. | `boundsOnlyKeepsEveryRowAndColumn` still passes; `tighteningThatCrossesBoundsIsInfeasible` passes. |

Files: `Sources/ZTronLPCore/Model/PresolveRules+MILP.swift` (new),
`Tests/ZTronLPCoreTests/PresolveMILPTests.swift` (new, one suite `PresolveMILPTests`),
`Sources/ZTronLPCore/Constants.swift` (two constants),
`Sources/ZTronLPCore/Model/PresolveWorkspace.swift` (one call in `runPasses` and its doc
comment), `Sources/ZTronLPCore/Model/Presolve.swift` (doc comments of
`Rules.boundTightening`, today "(reserved)", and of `Mode.boundsOnly`). Nothing else.

## What exists (read these first)

- `Sources/ZTronLPCore/Model/PresolveRules+Activity.swift`: `impliedBounds(column:row:)`
  and `impliedBounds(column:row:coefficient:)` return `(lower: Double?, upper: Double?)`,
  `nil` for an end the row says nothing about (infinite row bound, infinite activity of the
  other columns, a quotient that is not finite). Their doc comment says how the values are
  rounded.
- `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`: `setBounds(column:lower:upper:)` (the
  one place where a working bound changes; counts nothing, does not set `changed`),
  `record(_:rule:boundsTightened:)`, `changed`, `removing` (whether rows and columns may be
  removed), `rules`, `isInteger`, `xl`, `xu`, `feasibility`, `normalizeBounds(_:)` (integer
  rounding of rule 6 and the package's one judge of crossed bounds), `runPasses(stop:)`,
  and `singletonRows()`, the existing rule that tightens a bound from a row in both modes.
- `Sources/ZTronLPCore/Model/Presolve.swift`: `Presolve.run(_:tolerances:mode:options:)`,
  `Options(rules:maxPasses:…)`, `Rules`, `Statistics` (`boundsTightened`, `fired(_:)`).
- Tests that build a workspace directly: `Tests/ZTronLPCoreTests/CrossedBoundsRuleTests.swift`
  (`PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly, options: .init(rules: …))`),
  `PresolveActivityTests.swift`; `denseLP(...)` is the tests' model builder.
- Proofs, exact arithmetic (cite them in the doc comments by file and theorem name; they
  are in the repository under `verification/lean/`): the bounds themselves,
  `ImpliedFreeColumns.lean`: `implied_upper_pos`, `implied_lower_pos`, `implied_lower_neg`,
  `implied_upper_neg`. New for this group, `BoundTightening.lean` (read it at
  `S/lean/BoundTightening.lean`): `floor_round_valid`, `ceil_round_valid` (rounding inward
  with a snap ε keeps every integer point **when the computed value is within ε of the
  exact one**), `floor_round_invalid_beyond_eps`, `ceil_round_invalid_beyond_eps` (and not
  beyond), `tolerance_keeps_one_unit_more` (3 − 1e-12 stays 3),
  `relative_replacements_bounded_le` (N replacements of one column's range r₀ under the
  threshold θ and the crossing tolerance τ: N·θ ≤ r₀ + τ), `crossed_no_point`,
  `floor_below_lower_no_integer_point`, `large_range_defeats_threshold`.

## The readings (the session's; build exactly these)

**21.1.** In an extension of `PresolveWorkspace`:
`@discardableResult mutating func tighten(row: Int, column: Int) -> Int` looks the
coefficient up as `impliedBounds(column:row:)` does and calls
`tighten(row:column:coefficient:) -> Int`. It returns how many of the column's two bounds
it replaced (0, 1 or 2).
- `guard rules.contains(.boundTightening)` else 0.
- Both ends come from one call of `impliedBounds` (the row's activity before either end is
  written). A `nil` end is left alone. In this step an end is replaced when the implied
  value is strictly inside the working bound (implied upper < `xu`, implied lower > `xl`).
- One `setBounds` call with both ends. It does not `record`, does not set `changed`, and
  does not judge bounds that cross: those are the caller's (21.4).
- Test `aRowTightensAColumnBound` as the row says, plus: the gate (without the member in
  `rules`, nothing changes), a negative coefficient, a lower bound from a `≥` row.

**21.2.** For `isInteger[column]`: upper `(v + snap).rounded(.down)`, lower
`(v − snap).rounded(.up)`, `snap` = `CoreConstants.boundTighteningIntegerSnap = 1e-9`. Not
gated by `.integerRounding`: it is M1's own rounding. Tests as the row says, and the lower
side mirrored (`2x ≥ 5` gives x ≥ 3; a value of 2 + 1e-12 stays 2).
- **Known, and not yours to change:** the snap is absolute, and for integer values of
  about 1e7 and above the rounding of the quotient itself exceeds 1e-9, so a feasible
  integer point can be cut off (measured by the session in exact arithmetic; the package's
  own `integerSnap(_:)` of rule 6 is relative for that reason). The row's rule is built as
  written; the session keeps the consequence as a failing test of its own. Say in the doc
  comment that the rounding is valid where the computed value is within the snap of the
  exact one (`floor_round_valid`), and do not widen the snap.

**21.3.** `CoreConstants.boundTighteningImprovement = 1e-3`. With `range = xu − xl` of the
working bounds as they stand when `tighten` is called (one range for both ends): the upper
bound is replaced only if it is `+∞` (it becomes finite) or `xu − new > 1e-3·max(1, range)`;
the lower bound likewise. For an integer column the rounded value is the one judged.
- **Read literally:** when exactly one end is infinite the range is `+∞`, so the finite end
  can never improve by more than the threshold and stays; only the infinite end can become
  finite. Say so in the doc comment and pin it with a green test
  (`aFiniteEndOfAHalfBoundedColumnIsNotImproved`).
- Test `tighteningStopsOnSmallImprovements`: x, y continuous in [0, 10], rows
  `x − y/2 ≤ 0` and `y − x/2 ≤ 1`. In this step drive it by hand: a pass is each row and
  each of its columns once; repeat until a pass replaces nothing. It ends before
  `maxPasses` (20): print the number of passes. The bounds are valid for the feasible set
  (its vertices are (0,0), (0,1) and (2/3, 4/3)): `xl ≤ 0`, `yl ≤ 0`, `xu ≥ 2/3`,
  `yu ≥ 4/3`; print how far `xu` and `yu` end from 2/3 and 4/3. For the red run: without
  the threshold the same loop takes more passes; print how many.

**21.4.** `mutating func boundTightening() -> String?` (a reason when the run is
infeasible, as the other rules return it):
- `guard rules.contains(.boundTightening), !removing` else `nil`: **mode `.boundsOnly`
  only.** In mode `.full` the rule does nothing (rows, duals and bases are postsolved there
  and a tightened bound has no postsolve step). Check that `removing` is the flag that
  tells the modes apart, and say in the report if it is not.
- Every active row in index order, each active column of the row in the row's stored order
  (`lp.aT`), once per pass: `tighten(row:column:coefficient:)`. When it replaced k > 0
  bounds: `record(nil, rule: .boundTightening, boundsTightened: k)` and `changed = true`.
  Then, if `xl[column] > xu[column]`: `if let reason = normalizeBounds(column) { return reason }`,
  the package's one judge (bounds that cross beyond the tolerance, and any crossing of an
  integer column's rounded bounds, are infeasible; a continuous column within the tolerance
  takes the midpoint, as that function documents). No new judge.
- Called from `runPasses` right after `activityInfeasibility()` and before
  `redundantRows()` ("M1 after P1": the order rows MPR-01.3 and PRE-22.5 of the
  specification give): `if let reason = boundTightening() { return .infeasible(reason) }`.
  Bring the doc comment of `runPasses` up to date.
- **`Rules.all` does not change** in these steps (that is 21.6): tests name the member,
  for instance `options: .init(rules: Presolve.Options.Rules.all.union(.boundTightening))`.
- Tests: `tighteningThatCrossesBoundsIsInfeasible` on a model only M1 decides, for
  instance `x + y ≤ 2`, `x − y ≥ 3`, x, y in [0, 10]: `.reduced` without the member (P1's
  test reads the bounds as given), `.infeasible` with it. Mode `.full` with the member
  named: nothing changes. `statistics.fired(.boundTightening)` and
  `statistics.boundsTightened` count what happened. The system of 21.3 through
  `Presolve.run(…, mode: .boundsOnly, …)`: it ends, the bounds are valid. The existing
  `PresolveTests/boundsOnlyKeepsEveryRowAndColumn` passes unchanged (it runs the default
  rules; also run its model with the member named and say what the bounds are then).
- Then the whole Core target (`--filter ZTronLPCoreTests`) and the lint. Names that fail
  in the repository today are listed in
  `/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/redgreen-pre20/whole-suite-checkout-final.red-both.txt`
  (the whole suite, 193 names): report any failing name of the Core target that is not in
  that list.

## The report (your final message)

Per step: start and end time, the files changed, what the red run showed, what the green
run printed (the numbers), the kit made. Then: the Core target's result line and any new
failing name; the lint's lines; every place where a row or a reading did not hold on the
code and what you did; decisions of your own (signatures, names, where a constant is
read); what you did not do or could not check. Plain words, numbers with what they count.
