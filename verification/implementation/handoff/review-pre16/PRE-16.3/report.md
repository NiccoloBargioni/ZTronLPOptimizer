# Review of step PRE-16.3 (the split in `expandPrimal`, and the ray), Opus 5.5 at high effort, 2026-12-14

Saved by the session from the reviewer's final message (a sub-agent cannot write here).
Cost as the task notification gives it: 127,140 tokens, 25 tool calls, 408,925 ms. What a
reviewer reports is not the owner's word.

**Count: 0 critical, 1 high (provisional, the reviewer's word), 0 medium, 0 low. No gap
tests and no mutants (out of time). The reviewer's line: the step's own code (the split,
the reverse walk, the ray) can stand on what was measured; the one problem shows where the
ray meets rules P8, P6 and P4, and which step it belongs to is not proved.**

## What the session ran and read

- `swift test --filter ReviewPRE163FindingTests` in the checkout at the state after step
  16.3: 1 test, red, 1 issue (`lp.rayCheck(ray) == nil` fails), as the reviewer reports
  (`logs/session-findings-run.log`). The suite is in
  `Tests/ZTronLPCoreTests/ReviewPRE163FindingTests.swift`, unchanged; the reviewer had not
  compiled it in that target, the session did.
- **Read by the session, on what the reviewer left open (what the engine does with the
  record):** `Simplex.solve` puts presolve's record to `CompiledLP.rayCheck` on the problem
  as given before it answers from it (`presolveRayHolds`, `presolveRecordIsRefused`,
  specification §4.1 as revised on 2026-12-12); a refused record "proves nothing", the
  problem is solved again without presolve, and the answer carries the warning
  `refusedPresolveRay`. `InteriorPoint.solve` asks the same question. So by reading, the
  engines do not answer "unbounded" here: they lose the whole presolve on such a problem.
  The session's measurement of that with the rule among the defaults is in the group's
  record (`PRE16NoteTests` and HANDOFF.md), not here.
- Nothing is repaired.

## The reviewer's report

### Finding 1 (high, provisional; needs `.duplicateColumns` named, so it cannot reach a caller who did not name the rule)

- **Instance:** planted seed 29 of the PRE-15.2 duplicate family. A maximization with a
  known optimum of 5.171317801462003; the engine with default presolve answers optimal
  5.1713.
- **What happens** under `Presolve.Options(rules: .all.union([.duplicateColumns]))`: step 5
  merges column 11 into column 9. The ratio is −0.82197 and both columns are in [0, ∞), so
  the merged column has no bound at all; the free-merge test of 16.2 lets it through, since
  the split of 0 is (0, 0). Step 13 then has rule P6 take column 9 as a free column
  singleton of row 7 (coefficient 3.18, cost 1.58). Column 0 is then recorded as improving
  forever: `unboundedColumn` 0, direction +1.
- **The ray:** `unboundedColumnRay()` gives 1.0 on column 0 and 1.1454647285594375 on
  column 9. Column 9's entry is P6's ray, which the merge split then gives to x_j, since
  x_j's upper bound is ∞; that part is right. `lp.rayCheck(ray)` returns 0.0: it fails the
  objective test alone: c0 + c9·1.1455 = −1.8117 + 1.8117 ≈ 0.
- **Control runs:** with `.all` and no P8, nothing is recorded. P8 alone and v0.1 with P8
  record nothing either. So a problem that has an optimum gets a column recorded as
  improving forever once P8 is on beside the other rules.
- **Cause (the reviewer's reading):** the merge making a free column that P6 then takes
  (next to known item 4), plus P4 recording a cost that is cancelled. Not the split itself.
- **Why provisional:** the engine's own ray check was not run on this instance (`Simplex`
  takes no presolve options). Its check may refuse the ray and solve again without
  presolve, which would turn this into a lost reduction (medium). If the record is trusted,
  the answer is "unbounded" for a problem with an optimum (critical).
- **Test:** `aRecordedImprovingColumnAfterAMergeCarriesARay`.

### Confirmations (run); the probe file is in `logs/ReviewPRE163Probe.swift.txt`

- **Planted instances through the engine.** 100 seeds, with `.all ∪ .duplicateColumns` and
  with P8 alone: `Presolve.run`, then `Simplex(.dual, presolve: false)` on the reduced
  problem, then `expandPrimal`. 1378 firings and 199 optimal runs. Worst relative gap to
  the planted objective 8.2e-15; worst bound or row violation on the problem as given
  1.2e-14. The one other run is seed 29 above. Log: `logs/probe-run2.log`.
- **Random problems of the reviewer's own.** 3000 problems with an exact multiple column, λ
  in {−7, −3, −2, −1, −0.5, 0.25, 2}, bounds infinite on either side, free, fixed or
  negative. Both rule sets, 3532 firings, compared against the whole problem solved without
  presolve: 4188 optimal runs, none bad (worst objective gap 1.4e-14, worst violation
  2.8e-14); 1460 unbounded cases, every ray (from `expandPrimalRay` or
  `unboundedColumnRay`) passes `rayCheck` on the problem as given. A first run flagged 49
  mismatches that were the harness ignoring `unboundedColumn` on a `.solved` or `.reduced`
  outcome; after that was fixed, none were left (`logs/probe-run1.log` is that first run).
- **Rays with x_j bounded on the improving side.** λ = −2 (x_k ≤ 5), λ = 0.5 (x_k ≥ −3) and
  λ = −0.5: under v0.1 with P8, P8 alone and all with P8, both `unboundedColumnRay()` and
  the engine's reduced ray through `expandPrimalRay` pass `rayCheck`.
- **Tiny λ.** λ = 1e-20 merges; `expandPrimal([1e9])` gives [1, 9.99999999e28]: finite, no
  bound or row violation, `presolvePointIsUnwritten` false. λ = ±1e-300 is not merged (the
  ratio is refused): no route found to an infinite value from a finite point. A NaN z gives
  NaN for both columns (reading, and the author's test).
- **Read, not run:** the branches of `splitMergedColumn` (branch 2 compares the computed
  x_j itself against its bounds, and the clamp keeps x_k inside its bounds, so both values
  are inside their boxes for any z that is not NaN); the ends return the composing bounds
  exactly; the walk's `present` handling for a slack or free singleton taken before or
  after a merge, and for nested merges; `mergedColumnRay` matches the sides of
  `mergedBounds` for both signs of λ.
- **Default rules:** nothing changes for a caller who does not name `.duplicateColumns`.
- **Row and named tests:** what the row asks is built, the departures are the ones in the
  row as amended, and the named test is the row's claim.

### Gaps (read, not mutated)

No mutants and no gap tests. By reading, the mutants that would survive look harmless:
dropping `range.lower.isFinite &&` or `range.upper.isFinite &&` matters only for z = ∓∞,
which no test uses; `kept < keptLower` changed to `<=` (and `>` to `>=`) changes only the
branch label at equality, which will matter at 16.5, where `expandBasis` reads the branch;
`dz > 0` changed to `>= 0` makes no difference. The sign, ratio-side, tie and clamp mutants
are caught by `theSplitOfAMergedColumnByHand` and `mergedColumnsExpandThroughTheWalk`.

### Not checked by the reviewer

Whether the engine's ray check refuses the seed-29 record. The worst split error at
magnitudes from 1e4 to 1e9. A z off the merged range by a solver tolerance on a constructed
instance. A kept column fixed by a forcing row after its merge, on a real instance. Three
nested merges with λ < 0. No mutation runs.
