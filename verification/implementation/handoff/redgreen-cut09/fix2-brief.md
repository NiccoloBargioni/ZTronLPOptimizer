# CUT-09, fix cycle 2 of the tolerance finding: the capacity for the rules as they are computed

You repair one thing in a Swift package copy. Work only in
`/private/tmp/claude-501/s/496794050816/scratchpad/pkgfix2` (the package) and
`/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09-fix2/` (your deliverables).
Read nothing and write nothing under `/Users/admin/Documents/ZTronLPOptimizer`. No downloads,
no other agents, no commits, no git command that changes anything. Aim at 15 minutes; hand
back at 25 whatever the state.

## What is there

`Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift` holds
`admittedKnapsackRow(row:upperSide:lp:feasibility:bounds:integer:)`, built in cycle 1: a
knapsack row whose capacity `K` no point can pass that the search (`IncumbentRule.admits`,
`Sources/ZTronLPBranchAndBound/IncumbentRule.swift`) or the test oracle
(`IntegerEnumeration.feasiblePoints`, `Sources/ZTronLPTestSupport/Enumeration.swift`) admits.
Its private `Margin`, `columnTolerance(of:feasibility:)` and the block `if let margin { … }` in
the private core `knapsack(…, margin:)` compute `K`. Read them and their doc comments first.

## The finding (reported by the agent of cycle 1; the session confirmed it)

The proof behind `K` (T1e, T8, T9a of `verification/lean/KnapsackTolerance.lean`) takes each
rule's tolerance as computed exactly: (S) `act′ ≤ b + f·unit + r·mag′`,
(O) `act′ − b ≤ f₀·max(1, mag′, |b|)`, a column within `f₀`. The rules compute these in
doubles, to nearest:

- search, a row: `act′ ≤ fl(b + fl(fl(f·unit) + fl(r·mag′)))`;
- search, a column: not `v < fl(l − fl(f + fl(r·|l|)))`;
- oracle, a row: `fl(act′ − b) ≤ fl(f₀·max(1, mag′, |b|))`;
- oracle, a column: `fl(l − v) ≤ f₀`.

So they can admit a little more than (S) and (O) say. No admitted point was found above the
capacity (the green test `noPointAtTheEdgeOfTheTwoRulesIsAboveTheAdmittedCapacity` in
`Tests/ZTronLPBranchAndBoundTests/CutTests+ReviewGaps.swift`: the capacity has slack from its
own upward rounding), but the capacity as coded is below the one that is proved to cover the
computed rules, and the claim "holds at every admitted point" had no proof for them.

The proof now exists: section **T10** of `verification/lean/KnapsackTolerance.lean` in your
copy (compiled clean; read its header and statements, lines after `# T10`). With u = 2⁻⁵³,
eps = 2⁻¹⁰⁷⁵:

- `T10a_search_row`: the computed search rule gives
  `act′ ≤ b + (F + 2·eps) + (2·(1 + u)·r + u/(1 − u))·mag′`, `F = fl(f·unit)` as computed.
- `T10b_oracle_row`: the computed oracle rule gives `act′ − b ≤ (f₀·(1 + u)/(1 − u))·M`.
- `T10c_*`: the columns. Search: a tolerant bound `β` with `β ≤ l − T`, `T` an upward-rounded
  `f + r·|l|`, is never above an admitted value (what the code does already). Oracle: an
  admitted value is within `f₀/(1 − u)` of its bound, not within `f₀`.
- `T10d_constants`: for `u ≤ 1/2`, `2·(1 + u)·r + u/(1 − u) ≤ 2·r·(1 + 2u) + 2u`,
  `f₀·(1 + u)/(1 − u) ≤ f₀·(1 + 4u)`, and `2·eps + 2·η ≤ 3·η` when `2·eps ≤ η`.
- `T10e_search`, `T10e_oracle`, `T10e_both`: with any `r′ ≥ 2·(1 + u)·r + u/(1 − u)` and any
  `f₀′ ≥ f₀·(1 + u)/(1 − u)`, every point either computed rule admits has
  `act − (γ + max(r′, f₀′)·(1 + γ))·mag ≤ b + (max(F + 2·eps, f₀′·max(1, |b|)) + 2·η)`,
  which is the `hadm` of `T9a_row_holds`. Hypotheses: `r′·(1 + γ) ≤ 1`, `f₀′·(1 + γ) ≤ 1`.
