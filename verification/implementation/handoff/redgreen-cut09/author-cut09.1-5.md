# CUT-09.1 to CUT-09.5: the author's report (Fable 5.2 · xhigh; 228,268 tokens, 35 tool calls, 31.6 minutes)

CUT-09.1 to CUT-09.5: all five steps built, red then green, kits delivered. About 30 of the 45 minutes used. Nothing committed, nothing downloaded, no other agents; only the scratch copy and the kit folders were written.

FINAL STATE IN THE COPY (/private/tmp/claude-501/s/496794050816/scratchpad/pkg)
- `swift build --build-tests -Xswiftc -warnings-as-errors`: complete, exit 0, no warning (build.log).
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'`: 269 tests green (235 + 34 new).
- `CutReviewFindingTests --no-parallel`: unchanged, 69 tests all failing, 97 issues (findings.log).
- `bash Scripts/lint.sh`: exit 1 with only its two `lint:` lines about Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift (lint.log).
- Not run: the package's full test suite.

Files changed in the copy:
- Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift (490 lines; code added below `productUpward`, inside the enum; the 4-line file header reworded because "nothing here looks for a cover or builds a cut" was no longer true; `knapsackRow`, `KnapsackRow`, `productUpward` untouched)
- Sources/ZTronLPBranchAndBound/Constants.swift (step 5 only: `coverMinViolation = 1e-6`)
- Tests/ZTronLPBranchAndBoundTests/CutTests+Cover.swift (new, 690 lines, 34 tests)

Kits: /private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09.1/ … CUT-09.5/, each with files/ (same relative paths), red.log, stub.diff, green.log; CUT-09.5 also has files/Sources/ZTronLPBranchAndBound/Constants.swift, findings.log, build.log, lint.log. `stub.diff` is `diff -u <the step's file> <the stubbed file>`: "-" lines are the step's code, "+" lines the stub. All logs are from the last runs on the files as delivered (every step was rerun red and green after late comment rewordings and two added expectations).

PER STEP

CUT-09.1 (about 3 min). Built `sumDownward(_:_:)` (the negation of `Tableau.sumUpward` of the negations; cites `U4b_downward_sum`, `U6_down_chain`, `V4_certified_cover`) and `greedyCover(_ k: KnapsackRow, x:) -> [Int]?`.
- 9 tests: theDownwardSumIsNeverAboveTheExactSum, theGreedyCoverExceedsTheCapacity, aTieInTheKeyIsTakenByTheLowerColumn, aComplementedItemChangesTheOrder, noCoverWhenTheItemsRunOut, aSumToNearestIsNotACover, aSumUpwardIsNotACover, aPointALittleOutsideTheBoxStillGivesACoverAndANaNGivesNone, aSubnormalWeightKeepsTheOrderTotal.
- Red (stub: `greedyCover` answers `nil`, `sumDownward` is `x + y`): 244 tests, 18 issues, all 9 red. Green: 244.
- Cannot be red against `nil`: the `== nil` expectations (items run out, the two V4 examples, a NaN). Each sits in a test with a red line.

CUT-09.2 (about 2 min). Built `minimalCover(_ k:, cover:, x:) -> [Int]?`: one pass, a backward downward chain of the weights still to come, a forward downward chain of the weights kept; one addition per item before the pass, at most two in it.
- 5 tests: theCoverIsMinimal (the example gives {y, z}; 100 seeded whole-weight knapsacks, seed 0x0902, checked in integers: inside the cover given, weights above the capacity, at most the capacity without any one item), thePassGoesOnPastAnItemItCannotDrop (V5: 5, 1, 1 against 5 gives two items), theDropOrderTiesByTheLowerColumn, theDropIsDecidedOnDownwardSums, aNaNInThePointGivesNoMinimalCover.
- Red (stub: the cover as given, the state of step 1): 249 tests, 42 issues, all 5 red. Green: 249.

CUT-09.3 (about 1 min). Built `extended(_ k:, cover:) -> [Int]`.
- 4 tests: theExtensionAddsHeavyItems (V9b), anItemAsHeavyAsTheHeaviestOfTheCoverIsAdded (and one unit in the last place lighter is not), aComplementedItemIsAddedLikeAnyOther, nothingIsAddedTwice (also a column held twice, by position).
- Red (stub: `[]`): 253 tests, 8 issues, all 4 red. Green: 253. Not red: the empty-cover line.

