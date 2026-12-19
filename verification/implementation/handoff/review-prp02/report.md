## Review of group PRP-02 (trail and undo), the whole group: report

I found no critical finding. After a real mark, `undo(to:)` puts back the bounds, all eight activity arrays (bit for bit), the crossed count, `savedQueues` and the trail height. Only `work` differs, plus the two queue and crossing-row details listed below.

There is one high finding: a doc comment that is false. There are two medium findings, both about cost and how the callers to come will use the trail, and three low ones.

### Findings

**1. High. `undo(to:)` does not stop on a number that `mark()` never returned, or on a spent mark. Those rows are lost, and `.consistent` is then claimed at a point that is not a fixed point.**
- **Where:** `Sources/ZTronLPCore/Model/Propagation.swift:1277–1283`. The doc says "Anything else stops the process". The `precondition` only checks `0 ≤ mark ≤ trail.count`.
- **What happens (ran in the frozen copy, chain model a−b≥0, b−c≥0, a≤5):**
  - **Non-mark mid-propagation.** Fresh propagator, `propagate` → `.consistent` at height 3, then `undo(to: 1)`. Upper bounds are [5.0000001, 100, 100] with an empty queue. The next `propagate` says `.consistent` and leaves b and c at 100. A fresh propagator gives [5.0000001, 5.0000003, 5.0000005].
  - **Undo to the current height.** After `.consistent`, `setBounds(0, upper: 2)` puts [0, 2] on the queue at height 4. Then `undo(to: trail.count)` empties the queue. `propagate` says `.consistent` with upper bounds [2, 5.0000003, 5.0000005]; the right answer is [2, 2.0000002, 2.0000004].
  - **Spent mark.** Mark 4 is taken, the trail is undone to 3 and rises again to 6. `undo(to: 4)` is accepted: the bounds are from another history and the queue is empty.
  - This is exactly what the Note set out to prevent. The bounds stay valid, so it is not critical. The public `trail` makes `trail.count` look like a mark.
- **Smallest repair:**
  - Keep an ascending stack of live mark heights. `mark()` pushes when above the top; `undo(to:)` drops those above its argument. The precondition becomes "is on the stack", a binary search costing O(log marks).
  - Or reword the doc to say what happens to an unchecked value.
- **Test that would catch it:** an exit test (`#expect(processExitsWith: .failure)`) on `undo(to: 1)` after the chain's propagation with no mark taken.

**2. Medium. A propagator that never undoes still pays for the whole trail. It costs 24 bytes per change plus 64 bytes per stored entry of the changed column.**
- **Where:** `install`, `Propagation.swift:1020–1028`.
- **Who pays today:** `CutLoop.propagatedBounds` and `CompiledLP.impliedColumnBounds` never mark or undo. They are limited to 10·nnz work. The saved rows can reach the column share of that work: up to about 640 bytes per nonzero, which is 6.4 GB at nnz = 1e7.
- **Measured (release, counts × stride):** `aCreepingRowEndsAtTheLimit`'s model with no limit (2 nonzeros) leaves 1,999,996 entries. That is 48 MB of trail plus 128 MB of saved rows, and with array capacity at 2.8M, about 250 MB allocated. It takes 0.30 s.
- **Debug time of that test:** 7.1–7.4 s before the saved rows, 8.2–8.3 s after.
- **Smallest repair:** record nothing until the first `mark()`. Heights then count from that mark. This departs from the letter of PRP-02.1 ("every bound change … pushes"), so the owner has to decide. Two of the group's tests would need a `mark()` first.
- **Test:** `aPropagatorWithoutAMarkKeepsNoTrail`.

**3. Medium (reading 1 against the callers to come). A mark taken with many rows queued puts those rows ahead of every probe or dive.**
- **Where:** `mark()` and `undo` (lines 1255–1300). This is how the design works, not a code bug.
- **Measured (release; 20,000 binaries, 10,000 rows, nnz 80,000):**
  - The root propagation ends `.limit` at work 1,000 with 9,874 rows queued.
  - 200 probes, each mark, fix, `propagate(workLimit: 10,000)`, undo: all 200 end `.limit` at about 10,021 work and 1.4 ms each.
  - None reaches the probed column's rows, because they wait behind the restored queue.
- **Same risk elsewhere:**
  - HEU-02.1's per-worker propagator: if it is never propagated before its first `mark()`, that mark saves all m rows. Every dive then re-propagates the root first.
  - The saved queue is dropped only by a `.consistent` at its own height, so it never is.
- **Repair:**
  - Say in `mark()` that a caller should propagate to `.consistent` before marking.
  - Make PRB-01.2 and HEU-02.1 propagate their base to `.consistent` first.
