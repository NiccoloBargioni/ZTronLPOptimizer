# Step review of PRE-10.1 (what a slack column singleton is)

Reviewer: Opus 5.5 at high effort (the row's), a fresh agent on a copy of the package as it
is after this step. 2026-12-12: 32 tool calls, 6.0 minutes, 108,271 tokens. Saved by the
session from the reviewer's final message; its files are in `findings/`, `gaps/`,
`mutants/`, `logs/`; the brief is `brief.md`.

**Count: 0 critical, 0 high, 0 medium, 2 low; and a gap in the row's test (six changes to
the code that it does not notice). The step can stand as it is.** Its code does what the
row says, is right in doubles for every case run, and touches nothing on the list "What a
later rule must keep".

## What the session did with it

- The four gap tests are in `Tests/ZTronLPCoreTests/PresolveTests+ReviewGaps.swift`
  (`aSmallCostIsACost`, `anEntryThatIsNotFiniteBesideAFiniteOneIsNoSlack`,
  `aSmallEntryIsAnEntry`, `theBoundsAreNoPartOfWhatASlackIs`) and pass in the checkout. The
  session ran the six mutants against the tests as filed (`logs/session-mutants.txt`):
  without a mutant 120 of 120 pass; each mutant turns exactly the test named for it red.
- The two findings are failing tests in
  `Tests/ZTronLPCoreTests/PresolveReviewFindingTests.swift`:
  `theHeaderOfTheSlackRuleSaysWhatHoldsOfAStoredZeroAndOfARemovedRow` (F1 and the first of
  the two minor wording points) and `twoStoredEntriesInOneRowAreOneEntry` (F2). Nothing is
  repaired.
- The second minor wording point ("where rule 1 is on it has taken the column before") has
  no test: read, not run, by the reviewer and by the session.

## Findings

- **F1 (low, wording).** The header of `PresolveRules+SlackColumns.swift` says a column
  whose only active entries are stored zeros "is in no row and is not a slack (it is rule
  4's, or P4's)". Rule 4 needs `columnCount == 0`, and the stored zero counts there; P4
  takes a column without a cost only at a finite bound. Smallest example: column 0 free,
  cost 0, a single stored entry 0.0 in row 0 with −1 ≤ row ≤ 1: after `runPasses` with
  `[.emptyColumns, .dominatedColumns]` the column is still active. The column staying is
  harmless; only the sentence is wrong.
- **F2 (low, a healthy case refused on constructed data).** `slackEntry(column:)` refuses a
  column whose two stored entries are in the same row: `rowIndex [0, 0]`, `values [1, 2]`,
  `a.multiply([1])` gives [3], so the column is in one row with coefficient 3, and
  `slackEntry` returns nil. Low and not medium: only the memberwise `SparseCSC` initializer
  builds such a matrix (`fromTriplets` merges duplicates), the header's definition matches
  the code, and the singleton-row rule's `rowCount` treats duplicates the same way.

## The gap in the row's test

On the code as it stands `slackSingletonsAreRecognised` and the gap tests pass. Each mutant
leaves `slackSingletonsAreRecognised` green and turns one gap test red:

| Mutant | Change | Gap test that fails | Issues |
|---|---|---|---|
| M1 | `abs(c[j]) <= 1e-9` for `c[j] == 0` | `aSmallCostIsACost` | 4 |
| M2 | an entry counted only if `v > 0` or `v < 0` | `anEntryThatIsNotFiniteBesideAFiniteOneIsNoSlack` | 2 |
| M3 | entries that are not finite skipped | the same | 6 |
| M4 | entries with abs(v) ≤ 1e-12 ignored | `aSmallEntryIsAnEntry` | 6 |
| M5 | requires `xl ≤ xu` | `theBoundsAreNoPartOfWhatASlackIs` | 1 |
| M6 | requires a finite bound | the same | 2 |

M2 and M3 survive the row's test because it puts an entry that is not finite only in a
column of its own, never beside a finite entry in another active row.

## Confirmations

- Run: the hand matrix of the row's test and the 100 planted instances; the whole
  `PresolveTests`; small costs and small entries are not taken for zero; infinite and
  crossed column bounds still count as a slack, as the author decided.
- Read, not run: −0.0 is 0 and a NaN cost is refused; only active rows and active columns
  count; the working cost is read; the step adds no `Step` case, writes no row bound and
  removes no column; the citations of the proof's T7 match the Lean names; the cost
  statement of the doc comment is true.

## For PRE-10.2

The author's decision that the bounds are no part of what a slack is matches the row, but
the proof's setting assumes consistent column bounds and consistent row bounds
(`project_crossed_column`, `project_crossed_row`). So PRE-10.2 must call `normalizeBounds(j)`
and must also judge `rl_i ≤ ru_i` before it widens. The engines check crossed bounds before
they solve (read, not run); whether a direct `Presolve.run` can reach P5 with a crossed row
was not checked.

## Minor wording, read, not run

- "wherever the entry is" does not cover a NaN in a removed row: the code skips removed
  rows before the finite check, so that column is still a slack (now part of the first
  failing test above).
- "where rule 1 is on it has taken the column before" is not true for bounds that the
  singleton-row rule made equal in the same pass, which P5 sees before the next pass's
  rule 1.

## Not checked by the reviewer

The author's red and green logs; the Lean compile; modes other than `.full` (the step only
defines the predicate); how the predicate meets P4 in a full pass; whether the planted
family ever plants a slack with infinite bounds.
