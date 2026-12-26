# Review of step LU-05.3 (`ftran`), this step alone

*Reviewer: claude-opus-5-6 (the row names Opus 5.5 · high). The reviewer wrote no report
file; this is its final message, saved by the session, word for word in substance.*

The step is sound; one false sentence.

## Finding

1. **Medium by the brief's rule (a false sentence), no effect on results.** The doc comment
   of `ftran` (`Sources/ZTronLPNumerics/SparseLU.swift` 779-781) says "a row and a position
   with the same index belong to different pivots". They can belong to the same one. In the
   all-logical basis in order, all m pivots do. On the group's own 76 matrices, 4,807 of
   5,712 pivots do (ran). Repair: "need not belong to the same pivot". Test (red):
   `theCommentOfFtranSaysARowAndAPositionOfOneIndexBelongToDifferentPivots`.

## Checked and sound (ran, unless marked read)

- **Permutation:** 200 seeded LP-like bases, m 3 to 60, with 164 holding logicals, and with
  singletons and a nucleus. Rows, positions and column numbers are shuffled, so 5,676 of
  5,884 pivots are off the diagonal. B built by the reviewer's own code. Largest miss
  1.8e-13 against known whole-number solutions, and 4.4e-15 against the reviewer's own
  dense solve (m up to 30). Exchanging two basis positions exchanges the same two entries
  of x and nothing else, to rounding (40 bases).
- **Gap in the row's test:** in 41 of the 76 matrices every pivot has row = position, so
  they barely test the permutation. The proofs' example does, and the reviewer's 200 bases
  now do too. Its B comes from the shared helper `basisMatrix`, which is separate code from
  the initializer.
- **Open choice 8 (relative error):** the largest per-entry miss on the 76 matrices is
  5.2e-12, over all entries, so the stricter reading would also pass 1e-8.
- **Open choice 5 (allocation per solve), no finding:** -O build of the unmodified solver
  source with stubbed Core types; CPU time, best of 5 runs of 1,000 solves, m = 20,000. As
  built, 70 to 90 µs per solve; an in-place cycle, 88 to 133 µs; a caller's scratch vector,
  91 to 107 µs. The allocation alone is 1.4 to 1.7 µs, about 2 %. §5.7's "in place" is off
  only in wording (the author's G6). No cost test written.
- **Zero pivot (read):** unreachable through `init(basic:lp:)`. `SparseLU(m:)` has no
  pivots, so `ftran` on it silently returns zeros (ran: (1, 2, 3) gives (0, 0, 0)). It is
  internal and documented as "factors of no matrix".
- **A U row holding j_t twice:** only from a hand-built `SparseCSC`. For [2 + 3]·x = 10 it
  returns 5, where summing the duplicates gives 2.
- **Open choices 9 and 12:** repeated solves and repeated factorizations are bit-identical,
  and storage order depends on the input alone (read). A NaN or ±infinity in any row
  spreads without a trap.
- **Nothing older changed:** no line of the LU-01 to LU-04 tests was removed or edited
  (diff). In the source only two comment lines were replaced. The whole Numerics target has
  241 tests, 13 red: the 12 known ones and the reviewer's.

## Mutants (both ran; source restored, `cmp` clean)

- Skipping pivots with |u| < 1e-9 instead of exactly 0: **survives the group's tests**
  (their smallest pivot is 0.45). Killed by `aSmallPivotIsNotSkipped`.
- Ignoring U entries of 1e-9 or less: killed by `ftranMatchesDenseSolve` (its residual
  check) and by `aSmallEntryOfAURowCounts`.

## Test file

`ReviewLU05Step3Tests.swift`: 8 tests, 1 red, 7 green. Alone: 0.43 s of tests, 5.8 s wall,
4.1 s CPU.

## Not checked

The package's own release build; bases from the corpus; accuracy above m = 160 or on
ill-conditioned bases; overflow near 1e308; a right-hand side that is too short (read
only: same precondition).
