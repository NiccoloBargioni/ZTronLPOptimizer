# CUT-09, fix cycle 1 (the critical tolerance finding and the high term-limit finding): the fix agent's report (Opus 5.5 · max; 291,823 tokens, 78 tool calls, 28.9 minutes)

## CUT-09 fix 1: both review findings repaired

Both red tests are now green. `CutTests` runs 289 tests and all pass: the 282 existing ones plus 7 new ones. The strict build is clean. The lint output is unchanged from the copy as I received it, but it is not the two-line output the brief expects (reason under "Lint" below). I took 28 minutes. I worked only in `pkgfix2` and the kit folder, with no git commands, no downloads and no other agents.

### Finding 1: the formula as coded
In `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift`, `knapsackRow` and the new `admittedKnapsackRow(row:upperSide:lp:feasibility:bounds:integer:)` share one private core, `knapsack(…, margin:)`. With `margin == nil` the core is today's code, operation for operation. `Margin(feasibility:entries:)` works on the n stored entries of the row:

1. **Hypothesis checks.**
   - It answers `nil` if `f` is not finite.
   - It answers `nil` if `columnTolerance(of: 1)` is 1 or more. At that tolerance a binary could be admitted at −1 or 2, and the theorems need a binary at exactly 0 or 1 (hypothesis B).
2. **ρ′.**
   - γ = n·`ulpOfOne`, which is exact, and 1 + γ is rounded upward.
   - It checks r·(1+γ) ≤ 1 and f₀·(1+γ) ≤ 1 on upward products (hypotheses of `T1e_search` and `T1e_oracle`).
   - ρ′ = up(γ + up(max(r, f₀)·(1+γ))), which is at least the ρ of `T8_*`.
   - It checks ρ′ < 1 (`T9a`), then computes 1+ρ′ upward, 1−ρ′ downward (`sumDownward`), and 2η = 2n·2⁻¹⁰⁷⁴ exactly.
3. **The loop over the row's entries.**
   - b is `ru`, or `−rl` for the lower side (`T5_lower_side`).
   - A complemented binary adds up((1+ρ′)·w).
   - A substituted column is taken at its tolerant bound β = down(l − tol) or up(u + tol), with tol = max(up(f + up(r·|bound|)), f₀) (`T2c_sub_pos`, `T2d_sub_neg`). It then adds up(−a·β) and up(up(ρ′·|a|)·|β|), which is `−subM` of `T3_admitted_row`.
   - The loop also tracks the largest |a| of the row.
4. **α.**
   - unit = min(1, largest |a|), or 1 for a row with no coefficients, as `IncumbentRule.admits` takes it.
   - α = up(max(up(f·unit), up(f₀·max(1, |side|))) + 2η).
   - capAdm = up(capacity + α). This is `capAdm` of `T3` with ρ′ in place of ρ: `T1c_larger` lets a larger ρ and α keep the admitted inequality. `U5_up_chain` says the computed value is not below the exact one.
5. **K.** If capAdm is at least 0, K = `quotientUpward(capAdm, (1−ρ′)↓)` = `(x/y).nextUp`. Then (1−ρ′)·K ≥ capAdm, and `T9a_row_holds` with ρ = ρ′ gives Σ w·x̂ ≤ K at every admitted point.
6. **The rest.** Today's tests run on K: finite, at least 0, items present, upward total above K. `coverCuts` then uses this row with the cover functions unchanged (`T9_cover_with_K`, then `V7_map_back`).

The oracle's 1e-9 is entered as `BranchAndBoundConstants.coverOracleFeasibility`, with a Protects line, and is read as `KnapsackCoverCuts.oracleFeasibility`. A test checks that it equals `IntegerEnumeration.feasibilityTolerance`. The doc comments now say what holds after the repair:
- `knapsackRow`'s "Guarantees." paragraph is now "Validity.": exact points only, citing `T6`.
- `KnapsackRow` has a new Validity paragraph.
- `coverCut` and `coverCuts` now name the admitted points.
- The cost (`T7`) is stated.
- γ and η are called facts about doubles that the Lean file takes as hypotheses.

### Finding 2: the fallback
In `coverCuts`, the limit is `max(Cut.supportFloor, lp.n / 2)`. The extension is offered when `cover.count + added.count <= limit || termCount(k, of: cover + added) <= limit`; otherwise the cut of the cover alone is offered (`V1_cover`).
- **How the terms are counted.** The item count is an upper bound of the terms, and exact when no two items share a column. Only when it passes the limit is the exact count taken: columns whose ±1 sums are not 0. So the extension is dropped only where `clean` would reject the cut with it.
- **The cover alone.** Its cut is not refused by any count of mine; `clean` rejects it when it passes the limit, as §6.7 asks.

