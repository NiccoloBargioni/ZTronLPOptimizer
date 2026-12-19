# Review of group PRE-09 (P4, dominated columns), the whole group

Reviewer: Opus 5.5 at high effort (the row's), a fresh agent on a scratch copy equal to the
checkout after PRE-09.6. 2026-12-12, 18:16 to 18:33: 56 tool calls, 17.8 minutes, 224,361
tokens. Saved by the session from the reviewer's final message; the brief is `brief.md`, the
reviewer's files are in `findings/`, `mutants/`, `logs/`, `probes/`.

**Count: 0 critical, 0 high, 0 medium, 4 low (wording); a fifth wording point was left
without a test by the reviewer and taken up by the session. The group can stand.** No wrong
answer, status, dual, basis or count that the rule causes was found.

## What the session checked of this report before recording it

- The fuzz numbers are those of `logs/fuzz1.txt` and `logs/fuzz2.txt`: 549 + 370 + 370 + 370
  = 1,659 optimal problems, 2,072 + 1,722 + 1,534 + 1,829 = 7,157 firings of P4, 708 records,
  0 bad, 0 status mismatches.
- The mutant logs: against 7 issues without a mutant (the findings kept red), M22 has 8, M33
  8, M36 10, M6 10, M7 13, M51 42 against 40 on the whole Core target, M1 has 7 (survives;
  the session agrees it is equivalent in mode `.full`: the bounds P4's own `normalizeBounds`
  can still move are those a singleton row of the same pass moved, and that row's removal
  sets `changed`).
- The four wording tests were filed in the checkout and fail there on their text assertion
  only (1 issue each), the behaviour assertions pass: W1 to W3 and the fifth in
  `Tests/ZTronLPCoreTests/PresolveReviewFindingTests.swift`, W4 in
  `Tests/ZTronLPSimplexTests/ImprovingColumnWordingFindingTests.swift`.
- Not re-run by the session: the fuzz itself, the probes of the engines, the two proposed
  edits of the red tests (their log shows them green in the reviewer's copy).

## Findings (low, wording)

- **W1.** `PresolveWorkspace.unboundedColumn` is documented as "The first empty column whose
  cost improves forever". Since PRE-09.3, P4 records a column that is in rows and keeps it
  there. Measured: `min x − y`, `x + y ≤ 10`, x ≤ 5 free below, y in [0, 20] records column
  0, kept, reduced problem 1 × 2. Test:
  `theRecordOfAnImprovingColumnIsNotDocumentedAsAnEmptyColumn`.
- **W2.** The doc comment of `runPasses(stop:)` lists one pass without P4. Test:
  `theDocOfThePassesNamesP4`.
- **W3.** The doc comment of `record(_:rule:boundsTightened:)` says what one firing is for
  every rule except `.dominatedColumns`. Test: `theDocOfRecordSaysWhatAFiringOfP4Is`.
- **W4.** `Simplex.swift` is not one of the group's files, but the group makes this
  reachable. Its comment ("An empty column that improves forever…") and its user-visible
  warning for a withdrawn ray ("the model is unbounded along a column that is in no row…;
  the engine's own ray, of the rest of the model…") are false when the record is P4's.
  `InteriorPoint.swift` says the same in a comment. The answer itself stays right, because
  e_j is a true ray. The withdrawn path was not reached: read, not run. Test:
  `theWarningOfAWithdrawnRayDoesNotSayTheColumnIsInNoRow`.
- **Fifth (the session's, from the reviewer's remark).** The doc of
  `Options.Rules.dominatedColumns`, "that no row keeps there", reads inverted: the rule asks
  that no row keeps the column *from* the bound. Test:
  `theDocOfTheRuleSaysWhatTheRowsMustNotDo`.

## Confirmations by run

- **Fuzz of the whole pipeline** (`probes/Pre09Fuzz.swift`): random LPs through
  `Presolve.run`, the reduced problem solved with presolve off, then expanded and checked
  against the problem as given: bounds, rows, signs of d_j and y_i against position, basis
  statuses against the point, m basic columns, the objective against a solve without
  presolve, and the status of `Simplex` with and without presolve for both methods. Four
  variants: integer data with the default rules; fractional data with free rows and
  singleton rows under `.all`, under `[.dominatedColumns]` alone, and under v0.1 with P4.
  This covers the bound a singleton row made (two singleton rows that make the bounds equal
  included), the noise collapse, a side P2 relaxed, free rows with every other rule off, and
  a stored zero.
- **Reading.** The locks are right. The fixing goes only through `substitute`, `c0`,
  `deactivate` and one `record`. The column's own bounds are judged before it is taken.
  `.boundsOnly` does nothing. Passes terminate. The duals of rows removed later keep the
  sign the proof needs, whether the row later becomes forcing, a singleton row of another
  column, or redundant. A record cannot go stale, since locks only fall and bounds only
  tighten. The record's ray is a true ray of the original problem.
- **Engines.** The interior point never sees the record unless it converges
  (`logs/probes-ipm.txt`): with crossover the answer is `.unbounded`, without it a numerical
  failure, with and without the rule.
- **The two tests of the suite changed in PRE-09.6.** The exemption in
  `postsolvedDualsAreOptimalOnConstructedProblems` still holds what it should: it still
  checks optimality of the expanded pair and the objective.
  `aSingletonRowOnAnIntegerColumnIsRoundedOnTheNextPass` still catches a missing rounding
  through its default-rules check ([2, 0], against 1.5 without rounding); its name no longer
  describes the default path, where P4 rounds in the same pass.

## The three tests of other groups that the rule among the defaults turns red

All three come from P4 behaving correctly; none needs a new defect
(`logs/openA-red.txt`, `logs/probes-simplex.txt`).

- **`aLargeTermRowIsMetAfterThePass` and
  `demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound`.** P4 fixes y at 1, rightly.
  In pass 2 the singleton row gives x ≥ 1 + 4.4e-16 against x ≤ 1, v0.1's collapse in
  `normalizeBounds` makes them one value, and the presolve solves the model alone: optimal
  at x = (1 + 4.44e-16, 1), the row missed by 5.56e-4 on the exact products (the author's
  5.1e-4 is the same point with the product rounded: fl(1e12·x) = 1e12 + 4.8828125e-4, four
  units in the last place of 1e12), with a rounding-floor warning (floor 9.77e-4). The defect is the older collapse, already a failing test
  (`anAnswerOfThePresolveAloneDoesNotMissARowOfLargeTerms`).
  - Smallest change for `RefinementTests`: give the private `withVertex` a rules parameter
    and run this test without `.dominatedColumns` (read, not run).
  - `RoundingFloorWarningTests` goes through the public `Simplex`, which has no rule
    switch. Adding a row `x + y ≥ 2` that locks y is not a valid edit: it moves the vertex
    to (1, 1) and the row is then missed by 1e-3 (`logs/openA-largeterm-edit.txt`). So the
    presolve-on half has to assert the new presolve-alone answer, and only the presolve-off
    half keeps the old claim.
- **`aRayOfWhatPresolveLeavesIsARayOfTheProblemAsGiven`, two entries.** "an empty column":
  P4 takes w (P4 1, rule 4 0). "a redundant side": P2 relaxes the lower side, then P4 fixes
  the costless w and v, giving 2 × 2. Smallest edits, run and green in the reviewer's copy
  (`probes/Pre09OpenAEdits.swift`, `logs/openA-proposed-edits.txt`): the rule set
  `[.emptyColumns, .dominatedColumns]` for the first entry; cost −1 on w and v in the second
  (then P2 fires 1, P4 0, the problem stays 3 × 4, and the ray and the point still hold).

## A column in no row (`logs/probes-simplex.txt`)

- With a finite bound it is counted as P4's (P4 1, rule 4 0) and sets `usedRulesBeyondV01`.
  Under the rules of v0.1: rule 4 1, flag false. The point is the same.
- Under the defaults, rule 4 now fires only for free costless columns and for columns that
  improve forever.
- One that improves forever is recorded by P4 first and still removed by rule 4 in the same
  pass: under the defaults rule 4 fires once and the reduced problem stays 2 × 2. With rule
  4 off, P4 keeps the column (2 × 3) and both methods return unbounded with the ray
  (0, 0, −1).
- No engine reads `usedRulesBeyondV01` yet (the second solve of §7.5 is row PRE-18.2), so
  today this changes only the counts and the flag.

## The record that is not a firing

A record alone leaves `isIdentityMapping` true, all statistics 0 and `usedRulesBeyondV01`
false, with `unboundedColumn` = 0. No consumer goes wrong: the simplex still applies the
ray, and the reduced problem is the same either way. The only cost: the statistics do not
say which rule made the record.

## Test gaps: none found

Seven mutants (`mutants/`, `logs/mutant-summary.txt`): M22 no `changed` after a fixing, M7
ray direction swapped, M6 and M36 a costless column falls or rises forever, M33 never
`.fixed`, M51 P4 before the singleton rows: each killed by a test of the group. M1 (no
`changed` after P4's own `normalizeBounds`) survives and is equivalent in mode `.full`.

## Not checked by the reviewer

- The Lean file beyond its theorem list and the compile output.
- The withdrawn-ray path: read only.
- The whole `ZTronLPSimplexTests` and the branch and bound suites with P4 on, beyond the
  named tests (the session ran the whole suite: `whole-suite-issues-before.txt`,
  `whole-suite-issues-after.txt`).
- MIPLIB or netlib runs.
- Integer columns in mode `.full` beyond the author's two tests.
