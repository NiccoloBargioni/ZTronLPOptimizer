#!/usr/bin/env python3
"""The records of group PRP-02 in SPECIFICATION-v0.2.md, NOTES.md and HANDOFF.md.

    python3 -I records.py <checkout root> [--check]

Every edit replaces a text that must be there exactly once, or appends after one; the script
refuses otherwise and writes nothing. Run once.
"""
import os
import sys

root = sys.argv[1]
check = "--check" in sys.argv


def read(path):
    return open(os.path.join(root, path), encoding="utf-8").read()


def once(text, old, new, what):
    if text.count(old) != 1:
        raise SystemExit(f"refused ({what}): {text.count(old)} occurrences of {old[:70]!r}")
    return text.replace(old, new)


def row(text, step, tail, built):
    """Appends `built` to the 'Done when' cell of the row of `step`, which ends with `tail`."""
    lines = text.split("\n")
    hits = [i for i, line in enumerate(lines) if line.startswith(f"| {step} |")]
    if len(hits) != 1 or not lines[hits[0]].endswith(tail) or "Built 2026-12-19" in lines[hits[0]]:
        raise SystemExit(f"refused: the row of {step}")
    i = hits[0]
    lines[i] = lines[i][: -len(tail)] + " " + built + tail
    return "\n".join(lines)


# --- SPECIFICATION-v0.2.md -------------------------------------------------------------------

spec = read("SPECIFICATION-v0.2.md")

spec = once(
    spec,
    "*Files:* `Sources/ZTronLPCore/Model/Propagation.swift`, `Tests/ZTronLPCoreTests/PropagationTests.swift`. · *Design:* §8.2 · *Needs:* PRP-01\n",
    "*Files:* `Sources/ZTronLPCore/Model/Propagation.swift`, `Sources/ZTronLPCore/Model/RowActivity.swift` (step 3: a row saved and written back), `Tests/ZTronLPCoreTests/PropagationTests.swift`, `Tests/ZTronLPCoreTests/PropagationReviewFindingTests.swift` (the open findings of the group's review). · *Design:* §8.2 · *Needs:* PRP-01\n",
    "the Files line of PRP-02")
spec = once(
    spec,
    "so the height grows by the number of changes set, not of changed bounds, when one change moves both sides.\n",
    "so the height grows by the number of changes set, not of changed bounds, when one change moves both sides. **Both settled on 2026-12-19 by the session, beyond the rows' letter (§13.17 item 53 (c), (d)):** the queue is saved with the mark, so `mark()` is `mutating` and nothing is refused; and the height counts changes of a column, one entry each, whichever sides moved.\n",
    "the Note of PRP-02")

spec = row(
    spec, "PRP-02.1", " | Fable 5.2 · high | no |",
    "Built 2026-12-19 by the session (Fable 5.2 · high). As built: `public private(set) var trail`; `install`, the one place where a bound is tightened (`tighten(row:)` and `setBounds` call it, `fix` through `setBounds`), pushes the column and both bounds as they were, and the writing of the bounds with the count of crossed columns went to `write(column:lower:upper:)`, which the undo uses too. **Beyond the row's letter (the Note's two points; §13.17 item 53):** `mark()` is `mutating`: with rows queued it saves the queue beside the height (step 2 puts it back), with an empty queue it changes nothing; an entry is one change of a column, whichever sides moved, so the height grows by the number of changes, which is the number of changed bounds where each change moves one side (the row's test: the chain a − b ≥ 0, b − c ≥ 0, a ≤ 5, 3 bounds and 3 entries) and less where one change moves both (`aChangeOfBothSidesIsOneEntry`: 2 sides, 1 entry). 5 tests (the row's, `tightenSetBoundsAndFixEachPushTheOldBounds`, `aChangeOfBothSidesIsOneEntry`, `aCallThatChangesNothingLeavesNoEntry`, `aCopyHasItsOwnTrail`); red against a trail that is never pushed: 13 issues in the 5; green: 85 of 85 in the filter.")
