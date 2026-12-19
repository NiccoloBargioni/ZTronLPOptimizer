# Review of PRE-14.1 (Opus 5.5 at high effort, 2026-12-13): the reviewer's report, then what the session ran

By the harness: 95,532 tokens, 16 tool uses, 6.5 minutes. Brief: `../brief.md`.

**Findings: 0 critical, 0 high, 0 medium, 1 low (a comment). 1 test gap, with a mutant
that survives. The step can stand as it is.**

## Finding (low, wording): a flag's comment is false after `movedOntoTheKeptEnd()`

`MergedRange.lowerFromRemoved` says the flag means `lower` is "strictly above the kept
row's" end. `movedOntoTheKeptEnd()` keeps the flags as they were (its own comment says
so), so a moved range can have `lowerFromRemoved == true` while `lower` is the kept row's
own end. Measured: `x + y = 0.1` and `3x + 3y = fl(0.3)`: moved, the range is [0.1, 0.1]
with `lowerFromRemoved` true and `lower == rl[0]`. The same holds for `upperFromRemoved`.
Wording only; the later steps read the flags, so the comment should say the flag names the
row that supplied the end before the move. Test:
`findings/PRE141FindingTests.swift`, `theFlagOfAMovedEndIsWhatItsCommentSays` (red).

## Test gap: a crossed range whose two ends come from one row

Removing `lowerFromRemoved != upperFromRemoved` from the guard of `movedOntoTheKeptEnd()`
(`mutants/drop-one-from-each-row.diff`) is noticed by no test of the suite (219 pass): a
row crossed in itself would be "moved", an infeasible row made an equality. New test
`findings/PRE141GapTests.swift`, `aRowCrossedInItselfIsNotMoved`: passes on the code,
fails on the mutant with 2 issues.

## Confirmations (the reviewer's)

- The suite is green (219 tests); the step's test prints [2, 10] for λ = 2, [3, 8] for
  λ = −1, and a crossing of 2⁻⁵⁶ that moves onto [0.1, 0.1].
- The Lean file compiles clean; the cited theorems exist and say what the comment says
  (read). They are over finite rationals only.
- The direction of λ: `duplicateRowPairs` returns λ with `a_removed = λ·a_kept`, the
  direction `mergedRange` divides by (read).
- In doubles, run by a probe: a ratio of 1e-300 with a finite lower end overflows to a
  lower end of +∞, flag set, gap ∞ (the caller sees an infeasible crossing: right, the
  true end is above the double range); an upper end that overflows to +∞ only relaxes that
  side; a ratio of 1e300 that underflows an end to 0 keeps the kept row's end; −0.0 with
  λ < 0: the tie keeps the kept row's end, no flag; −0.0 in the kept row stays.
- Infinite ends (read, and in the step's test): −∞ over λ < 0 becomes +∞ on the upper
  side; −∞ against −∞ is a tie.
- The decision "a crossing whose two ends are both of one row comes back as it is" is
  sound (read): division is correctly rounded and monotone, so the quotient cannot cross
  the removed row in itself; a crossing within one row is a real one.
- Mutants killed by the step's own test (read against the test): `>` to `≥` on either end,
  the ends swapped for λ < 0, which end moves, `guard gap >= 0`, the gap not reset, the gap
  as `abs` or with its sign reversed.
- The other comments are true (read), with two qualifications: "within one rounding of the
  exact end" holds only in the normal range; the comment names the overflow case as not
  asked here.

## The reviewer's note for PRE-14.2

`MergedRange` carries no rounding for an end from the removed row, and
`movedOntoTheKeptEnd()` sets `gap` to 0: the caller has to keep the original gap to record
it, and the merge needs a new writer in `PresolveWorkspace`. (The session: step 2 does
both: it keeps `gap` before the move and adds `tighten(row:side:to:rounding:)`.)

## Not checked by the reviewer

NaN in `rl` or `ru`; pairs that are near multiples; how the later steps use the flags; the
planted family.

## What the session ran itself (2026-12-13)

- The two test files copied unchanged into `Tests/ZTronLPCoreTests/` and run in the
  checkout at the state of step 1 (`logs/session-in-checkout.log`): the finding red, 1
  issue; the gap test green.
- The mutant, in the reviewer's copy (`logs/session-mutant.log`): the gap test fails with
  2 issues; the source restored and compared equal to the step's.
- Journal: `review PRE-14.1`, 1 finding, 0 fixed. Nothing repaired: the finding stays a
  failing test (the owner, 2026-12-13: open findings wait for the sweep at the end of the
  specification).
