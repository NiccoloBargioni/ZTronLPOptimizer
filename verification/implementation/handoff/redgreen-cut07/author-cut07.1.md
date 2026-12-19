# CUT-07.1: the author's report (Fable 5.2 · high; 96,787 tokens, 10 tool calls, 9.1 minutes)

CUT-07.1 is built and green in the scratch copy; about 8 minutes of wall clock (11:52 to 12:01), nothing committed, nothing outside the scratchpad touched.

## What I built

`GomoryCuts.gomoryCandidates(lp:basis:x:) -> [Int32]` in the new file `Sources/ZTronLPBranchAndBound/Cuts/GomorySeparation.swift`, with the doc comment asked for (what it returns, the four points, assumptions, "Cost:").

- **Which columns:** those `basis.status` marks `.basic` and `integerFlags(of: lp)` flags integer. That is the flag `gomoryCut` tests with its default `integer`.
- **Value:** `x[j]` for a structural column, `lp.rowActivity(x)[j − n]` for a logical, the same call `Tableau.init` makes. No `Tableau` is built.
- **Fraction:** `gomoryFraction(value)`; `nil` (which includes NaN and infinite values) gives no candidate.
- **Order:** the key is `(Int(((f₀ − 0.5).magnitude / fractionSlack).rounded()), column)`, compared exactly. The only literal is 0.5, which lint rule D14 does not flag (it flags negative exponents only).
- **Preconditions with messages:** `x.count == lp.n` and `basis.status.count == lp.n + lp.m`. `lp.scaling == nil` is inherited from `integerFlags`.

## Checks

| Check | Result |
|---|---|
| `swift build --build-tests -Xswiftc -warnings-as-errors` | Build complete |
| `CutTests` against the stub (basic columns ascending) | 182 tests, the 7 new ones red with 14 issues, the 175 others green |
| `CutTests` against the function | 182 tests, all pass |
| `CutReviewFindingTests --no-parallel` | 54 tests, 79 issues, unchanged |
| `Scripts/lint.sh` | only the two known lines on `UnscaledResolveTests.swift` (C3 at 1632, C6 at 1633) |

The findings suite was run before a last one-line correction to a figure in the doc comment; the build, `CutTests` and lint were rerun after it. `stub.diff` was brought in line with that correction by hand and checked to apply.

## Tests, in `Tests/ZTronLPBranchAndBoundTests/CutTests+Separation.swift`

Most models are "one row `x_i = value` per column, logicals fixed and nonbasic" (helper `separationFixed`).

