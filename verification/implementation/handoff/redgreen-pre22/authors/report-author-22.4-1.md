PRE-22.4 report (test only; both tests green in the debug build, 40 instances each, and seen red).

**Clock.** I started writing at 16:32:10 and the first run was green after the P3 fix at about 16:33:31, so about 1.5 minutes against the 8-minute stop. The red run and the lint ended at 16:33:51.

**What I wrote.** Only `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg/Tests/ZTronLPCoreTests/PresolveMILPTests.swift`, appended under `// MARK: - PRE-22.4: validity by enumeration`. I added that MARK myself, because the file did not have it yet. It holds:
- `boundRulesByHand(_:)`, which repeats a pass until `ws.changed` stays false (at most 20 passes). A pass is `boundTightening()` (M1), `redundantRowsAsBounds()`, `forcingRowsAsBounds()`, then `dominatedColumnsAsBounds()`.
- `BoundRuleTally` and `compareBoundRules(_:seed:family:rules:into:)`.
- `boundRulesKeepTheOptimum`.
- `firingInstance(_:)` and `boundRulesKeepTheOptimumWhereTheyFire`.

**What `compareBoundRules` checks on each instance:**
- A reason from a rule on a feasible instance is an issue.
- The presolved problem must have the model's row and column counts.
- `IntegerEnumeration.optimum` on both sides must be present on both or neither (`nil` on one side only is an issue), and the objectives must agree to 1e-9.
- The optimal point of the presolved problem must be among `feasiblePoints(of: lp)`.

**Summary lines printed (green run):**
- `PRE-22.4 boundRulesKeepTheOptimum: 40 instances, 0 failed, P2 (redundantRows) fired on 8, P3 (forcingRows) on 0, P4 (dominatedColumns) on 6 instances, 12 row sides freed and 30 columns fixed in all`
- `PRE-22.4 boundRulesKeepTheOptimumWhereTheyFire: 40 instances, 0 failed, P2 (redundantRows) fired on 40, P3 (forcingRows) on 38, P4 (dominatedColumns) on 33 instances, 90 row sides freed and 235 columns fixed in all`

**Last line of the green run** (`/private/tmp/claude-501/s/894850763072/scratchpad/pre22/logs/PRE-22.4-green.log`): `✔ Test run with 55 tests in 1 suite passed after 9.950 seconds.`

**Red run** (`/private/tmp/claude-501/s/894850763072/scratchpad/pre22/logs/PRE-22.4-red.log`):
- **The change.** In `dominatedColumnsAsBounds()` I made P4 fix the column at the other bound: `let wrong = value == xl[j] ? xu[j] : xl[j]; setBounds(column: j, lower: wrong, upper: wrong)`.
- **First test.** `boundRulesKeepTheOptimum` had 6 of 40 instances fail. That is exactly the instances where P4 fired.
- **Second test.** `boundRulesKeepTheOptimumWhereTheyFire` had 33 of 40 fail.
- **Last line.** `✘ Test run with 55 tests in 1 suite failed after 9.948 seconds with 58 issues.`
- **Put back.** I restored `PresolveRules+MILP.swift` from the PRE-22.3 kit, and `cmp` against `S/kits/PRE-22.3/Sources/ZTronLPCore/Model/PresolveRules+MILP.swift` says identical. I checked it again at the end.
- **Cost.** The tree was rebuilt with the mutation, so the next build there recompiles.

**Kit.** `zsh S/snap.sh PRE-22.4` ran before the red run, so the kit holds the green test file. It has 8 files, which are the changes against `base`, including those of steps 22.1 to 22.3:
- `Sources/ZTronLPCore/Model/Presolve.swift`
- `Sources/ZTronLPCore/Model/PresolveRules+DominatedColumns.swift`
- `Sources/ZTronLPCore/Model/PresolveRules+ForcingRows.swift`
- `Sources/ZTronLPCore/Model/PresolveRules+MILP.swift`
- `Sources/ZTronLPCore/Model/PresolveRules+RedundantRows.swift`
- `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`
- `Tests/ZTronLPCoreTests/PresolveM2FindingTests.swift`
- `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`

**Lint.** Lines about `UnscaledResolveTests.swift` (known) and some others. Nothing mentions `PresolveMILPTests.swift`, but the brief says nothing else may appear and these did:
- `Tests/ZTronLPBranchAndBoundTests/CutSearchReviewFindingTests.swift:90`: `@unchecked Sendable` without an `// INVARIANT:` comment (rule C3).
- `Tests/ZTronLPBranchAndBoundTests/EngineStubTests.swift:150` and `:178`: the same, rule C3.
- `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift:1632`: the same, rule C3 (known).
- A blocking-primitive match (`NS(Recursive)?Lock|os_unfair_lock|…`, rule C6).
- `lint: raw tolerance literal 1e-3 in Sources/ZTronLPBenchmarks/main.swift` (rule D14).

I checked three of those files with `cmp`: `CutSearchReviewFindingTests.swift`, `EngineStubTests.swift` and `Sources/ZTronLPBenchmarks/main.swift` are identical to `base`, so they are not mine. I did not trace the C6 line to a file, and I did not check `UnscaledResolveTests.swift`. Running lint inside `base` printed nothing, because `base` holds only Sources and Tests.

**Was the second test needed?** Yes.
- **Family 1** (the row's family). P2 fired on 8 of 40, P3 on 0 and P4 on 6. P3 and P4 are below the brief's 5-of-40 line only in that P3 is at 0 and P4 is just above it, so the first test alone proves almost nothing about P3.
- **Family 2.** The same models with the cost sign flipped on about half the columns (chosen from the seed) and the upper side of one row (chosen from the seed) set to 0. Its test asserts that each rule fires on at least a quarter of the instances (10 of 40). P2 fired on 40, P3 on 38 and P4 on 33.

**What did not hold in the brief on the code:**
- **P3 under M1.** With M1 in the pass, P3 fired on 0 of 40 in the second family. M1 meets the row with upper side 0 first and tightens its columns to upper bound 0, so P2 then frees the row and P3 never has a row left to force. I therefore run the second family with the rules `withoutM1`, so P2, P3 and P4 stand alone there. The first family runs with M1, as the brief says. The brief's "first reason a rule gives" only applies to M1 and P4, since `redundantRowsAsBounds()` and `forcingRowsAsBounds()` return nothing.
- **Counting rows freed.** `rowsRemoved` and `columnsRemoved` stay 0 in mode `.boundsOnly`. So "rows freed and columns fixed" is counted by comparing the model with `assemble().reduced`. A row side counts as freed when it went from finite to infinite. A column counts as fixed when its bounds went from different to equal.

**Instances whose optimum differs (green run):** none. 0 failed in 80 instance runs (40 in each of the two tests).

**Not done or not checked:**
- No release build (200 instances), as the brief says. The session runs it.
- I did not run the whole suite, only `ZTronLPCoreTests.PresolveMILPTests`. That run is 55 tests, all passing.
- I did not try a different order of the rules within a pass.
- I did not check that the first family also exercises the case where the 20-pass limit is reached. No instance reported a reason or a failure.