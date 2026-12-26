# Review of SPX-01.3 (engine-owned buffers, rejected rows as flags with a list)

Reviewer: claude-opus-5-6. 2026-12-22. Debug builds only. Tree: `step3/tree`.
Tests: `Tests/ZTronLPSimplexTests/ReviewSPX01Step3Tests.swift`: 2 finding tests (red), 10
confirmation tests (green). Output: `review.log`.

No critical finding. No state of one run or one iteration was found to reach the next.

## Findings

### High

**H1. `aRunOfTheDualLoopStartsWithNoRejectedRow` stays green when the thing it names is broken.**
`DualLoopTests.swift`, the last test of the SPX-01.3 section. RAN.
With `clearRejectedRows()` taken out of the loop's entry (`SimplexEngine+Dual.swift`, "No row is
set aside when a run starts"), all 10 tests of `DualLoopTests` pass, the 26 pins included. The
test sets every row aside: the loop then finds no row, takes all back in the branch
`!rejectedList.isEmpty`, factors again and makes the same 8 pivots, and the test compares
status, iterations, hash and flags, not factorizations. With one flag left and not all, the
first leaving row is another one. That line is the only guard between a node and its sibling.
- The code is right today; the finding is about the test. A bare red test on the tree is not
  possible for it. Killed by four confirmation tests, first of all
  `aFlagLeftByAnInfeasibleNodeIsNotSeenByTheNextNode` (one flag left by an infeasible node, hot
  start of the sibling: without the clearing row 0 does not leave first).
- Smallest repair: set aside row 0 only, on an LP whose row 0 has the largest violation; or
  compare `refactorizations` too.

### Medium

**M1. "So that an iteration allocates nothing once they have grown" is false.**
`SimplexEngine.swift:252-253`. RAN: `anIterationOfTheDualLoopAllocatesNoArrayOfMNumbers` (red).
Every pivot allocates three arrays of m doubles: 30 pivots of an LP of 331 rows ask for 90; on
degen2 (444 rows) the requests of 3,584 bytes go 62, 122, 244 at 20, 40, 80 pivots. The count
matches the three calls of the weight update that read an array of the engine and write it, each
of which copies it (read, not isolated one by one): `Vec.multiply(work, tau, into: &tau)`,
`Vec.multiply(work, work, into: &work)`, `Vec.clip(dse, ..., into: &dse)`. They were there before
the group and the same three lines are in the kit of step 7 (read). The report says under "Not
checked" that this was not measured. Release was not measured.
- Smallest repair: in-place forms of the two `Vec` calls (one inout argument), or the sentence
  limited to the two buffers.

**M2. "No ratio test allocates" is false in the state after this step.**
`SimplexEngine+Dual.swift`, the comment at the reservation in `runDual`. RAN:
`aRatioTestAllocatesNoScratchForItsBreakpoints` (red): one pivot with 2,003 breakpoints asks for
one scratch array of 1,001 of them (24,056 bytes), the sort's. The report says so; the comment
does not. Step 5 removes the sort, so the test should turn green there (read, not run).
- Smallest repair: none after step 5.

### Low

**L1. No test of the group makes the loop reject a row.** RAN (mutants 2, 3, 8, 9 below: all 10
tests green). `theRejectedRowsAreClearedByTheirList` calls the two helpers by hand; the loop's own
rejection, the clearing after a pivot and the clearing when no row is left are not run by it, nor
by the 26 pins. One of the mutants is the defect the brief calls critical (a flag set without
its list entry). Killed by the confirmation tests, through a factorization that disagrees with
itself. Repair: keep those tests.

## Mutants

| # | mutant | `DualLoopTests` (10) | confirmation tests |
|---|---|---|---|
| 1 | no clearing at the loop's entry | **green** | red (4) |
| 2 | no clearing after a pivot | **green** | red: `aRejectedRowComesBackAfterTheNextPivot` |
| 3 | no clearing when no row is left | **green** | red (2) |
| 4 | `candidateBuffer` not reserved | red: `theCandidateBufferIsReused` | red |
| 5 | `flipBuffer` not reserved | red: `theCandidateBufferIsReused` | red |
| 6 | `flipBuffer` not emptied | did not end in 100 s | did not end in 100 s |
| 7 | `candidateBuffer` not emptied | red (5) | red (6 seen, then did not end) |
| 8 | flag set in the loop, list not | **green** | red (6) |
| 9 | row listed twice | **green** | red (3) |

## Found sound

- **The pin**: 26 of 26, as step 2 left them (RAN, `dualloop.log`).
- **Same runs as before the step, with rejections** (RAN): 1,440 hot-started runs on 60 random
  boxed LPs with a factorization that disagrees with itself (738 rejections, 8,217 pivots, 852
  factorizations; optimal, infeasible, cutoff, iteration limit, cancelled, failed). One digest
  over hash, status, iterations, factorizations and every bit of x and d: `cd5bfa221a737a01`
  with the sources of SPX-01.2 and with those of SPX-01.3. Test kept in `digest.swift`.
- **Every use of the old flags** (read): in the base the creation at each entry, one setting (behind a
  test of the flag), two clearings, two tests of the count and the read in the row choice; each
  has its replacement. Base, step 3 and step 7 have no use outside `runDual` and the helpers.
- **A flag does outlive a run** when the run ends infeasible, fails or is cancelled with a row set
  aside (RAN), and the next run clears it. A run cannot end at its iteration limit or at the
  cutoff with a flag up: both are tested before a row is chosen, and neither value changes on a
  rejection (read).
- **Nothing of an earlier run is seen**: three engines on the same 288 nodes, one left as it was,
  one emptied before each run, one with all rows set aside and false entries in both buffers: the
  same runs to the bit (RAN, `noRunSeesTheFlagsOrTheBuffersOfAnEarlierOne`).
- **Within a run**: each buffer is emptied before it is filled, and no `continue` lies between a
  fill and a later read without an emptying (read; mutants 6 and 7).
- **n is the bound**: the basis has m of n + m columns, `rowTouched` lists a column once (read);
  reached with one dense row of 700 columns, 699 flips, capacity unchanged (RAN).
- **The engine cannot gain rows or columns**: `lp`, `m`, `n` are `let` and the engine is not
  copyable; the cut loop and the search make engines with `makeEngine` (read). No resize needed.
- `theCandidateBufferIsReused` fails without the reservation (RAN). Its claim also holds on
  adlittle, israel, scagr7, share2b, stocfor1 from the first entry on and after a hot start (RAN).
- `DualCandidate`: the three fields as in the base (read, and
  `aCandidateHoldsTheColumnTheOrientedEntryAndTheRatio`).

## Not checked

- Release: neither the speed of the loop with stored buffers nor the allocations.
- The parallel pivot row (n >= 20,000), the sparse QR, scaled engines with rejections.
- Whether a rejection ever happens on a real instance: all of mine are staged.
- The review file was not compiled on the state after step 7. All names it uses are in that kit
  (read).
- The other suites of the target were not run.
- `malloc_logger` counts the whole process: beside other tests a request of the same size would be
  counted too. The numbers above are from runs of these suites alone.

## The tree

Sources restored: the three files `cmp` equal to `scratch/`, `DualLoopTests.swift` equal to the
kit's. The temporary digest test is out of the tree.
