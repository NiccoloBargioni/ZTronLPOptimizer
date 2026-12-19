# CUT-07.2: the author's report (Fable 5.2 · high; 104,251 tokens, 10 tool calls, 10.5 minutes)

CUT-07.2 is built and all four checks came out as the brief asks; about 10 minutes of the 12 used. One thing to know first: `build.log` predates a comment-only rewrap of one doc line, and the build after it (inside `swift test`) ran without `-warnings-as-errors`.

## What I built

`GomoryCuts.gomoryCuts(lp:basis:x:bounds:limit:minEfficacy:) -> (cuts: [Cut], refused: [Refusal])` in `GomorySeparation.swift`, after `gomoryCandidates`, in the same extension. `GomoryCuts.swift`, `Tableau.swift`, `Cut.swift` and the other test files are untouched.

- **Flags, bounds, tableau:** each is built once and handed to every row, as decided.
- **Limit:** the rows tried are `candidates.prefix(max(limit, 0))`, so `limit` counts rows tried and 0 or less tries none.
- **Results:** a success goes to `cuts`, a failure's refusal to `refused`, each in the order tried; nothing else is done to a cut.
- **Unfactorable basis:** `try? Tableau(...)` fails and both arrays are empty.
- **Doc:** covers what is tried, what is returned, the unfactorable basis (not counted), `.noTerm` (citing `N3_row_by_min` and `N5_e_equal_f` of `verification/lean/GomoryNoTerm.lean`, and that the separator does not conclude it), the assumptions and a "Cost:" line.
- **`gomoryCandidates`:** gained `integer: [Bool]? = nil`, with its doc saying what the caller then promises. I also added a precondition that the flags number n + m, which the brief did not ask for. Its seven tests are green unchanged.

No new mathematical claim is made.

## Check results

| Check | Result |
|---|---|
| Red against the stub (limit ignored, every candidate a `.fraction` refusal) | all 7 new tests fail, 26 issues, the 182 others pass |
| `swift build --build-tests -Xswiftc -warnings-as-errors` | complete |
| `CutTests` | 189 tests pass (182 + 7) |
| `CutReviewFindingTests --no-parallel` | unchanged: 54 tests, failing, 79 issues |
| `Scripts/lint.sh` | only its two known lines about `UnscaledResolveTests.swift` |

## Tests (7, in `CutTests+Separation.swift`, after the existing ones)

The test file also gained `import ZTronLPNumerics` (for `NumericalError`) and three private helpers. One of them, `separationTextbookAnd(k, equals:)`, is the textbook example plus a third integer column in its own row `k·x₂ = rhs`.

1. **`theSeparatorRespectsItsLimit`** (the row's test), on the textbook example with candidates `[0, 1]`:
   - limit 1 gives at most one cut and `cuts + refused == 1`;
   - limit 10 gives at least one cut;
   - limits 0, 1, 2, 3, `Int.max`, −1, `Int.min` try 0, 1, 2, 2, 2, 0, 0 rows;
   - on the three-candidate model (`2·x₂ = 5` added), limits 0, 1, 2, 3, 4, −5 try 0, 1, 2, 3, 3, 0 rows;
   - an integral optimum (integer columns at 2 and 7, a continuous one at 3.5) gives no cut and no refusal.
2. **`everyCutOfTheSeparatorIsTheCutOfItsRowAlone`**: on the textbook example both rows give a cut and the two differ (required, so a swap would show). The separator's cuts equal `gomoryCut`'s per row, bit for bit (columns, coefficients, `lower`, `efficacy`, family), in the order `[0, 1]`. All are `.gomory`. Limit 1 gives exactly the cut of column 0.
3. **`refusalsAreCountedInTheOrderTried`**:
   - With `2·x₂ = 5`, candidates are `[2, 0, 1]`. Limit 3 gives `refused == [.noTerm]` and the two cuts of columns 0 and 1. Limit 1 gives no cut and `[.noTerm]`. Limit 2 gives the cut of column 0 and `[.noTerm]`.
   - With `minEfficacy` 1e6, `refused == [.noTerm, .cleaned, .cleaned]`.
   - With `4·x₂ = 13` instead, candidates are `[0, 1, 2]` and `refused == [.cleaned, .cleaned, .noTerm]`; limit 2 gives `[.cleaned, .cleaned]`.
4. **`aRowWithNoTermIsARefusalOfTheSeparatorLikeTheOthers`**: `2·x₀ = 5`, x₀ integer in [0, 10], basis `[.basic, .fixed]`, x = [2.5], limit 5 gives no cut and `refused == [.noTerm]`.
5. **`aBasisThatCannotBeFactoredGivesNoCutAndNoRefusal`**: parallel columns (1, 2) and (2, 4), both basic, x = (0.5, 0.5). `Tableau` throws `NumericalError`, the candidates are `[0, 1]`, and the separator returns two empty arrays without trapping.
6. **`theBoundsHandedInAreTheOnesTheRowsAreCutWith`**: the textbook example with the upper bound of row 0's logical (column 2) taken as 3 instead of 2. The per-row result with those bounds differs from the one with the problem's bounds (required). The separator returns the former and not the latter. `bounds: nil` and `bounds: bounds(of: lp)` both give the problem's own result.
7. **`theLeastEfficacyIsHandedOnToEveryRow`**: the textbook example at threshold 0 gives two cuts with finite positive efficacies. At twice the larger efficacy, limit 2 gives no cut and `[.cleaned, .cleaned]`. At twice the first cut's efficacy, limit 1 gives `[.cleaned]`.

## Not covered by the brief, or departing from it

- **The row's count clause fails for an unfactorable basis.** In test 5 there are two candidates and limit 5, yet `cuts.count + refused.count` is 0. The row's "is the number of rows tried" holds only if such a round is read as trying none; the doc says this case is not counted. The return value also cannot tell it from a round with no candidate, so a caller that must count failed factorizations has no way to. That needs a decision; I built nothing for it.
- **No factorization when no row is tried.** With no candidate or `limit <= 0` the function returns before building the tableau or the bounds. This departs from the letter of "the tableau is built once", so a singular basis is not even detected there. The result is the same and the doc's Cost line says so.
- **The bounds test uses a looser bound, not a tighter one.** A structural bound does not change the textbook cuts (both structurals are basic), so I moved a logical's bound from 2 to 3. The point is then 1 away from the bound it is "at". Expected values are taken from `gomoryCut` with those bounds, not worked by hand, and I did not look at whether that result is cuts or refusals, only that it differs.
- **No cut order that differs from index order.** The two textbook cuts tie at fraction 0.3, so the cut-giving rows are always tried as `[0, 1]`. The non-index order `[2, 0, 1]` is exercised only between a refusal and the cuts.
- **`.fraction` from a shifted fraction leaving the range is not exercised.** The mixed-refusal models use `.noTerm` and `.cleaned`.
- **Expected cuts come from `gomoryCut` itself.** A defect in `gomoryCut` would not show in these tests. The refusal arrays and counts are by hand.

## Not done

Nothing in the brief is left open, apart from the build-log point at the top.

## Delivered

`stub.diff` is `diff -u` from the final file to the stub (the scratch copy is not a git repository), and the stub file itself is included as an extra.

Files are in /private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-07.2/:
- files/Sources/ZTronLPBranchAndBound/Cuts/GomorySeparation.swift
- files/Tests/ZTronLPBranchAndBoundTests/CutTests+Separation.swift
- red.log
- stub.diff
- GomorySeparation.stub.swift
- green.log
- findings.log
- build.log
- lint.log