### Choices the brief left open
- **API.** A second function over one private core. `coverCuts(lp:x:bounds:feasibility:minEfficacy:)` takes `feasibility` with no default.
- **ρ′ for ρ.** ρ′ is used in place of ρ throughout, which `T1c_larger` allows.
- **Upward quotient.** It is `nextUp` of the nearest quotient, at most one unit in the last place above the true upward rounding. I did not use a remainder test, because the exactness of a division remainder is not in the Lean files.
- **n.** n counts the row's stored entries, zeros included.
- **β rounded outward.** β is rounded outward, so it is not inside the threshold the search itself computes. This rests on rounding being monotone, which I reasoned and did not prove.
- **Guard B.** I added it; the brief does not list it.
- **`termCount`.** It is internal rather than private, so a test can reach it.
- **Left alone.** The `KnapsackRow` bullets and the head of `Constants.swift` are untouched, because they are open findings.

### Logs (all in the kit folder)
- **`red.log`:** 85 tests, 148 issues. `noCoverCutRemovesAPointThatIsAdmitted` had 26 issues and `aCoverWhoseExtensionPassesTheTermLimitKeepsACut` had 2.
- **`green.log`:** 289 tests, all passed. The 7 new tests are in `CutTests+Cover.swift`:
  - `theToleranceOfTheOracleIsAConstantOfThePackage`
  - `theAdmittedCapacityOnExamplesWorkedByHand`: upper side, lower side, complemented item, substitution at a lower and at an upper bound, 1,000 entries. Each value is checked against an exact value worked in fractions (`work/exact.py`), allowing up to 8 units in the last place above it.
  - `theExamplesOfTheMarginOfTheAdmittedRow`: both `T9c` examples, plus the whole-data cost.
  - `aPointOneRuleAdmitsAndTheOtherNotIsNotRemoved`
  - `theMarginFollowsTheFeasibilityOfTheRun`
  - `aCoverWhoseExtensionPassesTheLimitGivesTheCutOfTheCoverAlone`: exactly 100 terms keeps the extension; 101 gives the cover alone; a cover alone of 101 items gives no cut.
  - `theTermsOfACutAreCountedByColumn`

  Existing tests changed only by the added `feasibility: 1e-7` argument, in 25 calls.
- **`findings.log`:** 85 tests, 118 issues, 30 fewer.
  - `noCoverCutRemovesAPointThatIsAdmitted`: 26 issues, now passes.
  - `aCoverWhoseExtensionPassesTheTermLimitKeepsACut`: 2 issues, now passes.
  - Side effect, `theCoverStepsDoNoWorkThatIsThrownAway`: 3 issues to 2. Its sentence "the limit is looked at before the cut is built" is now true.
  - Side effect, `theWordsOfTheRoundOfCoverCuts`: 3 issues to 2. The old sentence "Each cut holds at every point that satisfies its row…" is gone from the doc of `coverCuts`.
- **`build.log`:** the strict build exits 0 with no warnings.
- **Mutation check (ran):** I built a version of the source without the repairs and ran `CutTests` on it. The 282 old tests pass on it; 12 expectations in 5 of the new tests fail. Log: `work/mutant.log`; the source was restored and rebuilt afterwards.
- **Lint (`lint.log`):** exits 1 with 139 lines, because the copy has no `Scripts/tolerance-allowlist.txt`, so rule D14 lists every literal in `Sources/`. The output is identical to the lint of the copy as received (`lint-before-change.log`), and no line names a file I changed.
- **Diff:** `change.diff` is against the copy as received, kept in `snapshot/`.

### What is wrong in the brief or the Lean file
1. **The rules' own rounding is not modelled (open, not tested).** The Lean hypotheses (S) and (O) treat each rule's tolerance as computed exactly. The code rounds it:
   - the search computes `ru + (f·unit + r·mag′)` and `xl − (f + r·|xl|)` to nearest;
   - the oracle computes `act − ru ≤ f₀·max(…)` with rounding.

   So the rules can admit slightly more than the model, by about one unit in the last place of |b|. For the columns, outward rounding closes this. For the rows I reasoned, but did not prove or test, that the slack in ρ′ absorbs it (f₀ − r ≈ 1e-9 of mag, and γ is twice what D1 needs). No theorem covers it. The decision is yours: restate (S) and (O) with the rounding, or add about 2⁻⁵³·|b| to α.
2. **The whole-data cost is about 5e8, not 1e9.** The brief's "lost from weights of about 1e9" uses `T7_whole_data`'s α of 1e-9. With the real α = f₀·|b| the margin is about 2e-9 of the weights, so a one-unit cover is lost from a capacity of about 5e8. I computed it in fractions (4.9e8 kept, 5e8 lost), and a test now pins it. The docs say 5e8.
3. **Hypothesis B needs a guard.** The theorems need a binary at 0 or 1, which fails for a tolerance of 1 or more. The brief's list of checks omits it, so I added it, with tests: 0.5 gives a row; 1, NaN and ∞ give none.
4. **A factor of 2 from `max3_le`.** For the oracle, the margin can be up to twice its own tolerance. That is not wrong, but it is part of the cost.

### Not done
- Terms on a repeated column are tested only on a row built by hand; I could not build a matrix with a duplicate entry through `coverCuts`.
- I wrote no Lean.

Everything is in `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09-fix1/`:
- `files/` (the 5 changed files at their package paths)
- `change.diff`
- `red.log`
- `green.log`
- `findings.log`
- `build.log`
- `lint.log`
- `lint-before-change.log`
- `work/exact.py`
- `work/mutant.log`
- `snapshot/`