spec = row(
    spec, "PRP-02.2", " | Fable 5.2 · high | no |",
    "Built 2026-12-19 by the session (Fable 5.2 · high). As built: `undo(to:)` pops the entries above the mark, the last first, writes each column's bounds back through `write` (the count of crossed columns follows), empties the queue (`RowQueue.removeAll`), and forgets the crossing row when no column is crossed. **Beyond the row's letter:** the queue that `mark()` saved at the mark's height is queued again, in its order (the Note's first point, 'or save it'; nothing is refused); a propagation that ends `.consistent` at the height of a saved queue drops it, its rows having been looked at; `undo` adds the stored entries of each column put back to `work`; a mark below 0 or above the height stops the process, **and a number in between that `mark()` never returned is not noticed, against the function's own comment: the high finding of the review, open (§13.17 item 53 (a))**. In this step the activities came back by an update; step 3 replaces that. 8 tests (the row's two, `anUndoneCrossingIsForgottenWithRowsQueuedAtTheMark`, `aMarkWithRowsQueuedKeepsThem`, `aMarkAfterALimitKeepsTheRowsLeft`, `undoEmptiesTheQueue`, `aMarkCanBeUndoneToTwice`, `eachMarkHasItsOwnQueue`); red against an `undo` that does nothing: 34 issues in the 8; green: 93 of 93. One mutant in a scratch copy (the saved queue is not put back): 4 of these tests and the test of step 3 fail.")
spec = row(
    spec, "PRP-02.3", " | Fable 5.2 · high | no |",
    "Built 2026-12-19 by the session (Fable 5.2 · high). As built: `RowActivity.SavedRow` (the two finite parts, their low parts, the two counts, the two allowances), `saved(row:)` and `restore(row:to:)` in `Sources/ZTronLPCore/Model/RowActivity.swift`, a file the group's line did not name; `install` saves one row for each stored entry of the column before the update, and `undo` writes them back, the last first. The row's test: 1,000 sequences on models whose numbers do not sum exactly (coefficients in tenths, bounds in sevenths), the mark after a propagation with a random limit, one to three fixes, each with a propagation: 965 sequences with a change above the mark (the highest trail 53), 336 marks with rows queued, 849 propagations ended `.infeasible`; the arrays with `==`, the allowances in a comparison of their own, and beside the row's letter the bounds, the queue and the height. Red against step 2's undo, which derives the activities again: 1,833 issues (the arrays differ in 504 sequences, the allowances in 645) and 3 in `anUndoneFixLeavesTheActivityAsItWas`; green: 95 of 95. No Lean file: the step states no arithmetic; a state is written back, and the tests compare it bit for bit (the reviewer agrees).")
spec = row(
    spec, "PRP-02.4", " | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |",
    "Built 2026-12-19 by a Sonnet 5.5 · high sub-agent (75,663 tokens, 5.7 minutes) on a scratch copy, applied by the session. The model: x0 to x3 integer, x4 continuous, all in [0, 10]; x0 + x1 ≤ 8, x1 + x2 = 6, x2 + x3 ≤ 5, x3 + x4 ≥ 3, x0 + x4 ≤ 9; the five decisions are fix x1 = 4, x3 in [0, 1], fix x0 = 3, x4 in [4, 6], x4 in [7, 10], the last one `.infeasible` (x4 in [7, 6]); the bounds before each decision are checked against hand values. Green in a debug and in a release build (96 of 96); red against an `undo` that does nothing (36 issues, scratch copy). The step took 559 s on the journal's clock, 79 s over the 8 minutes: the clock ran while the session wrote the agent's brief and checked its test. **Review (Opus 5.5 · high, the whole group, 2026-12-19; 220,609 tokens, 20.0 minutes): nothing critical; 1 high, 2 medium, 3 low; 3 settled, 3 open as failing tests** (`verification/implementation/handoff/review-prp02/report.md` and `SETTLED.md`; §13.17 item 53). The review found that every mark of this test has an empty queue, so its 'new `propagate`' has nothing to do: `nestedMarksWithRowsQueuedUnwindInOrder` (300 random models, marks five deep with rows queued and levels that end `.infeasible` at any depth, a copy of the propagator at each mark as the oracle, a second undo to each mark) closes that.")

spec = once(
    spec,
    "`Literal` is public because `CliqueTable` (PRB-02) is.\n",
    "`Literal` is public because `CliqueTable` (PRB-02) is. From the review of PRP-02 (2026-12-19; §13.17 item 53): propagate the base to `.consistent` before the `mark()` of the probes, because a mark taken with rows queued puts those rows ahead of every probe (`aMarkTakenWithRowsQueuedPutsThemAheadOfEveryProbe`); a trail entry is one change of a column with both of its old bounds, so the columns changed since a mark are the columns of `trail[mark...]`, each taken once; `undo(to:)` takes only a value that `mark()` returned and does not check it (item 53 (a), open).\n",
    "the Note of PRB-01")