1. **`candidatesAreMostFractionalFirst`** (the row's test)
   - Values 2.5, 3.4, 1.1, 7.6 in columns 0 to 3 have distances 0, 0.1, 0.4, 0.1 and give `[0, 1, 3, 2]`.
   - With 7.6 and 3.4 exchanged the result is again `[0, 1, 3, 2]`.
   - It also asserts that the two doubles do not tie: the distance of `3.4 − 3` is larger than that of `7.6 − 7`.
2. **`onlyBasicIntegerColumnsWithAFractionInTheRangeAreCandidates`** gives `[6, 4, 5]`:
   - column 0: 3.5, basic, continuous: out;
   - column 1: 4: out;
   - column 2: 0.005: out;
   - column 3: 0.995: out;
   - column 4: 0.01: in, distance 0.49;
   - column 5: 0.99: in, distance 0.49;
   - column 6: 6.5: in, distance 0;
   - column 7: integer, nonbasic at 2.5: out.
3. **`theEndsOfTheRangeAreCandidatesAsGomoryFractionHasThem`**
   - Values 2.99, 2.009, 2.01, 2.991 give `[0, 2]`.
   - `2.01 − 2` is below the double 0.01 and `2.99 − 2` above the double 0.99; the slack keeps both.
4. **`aBasicIntegerLogicalIsACandidateWithItsRowsActivity`** gives `[2, 0]`.
   - Model: rows `2x₀ + x₁` (free), `4x₀ = 13`, `0.5x₀ + x₁` (free); both columns integer; x₁ nonbasic at 0; x = (3.25, 0).
   - Activities are 6.5, 13, 1.625.
   - The logical of row 0 (column 2) is integer and basic at 6.5, distance 0; x₀ has distance 0.25.
   - The logical of row 2 (column 4) is basic at 1.625 but not integer (coefficient 0.5): out.
5. **`aCandidatesFractionIsTheOneOfItsTableauRow`**
   - Three models: the textbook example at (1.3, 3.3) gives `[0, 1]`; the logicals model gives `[2, 0]`; 2.5, 3.4, 1.1, 7.6 with column 1 continuous gives `[0, 3, 2]`.
   - For every candidate, `Tableau(lp:basis:x:).row(ofBasicColumn:)` has a `value` equal bit for bit to the value read, its `gomoryFraction` is not nil and has the same bits, and `gomoryCut(minEfficacy: 0)` does not answer `.continuousBasicColumn`.
   - Conversely, every basic column left out is unflagged or has a nil fraction.
6. **`distancesThatChainAreOrderedByTheKeyThenTheColumn`**
   - Values 0.6000000012, 0.6000000006, 0.6 have keys 100000001, 100000001, 100000000 and give `[2, 0, 1]`.
   - A second call gives the same array.
   - Rearranged as 0.6000000006, 0.6, 0.6000000012 they give `[1, 0, 2]`.
7. **`aValueThatIsNotFiniteGivesNoCandidate`**
   - x = (NaN, +∞, −∞, 2.5), all basic integer, gives `[3]`.
   - The logicals model with x₁ = NaN, then x₁ = ∞ (activities of rows 0 and 2 not finite), gives `[0]` both times, with no trap.

## Not covered by the brief

- **The key has rounding boundaries.** Two distances a hair apart on either side of a half-odd multiple of 1e-9 (for example 0.1000000005 ± 1e-16) get different keys and are ordered by their last digits, the accident the key is meant to remove. It is a total order and deterministic, and the row's own example sits in the middle of a bucket. I see no bucketing rule without such boundaries, so I name no better rule. The doc comment says this; there is no test of it.
- **The ranking fraction is not the cut's f₀.** `shifted` computes its own from the bounds, so a candidate can still be refused `.fraction` by `gomoryCut`, and a basic integer column with an integer value is never tried even if its shifted row had a usable fraction. The row and §6.5 ask for exactly this.
- **Flags are built per call.** The doc of `integerFlags(of:)` says the separator (CUT-07.2) builds them once a round and hands them on, but the row's signature has no `integer:` parameter. They are therefore built here and again by the caller, O(n + m + nnz) each time. The "never `.continuousBasicColumn`" guarantee holds only if CUT-07.2 passes `integerFlags(of: lp)` (or nil) to `gomoryCut`. An optional `integer:` parameter would remove both; not built.
- **A malformed basis is not caught.** Only `basis.status` is read, as `Tableau` does, and a basis that marks other than m columns basic is not detected here (`Tableau` throws for it).
- **Private items.** `textbookExample` is private to `CutTests.swift`, so the test file carries its own copy (`separationTextbook`, same numbers). `Tableau.basicColumns` is private; I read the statuses directly.
- **One artificial model.** The nonbasic integer column in test 2 sits at a lower bound of 2.5 in no row: consistent, but not something a solve would produce.

## Not done

Nothing of the step is left open. Not done because not asked: no Lean, no review, no mutation run, and no test of the precondition traps.

## Kit

Everything is in `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-07.1/`; the logs hold the grep-filtered lines only.

- `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-07.1/files/Sources/ZTronLPBranchAndBound/Cuts/GomorySeparation.swift`
- `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-07.1/files/Tests/ZTronLPBranchAndBoundTests/CutTests+Separation.swift`
- `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-07.1/red.log`
- `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-07.1/stub.diff`
- `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-07.1/green.log`
- `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-07.1/findings.log`
- `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-07.1/build.log`
- `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-07.1/lint.log`
