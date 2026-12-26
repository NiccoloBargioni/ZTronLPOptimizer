# Review of step LU-05.2 (`solveL`), this step alone

Reviewer: claude-opus-5-6. Tree: `step2/tree`, debug only. Test file:
`tree/Tests/ZTronLPNumericsTests/ReviewLU05Step2Tests.swift`: 10 tests, 2 red (2 issues), 8 green.
Output: `review.log` (my suites), `numerics.log` (the whole Numerics target: 243 tests, 14 red:
the 12 known ones and my 2; `SparseLUTests` all green), `mut-*.log`. My suites: 3.1 s in the final run;
an earlier `swift test` of them, its small build included, took 14 s of CPU.

**No wrong vector, trap, or NaN from finite factors was found. The index is right: every index is a
row, never a position. Both findings are about sentences.**

## Findings

1. **Medium by the scale (a row not met as worded); no effect on a user.** `SparseLU.swift:760`:
   `func solveL` is internal, row LU-05.2 says "as a private function" (the author's G3 and open
   choice 4, which had no test). Read. The type `SparseLU` is itself internal, with no `public`,
   `package` or `@usableFromInline`, so nothing outside the module reaches it.
   Smallest repair: change the row's word to "internal", since the test named in the same row must
   call the function. `private` plus a test-only hook would add code for nothing.
   Test: `rowLU052SaysPrivateWhereTheFunctionIsInternal`.

2. **Low (wording of the design).** §5.3 says both solves "skip a pivot whose value is zero".
   `solveL` skips nothing (open choice 7). The author reads "value" as u_t. The other reading is
   the value y[i_t]: it is what the same words mean in §5.8 ("walks the pivot order, skips zero
   pivots") and row LU-17.4 ("skips eta t when `y[i_t] == 0`"), and what `EtaFile.applyForward`
   does (`BasisFactorization.swift:84`). Read, and the built behaviour ran.
   The built reading is safe: it is the "dense" kernel of §5.8's table, O(nonzeros), and LU-17
   adds the skipping one. The other reading would also be safe: on finite factors it moves only
   the sign of a zero (ran: equal by `==` on 40 unit vectors).
   Smallest repair: one sentence in §5.3: the dense kernel applies every eta; the sparse kernel
   of §5.8 skips. If the owner wants the skip now, it is one line, and the author's test of the
   sign of zero changes with it.
   Test: `section53SaysAZeroValueIsSkippedWhereTheLPartSkipsNothing`.

## Checked and found sound

- **The index and the general pivot order** (`theLPartInvertsLExpandedByRowOnShuffledBases`). 110
  seeded factorizations: 40 of LU-04's kind with positions shuffled, 40 LP-like, 30 of small whole
  numbers with cancellations. L is expanded by my own code, rows and columns both by row of B.
  109 have pivot rows out of ascending order, all 110 have a pivot whose row is not its position,
  5 stop short of m. Etas: 1,868 empty, 555 of row singletons, 1,596 of the nucleus.
  `|L·y − b|` is at most 2.2e-16 of `|L||y| + |b|` in every row, also with multipliers up to 6.3e5.
- **The shape the sweep needs**: on the same 110, no eta names its own row, a row already pivoted,
  or a row twice, so the sentence "the order inside an eta does not reach the result" holds.
- **Bit for bit** the forward substitution with one product and one subtraction per entry, at
  sizes near 1, 1e-20 to 1e20 in one vector, and 1e-30
  (`theLPartIsTheForwardSubstitutionBitForBitAtEveryScale`).
- **Cost** (`theEtasOfAZeroCostLittleOnABasisOfLogicalsAndMoveNoValue`): 20,000 rows, 19,670
  logicals, a nucleus of 30 and 300 row singletons. The etas hold 1,478 entries; a unit vector
  needs 355 of them on average (40 vectors). The rest is wasted, but the walk over the 20,000 etas
  is longer. So O(nonzeros + m), as §5.7 says.
- **§5.8**: this loop is not in its way: LU-17 and LU-18 add kernels beside it, by columns as the
  etas are stored now.
- **Not finite** (`anEtaThatIsNotFiniteGivesWhatIEEEGives`): no trap, IEEE results.
- **Short of m, `init(m:)`, m = 0** (`factorsShortOfMApplyTheEtasTheyHave`): the etas there are,
  are applied; with none the vector is untouched, bit for bit.
- **Wrong length** (`aWrongLengthStopsTheLPartOnAnyFactors`): too short and too long both stop the
  process, also on factors with no pivot. The message is "dimension mismatch" and does not name the
  function. That is the wording of every solve in `Dense.swift`, so I do not count it.
- **The doc comment of `solveL`**: every sentence read against the code and the Lean file; true.
- **The row's "done when"** is met as worded: the 4 x 4 example, to 1e-14.
- **Nothing before the group changed** (diff of `kits/base` and `kits/LU-05.5`): the test file only
  gains lines; the source loses two comment lines and no code.
- **`Constants.swift` and the other comments**: this step makes none of them false.

## A correction to the author's report (not to the code)

"No multiplier is infinite after `init`" is false. A finite 6 x 6 with entries near 1e308
overflows in its first update; a row singleton then pivots in that position and leaves an infinite
multiplier, with 6 pivots and no throw. The L part then gives a NaN from ∞ · 0, which a skip would
hide, as the comment of `solveL` says. Ran: `anInfiniteMultiplierOfTheInitializerIsNotHidden`. It
is LU-04 step 5's open finding reaching the solve, so it is not counted again. If the owner
repairs that one by throwing, this test has to change.

## Mutants (one instrumented build, all run on `SparseLUTests` and on my confirmations)

| # | Mutant of `solveL` | `SparseLUTests` | Mine |
|---|---|---|---|
| 1 | skip an eta when y[i_t] is 0 | killed (sign of zero) | killed |
| 2 | skip when 0 < abs(y[i_t]) < 1e-14 | **survived** | killed |
| 3 | fused multiply-add | **survived** | killed |
| 4 | y read at the pivot's position | killed | killed |
| 5 | etas in reverse order | killed | killed |
| 6 | results below 1e-14 set to 0 | **survived** | killed |
| 7 | the last eta left out | **survived** (always empty after m pivots) | killed |
| 8 | multipliers below 1e-9 left out | killed | killed |
| 9 | no precondition | killed (`ftran`'s exit test) | killed |

(In the logs, 8 is `mut-9` and 9 is `mut-10`; `mut-0` is the unchanged code, all green.)
Survivors 2 and 6 matter most: an absolute tolerance slipped into the solve would lose small
right-hand sides silently. Reading y[i_t] inside the loop instead of before it is equivalent (read:
an eta never names its own row).

`SparseLU.swift` was put back: `cmp` with `scratch/` and with kit LU-05.5 is clean, and the tree was
rebuilt before the final runs.

## For other steps

None.

## Not checked

- No release build, no timing, no basis of the corpus. My family has orders 4 to 89, and one of 20,000.
- The general pivot order is still carried by tests alone, not by a proof.
- HiGHS was not consulted.