spec = once(
    spec,
    "*Files:* `Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift` (new), `Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairTests.swift` (new). · *Design:* §8.4 · *Needs:* PRP-02\n",
    "*Files:* `Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift` (new), `Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairTests.swift` (new). · *Design:* §8.4 · *Needs:* PRP-02\n*Note:* from the review of PRP-02 (2026-12-19; §13.17 item 53): propagate to `.consistent` before the first `mark()` of a dive, because a mark taken with rows queued has them queued again by every `undo(to:)` to it; `undo(to:)` takes only a value that `mark()` returned and does not check it (item 53 (a), open).\n",
    "a Note for FPR-01")
spec = once(
    spec,
    "*Files:* `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Tests/ZTronLPBranchAndBoundTests/DiveTests.swift` (new). · *Design:* §8.6 · *Needs:* PRP-02, SPX-04\n",
    "*Files:* `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Tests/ZTronLPBranchAndBoundTests/DiveTests.swift` (new). · *Design:* §8.6 · *Needs:* PRP-02, SPX-04\n*Note:* from the review of PRP-02 (2026-12-19; §13.17 item 53): the worker's propagator is propagated to `.consistent` once before its first `mark()`; a mark taken on a new propagator saves all its rows, and every dive would look at them again first. The reviewer's aside on HEU-02.1: bounds that 'equal the LP's with `==`' after the undo are the bounds the propagator's initializer read, which differ from the LP's for a fractional bound of an integer column.\n",
    "a Note for HEU-02")

ITEM = """53. **What group PRP-02 leaves open: one high finding of its review, the cost of a trail
    nobody undoes, and the readings beyond the rows' letter** (the propagator's trail and
    undo, built and reviewed 2026-12-19; `handoff/review-prp02/report.md` and `SETTLED.md`;
    notes: "The trail and undo (PRP-02.1 to PRP-02.4)"). Nothing in the code is repaired
    after the review: each open finding is a test that fails on purpose in
    `PropagationReviewFindingTests`, section "Group PRP-02".
    (a) *High, open: `undo(to:)` does not check that its number is a mark.* Its comment says
    that anything but a value `mark()` returned stops the process; the precondition asks
    only for 0 ≤ mark ≤ the height. A number inside the changes of one propagation, the
    height itself where no mark was taken, and a spent mark are all accepted: the bounds
    stay valid, the rows that were queued are lost, and the next `propagate` says
    `.consistent` at a point that is no fixed point (the chain a − b ≥ 0, b − c ≥ 0, a ≤ 5
    after `undo(to: 1)`: b and c stay at 100 where a new propagator gives 5 and a little).
    Three tests fail on purpose: `anUndoToANumberThatIsNoMarkStopsTheProcess`,
    `anUndoToAHeightWhereNoMarkWasTakenStopsTheProcess`, `anUndoToASpentMarkStopsTheProcess`.
    Two ways: a stack of the heights of the live marks (`mark()` pushes, `undo(to:)` drops
    those above its argument and stops the process for a number that is not on it; a
    binary search a call), which the session recommends before PRB-01.2 builds on
    `undo(to:)`; or a comment that says what happens to a number that is not a mark.
    (b) *Medium, open: a propagator that never takes a mark keeps the whole trail*: 24
    bytes a change and 64 bytes for each stored entry of the changed column.
    `CutLoop.propagatedBounds` and `CompiledLP.impliedColumnBounds` use the propagator that
    way, within a work limit of a few passes over the matrix; the reviewer's bound is about
    640 bytes a nonzero (counts times the size of an entry, not measured memory), and on
    the creeping row without a limit 1,999,996 entries, about 250 MB allocated in 0.30 s of
    a release build. `aPropagatorThatNeverMarksKeepsNoTrail` fails on purpose. The repair
    the review names, to record nothing before the first `mark()`, departs from the letter
    of row PRP-02.1 ("every bound change … pushes") and of §8.2, and two tests of the
    group would take a mark first: the owner's choice.
    (c) *The first point of the group's Note, as settled: the queue is saved.* `mark()` is
    `mutating`: with rows queued it saves them beside the height, unless a queue is saved
    at this height already (at one height rows only leave the queue, so the first holds
    the later ones); `undo(to:)` empties the queue, drops the queues saved above the mark
    and queues the one of the mark's height again; a propagation that ends `.consistent`
    at the height of a saved queue drops it. The review checked the argument against the
    four places that queue a row and found it sound. What it costs (finding 3, medium,
    settled without a code line: a paragraph in the comment of `mark()`, the test
    `aMarkTakenWithRowsQueuedPutsThemAheadOfEveryProbe`, a Note in groups PRB-01, FPR-01
    and HEU-02): a mark taken with rows queued puts those rows ahead of every probe, and
    with a work limit no probe comes to its own rows (the reviewer's measurement: 20,000
    binaries, 9,874 rows queued at the mark, 200 probes with a limit of 10,000, all 200 end
    `.limit` without a look at the probed column's rows). A caller propagates to
    `.consistent` first, then marks. Of two marks at one height the first one's queue
    comes back, also at an undo to the second (finding 5, low, settled by the comment of
    `undo(to:)` and the test `ofTwoMarksAtOneHeightTheQueueOfTheFirstComesBack`: the same
    bounds, the work of the rows looked at twice).
    (d) *The second point, as settled: the height counts changes.* One entry for each
    change of a column, both old bounds in it, whichever sides moved; row PRP-02.1's "the
    number of changed bounds" holds where each change moves one side. The review found
    that it fits PRB-01.2: the columns changed since a mark are those of `trail[mark...]`.
    (e) *Low, open: the crossing row can outlive the undo of the tightening it names*,
    when another column is crossed after the undo. It takes a continuous column whose
    bounds are crossed at the very edge of the rule's room and are uncrossed by a bound
    one place tighter; then only the row named in `.infeasible(row:)` is wrong.
    `anUndoneCrossingRowIsForgottenWhileAnotherColumnIsCrossed` fails on purpose. The
    reviewer's repair: note the height at which `propagate` sets the row, and take it back
    when an undo passes below it.
    (f) *Also beyond the rows' letter*: `undo(to:)` adds the stored entries of each column
    put back to `work`; `RowActivity.swift` gained the saved row (a file the group's line
    did not name); no Lean file (no arithmetic is stated); step PRP-02.4 took 559 s on the
    journal's clock, 79 s over the limit of a step.

"""
spec = once(spec, "\n## Appendix A — Public declarations added\n", "\n" + ITEM + "## Appendix A — Public declarations added\n", "item 53")
spec = once(
    spec, "`struct LinearPropagator`, `struct Literal`, `struct CliqueTable`;",
    "`struct LinearPropagator` (with `trail`, `mark()`, `undo(to:)`: PRP-02), `struct Literal`, `struct CliqueTable`;",
    "Appendix A")