CUT-09.4 (about 3 min). Built `coverCut(_ k:, cover:, extension:) -> Cut?`: coefficients +1 / −1, right-hand side size(C) − 1 − complemented items of E(C), through `Cut(…atMost:family: .knapsackCover)`; cites V1, V2, V3, V4, V7, V8.
- 10 tests: theCoverCutMapsBackThroughComplementation (V9c from the LP `3x − 2y ≤ 2`: stored columns [0, 1], coefficients [−1, 1], lower 0), theCoverCutOfAnExtendedCoverCountsTheCoverAlone, twoComplementedItemsAndAnExtensionMoveTheirOnesToTheRight (stored x₀ + x₂ − x₃ ≥ 1, and ≥ 2 with three complemented), aCoverOfOneItemAndAColumnHeldTwice, aSetThatIsNotCertifiedACoverGivesNoCut, anExtensionItemLighterThanTheCoversHeaviestGivesNoCut, aPositionOutOfRangeGivesNoCut, aPositionGivenTwiceGivesNoCut, aWeightBelowZeroGivesNoCut, theCoverCutHoldsAtEveryPointOfTheKnapsackRow.
- The last is 200 seeded knapsacks (seed 0x0904, 2 to 8 items, shuffled columns, 40% complemented). At all 2^k points the stored cut's violation equals Σ_{E(C)} x̂ − (size(C) − 1) computed in integers, and is at most 0 at every point of the row.
- Red: 263 tests, 8433 issues, 9 of 10 red. The stub is the unmapped, undefended cut `Σ x_j ≤ size(C) − 1` rather than `nil`, so that the defenses' `nil` expectations are red. Not red: theCoverCutOfAnExtendedCoverCountsTheCoverAlone (no complemented item, valid input). Green: 263.

