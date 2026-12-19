# PRE-13.5 — delivered in a second window, on the owner's word (2026-12-13)

**Second window.** The first window (below) stopped at the 8-minute budget with nothing
delivered. The owner, asked "Should step 13.5 go on with the same agent for one more
8-minute window, followed by the closing review?", answered **"Yes"**. The same agent
then wrote its drafted test with the edit tool, ran it once and made the kit: about 3
minutes by its clock, 1.5 minutes and 6 tool uses by the harness (132,834 tokens in its
context at the end). The session read the kit's diff (`kits/PRE-13.5.diff`: only
`PresolveTests.swift`, 345 lines added, no existing line changed; the two source files
of the kit equal step 4's) and applied it through the journal: `PresolveTests` 218 tests
pass in the checkout (223 of 952 steps).

What the test `nearDuplicatesAndFixedColumnsDoNotPair` holds, as measured in the checkout:

- **One coefficient off by 1e-6**, on the 100 instances of six planted duplicates.
  Variant A, every planted duplicate changed in one entry (the first entry on 200, a
  later one on 400): the 601 pairs of the unchanged instances drop to 1; no changed
  duplicate is the `removed` of any pair; the one pair among untouched rows stays, 0 new,
  0 pairs with exactly one changed row. Variant B, the 600 sources changed: 1 pair left,
  the same one. By hand: rows (1, 2, 3) and its multiples by 2, 0.5, 3, −7 pair; with any
  one entry off by 1e-6 they do not (12 cases).
- **A removed column.** By hand: (1, 2, 5) and (2, 4, 7) do not pair while the last column
  is in the problem and pair with ratio 2 after `fixedColumns()` took the fixed column
  out; (5, 1, 2) and (7, 3, 6) with the first column fixed pair with ratio 3 (the divisor
  changes). On the family: a column fixed at 2 is appended with entries out of ratio; 1
  pair before, none touching a row that carries the column; the column left on 100 of
  100; afterwards 600 of 600 planted duplicates are found and the list equals that of the
  unchanged instance bit for bit on every seed.
- **The order of the entries.** 1200 lists (the instance, variant A and the problem with
  the column, each stored ascending, descending and shuffled twice), 2412 pairs, 0
  different, ratios compared bit for bit.

Limits, the agent's own: "pairs among untouched rows stay" was judged on one pair per
variant (the family carries one pair that was not planted); the shuffle reaches the
transpose's order only; no mutant was run.

---

# The first window — stopped at its budget, nothing delivered

Agent: Sonnet 5.5 at high effort (the row's author). By the harness: 119,920 tokens, 29
tool uses, 11.0 minutes; by its own clock 12:20:50 to about 12:30. The brief is
`step5-brief.md` beside this file.

**In this window the step was not in the journal** (it was never started there) **and no
file of the repository or of the scratch package was changed by it.** The owner's rule: a step stops
at 8 minutes and the owner is asked (split, go on, or leave). The agent asked the session
for its word to go on; the session did not give it: it is the owner's.

## What happened (the agent's report, in short; its own word)

- It read the brief, the notes, the tests of PRE-13.1 to 13.4, the helpers
  (`proportionalRows`, `withDescendingRows`, `duplicateInstance`) and `fixedColumns()`.
- It composed the test in full and sent it as one shell command that was to write the
  text, insert it before the suite's closing brace and run the tests. That command
  stalled (moved to the background after 180 s, no output).
- It ran `swift test --filter ZTronLPCoreTests.PresolveTests` once more: 217 tests pass,
  which is the state before its step. Its test was not among them.
- It measured nothing about the three claims.

## Its plan, not compiled and not run

- **Part 1 (1e-6 off).** Variant A multiplies one entry of each planted duplicate by
  1 + 1e-6, at position (seed + k) mod 3 of the k-th planted row (first, last, middle); a
  duplicate with one entry cannot be told from its source by scale and is counted and
  left alone. Variant B changes one entry of each source and leaves the duplicates.
  Asserted: no changed duplicate is paired with its source or its source's root; no pair
  has exactly one changed row; pairs among untouched rows are those of the unchanged
  instance.
- **Part 2 (a removed column).** By hand: rows (1, 2, 5) and (2, 4, 7) with the last
  column fixed pair with ratio 2 only after `fixedColumns()`; rows (5, 1, 2) and (7, 3, 6)
  with the first column fixed pair with ratio 3 (the divisor changes). On the family: a
  column fixed at 2 is appended, with entries out of ratio; no row carrying it is in a
  pair before, and after `fixedColumns()` all 600 planted duplicates are found.
- **Part 3 (entry order).** The stored order against `withDescendingRows` and two
  shuffles, on the instance, on variant A and on the appended-column problem, ratios
  compared bit for bit.

## What the session found and did

- **The brief asked for more than the row.** The row names three claims; the session's
  brief asked each on the 100 planted instances, both ways round for the 1e-6 case, and a
  constructed fixed column on the whole family. That is more than a 5-minute package, and
  the agent spent its reading and composing time on it. The stalled command took the
  rest.
- **A shell was left behind:** the stalled command, 8 minutes old, a `cat` waiting on an
  input that never came. Had it gone on, it would have edited the scratch test file. The
  session stopped it by its process ids (the shell first, then the `cat`) and compared
  the scratch test file with the checkout's afterwards: equal, 7302 lines.
- **Nothing of the three claims is tested by this step.** What the tests of steps 1 to 4
  already hold by hand, on single built cases: a coefficient off by 1e-6 gives `nil`
  both ways (`theRatioIsReturned`); a deactivated column and rows stored in descending
  order (`normalizationIgnoresEntryOrderAndScale`, `proportionalRowsShareAKey`). Not held
  anywhere: the result of `duplicateRowPairs()` on a whole problem with near duplicates,
  with a column removed by the presolve's own rule, or with another entry order.