# --- NOTES.md --------------------------------------------------------------------------------

notes = read("verification/implementation/NOTES.md")
if "## The trail and undo (PRP-02.1 to PRP-02.4)" in notes:
    raise SystemExit("refused: NOTES.md has the section already")
NOTES = """
## The trail and undo (PRP-02.1 to PRP-02.4) and its review — for PRB-01, FPR-01, HEU-02, TRE-01, the owner

Built, applied and reviewed on 2026-12-19 (the owner: "Build prerequisites", the answer to what
CUT-23 stands on). Records: `handoff/redgreen-prp02/README.md`, `handoff/review-prp02/`.
§13.17 item 53.

**What there is** (`Sources/ZTronLPCore/Model/Propagation.swift`, section "The trail and undo
(PRP-02)"):

- `trail: [(column: Int32, lower: Double, upper: Double)]`, public, read-only: one entry for
  every change of a column's working bounds, with both bounds as they were. One change is one
  entry whichever sides moved (a `fix` strictly inside the bounds is one entry). A call that
  changes nothing leaves none. The columns changed since a mark are those of `trail[mark...]`
  (a column can be there more than once); their bounds now are in `lower` and `upper`.
- `mutating mark() -> Int`: the height. Mutating because, with rows queued, it saves the queue.
- `mutating undo(to:)`: bounds, activities (written back as saved, bit for bit, the error
  allowances included), the count of crossed columns and the queue are those of the mark;
  only `work` is not (it grows by the stored entries of the columns put back).
- `RowActivity.SavedRow`, `saved(row:)`, `restore(row:to:)` (internal).

**How to call it (read before PRB-01.2, FPR-01.5, HEU-02.1):**

1. **Propagate to `.consistent`, then mark.** A mark taken with rows queued (a new
   propagator, after `setBounds` alone, after `.limit` or `.infeasible`) is safe: the rows come
   back with every undo to it. But they come back ahead of the rows of the next probe, and a
   propagation with a work limit can spend the limit on them every time
   (`aMarkTakenWithRowsQueuedPutsThemAheadOfEveryProbe`). The saved queue goes away only when
   a propagation ends `.consistent` at that very height.
2. **Hand `undo(to:)` only what `mark()` returned, and not a spent mark** (one whose height
   the trail has been undone below). The code does not check it, against its own comment:
   the high finding of the review, open, item 53 (a). `trail.count` is not a mark unless
   `mark()` was called at that height: an undo to it empties the queue.
3. A mark can be undone to any number of times (both values of a binary).
4. After `.infeasible` an undo to a mark from before the crossing gives a propagator that
   propagates again. The row named can be stale in one corner (item 53 (e)).
5. A copy of the propagator copies the trail and the saved rows on its first write; the
   reviewer measured a probe by mark and undo at 7 µs against 20 to 77 µs on a copy.

**Open (each a failing test in `PropagationReviewFindingTests`, section "Group PRP-02"):**
item 53 (a), high: no check that the number is a mark; (b), medium: a propagator that never
marks keeps the whole trail and the saved rows (the cut loop's and the presolve's use);
(e), low: the stale crossing row.

**The checks, and what each showed:** each step red against a stub and green with its code
(13, 34 and 1,836 issues; 85, 93, 95, 96 tests of the filter `PropagationTests`); after the
settlement 100 of 100 in that filter (debug, the checkout; release, a scratch copy on the
same bytes), and 8 tests of `PropagationReviewFindingTests` fail on purpose (3 of PRP-01, 5
of this group; 10 issues). Mutants in a scratch copy: the saved queue not put back (5 tests
fail); the reviewer's three survivors against the new tests (the saved queue used up by an
undo, the bounds written back oldest first, the activities derived again): all three fail
now. A build with warnings as errors of the scratch copy: see the README. Lint: no line of
the group's files. **Not run:** the whole test suite; the cut loop's and the presolve's
tests, whose propagator now keeps a trail it does not use; any MIPLIB model.

**Costs of the agents:** the test of step 4, 75,663 tokens and 5.7 minutes (Sonnet 5.5 ·
high); the review of the group, 220,609 tokens and 20.0 minutes (Opus 5.5 · high). The four
steps took 784 s on the journal's clock (61, 60, 104, 559).

**What CUT-23 still stands on:** PRE-21.6 (held back on §13.17 item 42), then PRE-22, MPR-01,
MPR-02, PRB-01, PRB-02: 37 steps less these 4. FPR-01 needs PRP-02 alone and could start.
"""
notes = notes.rstrip("\n") + "\n" + NOTES

