# PRE-13.1 to PRE-13.4 — the author's report, as received (2026-12-13)

Author: Fable 5.2 at high effort (the rows' author), a fresh agent. By the harness:
174,226 tokens, 35 tool uses, 15.0 minutes in all; by its own count the four steps took
2.7, 1.8, 2.1 and 2.4 minutes (each inside the 8-minute stop), after about 4 minutes of
reading and a baseline run. The brief is `author-brief.md` beside this file; the kits'
diff is `kits/PRE-13.1-to-4.diff`.

What the author reports is its own word. What the session ran itself is at the end.

---

`swift test --filter ZTronLPCoreTests.PresolveTests` passes with 217 tests (213 before,
plus my 4). The lint count of "raw tolerance literal" is 0 before and 0 after. No existing
test line was changed.

One thing to know first: the brief's "source is itself removed" branch of the PRE-13.4
test never ran. It happened 0 times in 600 planted duplicates, so that assertion is
written but unexercised.

## Per step

| Step | Built | Test | Result | Measured | Minutes |
|---|---|---|---|---|---|
| PRE-13.1 | `normalizedRow(row:)`, static `normalized(_:)` (the sort's seam), typealias `NormalizedRow` | `normalizationIgnoresEntryOrderAndScale` | pass | worst relative difference of normalized values: multiples by 2, 3, −7 2.13e-16; rows stored descending 0; shuffled entries 0; row against its exact values 2.18e-16 (asked 1e-12) | 2.7 |
| PRE-13.2 | `rowKey(row:)`, static `key(of:)`, `mix(_:)`, `roundedToKeyBits(_:)`; `CoreConstants.duplicateRowKeyBits = 30` | `proportionalRowsShareAKey` | pass | one key for the four rows, both storage orders; different keys for different patterns and for 3 against 3.5 in one entry; rounding checked on hand-worked ties, the carry, a subnormal and the two part-2b values | 1.8 |
| PRE-13.3 | `rowsAreProportional(_:_:)`, static `ratio(from:to:)`; `CoreConstants.duplicateRowRatioTolerance = 1e-10` | `theRatioIsReturned` | pass | ratio within 1.27e-16 of 1, 2, 3, −7; `nil` both ways for 2.5 against 2.500001 and against 2.5·(1+1e-6); 49 ordered pairs answered, each both ways; worst abs(ratio·inverse − 1) 1.11e-16 | 2.1 |
| PRE-13.4 | `duplicateRowPairs()`, static `canPair(_:)` | `everyPlantedDuplicateRowIsFound` | pass | 600 of 600 planted duplicates paired with their source; worst relative distance from the planted factor 1.48e-16; 1 pair among rows that were not planted | 2.4 |

## Decisions the brief did not take

1. **Active entry does not follow `rowCount`.** `rowCount` counts every stored entry in an
   active column, stored zeros included. I used "column active and stored value not 0",
   because a stored zero in the lowest column would become the divisor. The header and doc
   comment say the two differ. A NaN is not 0 and counts as an entry.
2. **`rowActive` is read only by `duplicateRowPairs()`.** The other three functions answer
   for the entries of any row, removed or not.
3. **Shapes.** Columns come back as `[Int32]`. A row without an active entry gives no
   columns, no values and divisor 0. A row with a non-finite entry gives what the division
   gives.
4. **Sort.** The self-built transpose is ascending, but the type does not guarantee it
   (`CompiledLP.init(transpose:)` and `SparseCSC.init` check nothing). The function sorts
   only when the entries are not ascending, by column and then by position. Two entries of
   one column stay two entries.
5. **"A permutation of its entries."** Triplets in another order are sorted by
   `fromTriplets`, and the test checks that. The order reaches the function through a
   descending transpose handed to `CompiledLP.init`, and through `normalized(_:)` on
   shuffled entries; both are tested.
6. **Hash.** The SplitMix64 finalizer, folded as `state ← mix(state ^ word)` over the
   entry count, then each column and the bits of each rounded value. Each step is a
   bijection, so rows of one length differing in exactly one word never share a key; a
   collision only costs comparisons.
7. **Rounding.** Done on the significand's bits, ties to the even 30-bit significand, as
   in the brief's script. Subnormals round at their own leading bit; the largest double
   rounds to ∞; 0 and non-finite values pass through. `rowKey` is non-optional and cannot
   trap.
8. **The proportionality test.** With p, q the two rows' normalized values: same non-empty
   columns; both quotients of the divisors finite and not 0; every p_j, q_j finite and not
   0; `|p_j − q_j| ≤ 1e-10·min(|p_j|, |q_j|)`. I chose `min` over `max` so that the
   hypothesis of Lean statement 7 holds whichever row is removed. λ is the quotient of the
   first entries. `(i, i)` answers 1 where it answers.
9. **`duplicateRowPairs()` skips rows that can pair with nothing** (`canPair`), not only
   rows without an active entry. This changes no pair. Kept rows are re-normalized per
   comparison; nothing is cached.
10. **`duplicateInstance(seed)`** plants 6 rows of kind `.duplicate`, as `plantedInstance`
    does; the test asserts 600.
11. **More than the four named functions and assertions.** The static helpers above are
    internal seams. Each test also has hand-built checks: a deactivated column, empty rows,
    NaN and ∞ entries, the A, B, C triple, an inactive row. The tests print their measured
    numbers, as PRE-12.4's do.
12. **I ran `swift test --filter ZTronLPCoreTests` once after step 4**, which the brief did
    not ask for.

## What I found

- **The known false claim, confirmed in Swift.** The row (0x1.0066fed4b1621p+0,
  0x1.dc4a46b82d0f5p-1) and its multiple by −7 normalize to 0.9287945027463138 and
  0.9287945027463137 and get different keys. The test prints this and asserts nothing
  about it. I did not widen the key and did not file the failing test.
- **A row can fail to be a multiple of itself.** (1e200, 1e-200): the normalized second
  value underflows to 0, so `rowsAreProportional(i, i)` is `nil` and the row is skipped.
- **Rows 1e200·r and 1e-200·r** are each paired with r but not with one another (the ratio
  is no double). This is symmetric and tested.
- **A cap.** r rows of one key that are pairwise not proportional cost r·(r−1)/2
  comparisons. Apart from hash collisions, that needs one pattern with values that round
  to the same 30 bits and are not within 1e-10. Nothing calls the function yet, so I think
  none is owed for PRE-13. Before PRE-14 puts it into `runPasses` under §7.4's "O(z + m +
  n) expected", a per-bucket cap would be cheap; that is the owner's choice.
- **For PRE-14.** Because of decision 1, a row whose only entries in active columns are
  stored zeros has `rowCount > 0` and no active entry here.
- **Three red suites the brief does not name**, in the wider run:
  `ReviewPRE11GroupCoreFindingTests` (1 issue), "MPS format: fixed field 3 of IO-01" (1),
  `DualBoundReviewFindingTests` (14). No failing test mentions the new functions. The
  three named suites have the counts the brief gives (2, 3, 39).

## What I did not check

- Whether those three extra suites were red before my change; there is no base build to
  run.
- Any package tests outside `ZTronLPCoreTests`; they compiled.
- A stored zero inside a row, and two entries of one column: documented, not tested.
- That `duplicateRowPairs()` misses the part-2b pair; it follows from the keys, not run.
- Which seed holds the one non-planted pair.
- Speed or allocation on a large instance, and the quadratic worst case.
- Two claims in my doc comments: that Lean statement 7's hypothesis follows from the `min`
  test "up to the rounding of the quotients", and the avalanche property of the SplitMix64
  finalizer. Both are my reasoning or the literature, not measured.
- The header's figures (4.2e-16 over 1.6 million entries, 0 of 320,000, 72,176 of 400,000)
  are quoted from `exact-duplicate-rows.out.txt`, not re-measured.

---

## What the session ran itself

- **Before the build:** the exact arithmetic (`exact-duplicate-rows.py`, output beside
  it) and the compile of `verification/lean/DuplicateRows.lean` (exit 0, 19 theorems,
  standard axioms only).
- **The source read** before it was applied: the active-entry rule, the sort, the rounding
  of the significand to 30 bits with ties to even and its carry, the symmetric test with
  the smaller magnitude, the dictionary used for lookup only (never iterated), the order
  of the result.
- **Applied one step at a time through the journal** (26 to 47 s each): `PresolveTests`
  green after each, 214, 215, 216 and 217 tests. In the checkout the step-4 test prints
  600 of 600 planted duplicates found, 0 through a source that was itself removed, 1 pair
  among rows that were not planted, worst distance from the planted factor 1.48e-16.
- **Two findings filed as failing tests** (`Tests/ZTronLPCoreTests/PRE13FindingTests.swift`,
  `findings-red.log`): the pair at a midpoint of the key is not found (the rule's own test
  calls it proportional with ratio −7; `duplicateRowPairs()` returns no pair; the two keys
  differ); (1e200, 1e-200) and its double are not found (the row is not proportional to
  itself).
- **The three red suites the author names** are red on purpose since earlier groups
  (their tests are in the list of red names of the whole suite before this group).
- **Not run by the session:** a mutant of any of the four functions; the quadratic worst
  case; a stored zero inside a row.
