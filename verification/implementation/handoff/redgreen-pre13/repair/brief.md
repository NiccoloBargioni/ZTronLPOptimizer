# Repair of the critical finding of the closing review of group PRE-13

The owner's word (2026-12-13), to "Should I repair the critical finding next, with exact
arithmetic and a Lean proof first and its failing test as the target?": **"Yes"**. It
covers this one finding. The review's other findings (the cost inside one key, step 5's
test), the key that misses pairs, the row whose normalized value underflows, a cap, and
group PRE-14 are **not** covered: do not touch them, even where the change would be
small.

You wrote `ratio(from:to:)`. The review found that it returns a pair that is not a
duplicate: where the two normalized values of an entry are below the normal range they
are whole numbers of the smallest double h = 2⁻¹⁰⁷⁴, each within h/2 of the exact
quotient, and that error is not small beside 1e-10 of the value. (1e308, 1e-15) and
(1e308, 1.2e-15) both normalize their second entry to 2h and are answered with ratio 1.
The sentence in your doc comment ("Where ε·min(|p_j|, |q_j|) underflows (values below
1e-298) the test becomes equality: stricter, never looser") is wrong: it is looser.

## The repair, as the specification now has it (§7.2 P7; the session wrote it there first)

In `ratio(from:to:)`, the test of entry j becomes

    |p_j − q_j| + lost ≤ fl(ε·min(|p_j|, |q_j|)),
    lost = 0 where p_j and q_j are both normal doubles, else 2·h   (h = `Double.leastNonzeroMagnitude`)

and nothing else changes. Where both values are normal the answer must be what it was,
bit for bit: `lost` is exactly 0 there and is added to nothing that could round (write it
so that this is plain to a reader: for instance take the old comparison when both are
normal and the new one otherwise).

What stands behind it, all in `brief/`:

- `exact-subnormal-quotients.py` and `.out.txt` (exact arithmetic, run by the session):
  as built, 70,437 of 220,313 accepted pairs with a subnormal value are out of ratio by
  the exact test, worst 1.3e10 times the tolerance; with the repaired test 0 of 52,561;
  around the smallest normal double and in the normal range the two tests give the same
  answer on every pair (800,000 pairs).
- `DuplicateRowsQuotientError.lean` (compiled clean by the session), `lean-report.md`:
  `repaired_sound` (an accepted entry has its exact quotients within ε of one another
  from either side), `entries_of_q`, `entries_of_p` (which is `|b_j − λ·a_j| ≤ ε·|b_j|`
  and the same the other way round, for the exact ratio), `as_built_not_sound`,
  `mixed_refused` (one value below the smallest normal double M and the other at least
  2M: refused by size), `cost_refuses`, `cost_accepts`.
- `review-report.md`: the review, finding 1.
- `red-before.log`: the tests below, on the code as it stands.

**The cost, known and accepted for this repair:** an exact multiple whose normalized value
is below about 7.4e-314 (1.5·10¹⁰ h) is no longer paired; above about 1.24e-313 it is.
Do not try to save those rows (no second path that reads the entries, no change to
`canPair`, `normalizedRow` or the key): that is the other reading, listed as an open
question for the owner (specification §13.17 item 32).

## The tests: written before the repair, not yours to change

