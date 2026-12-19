# Closing review of group PRE-13: duplicate rows, the detection (presolve rule P7)

You are the reviewer the rows name for this group (the whole group: steps PRE-13.1 to
PRE-13.5). The package is a linear and mixed-integer solver in Swift 6 with Swift Testing.
Rule P7 of the presolve merges rows that are multiples of one another. This group builds
**the detection only**: four functions on the presolve's workspace that find such rows.
Nothing is removed, the rule is in no pass and behind no option; the next group (PRE-14,
not built) merges the pairs this group returns, and a later one (P8, duplicate columns)
is planned on the same detection.

- **PRE-13.1** `normalizedRow(row:)`: the active entries of a row sorted by column, the
  values divided by the first; returns columns, normalized values, the divisor.
- **PRE-13.2** `rowKey(row:)`: a 64-bit key of the columns and of each normalized value
  rounded to 30 significant bits.
- **PRE-13.3** `rowsAreProportional(_:_:)`: λ with `a_k = λ·a_i` when the patterns are
  equal and the ratio is constant to 1e-10 relative; `nil` otherwise.
- **PRE-13.4** `duplicateRowPairs()`: every `(kept, removed, ratio)`.
- **PRE-13.5** a test only: what must not pair.

All in `Sources/ZTronLPCore/Model/PresolveRules+DuplicateRows.swift` (new), two constants
in `Sources/ZTronLPCore/Constants.swift`, the tests at the end of
`Tests/ZTronLPCoreTests/PresolveTests.swift` (the five `// MARK: - PRE-13.x` sections).

## Where you work

Only in this folder: `/private/tmp/claude-501/s/917492272677/scratchpad/review-pre13/group`.

