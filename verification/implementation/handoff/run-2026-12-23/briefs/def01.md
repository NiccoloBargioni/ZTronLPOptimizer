# Brief: group DEF-01 (D1: certified postsolve), steps 1 to 8

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-author.md` first: it is
part of this brief.

- GROUP = `DEF-01`. PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu06/review/tree`
  (the folder's name is old: it is a lane copy at the repository's state of today with group
  DEF-00 on top: `AuditOptions`, `SolveContext.audit`, `DefenseEvent` with its thirteen
  kinds, `SolveRecord.defenses`, `DefenseLog`, `SimplexEngine.defenseLog`,
  `SimplexOutcome.defenses`, `Simplex.faults`; its debug build is a day old, so the first
  build recompiles most targets: that time is not on a step's clock; say the seconds).
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/def01` (`base`, `kits`, `logs`,
  `authors/scratch` are there; the kit tool is `snap.sh` as in the rules).
- Read: `R/SPECIFICATION-v0.2.md`: the rows under "##### DEF-01" (line 5571) with the
  group's note, design §13.1 (line 5883) and §13.0, §4.2 (the table the repair follows: a
  second answer may only improve on the first); the rows of DEF-00 and the report of its
  author `/private/tmp/claude-501/s/149215044765/scratchpad/def00/authors/report.md` (how
  `Simplex.solveReduced` carries a `DefenseLog` through its second runs and its runs
  without presolve: your event of row 4 goes the same way); `Simplex+UnscaledCheck.swift`
  and its test `ScalingOptimalityTests`; in `Simplex.swift` the function
  `resolved(first:…)` of STB-02 (the group's note: if it exists, row 4 calls it; say which
  you found); `Presolve.swift`: `expandPrimal`, `expandDuals`, the basis expansion and the
  steps' records; `InteriorPoint.swift`: where the postsolved answer is built.
- **Files of the rows:** `Sources/ZTronLPCore/Model/OptimalityCheck.swift` (new),
  `Sources/ZTronLPCore/Model/Presolve.swift`, `Sources/ZTronLPSimplex/Simplex.swift`,
  `Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift`,
  `Sources/ZTronLPInteriorPoint/InteriorPoint.swift`,
  `Tests/ZTronLPSimplexTests/CertifiedPostsolveTests.swift` (new, suite
  `CertifiedPostsolveTests`); row 6's test goes into a new file
  `Tests/ZTronLPInteriorPointTests/CertifiedPostsolveInteriorPointTests.swift` (list it as
  an open choice). **Two other agents edit `Presolve.swift` and files beside it today (the
  doubleton rule's repairs) and one built on `Simplex.swift` yesterday: keep each of your
  changes in those two files to a few contiguous blocks, put new code into
  `OptimalityCheck.swift` or a new extension file where a row allows it, and list the line
  ranges of every block per shared file in the report.** Do not touch
  `PresolveRules+*.swift`, `PresolveWorkspace.swift`, `BranchAndBound.swift`,
  `SearchTree.swift`, `Portfolio.swift` or anything under `Scripts`.
- **The measure must not refuse a healthy answer** (the owner's rule). Rows 3 and 4 put a
  check on every presolved LP solve of the package, in the default. Before row 4 changes
  any answer, measure with row 3's code what the three measures and the two basis tests
  give on clean answers: the 60 planted instances of the row, the 13 netlib instances, and
  **every presolved solve of the whole targets `ZTronLPSimplexTests` and
  `ZTronLPCoreTests`** (a package-level counter and a largest-value record are enough;
  remove or keep them as the rows say). Report the largest clean value of each measure
  against its limit, with the instance. A clean answer over the limit is one of two
  things, and you must say which by looking: (a) the limit is too tight for honest
  rounding (then the limit is weakened by the measured error, an open choice with the
  numbers), or (b) the postsolve of some rule really returns a wrong dual, reduced cost or
  basis (then it is a finding in that rule: a bare failing test in the finding file with
  the smallest instance, your grade, no repair; the check stays as the row says). Known
  open findings in this area, so that you can tell them from new ones: the specification's
  §13.17 item 59 (the default LP presolve; its point (j)) and item 76 (the doubleton rule
  under `presolve: .reduce`).
- Row 4: "the first answer with a warning" when the repair is not better: a healthy first
  answer is never replaced by a failure. Count the second solves (`postsolveRepairs`) and
  give, for the whole Simplex target, how many solves were repaired without a planted
  fault (expected 0; any other number is to be explained per instance in the report).
- Row 5's hook and row 7's snapshots are `package`, off by default: with them off nothing
  changes by one bit (pivot-sequence pins of other groups: `DualLoopTests`, the netlib
  pins: run them after row 4 and after row 8). Row 7's bound "steps × (m + n) ≤ 50,000,000"
  is a constant (the target's `Constants.swift`).
- Row 8 ends a solve as a numerical failure **only under the `.presolve` audit**; without
  the audit nothing of rows 7 and 8 runs.
- Whole test targets before step 1 and after step 8: `ZTronLPCoreTests`,
  `ZTronLPSimplexTests`, `ZTronLPInteriorPointTests` (names before and after, as the rules
  say).
- No new mathematics is expected here: the measures are the optimality conditions of a
  linear program (primal feasibility, dual feasibility, complementary slackness, m basic
  entries). If a row needs a claim beyond them, the rules' stop applies.
- Each of steps 1 to 7 is reviewed alone afterwards from its kit, and the group by a fresh
  reviewer.
- Finding file, if needed: `Tests/ZTronLPSimplexTests/CertifiedPostsolveFindingTests.swift`
  (suite `CertifiedPostsolveFindingTests`).
