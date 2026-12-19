# Brief: code review of group PRP-02 (the propagator's trail and undo), the whole group

You are the reviewer the specification names for this group (row PRP-02.4: "Opus 5.5 · high, the
whole group"). You are read-only: change no file anywhere, start no sub-agent, run no `git`
command that writes. You may write scratch files (Python models, small Swift programs, extra
test files that you remove again) under
`/private/tmp/claude-501/s/642156962994/scratchpad/review-prp02/scratch/` only, and you may
build and run tests in the frozen copy named below. Your report is your final message, as
plain text; it will be saved for the owner as it is.

## What was built

`REVIEW` is `/private/tmp/claude-501/s/642156962994/scratchpad/review-prp02`.

Specification: `REVIEW/spec-rows.md` (the group's four rows with its Note, §8.2 whole, and the
rows of later groups that will call the trail). The group gives the linear propagator of
PRP-01 (`LinearPropagator`, reviewed before and not under review here, except where this
group changes what it does) a trail and an undo:

- **PRP-02.1** `trail`, pushed by `install` (the one place where a bound is tightened, called
  by `tighten(row:)` and `setBounds`, and through it by `fix`); `mark()`.
- **PRP-02.2** `undo(to:)`; `RowQueue.removeAll()`; the saved queues (`savedQueues`).
- **PRP-02.3** the saved activities: `RowActivity.SavedRow`, `saved(row:)`,
  `restore(row:to:)` in `Sources/ZTronLPCore/Model/RowActivity.swift`; `savedActivities`.
- **PRP-02.4** a test alone, by another agent: `nestedMarksUnwindInOrder`.

Code: `Sources/ZTronLPCore/Model/Propagation.swift` (the stored properties after
`crossingRow`, `install` and `write`, the end of `propagate(workLimit:)`, the section "The
trail and undo (PRP-02)", `RowQueue.removeAll`). Tests:
`Tests/ZTronLPCoreTests/PropagationTests.swift`, from the mark "PRP-02: the trail and undo"
to the end.

- `REVIEW/group.diff`: the group's whole diff (before step 1 against after step 4).
- `REVIEW/tree/`: a copy of the package after step 4, with warm debug and release builds:
  `cd REVIEW/tree && swift test --filter ZTronLPCoreTests.PropagationTests` runs in about a
  minute. Read and build here, never in the owner's checkout
  (`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it may move on). To
  run a mutant you may edit a file under `REVIEW/tree/Sources`, and to try a test of your own
  you may add ONE file `REVIEW/tree/Tests/ZTronLPCoreTests/ReviewScratchTests.swift`; you
  must put every source file back byte for byte and remove your test file before your report
  (keep the originals beside your scratch files and `cmp` at the end; say in the report that
  you did). Run one build at a time.
- `REVIEW/logs/`: the red and green run of each step and one mutant run.
- `REVIEW/notes-prp01.md`: what PRP-01 handed over (the notes section). Two low findings of
  PRP-01's review are known and kept as failing tests
  (`Tests/ZTronLPCoreTests/PropagationReviewFindingTests.swift`); **do not report those
  again**.

## Readings beyond the rows' letter (decided by the builder; judge them, they are the main thing)

The group's Note leaves two points open "to be settled before PRP-02.1 is built". They were
settled like this, and the owner will be told; say for each whether it is sound and whether
the callers to come (PRB-01.2 probing, HEU-02.1 diving, FPR-01.5, the tree search) can live
with it:

1. **A mark with rows queued saves the queue** (the Note's "or save it"; nothing is refused).
   `mark()` is therefore `mutating`. It appends `(height, queue.rows)` to `savedQueues` when
   the queue is not empty and no queue is saved at this height yet. `undo(to:)` empties the
   queue, drops the saved queues above the mark and re-queues the one at the mark's height,
   if there is one. A propagation that ends `.consistent` at the height of the last saved
   queue drops it. The argument for keeping only the first queue of a height: at one height
   of the trail rows only leave the queue (a row is queued only with a change of bounds, and
   every change raises the trail). Check that argument against the code: is there any way to
   queue a row without raising the trail, or to raise and lower the trail back to a height
   so that a saved queue of that height is stale (too small) or wrongly kept? Think of:
   `undo` to a height below a saved queue's height and new changes up to the same height
   again; marks taken at one height before and after a `.limit`; a `.consistent` at a height
   where the saved queue belongs to an outer mark; `.infeasible` (the failing row stays at
   the queue's head; `propagate` returns at once while a column is crossed or a row's sides
   contradict); a mark taken while a column is crossed.
2. **One trail entry for each change of a column**, both old bounds in it, whichever sides
   moved (the entry type is the row's). The row's "the height grows by exactly the number of
   changed bounds" is true where each change moves one side and is read as "the number of
   changes" otherwise (`aChangeOfBothSidesIsOneEntry` pins it).

Also decided: `undo(to:)` counts work (the stored entries of each column put back); it stops
the process (`precondition`) for a mark below 0 or above the height; the header comment, the
type's comment and `crossingRow`'s comment were reworded; `RowActivity.swift` is a file the
group's Files line does not name. No Lean file was written: the group states no arithmetic
(a state is written back; the tests compare it bit for bit). Say if you see a claim in the
comments that would need a proof.

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user of the solver:
critical is a wrong answer (after an undo the propagator claims `.consistent` or keeps a
bound that the original bounds do not imply, so a later probing or dive would cut off a
feasible point or miss an infeasibility that the rows promise); high is an answer lost (a
crash, a hang, an `.infeasible` that is not one) or a claim of a row or a doc comment that is
false; medium and low below that.

1. **State after undo.** Is the propagator after `undo(to: m)` the propagator that was there
   when `mark()` returned `m`, in everything a later call can observe: `lower`, `upper`,
   `activity` (all eight arrays; the test's claim is bit for bit), `queue` (rows and order),
   `crossedColumns`, `crossingRow`, `savedActivities` (aligned with `trail`: one saved row
   for each stored entry of the entry's column, in the column's order, also for a column
   with stored zeros, an empty column, a column a row holds twice), `savedQueues`? `work`
   and nothing else may differ. Construct a sequence of `mark`, `setBounds`, `fix`,
   `tighten(row:)`, `propagate(workLimit:)` with limits, `undo(to:)` on which a later
   `propagate` differs from that of a propagator which never made the undone changes. A
   sequence run in the frozen copy is worth more than an argument.
2. **The crossing.** `crossingRow` is forgotten only when no column is crossed after the
   undo. Can an undo leave a column crossed (crossed before the mark) with a `crossingRow`
   that names a row whose tightening was undone? What does `propagate` then report, and is
   it what a propagator that never made the undone changes reports? Is `contradictingRow`
   (found at `init`) untouched?
3. **The public face.** `mark()` mutating; `undo(to:)` with a number that `mark()` never
   returned but that is in range (it undoes to it: is the doc honest about that?); a spent
   mark; `trail` public and read-only; a copy of the struct (value semantics: three arrays
   copied on write by a probing that copies the propagator). `Sendable`.
4. **Cost.** PRB-01 will probe each binary at both values: `mark`, `fix`, `propagate`,
   `undo`, tens of thousands of times on a MIPLIB model. What does each of the four cost
   now, and is anything linear in the number of rows or in the height of the trail per call
   that need not be (`queue.rows` at a mark, `removeAll`, the saved rows of a long column,
   `trail` growing without bound when a caller never undoes)? Say what the numbers are, not
   only that there is a cost.
5. **The tests**: for each test of the group, name a mutant of the code that it lets pass, if
   there is one (state it as a one-line change, and run it if you can). In particular: an
   undo that restores the bounds in the wrong order when one column has several entries
   above the mark; saved activities written back in the column's forward order; a
   `savedQueues` snapshot never dropped; a snapshot dropped at the wrong height; the crossed
   count not kept by the undo; `work` not counted. Does `undoRestoresActivitiesBitForBit`
   meet its row (1,000 sequences; the arrays with `==`; the allowances in a comparison of
   their own)? Does `nestedMarksUnwindInOrder` meet its row, and are its hand-computed
   values right?
6. **The rows to come** (`REVIEW/spec-rows.md`, last part): does anything they say about the
   trail not fit what was built (for example "the outcome from the trail" in PRB-01.2 when a
   change of both sides is one entry)?

## The report

Findings first, the most serious first, each with: a grade; the file and line; what happens,
with the sequence of calls or the numbers; how you know (ran it / read it); the smallest
repair you would make; and the test that would have caught it. Then what you checked and
found sound (briefly, with what you ran). Then the mutants table. Say plainly what you did
not check. Do not pad: no finding is an answer too.
