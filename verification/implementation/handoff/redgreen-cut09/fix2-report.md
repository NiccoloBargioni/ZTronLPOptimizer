# CUT-09, fix cycle 2 of the tolerance finding (the capacity for the rules as they are computed): the fix agent's report (Opus 5.5 · max; 200,201 tokens, 47 tool calls, 15.0 minutes)

CUT-09 fix cycle 2: the capacity now follows T10. Every check the brief asks for came out as it said it should. The target test `theAdmittedCapacityCoversTheRulesAsTheyAreComputed` is green and its file is untouched. Work took about 14 minutes, only in the scratch copy and the kit folder; no commits, no other agents.

**The formula as coded** (u = 2⁻⁵³, ulp = `Double.ulpOfOne`; every operation rounds upward except `1 − ρ′`, which rounds downward):
1. r′ = up(up(2·r·(1 + ulp)) + ulp). 2·r and 1 + ulp are exact. Then r′ ≥ 2·r·(1 + 2u) + 2u ≥ 2(1 + u)·r + u/(1 − u) (`T10d_constants`), which is the r′ of `T10e_search` (via `T10a_search_row`). Code value: 0x1.3884000000002p-38.
2. f₀′ = up(f₀·(1 + 2·ulp)). Then f₀′ ≥ f₀(1 + u)/(1 − u) (`T10d_constants`), which is the f₀′ of `T10e_oracle` (via `T10b_oracle_row`). It is also ≥ f₀/(1 − u), which covers `T10c_oracle_lower` and `T10c_oracle_upper`. Code value: 0x1.12e0be826d698p-30, which is f₀ + 3·2⁻⁸².
3. ρ′ = up(γ + up(max(r′, f₀′)·up(1 + γ))). This is at least the ρ of `T10e_both`; `T1c_larger` and `T9a_row_holds` take the rounding up. The hypothesis checks are now `up(r′·up(1+γ)) ≤ 1` and `up(f₀′·up(1+γ)) ≤ 1` (`T10e_search` and `T10e_oracle`), then `ρ′ < 1`.
4. α = up(max(up(f·unit), up(f₀′·max(1, |b|))) + 3·η).
   - `up(f·unit) ≥ fl(f·unit) = F` by (N4).
   - 3·η = 3n·2⁻¹⁰⁷⁴ is exact, because a row has fewer than 2³¹ entries. It covers 2·eps + 2·η when n ≥ 1 (`T10d_constants`), which gives the α of `T10e_both`.
   - A row with no entries is handled by a comment, not a guard: it has η = 0, but also no item, so it already gives `nil`.
5. Column tolerance = max(up(f + up(r·|bound|)), f₀′). The search's part is unchanged (`T10c_search_lower`, `T10c_search_upper`). β is still moved outward with outward rounding.
6. Unchanged: the items, the `nil` cases, K = quotientUpward(capAdm, 1 − ρ′), `knapsackRow`, `coverCuts` and the term limit.

**Checks against the brief:**
- I compared the brief's formulas with the Lean statements and with the two rules' code (`IncumbentRule.swift` lines 27–28 and 46–48; `Enumeration.swift` lines 87–88 and 105–111). They agree. The lower side is covered by exact negation plus symmetric round-to-nearest.
- I found nothing wrong in the brief or in T10.

**Choices the brief left open:**
- `Margin` is now internal instead of private, so tests can read its constants.
  - r′ and f₀′ are `static let`s, `Margin.roundoff` and `Margin.oracle`.
  - The field `twiceEta` became `underflow` and holds 3η.
- I did not change `Constants.swift`: r′ and f₀′ are derived from registered constants and add no new literal.
- The doc comments now state the formula as coded, cite T10a to T10e where the computed rules are meant, and name (N1) to (N5) as facts about doubles that T10 assumes.
- The cost paragraph keeps "about 5e8". The script gives the first lost capacity as b = 499,999,889 (two items whose weights sum to b + 1).

**Logs:**
- `red.log`: 84 tests, 121 issues; the target test fails with 3 issues.
- `build.log`: exit 0.
- `green.log`: CutTests, 294 tests, all passed (the 292 existing plus my 2 new ones).
- `findings.log`: 84 tests, 118 issues; the only passing test is the target.
- `lint.log`: only the two lines on `UnscaledResolveTests.swift:1632` and `:1633`.
- `mutant.log`: this cycle's code with the cycle-1 constants (r, f₀, 2η) fails with 11 issues. That is 5 in `theConstantsOfTheRulesAsTheyAreComputed`, 4 in `theCapacityCoversTheOraclesTestsAsTheyAreComputed` and 2 in the finding test. The source was then restored and checked byte for byte.

**Expected values changed:** none. The script (`exact-of-cycle2.py`) gives the same doubles for all six examples of `theAdmittedCapacityOnExamplesWorkedByHand`, because no K moves by a unit in its last place. Only its comments changed, to the new formula. The 8-ulp allowance is unchanged.

**New tests in `CutTests+Cover.swift`:**
- `theConstantsOfTheRulesAsTheyAreComputed`: r′, f₀′, 3η for n = 1 and n = 3, and ρ′ for n = 3, all against values worked in fractions.
- `theCapacityCoversTheOraclesTestsAsTheyAreComputed`:
  - `x ≤ −1e-9` at feasibility 0, which exercises the oracle's row test as computed;
  - `x − y ≤ −2e-9` with y in [−5, 0], which exercises the oracle's column test at an upper bound (`T10c_oracle_upper`; the finding test used a lower bound).

**What I ran versus what I only reasoned:**
- Ran: the script, the build, both test filters, lint and the mutant.
- Reasoned only: that the rules' code matches the brief, the (N4) step for f of either sign, that 3n·2⁻¹⁰⁷⁴ is exact, and the 2³¹ bound on row length.
- Not run: the full package test suite.

**Notes and findings of my own:**
- **Finding test's second number:** 0x1.2725ee5023ca3p-60 uses f₀(1 + u)/(1 − u) as the column tolerance. T10c only needs f₀/(1 − u), which gives 0x1.2725ec2a624d1p-60. So the test asks slightly more than T10 needs. The new code meets both; the exact K of the formula is 0x1.2725f6e729be8p-60.
- **Two changes cannot be seen in any capacity:** with the package's constants, the change from r to r′ and from 2η to 3η changes no capacity. f₀′ is larger than r′ (`T10f_examples` (ii)), and α ≥ f₀′ swamps 3η. Only the constants test catches these two; it is red under the mutant and green now.
- **Stale wording I could not edit:**
  - The doc of `noPointAtTheEdgeOfTheTwoRulesIsAboveTheAdmittedCapacity` in `CutTests+ReviewGaps.swift` still calls the target "a failing test until …". The rules forbid editing that file.
  - The registry entry of `coverOracleFeasibility` in `Constants.swift` still cites `T8_oracle`. That theorem is still in the chain, but the margin now goes through `T10e_oracle`.
- **Rounding at tiny capacities:** where b + α cancels, the code's K is well above the formula's exact K: for `x ≤ −1e-9` it is about 4·2⁻⁸² against 2.147·2⁻⁸². This is upward rounding, and a larger capacity is only a weaker row, so it is not a defect.

Everything is in `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09-fix2/`:
- `files/Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift`
- `files/Tests/ZTronLPBranchAndBoundTests/CutTests+Cover.swift`
- `change.diff`
- `snapshot/` (the two changed files as received)
- `red.log`, `green.log`, `findings.log`, `build.log`, `lint.log`, `mutant.log`
- `exact-of-cycle2.py` and its output `exact-of-cycle2.out`
- `make-mutant.py`
