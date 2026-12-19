# PRE-12.1, 12.2, 12.3 — the author's report, as received (2026-12-13)

Agent: Fable 5.2 at high effort (the rows' author), one run. By the harness: 255,037
tokens, 41 tool uses, 21.9 minutes; its own count about 20.5 minutes (reading 3.5,
PRE-12.1 4.5, PRE-12.2 5.8, PRE-12.3 6.5): each step inside the 8-minute budget, the run
inside its 30. The brief is `author-brief.md` beside this file. What the agent reports is
its own word, not the owner's; the session's checks are in NOTES.md.

Three things the author asks to be looked at before the group review:

- A finding test of another group turned green without being repaired (step 3, finding 2).
- `PlantedColumnKind.allCases` is now a hand-written list of five, not all seven cases
  (step 2, open choice).
- The row's "every `.boundedSingleton` is kept" holds for P6 alone only; beside other
  rules P6 takes a few (step 3).

## PRE-12.1

Built in `Sources/ZTronLPCore/Model/PresolveRules+Activity.swift`:
`impliedBounds(column:row:coefficient:)` reads `activity.minActivityBelow` and
`maxActivityAbove`; the difference and the quotient are unchanged; the doc comment cites
`outward_upper_pos`, `outward_lower_pos`, `outward_lower_neg`, `outward_upper_neg`.
`isImpliedFree(column:row:)`, its O(1) form with the coefficient, and
`impliedFreeTolerance(coefficient:)`.

Tests in `Tests/ZTronLPCoreTests/PresolveActivityTests.swift`:
`impliedBoundsNeverClaimMoreThanTheData` (the row's case gives upper == 2.5 exactly, the
mirror image lower == −2.5, a third case with negated coefficients upper 2.5),
`impliedFreeIsDecidedByTheRow` (on `2x + y + z = 10`, which implies [2, 4.5],
`−4x + y = 3`, which implies [−0.5, −0.25], and `2x + y + w = 10` with w unbounded above:
true for bounds equal to the range, wider, or one-sided; false for a cut of 1e-3 at
either end; false for a finite bound at an end the row does not bound),
`impliedFreeAtItsEdges` (a free column is true whatever the row; τ on each side at a = 2,
a = −4 and a = 0.5; NaN in a column bound or the entry; NaN bound of another column;
crossed bounds false, met bounds true). `impliedBoundsMatchHandComputation` passes
unchanged. Red run: 14 issues against a stub returning false and the nearest residuals.

Decisions:

- **τ = feasibility / max(1, |a_ij|), in the column's units.** It equals
  min(feasibility, removalTolerance(row)/|a_ij|), so it needs no walk of the row. The
  postsolved value lies outside a bound by at most that in exact arithmetic
  (`expanded_within_bounds_of_box_pos` / `_neg`); on top comes whatever the engine's point
  is outside the other columns' bounds, carried by the entries. Other readings, not
  built: τ_row/|a| uncapped (lets the column go more than the feasibility tolerance
  outside its bound where its entry is small beside the row's others); τ = 0 (measured
  below).
- NaN in a bound of the column, the entry or a bound of the row answers false, tested
  before "both bounds infinite", so a free column with a NaN entry is false. A NaN bound
  of another column is counted by the activity: that side is unknown, and a free column
  stays true.
- Crossed bounds (xl > xu) answer false, however close. Healthy input declined: bounds
  crossed by noise within τ. On the planted family: 0 of 400.
- A column with no entry in the row is implied free only if it is free.

Measurement, margin 0 under outward residuals (two-kind family, 100 seeds, fresh
workspace): 216 implied columns, 225 finite ends, 54 ends with margin 0. With τ = 0, 13
of those 54 ends (13 of 216 columns) would be refused, by at most 7.1e-15. With τ as
built, 0 are refused: P6 alone takes 216 of 216.

The pin (kept out of the suite by the author; run once, it fails with 1 issue, the
function gives 7.999999999999998). Filed by the session as
`Tests/ZTronLPCoreTests/PRE12FindingTests.swift`:

```swift
/// `0.3x + y ≤ 4.1`, y fixed at 1.7, x in [0, 10]. The residual without x is 1.7 exactly,
/// so nothing is rounded outward. With the doubles read as exact numbers (python3 -I,
/// fractions.Fraction): x = 0x1.fffffffffffffp+2 = 7.999999999999999 satisfies the row,
/// 0.3·x + 1.7 is 4.44e-17 below 4.1. The function gives fl(fl(4.1 − 1.7) / 0.3) =
/// fl(2.3999999999999995 / 0.3) = 0x1.ffffffffffffep+2, one double below: the difference
/// rounds down and the quotient rounds down again.
@Test func theImpliedUpperBoundKeepsEveryDoubleThatSatisfiesTheRow() {
    let lp = denseLP(rows: [[0.3, 1]], rl: [-inf], ru: [4.1], c: [0, 0], xl: [0, 1.7], xu: [10, 1.7])
    let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
    let feasible = 0x1.fffffffffffffp+2
    let upper = workspace.impliedBounds(column: 0, row: 0).upper
    #expect(upper != nil && (upper ?? 0) >= feasible, "x ≤ \(String(describing: upper)) cuts off x = \(feasible)")
}
```

Not repaired; rounding the difference and quotient outward is the other reading. For
`isImpliedFree` this error is far below τ.

## PRE-12.2

Built in `Sources/ZTronLPTestSupport/Generators.swift`: cases `.impliedFreeSingleton` and
`.boundedSingleton`; `allCases` written out as the five kinds of PRE-04; `everyKind` with
all seven; `anchors` and `plantImpliedSingleton(cut:using:)`; the generator filters
`everyKind` instead of `allCases`.

How existing families stay bit for bit: the default `kinds` is still `allCases`, which is
still the five in order. `everyKind` starts with those five, so a list without the new
kinds is filtered and drawn exactly as before. Shown by the existing Fixture and Presolve
tests staying green, plus `theDefaultMixOfPlantedColumnsIsTheFiveKindsOfBefore`.

Open choice, not built twice: `allCases` no longer lists every case, which is not what
`CaseIterable` promises. The other reading is the synthesized seven with a separate
five-kind default; that needs six existing uses of `allCases` in `FixtureTests` rewritten.

One existing test edited: the exhaustive switch at
`Tests/ZTronLPTestSupportTests/FixtureTests.swift:937` got an arm for the two kinds that
records an issue; it would not compile otherwise.

What the kinds do: the row, costs, dual and value are those of `plantFreeSingleton`.
Columns are drawn among unplanted columns with a finite bound. The seed picks one end of
the residual to bound; a one-sided column gets the sign that brings its finite bound into
that end, so one end of t's range is always finite. An end the row does not bound gets no
bound on t. Margin per finite end: 0 with probability 0.3, otherwise uniform in [0, 2].
`.boundedSingleton`: the row holds an anchor, a column at least 0.1 from a finite bound;
that gives room of at least 0.5·0.1/4 = 0.0125 on the bounded end; the end with more room
is cut by a share in [0.25, 0.75] of the room, so the bound lies at least 0.003125 inside
the range (at least 31,250 × τ, τ ≤ 1e-7), and the known value lies at least 0.003125
inside the bound. Measured smallest cut on the family: 0.352. The known point satisfies
the new bounds, t's reduced cost is 0, and a point optimal without a bound that satisfies
it is optimal with it. A base without an anchor cannot carry `.boundedSingleton`; all 400
were planted here. The new rows are not closed, as for `.freeSingleton`.

Tests in `FixtureTests.swift`: `plantedImpliedFreeSingletonsKeepTheKnownPoint` (100 seeds,
4 columns of the two kinds: optimal pair with violation ≤ 1e-9; objective and base point
unchanged; per implied column one entry, equality row, reduced cost 0, value within
bounds, each bound at or beyond the range recomputed in the test, no bound at an open
end; per bounded column exactly one end cut by at least 3e-3, known value at least 3e-3
inside; measured 216 implied, 184 bounded, 225 finite ends, 207 open ends, 54 margins of
0), `plantedImpliedFreeSingletonsHoldInAMixOfAllKinds` (100 seeds, 9 columns of
`everyKind`: 123 implied, 135 bounded), `theDefaultMixOfPlantedColumnsIsTheFiveKindsOfBefore`.
Red run: 540 issues against a stub that planted a plain free singleton.

## PRE-12.3

Built in `Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift`:
`freeSingletonEntry(column:)` accepts a column that is free or `isImpliedFree` for its
row; `isFreeSingleton` follows. The rule body, cost update, step and postsolve are
untouched. The header says why each part holds (point, optimum, duals, basis, ray).

Circularity: none in the default set. In mode `.full`, the only mode where P6 runs, no
rule of `runPasses` derives a column bound from a row with two or more active columns:
bounds are written by the singleton-row rule, integer rounding and the collapse of
crossed bounds; P3 and P4 fix a column at a bound it already has and remove it; M1 is
`.boundsOnly`; doubleton equations are `.reduceMILP`.

Tests in `Tests/ZTronLPCoreTests/PresolveTests.swift`: `impliedFreeSingletonsAreRemoved`
(100 instances, three rule sets: P6 alone, v0.1 + P6, the defaults: every
`.impliedFreeSingleton` and its row are gone; P6 alone: each is a P6 firing, and every
`.boundedSingleton` and its row are kept; reduced objective at the known point within
1e-9·(1 + |objective|)), `anImpliedFreeSingletonIsTakenAndABoundedOneIsNot` (by hand on
`min t + y`, `2t + y = 10`), `twoSingletonsOfOneRowImpliedByEachOther`. Red run: 873
issues before the build.

Why "kept" is asserted for P6 alone only. Measured over the 184 bounded singletons:

| Rule set | P6 firings | Implied taken by P6 (of 216) | Bounded taken by P6 | Bounded removed by another rule |
|---|---|---|---|---|
| P6 alone | 227 | 216 | 0 | 0 |
| v0.1 + P6 | 228 | 216 | 1 (seed 44) | 0 |
| defaults | 232 | 215 | 3 (seeds 41, 44, 95) | 2 |

Beside other rules P6 does take a few bounded singletons. Not traced; the likely cause is
another rule tightening or fixing a column of the row first, after which the working
bounds imply the cut bound. Under the defaults, one implied singleton leaves by another
rule. P6 alone fires 11 times beyond the 216 planted columns (not traced).

Comparison filters before and after the step: one name changes result,
`SlackColumnsReviewFindingTests.theWarningOfAWithdrawnClaimDoesNotCallAColumnOfARowAColumnInNoRow`,
both methods, red to green.

## Findings

1. The nearest difference and quotient cut off a double (step 1): the pin above.
2. G5's finding test is green without G5 being repaired. Its model is
   `min −x − 1e-5·u + 5e-9·v`, `x − s = 0`, `−1000u + v = 0`, all columns ≥ 0. P6 now
   takes u, whose bound u ≥ 0 the row implies; v gets the cost 5e-9 − 1e-8 = −5e-9 and is
   recorded as improving forever; the engine's ray check refuses that record and solves
   again without presolve. The answer is still "unbounded" with ray (1, 1, 0, 0), but the
   warning is the refused-record one. This model is now solved twice under the default
   presolve.
3. After P6 takes a column, a later collapse of crossed bounds of another column of that
   row moves that column half the gap outside the box the test read. The postsolved value
   can then be outside its bound by |a_ik/a_ij| times that. The workspace's known
   exception; no test written, not measured.

## Not checked by the author

The engines end to end on the new family; scaled models, `.reduceMILP`, integer columns
among a row's other columns; the presolve on the mixed seven-kind family; the netlib pins
beyond their staying green; the 628 of 200,000 figure was not re-run; the whole
`swift test`. The measurement probe is kept at the scratchpad,
`pre12/kits/PRE-12.3/probe.swift.txt`, and copied beside this file.