- The facts about doubles T10 takes as hypotheses are (N1) to (N5) of its header.

## The repair

Make the code compute the capacity T10e and T9a give. With `ulp = Double.ulpOfOne` (= 2u):

1. `r′ = up(up(2·r·(1 + ulp)) + ulp)` in place of `r` (2·r and 1 + ulp are exact).
2. `f₀′ = up(f₀·(1 + 2·ulp))` in place of `f₀`, in ρ′, in α and in the column tolerance.
3. `ρ′ = up(γ + up(max(r′, f₀′)·(1 + γ)))`; the hypothesis checks are on `r′` and `f₀′`.
4. `α = up(max(up(f·unit), up(f₀′·max(1, |b|))) + 3·η)`: `up(f·unit) ≥ F` (N4), and
   `2·eps = 2⁻¹⁰⁷⁴ ≤ η = n·2⁻¹⁰⁷⁴` for a row of n ≥ 1 entries, so `2·eps + 2·η ≤ 3·η`. Say in
   a comment what happens for a row without entries (it has no item and gives `nil`), or
   guard it.
5. Column tolerance: `max(up(f + up(r·|bound|)), f₀′)`. The search's part stays as it is
   (T10c: its upward rounding already dominates what the rule computes).
6. Everything else stays: the items, the `nil` cases, `K = capAdm / (1 − ρ′)` rounded upward,
   `knapsackRow` bit for bit, `coverCuts`, the term limit.

If you find the formulas above wrong against the Lean statements or against the code of the
two rules, do not follow them: say so in your report and build what the theorems give.

## What must hold when you are done

- `theAdmittedCapacityCoversTheRulesAsTheyAreComputed` in
  `Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift` is green **without changing
  what it expects** (two capacities worked in exact fractions and rounded downward, and the
  doc citing a `T10e_` theorem). It is red today with 3 issues.
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'`: all green (292 today). The
  test `theAdmittedCapacityOnExamplesWorkedByHand` of cycle 1 compares capacities with exact
  values from a script (a copy is at
  `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09-fix2/exact-of-cycle1.py`):
  rework the script for the new formula and update the expected values from it; keep the
  allowance as it is. Any other expected value you change, list with its reason.
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutReviewFindingTests' --no-parallel`: the
  other tests of that suite fail as before (84 tests, 121 issues today; after you: 118
  issues, one test passing).
- `swift build --build-tests -Xswiftc -warnings-as-errors`: exit 0.
- `bash Scripts/lint.sh`: only its two lines about
  `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift` (the allow-list is in the copy now).
- The doc comments say what is true after the change: the formula as coded, T10 cited where
  the computed rules are meant, (N1) to (N5) named as facts about doubles the theorems take
  as hypotheses, the cost paragraph still right (check the 5e8 figure with your script).
- At least one new test in `Tests/ZTronLPBranchAndBoundTests/CutTests+Cover.swift` that fails
  without the change and passes with it, other than the moved one (for instance the three
  constants against values worked in fractions), and a check that a version without the
  change fails it (run it; restore the source).

## Rules

- Change only `KnapsackCoverCuts.swift`, `CutTests+Cover.swift` and, if a constant needs an
  entry, `Constants.swift` with its registry comment. Do not edit
  `CutReviewFindingTests.swift` or `CutTests+ReviewGaps.swift`, and no Lean file.
- No new machinery: no new files, no new targets.
- A defense must not refuse a healthy case: no new `nil` beyond the hypothesis checks.

## Deliverables, in `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09-fix2/`

`files/` (each changed file at its package path), `change.diff` (against the copy as you
received it; keep that state in `snapshot/`), `red.log` (the findings suite before),
`green.log` (`CutTests` after), `findings.log` (the findings suite after), `build.log`,
`lint.log`, `mutant.log`, your script.

## Report (your final message)

Plain declarative sentences. The formula as coded, step by step, each step with its theorem;
every choice the brief left open; the numbers of the logs; the expected values you changed and
why; what you ran and what you only reasoned; anything wrong in this brief or in T10; any
finding of your own with its test.
