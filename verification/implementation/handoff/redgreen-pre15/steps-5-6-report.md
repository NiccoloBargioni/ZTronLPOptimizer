# Group PRE-15, steps 5 and 6: the test author's report (Sonnet 5.5, high effort, 2026-12-14)

Saved by the session from the agent's final message (a sub-agent cannot write a report
file). Cost by the harness: 127,160 tokens, 17 tool calls, 3.5 minutes. Brief:
`steps-5-6-brief.md`. Kits: `kits/PRE-15.5`, `kits/PRE-15.6`.

Both steps done and green, each in 1 to 2 minutes. After PRE-15.6,
`swift test --filter ZTronLPCoreTests.PresolveTests` passes 239 tests (237 after PRE-15.5,
236 before), 0 compiler warnings. No source file and no existing test changed; additions at
the end of `Tests/ZTronLPCoreTests/PresolveTests.swift` only.

## PRE-15.5 (about 1.1 minutes)

`dominatedDuplicatesPostsolve`: pass. The 100 instances of `duplicateColumnInstance(seed)`,
under P8 alone and under v0.1 with P8, written the way `dominatedColumnsNeedNoDualRepair`
is: the planted optimal pair is reduced, the duals and the basis expanded, everything judged
on the original problem.
- Fixed columns: 668 over the 100 instances and the two rule sets (asserted positive); more
  than twice the 277 planted dominated copies; which are not planted ones was not checked.
- Sign of the reduced cost: worst 0.0 (at lower at least −1e-9, at upper at most 1e-9).
- Dual feasibility: worst 0.0 (limit 1e-9). Complementarity: worst 7.1e-15 (limit 1e-7).
- `optimalityViolation` of the postsolved pair at most 1e-7. The basis has m basic columns.
- With P8 alone each fixed column is exactly nonbasic on the bound it took and its value is
  the step's; with v0.1 and P8 a fixed column may also be basic, as in P4's test (a
  singleton row made the bound). Under P8 alone the expanded duals equal the planted ones.

## PRE-15.6 (about 1.6 minutes, one compile error fixed)

- `aCheaperColumnWithABoundDoesNotDominate`: pass. The four cases of the table, columns
  (1, 3) and λ·(1, 3): k cheaper, λ = 2, x_k ≤ 8; k cheaper, λ = −2, x_k ≥ −5; j cheaper,
  λ = 2, x_j ≤ 20; j cheaper, λ = −2, x_j ≤ 20. With the bound: one pair, `classify` names
  the intended column, both columns stay, no step, no firing, `usedRulesBeyondV01` false,
  `unboundedColumn` nil. Without it: one step with the table's column, value and `atUpper`
  (column 0 at 1, column 0 at 1, column 1 at 2, column 1 at 9 at its upper bound).
- `integerDuplicatesAreLeftAlone`: pass. Two shapes (k cheaper with x_j in [1, 10], x_k in
  [0, ∞); j cheaper with x_j in [0, ∞), x_k in [2, 9]), each four ways: both continuous
  (one pair, one step, one firing); column 0 integer, column 1 integer, both (no pair,
  `columnsAreProportional` nil both ways, both columns stay, no step, nothing fires).

## Decisions the brief did not take

1. Dual feasibility and complementarity asserted with loops over the original problem, and
   `optimalityViolation ≤ 1e-7` as well (the helper alone does not check dual feasibility
   in the sense of infinite bounds).
2. Tolerances: 1e-9 for the sign and dual feasibility, 1e-7 for complementarity and the
   pair (the 1e-7 is the one P4's test uses).
3. P4's relaxed-side zeroing of the reduced duals kept (a no-op here).
4. PRE-15.6 uses the two-row model of `eachDominationCaseFixesTheRightColumnAtTheRightBound`.
5. Beyond the row, PRE-15.6 also asserts the class, the pair, the bounds, the statistics.

## Findings, and not checked

No test failed, nothing was bent, no new defect. The planted instances give no λ < 0 pairs,
so PRE-15.5 covers λ of 2, 0.5 and 3 only. Not checked: other suites; which of the 668
fixed columns are not planted copies; the default rules and all rules with P8 in PRE-15.5;
whether the new tests detect a mutated rule; whether the basis of PRE-15.5 factors.