CUT-09.5 (about 3 min). Built `coverCuts(lp:x:bounds:minEfficacy:) -> [Cut]` (`bounds` defaults to `nil`), `KnapsackCoverCuts.minViolation`, and `BranchAndBoundConstants.coverMinViolation = 1e-6` under a new MARK "Knapsack cover cuts (§6.6)"; its "Protects:" line is marked as an inference.
- 6 tests: aFractionalKnapsackOptimumIsCutOff (max 6x + 7y + 5z over 3x + 4y + 5z ≤ 8; optimum (1, 1, 0.2) derived by value per weight and solved with `Simplex(.dual, presolve: false)`; one cut −y − z ≥ −1, violation 0.2, efficacy 0.2/√2, valid at the row's binary points), aCoverCutThePointDoesNotViolateIsNotReturned, aLowerSideGivesItsCut (3x + 4y + 5z ≥ 4 at (0, 0, 0.8) gives y + z ≥ 1), theCutsComeInTheOrderOfTheRowsUpperSideFirst (row 0, then the upper and lower sides of a ranged row 1; two calls bit-equal), aRowWithAContinuousColumnGivesTheCutOfWhatIsLeft, theBoundsOfANodeGiveTheCutsOfThatNode.
- Red (stub: `[]`, `minViolation = 0.0`, no registry constant): 269 tests, 7 issues, all 6 red. Green: 269. Not red: the `.isEmpty` lines.
- No registry test existed to touch: the lane tests a constant by value in its users' tests, and the value is tested the same way here, with a violation of 2⁻¹⁹ kept and 2⁻²⁰ not, at `minEfficacy` 0.

Reading took about 6 min; the closing checks and two reruns (all five steps, then steps 4 and 5) about 11.

CHOICES WHERE THE ROWS WERE SILENT, AND THE READING NOT TAKEN
1. `greedyCover` returns positions in the order taken (the last one passed the test). Not taken: ascending positions.
2. A NaN: `nil` from `greedyCover` and from `minimalCover`, decided on the key, so a NaN at a column the row or cover does not hold is not read. Not taken: skipping the item, or `minimalCover` returning the cover unchanged.
3. The key is computed as the row writes it, `(1 − x̂)/weight` with x̂ = `1 − x` to nearest for a complemented item; ties by column, then position. Not taken: simplifying to `x/weight`.
4. `minimalCover` returns the kept items in the order of the cover given, so an undropped cover comes back identical and `coverCut`'s sum repeats step 1's. It does not test the cover given (the row: "or by step 1's test if none was dropped"); a non-cover comes back as it is and `coverCut` refuses it.
5. `extended` returns the added items only, in ascending position; `[]` for an empty cover. Not taken: returning the extended set E(C). `coverCut(_:cover:extension:)` needs the two apart.
6. `coverCut` answers `nil` for: a position out of range in either list; a position twice (within a list or across both); a cover not certified by its own sequential downward sum in the order given (a NaN capacity or weight certifies nothing); an extension item lighter than the cover's heaviest. One defense is beyond the brief's list: any weight of the row below 0 or NaN (`hR` and `hm0` of `V8_chain`; a hand-built row only). A cut without terms (0 ≥ 0) is returned as it is.
7. Only `coverCut` is the gate. In `minimalCover` and `extended` a position out of range is a documented precondition (it traps on the array). Not taken: `nil` there too.
8. `coverCuts` takes `bounds` as `gomoryCuts` does (n + m entries, the first n read and copied once for `clean`) and makes the flags once. Order: rows, upper side before lower. A side that gives no cut is silent. Not taken: counting refusals as `gomoryCuts` does (the row's signature returns `[Cut]`).

FOUND WRONG, OR THE CODE CANNOT MEET (reported, not worked around)
A. The brief's 09.1 test "a row one unit in the last place easier, which is a cover" does not hold under the row's own rule. For both V4 examples in key order, the capacity one unit lower is exceeded by the exact weights (1 + 3u against 1 + 2u; 1 + u against 1), but the downward chain gives 1 + 2u and 1, and `greedyCover` answers `nil`. Pinned: `nil` in that order; the cover [1, 2, 0] at (0.5, 1, 1), where the sums are exact; and two units easier certifies in column order.
B. `coverCut` can refuse a true cover that `minimalCover` certified. The steps take lower bounds in different groupings. With weights 1, 1, u/2, u/2 and capacity 1, the pass keeps {1, 2, 3}, certified on u/2 + u/2 + 1 = 1 + u; `coverCut` in the order given sums 1, 1, 1 and answers `nil`.
   - It is a cut lost, never an invalid one. It happens only where the weights exceed the capacity by less than the rounding, never on whole weights below 2⁵³.
   - It is pinned as "what is" in aSetThatIsNotCertifiedACoverGivesNoCut. It is a candidate for a failing test in the findings suite, which I was told not to edit, and it touches the owner's rule that a defense must not refuse a healthy case.
   - Two repairs not built: `minimalCover` falling back to the cover given when its result's sequential sum does not certify (a weaker cut instead of none, but then not "minimal for the downward sums" as the row says); or a second-order sum from the two-sum remainders (tighter, but not in the Lean files).
C. Row CUT-09.2's "otherwise minimal for the downward sums" holds only for the lower bounds the pass took in its own grouping. theDropIsDecidedOnDownwardSums shows a result that is a cover and not minimal exactly (without one item 1 + u/2 > 1).
D. The 1e-6 of §6.6 never decides at the default `minEfficacy` of 1e-5. A cover cut has ±1 coefficients, so its norm is at least 1, and an efficacy of 1e-5 or more already implies a violation of 1e-5 or more. The constant acts only with `minEfficacy` below 1e-6 (the test uses 0).
E. `KnapsackRow`'s doc says "No column is there twice"; the brief says one can be. The code goes by position. A cover holding a column plain and complemented gives a cut without terms, which `coverCuts` never keeps (violation 0). The doc was not changed (under review).
F. The key of a complemented item is `1 − (1 − x)` to nearest, which is not `x` in doubles. A tie that holds on paper between a plain and a complemented item can be broken by rounding instead of by column. This affects the order only, never validity. Not tested.
G. §6.7's limit of max(100, n/2) terms applies to the extended cover: a longer cover cut is rejected by `clean` without a trace. Not tested.
Nothing wrong was found in `knapsackRow` or `productUpward`; they were read, not reviewed.

NOT DONE / NOT TESTED
- The preconditions (traps): `x` shorter than the columns, a position out of range in `minimalCover` or `extended`, a scaled problem, bounds shorter than n.
- An infinite weight or an overflowing sum; a NaN `minEfficacy`; the term limit of G.
- A doubled column coming from a real matrix through `knapsackRow` (hand-built rows only).
- The tie by position in step 2.
- The Lean files were not recompiled (taken as compiled clean).
- CUT-09.6 (generated instances against the enumerated points), selection, lifting, and any call from the search: not mine, not built.
