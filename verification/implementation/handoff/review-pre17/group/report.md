# Review of group PRE-17 (the order of a pass, the cap on the hashing rules, every plant at once, the statistics)

Reviewer: Opus 5.5 at high effort, 2026-12-14, 20:08 to 20:20 on its own clock (161,254
tokens). The reviewer could not write this file; the session wrote it from the reviewer's
final message, with the session's rerun at the end. Nothing was repaired. The reviewer's
copy of the sources is the checkout's, file for file.

**Counts: critical 0, high 0, medium 1, low 1. Gaps closed: 6. Confirmations kept: 3. No
wrong answer found.**

## Findings

**M1 (medium, PRE-17.2 against its row and §7.4): one call of `Presolve.run` hashes in 4
passes, not 2.**
- Where: `PresolveWorkspace.hashingPasses` and `Presolve.run` (`Presolve.swift`, around
  line 652). The count is the workspace's. When `impliedFreePromisesHold()` fails,
  `Presolve.run` builds a second workspace whose count starts at 0.
- Model: `withdrawnAndFeasible(eps: 5e-8)`, copied from `PresolveTests` (3 rows, 4
  columns).
- Measured: 2 hashing passes in the first workspace and 2 in the second. No answer is
  wrong; the cost is at most twice the limit. The author of the step and the session had
  this doubt on file; it is now measured.
- Test: `oneCallOfPresolveRunHashesInAtMostTwoPasses` (red), filter
  `ZTronLPCoreTests.ReviewPRE17FindingTests`.

**L1 (low, PRE-17.3 against its row): seed 12 of the 50 instances has no
`duplicateDominated` column.**
- The row says "50 instances with every row and column kind". The kinds are drawn by the
  seed, and the test checks each kind only over the 50 together. Every other seed has
  every kind.
- Test: `everyInstanceOfEveryPlantAtOnceHoldsEveryKind` (red; it lists the missing kinds).

## Gaps closed (green, `gaps/ReviewPRE17GapTests.swift`, filter `ZTronLPCoreTests.ReviewPRE17GapTests`)

- **G1 (17.4):** the statistics add up for every rule set and pass limit: 3,200 runs (50
  instances × 16 rule sets × pass limits 1, 2, 3 and 20). `rowsRemoved == m −
  rowOrigin.count` and `columnsRemoved == n − columnOrigin.count` in every run; `fired` is
  0 for every rule that is off; `hashingPasses ≤ min(2, maxPasses)`, and 0 when both
  hashing rules are off.
- **G2 (17.4, the author's doubt):** when the first run is withdrawn, the result's
  statistics are exactly the second workspace's; the first run's P6 firing is not counted.
- **G3 (17.2, untested before):** an "infeasible" verdict of P7 is returned in pass 1 and
  from a duplicate that only appears in pass 2, with P7 alone and with the default rules.
- **G4 (17.3):** the step's test reads "a fixed point" from `changed == false`, the flag
  the loop stops on. G4 gives the finished workspace more passes: no step is added and the
  statistics do not move, on all 50 instances. Measured beside it: a fresh run on the
  reduced problem fires once, on seed 37 (P8, one merge); with the limit raised to 100 (a
  scratch change, reverted) seed 37 hashes in 4 passes and P8 fires 6 times instead of 5:
  **a duplicate column the cap leaves in, as designed.**
- **G5 (17.1):** the group's own order test places P7 after the singleton rows only. G5
  places it after P3, P4 and P5 too; it goes red when P7 is moved back to just after P1's
  test (`logs/mutation-old-order.txt`; the source restored and checked).
- **G6 (17.3, the copied helper), closed only partly:** both authors' copies of the
  instance builder are private. G6 pins the review's two copies (Core and Simplex) to one
  fingerprint over the 50 instances (m 1188, n 1989, 6398 nonzeros, objective sum
  −1470.471751415757). The authors' copies are tied in only once their helpers are made
  internal.

## Confirmed (green, `confirmations/`, filter `ZTronLPSimplexTests.ReviewPRE17`)

- **C1, no wrong answer on the 50 instances:** 3,250 runs (presolve off, and 16 rule sets ×
  pass limits 1, 2, 3 and 20). The presolve never answered "infeasible"; every reduced
  problem, solved by the dual simplex and expanded, is optimal; largest violation of the
  model as given 3.2e-14; largest difference from the generator's objective 6.9e-15
  relative (that objective comes from the constructed optimum, apart from the solver).
- **C2, the 13 netlib fixtures, default rules:** each workspace hashes in exactly 2
  passes; the statistics add up; the reduced problem, solved and expanded, reaches the
  objective of the solve without presolve within 1e-6 relative, violation at most 1.9e-11.
  P7 fired on degen2, P8 on scagr7 and beaconfd.
- **C3, a duplicate the cap leaves in is read correctly downstream** (the chain model of
  step 2): the feasible version agrees with the solve without presolve; a version made
  infeasible only in pass 4 comes back `reduced` (the cap keeps P7 from seeing it) and the
  dual solve, the primal solve and the solve without presolve all answer "infeasible".
- Read and found consistent: the order in `runPasses` is §7.4's; in P2 to P8 every
  `record(…)` sits on a branch that changes the workspace and none before a verdict; P7's
  flags are set only where an end is strictly tighter (the one disputed flag is the open
  finding `theFlagOfAMovedEndIsWhatItsCommentSays`); in `.boundsOnly` the count stays 0;
  the simplex calls the presolve once per solve and the branch and bound in `.boundsOnly`,
  so the second workspace (M1) is the only way over the limit.
- **The two planted duplicate columns that stay** (17.4's doubt) are not the cap's: they
  stay with the limit at 100. Seed 10: the source column has already left. Seed 19:
  column 38 and its source 21 are both left in row 8 alone and P8 does not take the pair;
  why is a question for the P8 group (`logs/probe-staying.txt`).

## Not looked at

Interior point solves; modes other than `.full` and off on the 50 instances; the MIPLIB
corpus; whether P7 should leave rows of one column to the singleton-row rule (17.1's note;
the two answers differ by 1e-8); why P8 does not take the seed-19 pair; the two v0.1
`setBounds` calls, beyond reading them; the whole suite.

## The session's rerun (20:20)

The four test files filed in the checkout (`Tests/ZTronLPCoreTests/ReviewPRE17FindingTests.swift`,
`ReviewPRE17GapTests.swift`; `Tests/ZTronLPSimplexTests/ReviewPRE17EngineTests.swift`,
`ReviewPRE17NetlibAndCapTests.swift`) and run there with `--filter ReviewPRE17`: 12 tests,
the 2 findings red, 10 green (`logs/checkout-rerun.log`).
