# Group PRP-02, the run of 2026-12-19: records

The owner's message: "Build prerequisites" (the answer to "Should I build the prerequisites of
CUT-23 first, or leave CUT-23 until they exist?"). Of the eight groups CUT-23 stands on, only
PRP-02 (the propagator's trail and undo, 4 steps) could start; the others sit behind PRE-21.6,
which is held back on §13.17 item 42. PRP-02 is built, applied and reviewed. **One high finding
of the review is open and not repaired** (`undo(to:)` does not check that its number is a mark).
The session committed nothing; a snapshot commit of the whole checkout by another session
(84458bf5, 04:22) holds the group's code and tests, not the records written after it.

## The order of the work

1. **State first.** `step.py`'s needs, read with its own loader: CUT-23 needs PRB-02 and MPR-02;
   PRB-02 needs PRB-01 (PRP-02, MPR-01); MPR-02 needs MPR-01 (PRE-17, PRE-22); PRE-22 needs
   PRE-21, whose step 6 is held back. Read: the rows and the Note of PRP-02, §8.2, the notes
   section of PRP-01, `Propagation.swift`, `RowActivity.swift`.
2. **The Note's two points, settled before step 1** (the session's decisions, beyond the rows'
   letter; §13.17 item 53 (c), (d)): a mark with rows queued saves the queue (so `mark()` is
   `mutating`; nothing is refused); one trail entry for each change of a column.
3. **No Lean file.** The group states no arithmetic: a state is written back, and the tests
   compare it bit for bit. The reviewer was asked and agrees.
4. **Each step in a scratch copy first**, tests first, then applied to the checkout by
   `kit/prp02.py <root> <step> [--stub]`, which builds each step's state of the three files
   from the baseline (`kit/base/`) and the blocks (`kit/blocks/`) and refuses unless every
   file is in a state it can produce itself:

   | Step | Red run | Green run (filter `PropagationTests`) | Journal's clock |
   |---|---|---|---|
   | PRP-02.1 | 13 issues in 5 tests (a trail that is never pushed) | 85 of 85 | 61 s |
   | PRP-02.2 | 34 issues in 8 tests (an `undo` that does nothing) | 93 of 93 | 60 s |
   | PRP-02.3 | 1,836 issues in 2 tests (step 2's undo, which derives the activities again) | 95 of 95 | 104 s |
   | PRP-02.4 | 36 issues in the row's test (an `undo` that does nothing; scratch copy) | 96 of 96, debug and release | 559 s |

   Logs: `prp02.k-red.log`, `prp02.k-green.log` (the checkout), `…-scratch.log` (the
   rehearsal), `prp02.4-release-scratch.log`.
5. **One mutant before the review** (`mutant-queue-not-restored.log`, scratch copy): `undo`
   does not put the saved queue back; 5 tests fail.
6. **Step 4, a Sonnet 5.5 · high sub-agent** (`kit/brief-02.4.md`; its test as it came back is
   `kit/tests4.agent.swift`, applied unchanged): 75,663 tokens, 8 tool uses, 5.7 minutes. The
   session checked it in release and red against an empty `undo`. **The step took 559 s on the
   journal's clock, 79 s over the 8 minutes of a step**: the session opened the step before it
   wrote the brief, and checked the test before it closed the step.
7. **The row's review** (Opus 5.5 · high, the whole group; `../review-prp02/brief.md`,
   `report.md`): 220,609 tokens, 43 tool uses, 20.0 minutes. Nothing critical; 1 high, 2
   medium, 3 low.
8. **The settlement** (`../review-prp02/SETTLED.md`): tests by `kit/settle/settle.py`
   (`gaps.swift` appended to `PropagationTests.swift`, `findings.swift` to
   `PropagationReviewFindingTests.swift`), two doc comments by `kit/prp02.py <root> 4
   --settled`, and three lines in the header comment of the finding suite by hand (the file
   as it ended is `kit/settle/PropagationReviewFindingTests.final.swift`). No line of code
   changed after step 4. 3 findings settled, 3 open as 5 failing tests.
9. **Records** by `kit/records.py`: the rows, the Files line and the Note of PRP-02, a Note in
   groups PRB-01, FPR-01 and HEU-02, §13.17 item 53, Appendix A; the notes section; the
   hand-off's bullet.

## The checks, and what each showed

- Debug, the checkout, on the final bytes (`prp02-settled-debug.log`): filter
  `ZTronLPCoreTests.Propagation`, 108 tests; 100 pass (`PropagationTests`), 8 fail on purpose
  with 10 issues (`PropagationReviewFindingTests`: 3 of PRP-01, as before the group, and 5 of
  this group).
- Release, the scratch copy (`prp02-settled-release-scratch.log`): the same 100 and 8. Run on
  the source before the two doc comments were reworded (comment lines only) and before the
  three header lines of the finding suite.
- Mutants after the settlement, scratch copy (`settled-mutant-*.log`): the reviewer's three
  survivors all fail now (table in `SETTLED.md`).
- A build with warnings as errors of the whole scratch copy, tests included
  (`prp02-strict-build-scratch.log`): clean, 0 warnings; on the same bytes as the release run.
- Lint (`prp02-lint.log`): `Scripts/lint.sh` fails on lines of other files; none of
  `Propagation.swift`, `RowActivity.swift` or the propagation tests.
- **Not run:** the whole test suite; the tests of the cut loop and of the presolve's implied
  bounds, whose propagator now keeps a trail it does not use (finding 2); any MIPLIB model.

## What is open

§13.17 item 53: (a) high, `undo(to:)` does not check its mark; (b) medium, the trail of a
propagator that never marks; (e) low, a stale crossing row. And what CUT-23 still stands on:
PRE-21.6 (item 42), PRE-22, MPR-01, MPR-02, PRB-01, PRB-02.
