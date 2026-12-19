# The author's report: PRE-21.5 (Sonnet 5.5 at high effort)

Saved by the session from the author's final message. 23:47:31 to 23:49:14 on its clock.

Green: `tighteningKeepsEveryIntegerPoint` passes, the red check fails it as it should, the
kit is made. The row held on the code.

- **Written:** only `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`: `import ZTronLPTestSupport`,
  `static let tighteningCount` (40 under `#if DEBUG`, 200 otherwise),
  `static func tighteningInstance(_ seed: UInt64) -> CompiledLP`, the test. No test of the
  suite changed.
- **The instances:** `InstanceGenerator.randomMILP(rows:columns:seed:upper:)`, seeds 0, 1,
  2, …; pure integer and integral data (the defaults); rows 2 to 4, columns 5 to 8, upper 1
  to 3 drawn in that order from `SeededGenerator(seed: seed &+ 0x5EED_0021)`.
- **The test:** `Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Rules.all.union(.boundTightening)))`;
  a missing list of `feasiblePoints` is an issue, for the model as given and the presolved
  one; an outcome that is not `.reduced` is an issue; the two lists must be equal.
- **On 40 (debug):** `40 instances, 0 failed, 51076 feasible points in all, M1 fired on 33
  instances, 71 bounds tightened, points per instance 2 to 9464, 0 instances without a point`.
- **On 200 (debug, count set to 200 and set back; 21 s):** `200 instances, 0 failed, 216066
  feasible points in all, M1 fired on 174 instances, 355 bounds tightened, points per
  instance 2 to 9986, 0 instances without a point`.
- **Red check:** the integer upper rounding made one unit too tight
  (`($0 + snap).rounded(.down) - 1`): 39 of 40 instances failed (24 with a different list,
  15 with an outcome that was not `.reduced`), 1 still passed. The line put back; `cmp`
  against kit PRE-21.4's file: the same.
- **Kit:** `kits/PRE-21.5`, 5 files (the four source files of 21.4 unchanged, and the test
  file).
- **Decisions of the author:** the mix constant `0x5EED_0021`; the suite's existing
  `Self.withM1` as the rules. Its first revert of the count hit the `#else` branch too; it
  restored the file from a backup copy it had made in the scratch folder and deleted the
  backup; the final file matches the kit.
- **Not checked:** a release build with the count of 200; whether the one instance that
  survived the red check has nothing tightened under the correct code.
