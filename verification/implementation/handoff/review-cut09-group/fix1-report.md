# Fix cycle 1 of the closing review of group CUT-09 (2026-12-17; Opus 5.5 · max; 193,276 tokens, 48 tool calls, 12.0 minutes). The agent's report, as received

Fix cycle 1, group CUT-09: both repairs are built and proved, and all tests pass. It took 11 minutes (12:56 to 13:07). There were no commits, I wrote nothing in /Users/admin/Documents/ZTronLPOptimizer, and no background process is left running.

Where everything is (folder /private/tmp/claude-501/s/759367450788/scratchpad/kits/fix1-group09/):
- The unified diff: /private/tmp/claude-501/s/759367450788/scratchpad/kits/fix1-group09/change.diff (3 files, 295 lines added, 8 removed).
- The changed files, at their package paths: /private/tmp/claude-501/s/759367450788/scratchpad/kits/fix1-group09/files/Sources/ZTronLPBranchAndBound/IncumbentRule.swift, /private/tmp/claude-501/s/759367450788/scratchpad/kits/fix1-group09/files/Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift and /private/tmp/claude-501/s/759367450788/scratchpad/kits/fix1-group09/files/verification/lean/KnapsackGuards.lean.
- The two source files as they were before the change are in /private/tmp/claude-501/s/759367450788/scratchpad/kits/fix1-group09/orig/.
- Logs, lists of failing tests and the two measurement scripts are in /private/tmp/claude-501/s/759367450788/scratchpad/kits/fix1-group09/logs/.

WHAT CHANGED
1. `IncumbentRule.admits`: the first line of the row loop is now
   `if lp.rl[i].isFinite || lp.ru[i].isFinite, !magnitude[i].isFinite { return false }`
   A row with no finite bound goes through exactly the code it went through before. The doc of `admits` gained the condition on a row's activity and cites G3.
2. `Margin.init`: the guard is now
   `guard f.isFinite, Tableau.sumUpward(1, KnapsackCoverCuts.columnTolerance(of: 1, feasibility: f)) < 2 else { return nil }`
   Doc changes, and no others:
   - the (B) comment, citing G1;
   - in the doc of `admittedKnapsackRow`, the sentence on when it is `nil` for a binary at −1 or 2 (cites G1);
   - in the same doc, one sentence added to the list of facts about doubles: (D1) and (D2) hold where nothing overflows; the rule accepts no row with a finite bound whose magnitude overflows (neither does the oracle); and where the magnitude is finite, so is the activity (G3).

WHAT IS PROVED AND WHAT IS ASSUMED
The proof is `verification/lean/KnapsackGuards.lean`: core Lean, exact `Rat`, no `sorry`. With the 4.36.0 binary it exits 0, and the output is only the 11 `#print axioms` lines (propext, Classical.choice, Quot.sound; no sorryAx).
- G1 (theorems G1_search, G1_oracle, G1_integral, G1_binary, G1_below_one, G1_code_T). Take T at least the search's computed tolerance at the bound 1 and at least f₀, with up(1 + T) < 2. Then every value that the search's column test or the oracle's column test admits for a column with bounds 0 and 1 has −1 < v < 2, so an integral one is 0 or 1. G1_code_T proves that the code's T meets that hypothesis.
- G2 (G2_old_guard, checked by `decide +kernel`). T = 1 − 2⁻⁵³ is below 1, so the old guard accepts it. 1 + T lies exactly halfway between 2 − 2⁻⁵² and 2, and rounding to nearest, ties to even, gives 2, so the search admits a binary at 2. Rounded upward, 1 + T is 2, so the new guard refuses this T.
- G3 (G3_step, G3_partial, G3_no_overflow, G3_from_zero). At every step, the exact sum the activity rounds is at most, in size, the exact sum the magnitude rounds. Each computed partial sum of the activity is at most the computed partial sum of the magnitudes in size. So where no step of the magnitude reaches Ω, no step of the activity does. The statement is true as worded for the code's arithmetic (rounding to nearest). It needs rounding to be symmetric, and it is false for directed rounding.
- Hypotheses (not proved):
  - R1: rounding to nearest is monotone.
  - R2: rounding to nearest is not above rounding upward.
  - R3: rounding leaves 0, 1 and 2 alone.
  - R4 (G1 only): rn(−T) = −T, because T is a double. This is one more instance than the brief listed. It is needed: with only the three listed facts, a monotone rounding could send −t₀ (just above −1) to −1.
  - R5 (G3 only): rounding is symmetric.
  - Ω (G3 only): a computed sum is finite exactly where the exact sum is below Ω in size, and a finite computed magnitude had no infinite term or step. This is taken as a fact about IEEE arithmetic.
  - For G2: the multiples of 2⁻⁵² are the doubles of [1, 2]. This is taken as the definition.