- No code change is needed.

**4. Low. `crossingRow` can survive an undo while naming a row whose tightening was undone.**
- **Where:** line 1299, with the comment at 205–211.
- **How:** a continuous column crossed at the edge of its room can be uncrossed by a one-ulp tightening, because the room's rounding steps (found with a Python model, then run in the frozen copy).
- **Model:** row 0: 2y − z = 0, with y and z integers in [0,1] and [0,2]; row 1: x ≤ 1, with x continuous in [2.9802322387695314e-12, −1.999970197682053e-07].
- **Sequence:**
  1. `propagate` → `.infeasible(row: 1)`; then `mark()`.
  2. `setBounds(x, lower: 2.9802322387695318e-12)` → x is no longer crossed.
  3. `fix(z, 1)`, `propagate` → `.infeasible(row: 0)`.
  4. `undo(to: mark)`: the bounds come back bit for bit, but `propagate` now says `.infeasible(row: 0)`. A propagator that never made the changes says `.infeasible(row: 1)`.
- Only the named row is wrong, and only through this rounding edge.
- **Repair:** when `propagate` sets `crossingRow`, push (height, previous value), and have `undo` pop the pushes above the mark.
- **Test:** this sequence.

**5. Low. Two marks at one height: undoing to the inner one brings back the outer mark's queue.**
- **Ran:** chain model, `mark()` = 0 with [0,1,2]; `propagate(workLimit: 0)` → `.limit` with [1,2], still at height 0; `mark()` = 0 again. Then fix, propagate, `undo(to: inner)` gives the queue [0,1,2], not [1,2].
- The bounds after the next propagation are identical; the work is 14 against 12.
- The `mark()` doc admits this. The `undo` doc at 1272–1273 ("because nobody has looked at them with these bounds") is not true of row 0 here.
- Mutant M9 (keep the last queue of a height) survives every test, and is equivalent in bounds.
- **Repair:** reword the doc.

**6. Low. Test gaps.**
- **M11 survives every group test.** M11 removes the saved queue when `undo` restores it, so a second undo to the same mark loses it. The code itself is right.
  - `aMarkCanBeUndoneToTwice` takes its mark with an empty queue, so it kills none of the 15 mutants.
  - A test of mark with rows queued, then fix/propagate/undo twice, would kill M11.
- **`nestedMarksUnwindInOrder`:** "a new `propagate` of a copy" does nothing, because the queue is empty at all five marks. The comparison only shows that the recorded bounds are a fixed point.
  - It lets M1, M3/M4/M6/M7/M8/M10/M11/M13/M14 and M12 pass.
  - Fix: take one level's mark after a `.limit` (rows queued), and compare the activities bit for bit at each level.

### Checked and sound

- **Reading 1 (save the queue at a mark).** This is sound.
  - The four enqueue sites are lines 985, 991, 1372 and 1297. Each of the first three follows an `install` in the same call: `again` is set only on a moved side. Line 1297 is the restore. So rows only leave the queue at one height (`propagate` line 1193; `nextRow()` is internal).
  - A saved (h, Q) can never be stale. The trail prefix up to h only changes through an undo below h, which drops it.
  - A `.consistent` at h that drops an outer mark's queue is right: every row was looked at, at those exact bounds, with no change.
  - An `.infeasible` row stays at the head of the queue and is saved by a later mark.
  - A mark taken while a column is crossed is harmless, because `propagate` returns at once.
  - Callers can live with it, given findings 1 and 3.
- **Reading 2 (one entry per change).** This is sound and fits PRB-01.2.
  - The changed columns are `trail[mark...]`, de-duplicated. Their new bounds are in `lower` and `upper`; the entries hold the old ones.
  - Every entry is a strict change.
  - The row's wording "changed bounds" should say "changes". `aChangeOfBothSidesIsOneEntry` already pins this.
  - FPR-01.5 and HEU-02.1 fit as well.
  - One aside on HEU-02.1: "bounds equal the LP's with ==" fails anyway for fractional integer bounds, because `init` reads them by the rule. That is not a trail matter.
- **Alignment of the saved rows.** All snapshots of one `install` come from the same state, so their order within a column is immaterial as long as they are paired. Each `undo` pops exactly the column's range.
  - Ran 500 random sequences on a hand-built `SparseCSC` with a column that holds one row twice, a stored zero and an empty column: 0 sequences failed to restore.
- **Crossed count, `contradictingRow` and the precondition.**
  - The crossed count stays exact through `write`.
  - `contradictingRow` is a `let` and is untouched.
  - The precondition traps correctly below 0 and above the height.
