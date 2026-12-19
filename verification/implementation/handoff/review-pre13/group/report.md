# Closing review of group PRE-13 (duplicate rows, the detection) — 2026-12-13

Reviewer: Opus 5.5 at high effort (the row's reviewer, the whole group). By the harness:
137,646 tokens, 19 tool uses, 9.8 minutes. The brief is `brief.md` beside this file;
the reviewer's test files are in `findings/`, its mutants in `mutants/`, its logs in
`logs/reviewer-logs.tar.gz`.

**Findings: 1 critical, 0 high, 1 medium, 1 low. Nothing is repaired.** The journal has
`review PRE-13.5`: 3 findings, 0 fixed.

The reviewer's words are its own. What the session ran itself is at the end.

---

## The reviewer's report

The group can stand as detection code, but not as a base for PRE-14's merge until the
subnormal wrong pair (finding 1) is answered. It sits on extreme data. Nothing else in
the group is wrong.

### Findings

**1. Critical: a pair that is not a duplicate is returned as one.**

- **Where:** `PresolveRules+DuplicateRows.swift`, in `ratio(from:to:)`.
- **Cause:** the test compares the normalized values p = a_j/a_1 and q = b_j/b_1. When
  those quotients are subnormal, each carries an absolute error of up to about 2.5e-324.
  That is far more than 1e-10 of their size, so entries well out of ratio round to the
  same quotient, give |p − q| = 0, and pass.
- **Example 1:** rows (1e308, 1e-15) and (1e308, 1.2e-15) give p = q = 1e-323.
  `rowsAreProportional(0, 1)` returns 1.0 and `duplicateRowPairs()` returns (0, 1, 1.0),
  though the second entries differ by 20%.
- **Size of the breach:** |b_2 − λ·a_2| is 1.67e9 times ε·|b_2|, the hypothesis of
  `dot_tolerance`. With x_2 up to 1e9, the merge would move row 1's activity by 2e-7,
  more than the feasibility tolerance of 1e-7.
- **Example 2, milder:** (1e290, 1e-30) and (1e290, 1e-30·(1 + 2e-10)) pair, at twice the
  tolerance.
- **Example 3:** (1e10, 1e-310) and (1e10, 1.0002e-310) pair.
- **The code's comment is wrong too:** it says the test "becomes equality: stricter, never
  looser" below 1e-298. It is looser.
- **Reach:** it needs entries within one row more than about 5e-314 apart in ratio. No
  real model has that, but by the brief's rule a wrong pair is critical.
- **Test:** `ReviewPRE13GroupFindingTests.entriesOutOfRatioBehindASubnormalQuotientDoNotPair`
  (red, 4 issues).

**2. Medium: the cost is quadratic within one key, and no cap is built.**

- The authors wrote this down in the row.
- **Construction:** 5^k rows of one pattern with values (1, 1 + d·2e-10), d from 0 to 4.
  They all share one key and are pairwise not proportional.
- **Timings (debug build; release not measured):**

| Rows of one key | Entries per row | Time |
|---|---|---|
| 125 | 4 | 0.029 s |
| 625 | 5 | 0.75 s |
| 3125 | 6 | 20.9 s (26.9 s on a second run) |

- The same 3125 rows split over 50 patterns take 0.34 to 0.45 s. That is about 62 rows per
  bucket, so the baseline is still quadratic inside each bucket.
- About 4.3 µs per comparison, most of it normalizing the kept row again. A pass would
  hurt from roughly 1,000 rows of one key (about 2 s, debug).
- It needs rows that agree to 30 bits but not to 1e-10: constructed data, not ordinary
  data.
- **Test:** `ReviewPRE13GroupFindingTests.manyRowsOfOneKeyCostAboutAsMuchAsRowsThatSpread`
  (a timing test: it asks for no more than 10 times the split rows; red).

**3. Low: part 1 of step 5 tests the key, not the tolerance.**

- `nearDuplicatesAndFixedColumnsDoNotPair` stays green with the tolerance raised to 2e-6
  (`mutants/M6-tolerance-2e-6.diff`).
- The reason: an entry off by 1e-6 already gets a different key, because the 30-bit grid
  is 9.3e-10 wide.
- Its claim still holds and the group as a whole catches the mutant (`theRatioIsReturned`
  and `everyPlantedDuplicateRowIsFound` both go red). But step 5 never exercises the band
  where the key does not separate rows, 1e-10 to 9.3e-10.

### Gaps in the tests

Each has a diff in `mutants/` and a test in `findings/ReviewPRE13GroupGapTests.swift`,
green on the code and red on its mutant. All five group tests stay green on each.

| Mutant | Change no group test notices | Test that catches it |
|---|---|---|
| `M1-max-side.diff` | `min` → `max` in the tolerance | `theToleranceIsTakenOfTheSmallerMagnitude`, on p = 0x1.debcaaa68e84dp+0 and q = 0x1.debcaaa75c228p+0, found by search |
| `M2-no-inverse-check.diff` | the check on the inverse quotient dropped | `aRatioWhoseInverseOverflowsIsNoPairEitherWay`, on rows (1e300, 1e300) and (1e-10, 1e-10), where λ = 1e-310 and the inverse is ∞ |
| `M3-last-kept-wins.diff` | the bucket walked from its end | `aRowIsPairedWithTheFirstKeptRowItMatches`, on K1 = (1, 1), K2 = (1, 1 + 1.8e-10), R = (1, 1 + 9e-11); R must pair with K1 |

Caught by the existing tests, run: ignoring `columnActive` (M4: all five tests go red,
including step 5's part 2); no sort (M5: four tests go red, including step 5's part 3;
`everyPlantedDuplicateRowIsFound` stays green).

Read, not run: the tie rule, the number of bits, a key that ignores the values or the
columns, and a walk in reverse order; each is pinned by an explicit assertion in
`proportionalRowsShareAKey` or `everyPlantedDuplicateRowIsFound`. `canPair` set to always
true is equivalent apart from cost, as its comment says.

### Confirmations

- **The hypothesis gap** (exact, a Python simulation of `ratio`): over 189,735 pairs
  accepted at the tolerance's edge, the worst |b_j − λ·a_j|/(ε·|b_j|) is 1.0000024. So
  "up to the rounding of the quotients" is true, by a factor of about 1 + 2.4e-6 on ε.
- **The chain** (run):

| Order of A, B, C | Pairs returned |
|---|---|
| ABC, ACB | A←B; C is kept, the lost pair the code documents |
| BAC, BCA | B←A and B←C |
| CAB, CBA | C←B |

  Every pair returned passes the rule's own test. The lower index is always kept, and no
  row is both kept and removed (run, and read).
- **Singleton rows:** 100,000 rows of one column give 99,999 pairs, all with row 0, in
  0.27 s, which is linear. Ratios such as 5e-201 come back right.
- **Determinism:** the key is a pure function (fixed SplitMix64, no `Hasher`). The buckets
  are only looked up, never walked. The same keys came out in two processes, on this
  machine only; other platforms were read, not run.
- **Read, not run:** `-0.0` is skipped. NaN and ±∞ are refused by `canPair`. A hash
  collision costs only a comparison, since columns are compared. `Int32` columns go
  through `UInt32(bitPattern:)`. Two entries of one column cannot make a wrong pair.
- **The rest of the package:** no source outside the new file calls the four functions
  (grep), and `group.diff` touches only the three files. The default presolve and the
  statistics were not run.
- **Steps against their rows:** each step builds what its row asks. The departures (the
  key's claim, the underflow, no cap) are named in the rows as they stand.

### Note for PRE-14

Even correct pairs within 1e-10 can move a removed row by more than 1e-7. Rows
x1 + x2 ≤ 2000 and x1 + (1 + 9e-11)·x2 ≤ 2000, on the box [0, 2000]², are returned as a
pair with λ = 1. The merged row allows x = (0, 2000), which breaks the removed row by
1.8e-7. PRE-14 should check ε·(1 + 1e-5)·Σ|a_kj|·max(|xl_j|, |xu_j|) ≤ the feasibility
tolerance before it merges; failing that, tighten by that amount or refuse, and refuse
when a bound is infinite. That check would also catch finding 1.

### Not checked by the reviewer

A release build; platforms other than macOS on Apple silicon; the whole suite; the Lean
file (not compiled again); why `everyPlantedDuplicateRowIsFound` goes red under the 2e-6
tolerance (seen, not looked into).

---

## What the session ran itself

- **The reviewer left its package as it found it:** its `Sources` and `Tests` compared
  equal to the checkout's after the review; no process was left.
- **The two test files are in the checkout unchanged**
  (`Tests/ZTronLPCoreTests/ReviewPRE13GroupFindingTests.swift`,
  `ReviewPRE13GroupGapTests.swift`).
- **Finding 1, red in the checkout** (`logs/findings-red-in-checkout.log`, 4 issues):
  (1e308, 1e-15) against (1e308, 1.2e-15), and (1e290, 1e-30) against
  (1e290, 1.0000000002e-30): `rowsAreProportional` answers 1.0 and `duplicateRowPairs()`
  returns (0, 1, 1.0) for both.
- **Finding 2, red in the checkout** (same log): one key 15.5 s, the same rows spread
  over 50 patterns 0.35 s, a factor of 44 (the test allows 10). The suite is 16 s longer
  for this test.
- **The gap tests, green in the checkout** (`logs/gaps-green-in-checkout.log`).
- **The mutants, run by the session in the reviewer's scratch package**
  (`logs/session-mutants.tsv`, logs in `session-mutant-logs.tar.gz`), the source restored
  and compared after each:

| Mutant | The group's 218 tests | The gap tests | The gap test that turns red |
|---|---|---|---|
| none | pass | pass | |
| M1, `max` for `min` | pass | fail, 2 issues | `theToleranceIsTakenOfTheSmallerMagnitude` |
| M2, no check of the inverse | pass | fail, 2 issues | `aRatioWhoseInverseOverflowsIsNoPairEitherWay` |
| M3, the last kept row wins | pass | fail, 1 issue | `aRowIsPairedWithTheFirstKeptRowItMatches` |
| M6, tolerance 2e-6 | fail, 5 issues | fail, 3 issues | two of them |

- **Finding 3 (low), shown by M6:** `nearDuplicatesAndFixedColumnsDoNotPair` alone stays
  green with the tolerance at 2e-6. The group's tests that notice it are
  `theRatioIsReturned` (4 issues) and `everyPlantedDuplicateRowIsFound` (1 issue: the
  triple (1, 1), (1, 1 + 9e-11), (1, 1 + 1.8e-10) by hand, whose third row then pairs
  with the first — which answers what the reviewer saw and did not look into). No test
  was added for this finding: the gap is the step's own test, and closing it is the
  owner's choice.
- **What the review confirmed by its own runs now has tests in the suite**
  (`PRE13NoteTests`, green, written by the session): the chain in all six orders
  (`theChainInEveryOrderOfItsRows`), singleton rows of one column
  (`singletonRowsOfOneColumnAllPairWithTheFirst`, 2,001 rows), the note for PRE-14
  (`aPairInsideTheToleranceCanMoveTheRemovedRowByMoreThanTheFeasibilityTolerance`: the
  two activities are 1.8e-7 apart at (0, 2000)), and the hypothesis of the proof up to
  rounding (`whatTheRuleAcceptsMeetsTheHypothesisOfTheProofUpToRounding`: 20,022 pairs
  accepted at the edge, 19,978 refused, worst residual 0.999999 of ε·|b_j| with the
  residual taken with one rounding; the reviewer's exact figure, 1.0000024 on its own
  sample, was not rerun).
- **How finding 1 sits beside the session's earlier finding** (the session's reading):
  both come from a normalized value below the normal range. At 0 the row is refused (a
  missed pair, `PRE13FindingTests`); between 0 and the smallest normal double it is
  compared with too few bits (a wrong pair, this finding).
- **Not run by the session:** the reviewer's Python simulations, its timings for 125 and
  625 rows, its 100,000 singleton rows, mutants M4 and M5, a second process for the keys,
  a release build.
