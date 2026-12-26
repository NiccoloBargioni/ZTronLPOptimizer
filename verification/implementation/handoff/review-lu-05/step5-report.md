# Review of step LU-05.5 (`btran`), this step alone

Model: `claude-opus-5-6`.

## Findings

None: no wrong value, index, trap, false `.singular` or false doc sentence found in this step.

Test gap (low, closed by the confirmation suite, no repair of the source needed): three
one-line mutants of the second loop pass all 94 tests of `SparseLUTests` (see Mutants). The
group's storage-order test prints how many results differ and asserts only 1e-12, so the doc's
"the sum runs in the order the eta is stored" was not pinned; and no test looks at small values.

## Checked and found sound (ran, unless it says read)

- Solve on Bᵀ, own bases (logicals, triangular part, nucleus; rows and positions permuted
  independently), own elimination: 398 solves on 200 bases (m 8 to 60; 1 basis passed over by my
  reference's pivot floor), worst relative miss 7.1e-11 (asked 1e-8). 13,738 of 14,118 pivots
  have row != position; in a 16-basis sample of the group's `matrixLP`/`mixedBasis` cases only
  99 of 1,208 do, so the group's random tests exercise the permutation weakly (the 4 x 4
  example of the proofs does exercise it). My bases stay in the file for that reason.
- Pair cᵀ·ftran(b) = btran(c)ᵀ·b: worst 1.02e-15 of the sums of magnitudes. Unit vectors
  (every index, 40 bases): back at the right index, worst 1.39e-12.
- Two positions of `basic` exchanged with c: same y to rounding (worst 1.85e-15); same bits on
  194 of 199. Not bit for bit in general: the pivot order may change, since ties go to the
  lower position.
- Against `DenseLUBasis.btran`, 48 of 50 bases (dense LU did not factor the other 2, which were
  skipped): worst difference 1.5e-9, on one ill-conditioned basis; largest backward error
  1.23e-16 sparse, 7.8e-17 dense. No difference beyond conditioning.
- Cost: 16 times the order takes 12.8 to 14.7 times the thread's CPU time (bidiagonal).
- The row's test is met as worded. It transposes `basisMatrix` (Support.swift, written from the
  LP) and solves by `dgesv`: nothing shared with `btran`, so they cannot be wrong the same way.
- Earlier groups: the test file only gained lines; in `SparseLU.swift` only two comment lines
  of the base are gone. Whole Numerics target: 242 tests, 12 issues, the 12 known ones.

## Open choices

- 5: ONE allocation of m per call, not two (read): `w` in `btran` is the vector that
  `solveUTranspose` returns. The doc comment is right, the brief's count is not. A caller whose
  array is shared pays a second one by copy-on-write.
- 6: with a zero pivot, v_t is 0 after the Uᵀ part, but the second loop still subtracts there,
  so the row need not end at 0 (−1.5 in the author's own test). The code's comment is right;
  the report's "the row keeps 0" holds for `solveUTranspose` only. Unreachable through `init`.
- 9: storage order, now pinned bit for bit; LU-10.4 is held to it by the same test.

## For LU-08 (conventions against `DenseLUBasis`)

Same: c by position, y by row; logical −1; `inout`; wrong length is a precondition. Different:
1. a NaN in c stays in the rows tied to it by stored entries (dense LU spread it to all three
   rows of the example), so a finiteness check must read every entry;
2. c = 0 gives −0 where a logical is the pivot, dense LU gives +0;
3. `DenseLUBasis` before `refactor` returns silently, also on a wrong length (read); `SparseLU`
   has no such state, so `SparseLUBasis` (LU-07) has to decide it;
4. the caller's buffer is replaced, not written in place (read).

## Mutants (ran, against `SparseLUTests` and my suite)

| Mutant of the second loop | Group's tests | Mine |
|---|---|---|
| runs forward | killed (4 tests) | killed |
| skips an eta whose w[i_t] is 0 | killed (3 tests) | killed |
| sums the eta in reverse storage order | SURVIVES | `theSumOverAnEtaRunsInStorageOrderBitForBit` |
| collects the sum, subtracts once | SURVIVES | same test |
| sets results below 1e-11 to 0 | SURVIVES | `aSmallRightHandSideGivesTheSameResultScaled` |

The source is restored: `SparseLU.swift` and `Constants.swift` are `cmp`-equal to the originals.

## Test file

`Tests/ZTronLPNumericsTests/ReviewLU05Step5Tests.swift`: 9 confirmations, all green; no finding
suite. 2.6 s in debug, 6.6 s user CPU for the whole command (machine loaded). Log: `review.log`.

## Not checked

Release build; corpus bases; orders above 160 for accuracy (the cost test goes to 16,000);
overflow of finite input; a dropped entry's effect on `btran`; time of the allocation (step 3).
