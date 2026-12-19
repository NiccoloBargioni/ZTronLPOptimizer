# Brief: step PRE-21.5 (test only: bound tightening keeps every integer point)

You add one test to a Swift 6 package (an LP/MILP solver; Swift Testing) in a scratch
copy. You are the author the specification's row names (Sonnet 5.5 at high effort). Steps
21.1 to 21.4 are built in the copy already; 21.6 comes after you.

## Rules

- S = `/private/tmp/claude-501/s/665872153694/scratchpad/pre21`; the package is `S/pkg`.
- **Write only `S/pkg/Tests/ZTronLPCoreTests/PresolveMILPTests.swift`** (add to the suite
  `PresolveMILPTests` that is there; change none of its tests). No source change is part
  of the step. Never write into `/Users/admin/Documents/ZTronLPOptimizer`. No git commands
  that change anything, no downloads, do not call `lean`.
- For the red check only, you may break a line of
  `S/pkg/Sources/ZTronLPCore/Model/PresolveRules+MILP.swift` and must put it back exactly:
  afterwards `cmp` it against `S/kits/PRE-21.4/Sources/ZTronLPCore/Model/PresolveRules+MILP.swift`
  and say in the report that they are the same.
- A step is a 5-minute package; **8 minutes is a hard stop**: if the test is not green
  then, stop, make no kit, report where it stands. Note the clock at start and end.
- Command: `cd S/pkg && caffeinate -i swift test --filter PresolveMILPTests 2>&1 | tail -40`.
- When green: `bash S/snap.sh PRE-21.5`.
- Where the row does not hold on the code, do not bend the test: report it.
- You cannot write a report file: your final message is the report.

## The row

| Step | Do | Done when |
|---|---|---|
| PRE-21.5 | Test only: validity by enumeration. | `tighteningKeepsEveryIntegerPoint`: on 200 small `randomMILP` instances (40 in debug) `IntegerEnumeration.feasiblePoints` is unchanged. |

## The reading (build exactly this)

- The instances: `InstanceGenerator.randomMILP(rows:columns:seed:integerFraction:upper:integralData:)`
  (`Sources/ZTronLPTestSupport/Generators.swift`), pure integer (`integerFraction: 1`, the
  default) with integral data (the default), small enough for the enumeration: rows 2 to
  4, columns 5 to 8 and `upper` 1 to 3, all chosen from the seed, seeds 0, 1, 2, …
  A `static func tighteningInstance(_ seed: UInt64) -> CompiledLP` and a
  `static let tighteningCount` (40 under `#if DEBUG`, else 200), so that step 21.6 can use
  the same instances.
- The oracle: `IntegerEnumeration.feasiblePoints(of:)`
  (`Sources/ZTronLPTestSupport/Enumeration.swift`); `nil` means "no list", which the test
  must not accept in silence: every instance must give a list for the model as given and
  for the presolved one (record an issue otherwise).
- The run: `Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Presolve.Options.Rules.all.union(.boundTightening)))`.
  Its outcome is `.reduced` on every instance (x = 0 is feasible), and the list of
  feasible points of `pre.reduced` is equal to the list of the model as given.
- Print one line: instances, the total number of feasible points, on how many instances
  `pre.statistics.fired(.boundTightening) > 0`, the total of `pre.statistics.boundsTightened`,
  and the smallest and largest number of points of an instance. An instance with no
  feasible point but x = 0 is fine; say how many there are.
- The red check: break the rule once so that it cuts a point off (for instance make the
  integer rounding one unit too tight) and see the test fail; say how many instances
  failed; put the line back (see the rules).
- Also say, from a run with the count set to 200 and set back (debug build is fine): the
  same numbers on 200.

## The report (your final message)

Start and end time; what the red check showed; the printed line on 40 and on 200; the
`cmp` result; the kit; anything in the row or the reading that did not hold; decisions of
your own; what you did not check. Plain words, numbers with what they count.
