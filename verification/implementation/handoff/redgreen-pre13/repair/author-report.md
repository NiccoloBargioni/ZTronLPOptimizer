# Repair of the critical finding of PRE-13's closing review — 2026-12-13

The owner's word, to "Should I repair the critical finding next, with exact arithmetic and
a Lean proof first and its failing test as the target?": **"Yes"**. It covers this one
finding (rows out of ratio returned as a pair where a normalized value is below the
normal range).

Order of the work: exact arithmetic (`exact-subnormal-quotients.py`, `.out.txt`), the
session's tests on the code as it stood (`red-before.log`, checksums in
`defect-tests.sha1`), the Lean proof (`lean-brief.md`, `lean-agent-report.md`, compile
output), the specification (§7.2 P7, §13.17 item 32, row PRE-13.3), then the code.

Author of the repair: Fable 5.2 at high effort, the agent that wrote `ratio(from:to:)`,
continued with the brief `brief.md`. By the harness: 11 tool uses, 2.8 minutes (203,627
tokens in its context at the end, about 29,000 more than after the group's four steps);
by its own clock about 2 minutes of the 8 allowed. The diff of the source is
`repair.diff`.

## The red-to-green table (run by the session in the checkout)

| Test | Before (`red-before.log`) | After (`green-after.log`) |
|---|---|---|
| `entriesOutOfRatioBehindASubnormalQuotientDoNotPair` (the reviewer's) | red, 4 issues | green |
| `DuplicateRowQuotientErrorTests.entriesOutOfRatioDoNotPairWhereAQuotientIsSubnormal` | red, 6 issues | green |
| `DuplicateRowQuotientErrorTests.rowsWithOneNormalizedRowGetOneAnswerAndItIsNoPair` | red, 2 issues | green |
| `DuplicateRowQuotientErrorTests.anExactMultipleWithASubnormalQuotientAboveTheBoundIsFound` | green | green |
| `DuplicateRowQuotientErrorTests.aSubnormalRatioIsReturned` | green | green |
| `anExactMultipleWithAVerySmallNormalizedValueIsFound` | green | **red, 1 issue: the repair's cost** |

The two test files compared equal to their checksums after the repair was applied. Only
afterwards were two tests moved, bodies unchanged (`after-the-moves.log`): the reviewer's
test from `ReviewPRE13GroupFindingTests` to `ReviewPRE13GroupGapTests` (the finding is
settled), and the cost test from `DuplicateRowQuotientErrorTests` to `PRE13FindingTests`
(an open question, §13.17 item 32).

Beside the table, in the same run: `ZTronLPCoreTests.PresolveTests` 218 tests green, the
lines of PRE-13.4 and PRE-13.5 as before the repair (600 of 600 planted duplicates; 601
pairs; 1200 lists, 2412 pairs, 0 different); `ReviewPRE13GroupGapTests` green;
`PRE13NoteTests` 7 green (20,022 pairs accepted at the edge, worst residual 0.999999 of
ε·|b_j|, the same numbers); the author's `DuplicateRowQuotientRepairTests` 4 green.

## The author's report (its own word)

**The lines changed (one file, `PresolveRules+DuplicateRows.swift`).**

1. The comparison. The allowed amount is computed as before. Then:

   ```swift
   if p.isNormal && q.isNormal {
       guard Swift.abs(p - q) <= allowed else { return nil }
   } else {
       let lost = 2 * Double.leastNonzeroMagnitude
       guard Swift.abs(p - q) + lost <= allowed else { return nil }
   }
   ```

   The normal branch is the old line unchanged, so the answer there is the old one by
   construction.
2. Doc comment, condition 4: now `|p_j − q_j| + lost ≤ fl(ε·min(|p_j|, |q_j|))`, with
   `lost` defined and the statement that nothing is added where both values are normal.
3. Doc comment, the wrong sentence ("stricter, never looser") is gone. In its place: what
   a value below the normal range is, why its rounding is charged, the Lean theorem
   names, and the cost with the two numbers.
4. File header: five comment lines after the tolerance paragraph.

`Constants.swift` is untouched. Lint "raw tolerance literal": 0 before and after.

**Its own tests (`DuplicateRowQuotientRepairTests`, 4, green).**

- `normalValuesAreComparedAsBefore`: 1.5 against 1.5·(1 + k·1e-13) for k below 2000, both
  ways; the answer equals the old comparison restated in the test; more than 900
  answered and more than 900 refused.
- `theTwoPathsGiveOneAnswerAtTheSmallestNormalDouble`: the smallest normal double M, the
  double below it and the double above it; all nine ordered pairs answer 1.
- `theTestIsSymmetricAcrossTheSmallestNormalDouble`: 100 pairs of M − i·h against
  M + k·h; each answers one way exactly when it answers the other; both outcomes occur.
- `aValueInTheFirstBinadeAboveTheBoundIsPaired`: v = 2³⁵·h, where the right side is 3h;
  v with v and with v + h pair both ways, v with v + 2h does not.

**Decisions the brief did not take.** The branch form with `isNormal` (p and q are
already finite and not 0 there, so "not normal" means subnormal). The factor 2 is written
inline, not a named constant. The left-hand sum is computed in doubles; the doc comment
argues it is exact wherever it can decide (both values below 2M are whole numbers of h;
beside a value of 2M or more the difference alone exceeds the right side): the author's
argument, not from the Lean file. One sentence beyond the brief's two cost numbers:
between them, pairing depends on whether the two values are the same double. Its tests
feed hand-made normalized rows straight into `ratio(from:to:)`.

**What it found.** A value just below M beside a normal value just above it is still
paired when the two are within the tolerance (`mixed_refused` only covers a partner of
2M or more: consistent). The sentence the review faulted was its own, next to the "up to
the rounding of the quotients" claim it had listed as unchecked in its first report.

**What it did not check.** The 16-second timing test; any suite outside the brief's
filters; the Lean file, the exact-arithmetic script and the review report (theorem names
and the two cost numbers in the doc comment are quoted from the brief); "bit for bit in
the normal range" rests on the branch plus its 2,000-value test.

## What the session checked itself

- **The diff, before applying:** the comparison as the brief set it; the old line kept
  verbatim in the normal branch; no other code line changed; the two cost numbers and
  the theorem names in the doc comment match the proof file and the exact arithmetic.
- **Exact arithmetic of the two tests in doubles** (`exact-subnormal-quotients.out.txt`):
  as built, 70,437 of 220,313 accepted pairs with a subnormal value are out of ratio
  (worst 1.3e10 times the tolerance); repaired, 0 of 52,561; around the smallest normal
  double and in the normal range the two tests give the same answer on every one of
  800,000 pairs; the smallest value accepted against itself is 1.5·10¹⁰ h = 7.41e-314.
- **The proof:** compiled by the session, 11 theorems, standard axioms only.
- **The author's sentence "above about 1.24e-313 it is paired"**: in doubles this holds
  because the allowance rounds to at least 3h once 1e-10 of the value exceeds 2.5h and
  the two values of an exact multiple are at most h apart; the Lean statement
  (`cost_accepts`) is for two values that round alike. Measured: 3,960 of 4,000 exact
  multiples found between 1e-313 and 1e-312, all above.
- **Not run:** a mutant of the repair (the code before the repair is the mutant
  "nothing charged", and `red-before.log` is its run; the author's
  `aValueInTheFirstBinadeAboveTheBoundIsPaired` would notice a charge of one h, by
  reading); the reviewer's mutants M1 to M3 again after the repair (the lines they change
  are untouched).