TEST COUNTS
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'`: before, 315 tests with 5 issues (aRowWhoseActivityOverflowsIsNotAdmitted 4, noKnapsackRowWhereTheRuleAdmitsABinaryAtTwo 1). After, 315 tests, all passing.
- `swift test --filter ZTronLPBranchAndBoundTests`: before, 604 tests in 67 suites, 179 issues (28 known), 98 failing names. After, 604 tests, 174 issues (28 known), 96 failing names.
  - The two lists differ only by those two tests, which went from red to green. No test went from green to red.
  - The six other failing suites have the same issue counts before and after: CutReviewFindingTests 124, RowAgainstABoundEngineFindingTests 14, DuplicateRowsCrossedEndsEngineFindingTests 4, ReviewPRE14GroupEngineFindingTests 2, ReviewPRE14GroupMergedScaleLooseFindingTests 1, RootPointLengthFindingTests 1.
  - aRowWithoutABoundAsksNothingOfItsActivity is green before and after.
- `swift build --build-tests -Xswiftc -warnings-as-errors`: exit 0, no warnings.
  - The test runs were built just before my last edit, which changed only the wording of one comment sentence in the doc of `admits` (the code is identical).
  - The strict build compiled the final text: I reran it and it recompiled the module, exit 0.
- Tests that read source wording: CutReviewFindingTests reads KnapsackCoverCuts.swift in 5 tests. Its count is unchanged, so my wording affects none of them.

COST ON HEALTHY INPUT
- Repair 1: yes, it refuses a case that was rightly accepted before. Take `x − y ≤ 1`, continuous columns with upper bound +∞, at x = y = 1e308. The exact and computed activity is 0, but the computed magnitude (2e308) overflows. It was accepted before (the allowance was +∞) and is refused now. The same holds for `1e308·x − 1e308·y ≤ 1` at (1, 1). The oracle refuses these too. It only happens where Σ|a·x| reaches about 1.8e308. The Python copy of the row test is logs/guard1_cost.py. Under the owner's rule that defenses must not refuse healthy cases, this is his call; I built what the brief specifies.
- Repair 2: no. Beyond what the old guard refused, the new guard refuses only T = 1 − 2⁻⁵³. That T is reached only at f = 0.9999999999977794. There r = 20000·2⁻⁵³, f + r is exact, and the search's own tolerance equals T, so it does admit a binary at 2: the defect itself. Over 2,000 consecutive doubles from the test's starting tolerance (logs/guard2_cost.py), the new guard refuses 1 tolerance the old one accepted, and at it the search admits a binary at 2. It refuses none where the search does not.

THINGS I FOUND WRONG OR THAT NEED A DECISION (nothing repaired)
1. Four test files in ZTronLPCoreTests (PropagationTests+Defects.swift, +FixFindings.swift, +SecondFindings.swift, +Mutants.swift) describe themselves as "a verbatim copy of `IncumbentRule`". After repair 1 they no longer are. I did not edit them (tests are off-limits) and did not run them (they are in another target).
2. For a row without a finite bound, the rule kept as it was still refuses the row when its activity is NaN (overflowed terms of opposite signs, for example `2x − 2y` at x = y = 1e308). So the test's sentence that such a row "asks nothing of its activity" is not quite true. I kept the behaviour exactly, as the brief asks.
3. The owner's memory rule says the Lean is written by an Opus 5.5 · high sub-agent. The brief said no other agents, so I wrote it myself.
