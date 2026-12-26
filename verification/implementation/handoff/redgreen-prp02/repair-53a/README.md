# The repair of §13.17 item 53 (a): `undo(to:)` takes only a live mark (2026-12-22)

The owner, 2026-12-22, on the session's question of 2026-12-19 ("Should I apply item 42's
three parts and finish PRE-21 …, add the live-mark check to `undo(to:)`, and then continue
down the chain to CUT-23?"): **"Yes, continue"**. The finding: `../../review-prp02/report.md`,
finding 1 (high); `SETTLED.md` there.

## What changed (`kit/repair.py <root> source`, then `… tests`)

- `Sources/ZTronLPCore/Model/Propagation.swift`: `private var liveMarks: [Int]`, the heights
  of the marks that can still be undone to, ascending and each once. `mark()` notes its height
  (one comparison, one append at most). `undo(to:)` looks for its argument from the end of
  the stack, stops the process when it is not there, and forgets the marks above it; the
  mark itself and those below stay live. The range check that was there is contained in it
  (a live mark is never above the height). Two doc comments say so. No other line changed.
- The three tests that failed on purpose since 2026-12-19 pass, their assertions unchanged:
  first where they were (`after-source-propagation.log`: the finding suite's failing names go
  from 8 to 5), then moved to `PropagationTests` with the type that owns `chain()` as the only
  change of code and "FAILS:" reworded to "Before the repair". Two more tests:
  `anUndoBelowZeroOrAboveTheHeightStopsTheProcess` (the old range still stops the process) and
  `aLiveMarkCanBeUndoneToAndASpentHeightMarkedAgain` (a mark is undone to twice, the outer
  mark stays live through it, a second mark of one height is the same mark, a spent height
  is live again once marked anew).
- No Lean file: no arithmetic is stated.

## The checks, and what each showed

| Run | Before | After |
|---|---|---|
| `ZTronLPCoreTests.Propagation`, debug, the checkout | 108 tests, 8 failing on purpose (10 issues) | 110 tests, 5 failing on purpose (7 issues): 3 of PRP-01, item 53 (b) and (e); `PropagationTests` 105 of 105 |
| `FixPropagateRepair` (the one caller of `mark` and `undo` in the sources), debug | 13 tests, 5 failing names | the same 5 names (compared by name) |
| `ZTronLPCoreTests.Propagation`, release, a scratch copy on the same bytes | | 110 tests, the same 5 failing on purpose (7 issues); `release-propagation-scratch.log` |

Rehearsed first in a scratch copy brought up to the checkout's sources and tests (the logs
ending `-scratch.log`), then applied to the checkout by the same script; the three files
compared byte for byte.

**Not run:** the whole test suite; a mutant of the repair (the three tests were red before it
and are green after it, unchanged); a review of the repair.
