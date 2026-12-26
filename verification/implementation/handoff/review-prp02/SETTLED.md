# Review of group PRP-02: what became of each finding

Review: `report.md` (Opus 5.5 · high, the whole group, 2026-12-19; 220,609 tokens, 43 tool
uses, 20.0 minutes; brief: `brief.md`). Settled by the session (Fable 5.2) the same day, by
`handoff/redgreen-prp02/kit/settle/settle.py` (tests) and `kit/prp02.py . 4 --settled` (two doc
comments), first in a scratch copy of the package and then in the checkout.
**No line of code was changed after step 4**: `RowActivity.swift` has the bytes of
`refs/steps/PRP-02.4`, and `Propagation.swift` differs from them in comment lines only (10
added, 1 replaced; every changed line starts with `///`). 6 findings: 3 settled, 3 open. By the
standing rule an open finding is a test that fails on purpose until the owner decides.

| # | Grade | What | What became of it |
|---|---|---|---|
| 1 | high | `undo(to:)` accepts a number in range that `mark()` never returned, and a spent mark; its comment says such a number stops the process. The rows that were queued are lost and the next `propagate` says `.consistent` at a point that is no fixed point. The bounds stay valid. | **Open, not repaired.** Three tests fail on purpose, each an exit test that asserts what the comment says: `anUndoToANumberThatIsNoMarkStopsTheProcess`, `anUndoToAHeightWhereNoMarkWasTakenStopsTheProcess`, `anUndoToASpentMarkStopsTheProcess`. The false sentence is left as it is: which way it becomes true (a stack of the live marks, or other words) is the owner's choice. The session recommends the stack before PRB-01.2. §13.17 item 53 (a). |
| 2 | medium | A propagator that never marks keeps the whole trail and the saved rows (24 bytes a change, 64 a stored entry of the changed column). The cut loop and the presolve's implied bounds use it that way. | **Open.** `aPropagatorThatNeverMarksKeepsNoTrail` fails on purpose. The reviewer's repair (nothing recorded before the first `mark()`) departs from the letter of row PRP-02.1 and of §8.2. The reviewer's figures are counts times the size of an entry, not measured memory; the session did not measure. Item 53 (b). |
| 3 | medium | A mark taken with many rows queued puts those rows ahead of every probe or dive; with a work limit no probe comes to its own rows. The design, not a defect of the code. | **Settled, a comment, a test and three notes.** A paragraph in the comment of `mark()` (propagate to `.consistent`, then mark); `PropagationTests.aMarkTakenWithRowsQueuedPutsThemAheadOfEveryProbe` shows both sides on six rows over binaries; a Note in groups PRB-01, FPR-01 and HEU-02 of the specification. Item 53 (c). |
| 4 | low | The crossing row can outlive the undo of the tightening it names, when another column is crossed after the undo (a continuous column at the very edge of the rule's room). Only the row named is wrong. | **Open.** `anUndoneCrossingRowIsForgottenWhileAnotherColumnIsCrossed` fails on purpose with the reviewer's numbers (`.infeasible(row: 0)` where a propagator that never made the changes says row 1). Item 53 (e). |
| 5 | low | Of two marks at one height the first one's queue comes back, also at an undo to the second; a sentence of `undo(to:)` said the rows queued again were ones "nobody has looked at". | **Settled, the sentence and a test.** The comment of `undo(to:)` now says which rows come back and what the extra look costs; `ofTwoMarksAtOneHeightTheQueueOfTheFirstComesBack` shows it on the chain (queue 0, 1, 2 where the second mark had 1, 2; the same state after the next propagation; 2 more of work). The reviewer's mutant M9 (keep the last queue of a height) is another design with the same bounds, not a gap. Item 53 (c). |
| 6 | low | Test gaps: no test undid twice to a mark with rows queued (mutant M11 passed every test); `nestedMarksUnwindInOrder` takes every mark with an empty queue, so its "new `propagate`" does nothing (it let M1, M12 and others pass). | **Settled, two tests.** `aMarkWithRowsQueuedCanBeUndoneToTwice` and `nestedMarksWithRowsQueuedUnwindInOrder` (300 random models, five marks each, 715 marks with rows queued, 607 levels ended `.infeasible`, 411 marks at the height of the mark outside them, a copy of the propagator at each mark as the oracle, two undos to each mark). The row's own test is left as the agent wrote it. Mutants below. |

## The mutants run by the session (scratch copy, debug, filter `PropagationTests`)

The reviewer's own files (`scratch/mutants/` of the review, one changed place each), run
against the tests after the settlement; logs `handoff/redgreen-prp02/settled-mutant-*.log`.

| Mutant | Before the settlement (the reviewer's table) | After |
|---|---|---|
| M11, the saved queue is used up by the undo that restores it | passed every test | fails 3: `aMarkWithRowsQueuedCanBeUndoneToTwice` (3 issues), `nestedMarksWithRowsQueuedUnwindInOrder` (1,310), `aMarkTakenWithRowsQueuedPutsThemAheadOfEveryProbe` (4) |
| M1, the bounds written back oldest first | passed `undoRestoresTheBounds` and the nested test | fails 8, the new nested test with 987 issues |
| M12, the activities derived again | passed the nested test | fails 3, the new nested test with 3,521 issues |

Before the review, one mutant of the session's own (`mutant-queue-not-restored.log`: `undo`
does not put the saved queue back): 5 tests fail.

## One thing the new test taught

The first form of `nestedMarksWithRowsQueuedUnwindInOrder` expected the queue of the copy
after every undo and failed 73 times, all on the queue and none on the state: when a
propagation has ended `.consistent` at the height of a mark since the mark was taken, the
saved queue is dropped, and the undo leaves the queue empty, which is right (the rows have
been looked at, and a propagation on both gives the same state). The test now names that case
and counts it (72 undos).

## The state after the settlement

- `PropagationTests`: 100 of 100 in a debug build of the checkout (`prp02-settled-debug.log`,
  on the final bytes).
- `PropagationReviewFindingTests`: 8 tests, all failing on purpose, 10 issues: 3 of PRP-01 (as
  before the group) and 5 of this group.
- The release run and the build with warnings as errors, in the scratch copy: see
  `handoff/redgreen-prp02/README.md`.
- Journal: `review PRP-02.4 --by "Opus 5.5" --effort high --findings 6 --fixed 3`.

## 2026-12-22: finding 1 repaired

At the owner's word ("Yes, continue", on "add the live-mark check to `undo(to:)`"), the
recommended way: a stack of the heights of the live marks. `undo(to:)` now stops the process
for a number that is not a live mark, as its comment said. The three tests pass unchanged and
left the finding suite. Records: `handoff/redgreen-prp02/repair-53a/README.md`. Journal:
`review PRP-02.4 … --findings 6 --fixed 4`. Open now: findings 2 (medium) and 4 (low).