- `pkg/` is a full copy of the package with the whole group applied (its build folder is
  cloned: the first build compiles little). Build, run, change and break it as you like.
  `swift test --filter ZTronLPCoreTests.PresolveTests` runs the group's tests (all pass).
  Suites of `ZTronLPCoreTests` that are red on purpose (open findings kept as failing
  tests): `PRE13FindingTests` (2 issues, this group's, see below), `PRE12FindingTests`,
  `ReviewPRE12GroupCoreFindingTests`, `ReviewPRE11GroupCoreFindingTests`,
  `PresolveReviewFindingTests`, `DualBoundReviewFindingTests`, one MPS-format test. The
  whole suite takes five minutes and is red on purpose elsewhere: run a filter.
- `spec.md`: rule P7 (and P8) of the design, §7.4 (the order in a pass, the cost promised),
  the rows of PRE-13 and PRE-14 as written, then P7 and the rows as they stand now with
  what was built, and item 31 of the open questions.
- `notes.md`: the notes on `PresolveWorkspace`, on the planted rows of the test generator
  and on the constant registry.
- `before/`, `after/`, `group.diff`: the three files the group changed, before and after.
- `DuplicateRows.lean`: the proof this group rests on, over the rationals (compile output
  and the Lean agent's report beside it). Core Lean 4 only is installed
  (`/opt/homebrew/bin/lean`); there is no Mathlib.
- `author/`: the briefs and reports of the two authors (`author-report.md` for steps 1 to
  4 with its twelve decisions and its findings; `step5-report.md`),
  `exact-duplicate-rows.py` and its output (the exact arithmetic run before the proof).
- `logs/whole-before-pre13.red.txt`: the names of the tests that were red in the whole
  suite before this group (155).

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## Known already — do not spend your time finding these again

Each is filed as a failing test in `pkg/Tests/ZTronLPCoreTests/PRE13FindingTests.swift`
and is the owner's to decide. Judge whether the description and the test are right, and
what else follows from them; do not re-derive them.

1. **Proportional rows do not always share a key** (row PRE-13.2's claim is false in
   general): a normalized value at a midpoint of the 30-bit grid rounds two ways for a row
   and its multiple by 3 or −7. A pinned pair; 0 of 320,000 on random data. A missed pair,
   not a wrong one.
2. **A row whose normalized value underflows or overflows** is proportional to nothing,
   not even to itself.

Also known: the tolerant relation is not transitive (`DuplicateRows.lean`,
`tolFix_counterexample`), and the branch of `everyPlantedDuplicateRowIsFound` for a source
that is itself removed never ran (0 of 600).

## What to judge

1. **Each step against its row** (`spec.md`): is what the row asks built, is the row's
   named test the row's claim, and where the build departs from the row, is the departure
   named in the row as it stands now?
2. **A wrong pair.** The detection's one way to cause a wrong answer later is to return a
   pair that is not a duplicate, or a wrong ratio: PRE-14 will intersect row k's sides,
   divided by the ratio, into row i and remove row k. Look for two rows the code pairs
   whose activities are not within the bound of `DuplicateRows.lean`, `dot_tolerance`, on
   some point of the box: different patterns taken for equal (a stored zero, two entries
   of one column, a deactivated column, `-0.0`), a ratio whose sign or magnitude is off
   (subnormal divisors, a quotient of divisors that rounds, λ near the largest or smallest
   double), the test with the smaller magnitude against the proof's hypothesis
   `|b_j − λ·a_j| ≤ ε·|b_j|` in doubles (the author says it follows "up to the rounding of
   the quotients": measure the gap), NaN, ±∞. And what the 1e-10 means for the merge:
   with entries of 1e6 and bounds of 1e6 the allowed error of the activity is 1e2·n; say
   what PRE-14 would have to check, as a note for that group, with a smallest example of
   a pair this group returns whose merge would change the feasible set by more than the
   feasibility tolerance (1e-7).
3. **The chain.** A row is compared with the kept rows of its key in ascending order and
   paired with the first it is proportional to. With the relation not transitive, build
   the cases: A~B, B~C, A≁C in each order of indices (which pairs come back, and is each
   returned pair proportional by the rule's own test?); a `removed` row that would have
   been the only match of a later row (a pair the walk loses); the result after a row is
   deactivated. Is "the lower index kept" always true, and is no row both `kept` and
   `removed`?
4. **A missed pair, beyond the two known.** Rows the rule's own test calls proportional
   and `duplicateRowPairs()` does not return: anything other than the key's rounding and
   the underflow (the order of the walk, `canPair`, an empty bucket, a hash collision
   handled wrongly, `Int32` columns beyond 2^31, a row with one entry — every singleton
   row of one column is a multiple of every other: are they all paired, and at what
   cost?).
5. **Determinism and cost.** The key must be the same in every process and on every
   platform (no `Hasher`, no dictionary order): read and run twice. The cost: measure
   `duplicateRowPairs()` on a problem with many rows of one key that are pairwise not
   proportional and on one with many singleton rows of one column, against §7.4's
   "O(z + m + n) expected"; say at what size it would hurt a pass. Normalizing the kept
   row again for every comparison: what does it cost on the planted family?
6. **The rest of the package.** The group must change nothing for a caller: the default
   presolve of both engines, the options, the statistics. Confirm that no pass calls the
   new functions and that the three changed files are the only ones (`group.diff`).
7. **The tests.** Find the changes to the four functions that no test notices: the sort,
   the divisor, the number of bits, the ties rule, the mixing (a key that ignores the
   values, or the columns), the tolerance and its side (`min` against `max`), the
   symmetry, the order of the walk, "the first kept row", `canPair`. For the test of step
   5 (`nearDuplicatesAndFixedColumnsDoNotPair`): does each of its three parts fail when
   its claim is broken?

## What to hand back

One report, in plain sentences, as your final message. Lead with the count of findings by
severity (critical, high, medium, low) and one line on whether the group can stand.

- A finding: what is wrong, where (file and function), a smallest example with its numbers
  as you measured them, and a Swift Testing test that fails on the code as it stands and
  says what should hold. Put each test in `findings/` as a file that compiles inside
  `pkg/Tests/ZTronLPCoreTests`, and say so. No locks, no `Thread.sleep`, no
  `@unchecked Sendable` in a test (the repository's lint refuses them).
- A gap in the tests: the change to the code that no test notices (a diff in `mutants/`,
  made with `diff -u` of the one file, so that `patch <file> < diff` applies it), and a
  test that passes on the code and fails on that change, with both runs in a log in
  `logs/`.
- A confirmation: what you checked and found right, and by which run or reading. Say
  "read, not run" where that is the case.
- Severity by consequence. This group returns pairs and removes nothing, so judge by what
  the pair would do in the merge the design describes: a pair that is not a duplicate, or
  a wrong ratio, returned as one is critical; a result that differs between runs, or a
  cost that breaks the promise of §7.4 on ordinary data, is high; a missed pair or a
  weakness that needs constructed data is medium; wording is low. Do not raise a severity
  to make a point and do not lower one to be kind.
- Say what you did not check. Leave `pkg/Sources` as you found it when you end (restore
  every mutant).

Aim for 20 minutes; stop at 30 and report what you have. Do not repair anything: findings
and tests only. Your final message is the report itself; a report file may not survive.