# --- HANDOFF.md ------------------------------------------------------------------------------

handoff = read("verification/implementation/HANDOFF.md")
BULLET = """- **PRP-02 (the propagator's trail and undo) built, applied and reviewed on 2026-12-19; the
  rest of what CUT-23 stands on waits for PRE-21.6** (the owner, asked whether to build what
  CUT-23 needs: "Build prerequisites"). The chain: CUT-23 needs PRB-02 and MPR-02; PRB-02
  needs PRB-01, which needs PRP-02 and MPR-01; MPR-02 needs MPR-01, which needs PRE-22, which
  needs PRE-21, whose step 6 is held back on §13.17 item 42. Only PRP-02 could start, and it is
  done: `trail`, `mark()`, `undo(to:)` in `Propagation.swift`, the saved rows in
  `RowActivity.swift`. The review (Opus 5.5 · high): nothing critical, **one high finding
  open** (`undo(to:)` does not check that its number is a mark; item 53 (a)), two more open
  (53 (b), (e)), three settled. 100 tests of the filter `PropagationTests` pass;
  `PropagationReviewFindingTests` fails on purpose (8 tests). Nothing is committed. Read
  `NOTES.md`, "The trail and undo (PRP-02.1 to PRP-02.4)", before PRB-01, FPR-01 or HEU-02.
  **Next: the owner's word on item 42** (the session recommends its (a), (b) and (c), then
  PRE-21.6 and the review of PRE-21, then PRE-22, MPR-01, MPR-02, PRB-01, PRB-02, CUT-23) and
  on the repair of item 53 (a) before PRB-01.2. Records: `handoff/redgreen-prp02/README.md`.
"""
handoff = once(handoff, "- **CUT-22 built, applied and reviewed on 2026-12-19; CUT-23 is not started:", BULLET + "- **CUT-22 built, applied and reviewed on 2026-12-19; CUT-23 is not started:", "the handoff's bullet")

if check:
    print("every edit applies; nothing written")
    sys.exit(0)
for path, text in (("SPECIFICATION-v0.2.md", spec), ("verification/implementation/NOTES.md", notes),
                   ("verification/implementation/HANDOFF.md", handoff)):
    open(os.path.join(root, path), "w", encoding="utf-8").write(text)
    print("written:", path)
