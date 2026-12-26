# Review of step SPX-01.4 (the binary heap over the candidate buffer, not yet used)

Reviewer: claude-opus-5-6. 2026-12-22. Tree: `MINE/tree`, debug build only.

**Verdict: the step is sound. 0 critical, 0 high, 0 medium, 1 low (a gap in the tests, not a
defect in the code).** No test is red.

## Findings

### Low 1: no test of the step sees whether `heapifyCandidates()` allocates
`SimplexEngine+Dual.swift:424-427` says "in place ... with no allocation". That is true (read:
one `withUnsafeMutableBufferPointer`; RAN: address and capacity do not change). But
`theHeapPopsInRatioThenColumnOrder` reads the capacity only AFTER heapify and compares it after the
pops, so it speaks of the pops alone. RAN, mutant 11 (`candidateBuffer = candidateBuffer.map { $0 }`
at the top of heapify, one allocation a call): all 12 tests of `DualLoopTests` stay green.
- Closed by the green test `ReviewSPX01Step4ConfirmationTests.theHeapStaysInTheStorageOfTheBuffer`,
  red on mutant 11 (`mut-11b.log`). There is no red test: the code is right.
- Smallest repair (not built): read the address and the capacity before `heapifyCandidates()` in
  the author's test, on a buffer filled by `append` (`engine.candidateBuffer = items` shares its
  storage with `items`, so the first write there copies), or take the test above.
- At this step the loop does not call heapify, so nothing pays. Whether
  `theCandidateBufferIsReused` would see such a copy from step 5 on: not run.

## Found sound

| what | how | result |
|---|---|---|
| order = sort by `breakpointPrecedes`, small buffers | RAN `everySmallBufferPopsInTheSortedOrder` | 232,888 buffers, 0 wrong, entry for entry |
| the same, large, heavy ties, 1 to 12 ratios with -0, 1e300, +inf, +/-nan | RAN `randomBuffersWithHeavyTiesPopInTheSortedOrder` | 20,000 buffers of 1 to 400, 0 wrong |
| the least at every place, sizes 1 to 65, by ratio and by column alone | RAN `theFirstPopIsTheLeastWhereverItStandsInTheBuffer` | 0 wrong |
| after heapify and after every pop: a heap of exactly the rest, in 0 ..< count | RAN `afterEveryPopTheBufferIsAHeapOfExactlyTheRest`, sizes 1 to 48 | 0 wrong |
| -0 ties with 0; +inf after every finite; no number last; bits kept | RAN `zerosInfinityAndNoNumberPopAsTheSortPutsThem` | 0 of 2,000 orders wrong |
| empty buffer: heapify does nothing, pop traps | RAN `aPopOfAnEmptyBufferTraps` (exit test), the storage test | as documented |
| storage: same address and capacity through heapify and 500 pops | RAN `theHeapStaysInTheStorageOfTheBuffer` | unchanged |
| not used by the loop | read: no call of either routine in `Sources`; `runDual` still sorts at line 722 | true |
| the pin | RAN `DualLoopTests` (12 green, `dualloop.log`) | the 26 pinned hashes hold |

Exact extent of the small test: sizes 0 to 5 are every assignment of 3 ratios to the columns in
every order of arrival; sizes 6 and 7 are every multiset of the 3 ratios in every order of
arrival, with ONE assignment of the ratios to the columns for each multiset (dealt round).

Pop shrinks the buffer (`removeLast`); there is no separate count. What step 5 scans is therefore
the whole buffer.

Doc sentences read against the loop: "ratios are 0 or more" (-0 occurs, from `min(d, 0)/entry` at
an upper bound, and ties with 0); "entries larger than at least 1e-12" (both filters, the fragile
one too, have that floor); "no number only if a reduced cost is none" (an infinite entry, the
other source, is removed because it makes the tolerance infinite). All hold. "Linear" and
"logarithmic" were read from the code, not measured.

## Mutants (RAN; 1 to 10 in one build behind a switch, 11 in its own)

Group = the two heap tests of `DualLoopTests` for 1 to 10, the whole suite for 11.

| mutant | group's tests | mine |
|---|---|---|
| 1 choice between the children ignores the column on ties | killed | killed |
| 2 child against moved entry ignores the column on ties | killed | killed |
| 3 last parent (count - 3)/2 | killed (seed 3 of the row's three seeds, and seed 4) | killed |
| 4 pop removes the first entry without the swap | killed | killed |
| 5 no sift when two entries are left | killed | killed |
| 6 a right child that is the last entry is ignored | killed | killed |
| 7 pop sifts over one entry too few | killed | killed |
| 9 heapify skips the root | killed | killed |
| 10 the sift stops after one level | killed | killed |
| 11 heapify copies the buffer first | **survives** | killed |

(There is no 8.) The row's own test alone kills 1 to 7, 9 and 10. So the answer to the brief's question
is no: it is not green with a heap that ignores the column on ties.

A correction to my own work: the first version of my storage test was green on mutant 11, because
the allocator handed the freed block back at the same address. It now reads the address while the
filled buffer is alive, and is red on the mutant.

## Tests

`tree/Tests/ZTronLPSimplexTests/ReviewSPX01Step4Tests.swift`: finding suite empty (0 red),
confirmation suite 7 green, 13.5 s (`review.log`). Every engine name it uses is declared with the
same signature in `kits/SPX-01.7` (read; not compiled there).

Sources restored: the three files `cmp` equal to `MINE/scratch`; the final runs are on them.

## Not checked

No release build. No timing and no allocation counter. The heap inside the loop (step 5). My test
file on the state after step 7. The author's claim of 14 red issues against the stub.