- **The public face.** `trail` is `private(set)`. The type is `Sendable`. Copies have value semantics.
- **Cost per probe (release):**

| Model | mark | fix | propagate | undo | Probe on a copy instead |
|---|---|---|---|---|---|
| 20,000 binaries | 0.02 µs | 0.31 µs | 6.5 µs | 0.20 µs | 19.7 µs |
| 100,000 binaries | 0.02 µs | 0.38 µs | 7.2 µs | 0.20 µs | 77 µs |

  - Each probe makes about 1.35 changes and saves about 5.8 rows.
  - Probing on a copy grows with n + m + the trail, so mark/undo is the right path.
  - A column of 100,000 entries costs 2.7 ms to fix and 1.7 ms to undo, both O(length).
  - The first write to a copy carrying 25.6 MB of saved rows costs 1.1 ms.
  - `mark()` costs O(queue) only when the queue is not empty; `removeAll` costs O(queue).
- **The two tests the brief names:**
  - `undoRestoresActivitiesBitForBit` meets its row: 1,000 sequences, `==` on the arrays, and the allowances compared bit for bit on their own.
  - `nestedMarksUnwindInOrder` meets its row by the letter (subject to the weakness in finding 6).
  - I re-derived its hand values: [0,7], [1,6], [0,5], [0,5], [0,9], then the five levels, with level 5 x4 ∈ [7,6] reported through the crossed column's first row, r3.
- **Proofs.** No comment needs a Lean proof: the invariant is a fact about the code, not arithmetic.

### Mutants (debug, the group's 16 tests plus my 2 scratch tests; 15 run)

| Mutant | Killed by | Survives |
|---|---|---|
| M1 bounds written back oldest first | anUndoneCrossingIsForgotten, …WithRowsQueuedAtTheMark, aMarkAfterALimitKeepsTheRowsLeft, eachMarkHasItsOwnQueue, undoRestoresActivitiesBitForBit | undoRestoresTheBounds, nestedMarksUnwindInOrder |
| M2 the column's entries paired forward | aMarkWithRowsQueuedKeepsThem, aMarkAfterALimitKeepsTheRowsLeft, nested, bit-for-bit | anUndoneFixLeavesTheActivityAsItWas |
| M2b the trail's entries' activities written back oldest first | undoRestoresTheBounds, nested, bit-for-bit, 3 more | — |
| M3 saved queue never dropped | undoEmptiesTheQueue, bit-for-bit | — |
| M4 dropped at any height | 4 tests incl. eachMarkHasItsOwnQueue | — |
| M5 crossed count not kept | both crossing tests, nested | bit-for-bit |
| M6 `work` not counted | undoRestoresTheBounds only | — |
| M7 crossing row kept | anUndoneCrossingIsForgotten only | — |
| M8 queue not emptied | 4 tests | — |
| M9 keep the last queue of a height | none | all |
| M10 the mark's own queue dropped | 5 tests | — |
| M11 saved queue consumed by the undo | none | all |
| M12 activities derived again (update) | anUndoneFixLeavesTheActivityAsItWas, bit-for-bit | nested |
| M13 save a queue only when none is saved | eachMarkHasItsOwnQueue only | — |
| M14 queue restored reversed | 5 tests | — |

- None of the five PRP-02.1 tests calls `undo`, so each lets every undo mutant pass.
- `aMarkCanBeUndoneToTwice` kills none of the 15.

### What I did not check

- I ran no mutants in release, and no MIPLIB model went through the propagator.
- The memory figures are counts × stride, not measured RSS.
- I did not measure the release time of the creeping test before the group.
- I did not try an exit test of the precondition.
- I did not review PRP-01 behaviour outside what this group changes.

### Housekeeping

- Source mutants were put back each time. `cmp` against the copies in `scratch/orig/` shows `Propagation.swift` and `RowActivity.swift` byte-identical.
- The temporary `Tests/ZTronLPCoreTests/ReviewScratchTests.swift` is removed. A copy is kept at `/private/tmp/claude-501/s/642156962994/scratchpad/review-prp02/scratch/ReviewScratchTests.swift.kept`.
- The debug build was rebuilt from the restored sources: `PropagationTests` passes, 96 tests in 6 suites.
- The release products under `tree/.build` were rebuilt with `-Xswiftc -enable-testing` and still contain the scratch test. They will recompile on next use.
- Mutant files and logs are in `/private/tmp/claude-501/s/642156962994/scratchpad/review-prp02/scratch/mutants/`.
- The edge-case search is in `/private/tmp/claude-501/s/642156962994/scratchpad/review-prp02/scratch/edge2.py`.