In `pkg/Tests/ZTronLPCoreTests/` (the package is at the checkout's state of now):

| Test | Before | After, as it must be |
|---|---|---|
| `ReviewPRE13GroupFindingTests.entriesOutOfRatioBehindASubnormalQuotientDoNotPair` (the reviewer's) | red, 4 issues | green |
| `DuplicateRowQuotientErrorTests.entriesOutOfRatioDoNotPairWhereAQuotientIsSubnormal` | red, 6 issues | green |
| `DuplicateRowQuotientErrorTests.rowsWithOneNormalizedRowGetOneAnswerAndItIsNoPair` | red, 2 issues | green |
| `DuplicateRowQuotientErrorTests.anExactMultipleWithASubnormalQuotientAboveTheBoundIsFound` | green | green (a healthy case the repair must keep) |
| `DuplicateRowQuotientErrorTests.aSubnormalRatioIsReturned` | green | green |
| `DuplicateRowQuotientErrorTests.anExactMultipleWithAVerySmallNormalizedValueIsFound` | green | **red: the repair's cost, expected** (the session moves it to the open findings afterwards) |

**Do not edit, move or delete any existing test file** (`ReviewPRE13GroupFindingTests`,
`DuplicateRowQuotientErrorTests`, `PRE13FindingTests`, `PRE13NoteTests`,
`ReviewPRE13GroupGapTests`, `PresolveTests`). If one of them cannot go the way the table
says, stop and report: do not bend the test or the repair to it.

Everything else must stay as it is: `ZTronLPCoreTests.PresolveTests` 218 tests green with
the same printed numbers for PRE-13.4 and PRE-13.5 (`PRE-13.4: 600 of 600 …`,
`PRE-13.5: 600 planted duplicates; A: … 1 pairs against 601 unchanged …`),
`ReviewPRE13GroupGapTests` 3 green, `PRE13NoteTests` 7 green, `PRE13FindingTests` 2
issues, `ReviewPRE13GroupFindingTests.manyRowsOfOneKeyCostAboutAsMuchAsRowsThatSpread`
red (a timing test of 16 s: run it once at most).

## What you change

Only `pkg/Sources/ZTronLPCore/Model/PresolveRules+DuplicateRows.swift`:

1. the comparison in `ratio(from:to:)`, as above;
2. its doc comment: condition 4 as it now is; the wrong sentence replaced by what is
   true (what a value below the normal range is, why its error is charged, what is
   proved and where, what it costs with the two numbers); "up to the rounding of the
   quotients" stays true for normal values and can now name the proof for the others;
3. the file's header where it describes the tolerance, in a sentence or two, with the
   date and "the critical finding of the group's closing review";
4. nothing in `Constants.swift` unless you need a named constant (the factor 2 and
   `Double.leastNonzeroMagnitude` are not tolerances; if you name the 2, it goes into
   `CoreConstants` with a `/// Protects:` line). No decimal floating literal with a
   negative exponent in the source file (lint rule D14): check with
   `bash Scripts/lint.sh 2>&1 | grep -c "raw tolerance literal"` in `pkg`, 0 before and
   after.

You may add tests of your own for the repair in a **new** file
`pkg/Tests/ZTronLPCoreTests/DuplicateRowQuotientRepairTests.swift` (for instance: the
two paths give one answer at the smallest normal double; the test stays symmetric where
one value is subnormal and the other normal; a row with a subnormal value in the first
binade above the bound). Keep it to what the repair needs.

## Where you work, and how you finish

Only in `/private/tmp/claude-501/s/917492272677/scratchpad/pre13r` (`pkg` there is the
package you built the group in, brought to the checkout's state). Never write into
`/Users/admin/Documents/ZTronLPOptimizer`. No network, no downloads, no sub-agents, no
git command that changes anything. Write files with the edit tool, not with a shell
heredoc; run shell commands in the foreground with their output redirected to a file;
leave no process running.

- Run, in `pkg`: `swift test --filter DuplicateRowQuotientErrorTests --filter
  ReviewPRE13GroupFindingTests/entriesOutOfRatioBehindASubnormalQuotientDoNotPair
  --filter ZTronLPCoreTests.PresolveTests --filter ReviewPRE13GroupGapTests --filter
  PRE13NoteTests --filter PRE13FindingTests` (and your own file's filter), output to
  `/private/tmp/claude-501/s/917492272677/scratchpad/pre13r/after.log`.
- Then `bash /private/tmp/claude-501/s/917492272677/scratchpad/pre13r/snap.sh REPAIR`
  (once).
- **Budget: 8 minutes, a hard stop.** If the repair is not in the state the table asks
  for at 8 minutes, stop and report where it stands.
- Your final message is the report: the lines you changed, each test of the table with
  its result after, the printed lines of PRE-13.4 and PRE-13.5, your own tests with what
  they measure, every decision this brief did not take, what you found, what you did not
  check, the minutes.
