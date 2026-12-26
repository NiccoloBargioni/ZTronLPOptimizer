# Brief: code review of group CRA-01 (a penalty crash for the primal simplex: the sweeps), the whole group

You are the reviewer the specification names for this group (row CRA-01.7: "Opus 5.5 ·
high, the whole group"). You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it may move on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/cra01/review`.

- `REVIEW/tree/`: a frozen copy of the package after step 7, with a warm debug build.
  `cd REVIEW/tree && swift test --filter ZTronLPSimplexTests.PenaltyCrashTests`. Read and
  build here (the whole Simplex target is slow: run suites by filter). To run a mutant
  you may edit a file under `REVIEW/tree/Sources`; put every source file back byte for
  byte (originals in `REVIEW/scratch/`, `cmp` at the end; say so in the report). One
  build at a time; other agents build other copies.
- `REVIEW/group.diff`: the group's whole diff (a new source file, a new test file, five
  constants appended to the Simplex target's `Constants.swift`).
- `REVIEW/spec.md`: the rows of CRA-01 and CRA-02 (the group that will hand the point to
  the primal simplex) and design §5.15.
- `REVIEW/authors/`: the briefs and reports of steps 1 to 6 (`report-cra01.md`: 7 open
  choices) and of step 7 (`report-cra01.7.md` if there; its result is in the last
  section below).
- `REVIEW/lean/`: `PenaltyCrash.lean` (compiled) and its `REPORT.md`: while no row changes
  side the change of h along a column is `g·t + H·t²/2`; the Newton step, a clipped step
  and the half step do not raise that model; **three examples where a step raises the
  true h** (a row that held is violated after the move; a violated row crosses its
  range), so "h never rises" holds only because a move is measured and undone; "half
  once, then drop" can leave a column where a smaller step would lower h; the pass
  counts (1, 3 or 4 per move, not counting the pass that reads the column).

## What was built

The internal `struct PenaltyCrash` (`Sources/ZTronLPSimplex/PenaltyCrash.swift`):
`init(lp:)` (start at the bound nearer zero), `residual`, `value()` (h, compensated),
`proposedStep` (g, H, the clipped Newton step, or the bound the cost prefers when H = 0),
`moveColumn` (apply, measure the true change of h, undo and try half once, else drop),
`sweep(gate:)`, `run(gate:)` (6 rounds of 5 sweeps; after each round `λ += r/μ`,
`μ /= 10`). Nothing calls it: CRA-02 will.

## Judge first

1. **h never rises beyond the allowance, and the bookkeeping is true.** On LPs of your
   own (seeded; with free columns, range rows, equality rows, infinite ends, a column
   with no row, a row with no column, large and tiny costs, bounds of width 0): after
   every `moveColumn`, `value()` recomputed from scratch is not above the value before by
   more than the row's allowance; `activity` equals `lp.rowActivity(x)` (to what
   tolerance, and exactly after an undo?); `x` stays inside the box (exactly); the
   running value the author keeps (open choice 3, with `resetRunningValue()`) stays
   equal to `value()`: can it drift, and can a drift make a rising move pass or a
   falling one be refused? What happens when a caller changes λ or μ and forgets the
   reset (the member is not in the rows)?
2. **The measured change is the true one:** the author's formula for a row's change,
   `(r′ − r)·(λ + (r′ + r)/2μ)`: verify it algebraically against φ = λ·r + r²/(2μ) for a
   row that changes side, leaves or enters its range (it should be exact for every
   case), and in doubles on rows where r′ − r cancels badly (activities near 1e15 with a
   residual near 1): how far can the measured change be from the true one, against the
   allowance 1e-12·(1 + |h|)?
3. **Non-finite and extreme data:** an LP with an infinite cost cannot come in, but a
   bound of ±1e30, a coefficient of 1e-300 (H underflows to 0 with a violated row: which
   branch runs, is a step of −g/0 possible?), a column whose step overflows, μ after six
   divisions on ‖c‖∞ = 1e300 or 1e-300: no NaN in `x`, no trap, the point inside the box.
   A NaN in `x` handed to the primal simplex later would be high.
4. **The open choices** (1 to 7), each in a line, sound or not, and what the other
   reading costs: above all 1 (the start at the nearer bound even when 0 is inside),
   2 (`work` counts only the passes that write: real passes are 2, 4 or 5 per column, so
   the rows' "about 30·nnz … 120·nnz at most" is met only by not counting the read: is
   §5.15's sentence then true of the code?), 5 (the multiplier update after the last
   round), 6 (H = 0 with an infinite preferred bound stays).
5. **Cancellation and limits:** the gate is asked once per sweep: how long is a sweep on
   a large LP (time one in debug at about 1 million nonzeros), i.e. by how much can a
   time limit be missed; rule L1 of the package (limits honoured within a bounded work
   amount): met?
6. **Step 7 and determinism:** bit-for-bit under threads; the feasibility count against
   the row's 45 of 50 (see the last section).

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user once
CRA-02 calls this code (`CrashKind.penalty` is not a default: §5.15): a NaN, a point
outside the box, a trap or a call that does not return on a healthy LP is high; h
rising beyond the allowance, or a time limit missed by more than a bounded amount, is
medium; a false sentence in a doc comment or a row not met as worded is medium; the
rest low.

Mutants: name the one-line changes the group's tests let pass and run those you can (the
sign of g; H without 1/μ; the clip to the wrong bound; the undo that restores x but not
the activity; the half step taken without a second measurement; the multiplier update
with the new μ; `work` counted twice; the gate checked after the first move).

## What you hand back

1. **Tests, in the frozen tree** (they will be copied into the checkout as they are):
   `REVIEW/tree/Tests/ZTronLPSimplexTests/ReviewCRA01Tests.swift` with two suites:
   `ReviewCRA01FindingTests` (one bare failing test per finding, red on the tree as it is,
   with a comment that says what fails and by how much; a wording finding gets a test that
   reads the source file and fails while the stale sentence is there) and
   `ReviewCRA01ConfirmationTests` (a green test for each thing you checked and found sound
   that the group's tests do not already pin, and for each surviving mutant a test that
   kills it). Run both; keep the output in `REVIEW/review.log`. Under a minute in debug in
   all.
2. **`REVIEW/report.md`**: findings first, the most serious first, each with a grade, the
   file and line, what happens with the numbers, how you know (ran it / read it), the
   smallest repair you would make, and the name of its test; then the judge-first points;
   then what you checked and found sound, with what you ran; then the mutants table; then
   plainly what you did not check.
3. **Your final message: at most 45 lines**: one line per finding (grade, where, what, its
   test), one line per judge-first point, the counts of your test file, what you did not
   check. No padding: no finding is an answer too.



## Added when the brief was handed over (this holds where it differs from the text above)

- Step 7 (Sonnet 5.5 · high; 3 tests, the suite has 17): bit for bit on 50 of 50 in two
  runs and under 8 tasks at once. **Feasibility in release: 46 of 50 within the row's
  bound (the row asks 45: met by one)**; the four over it are over by 5 % to 61 % of
  the allowed amount (index 27, range rows, 48 × 55: 0.584 against 0.364; index 29,
  maximize, 51 × 49: 0.446 against 0.389; index 40: 0.740 against 0.702; index 41:
  0.548 against 0.369); median ratio 0.00078; work over nonzeros 49.3. Debug: 10 of 10.
  Judge (point 6): is the count robust (another seed of the same generator: how many of
  50 for seeds 1 to 10? a row met by one on one seed is a number to report, with the
  spread), and what holds the four back (the dropped half steps of the proofs' example
  (b)? the schedule's μ?): say it, repair nothing.
- The author's design points: the allowance lets k kept moves raise h by k·1e-12·(1 + B);
  "half once, then drop" leaves a column at 0 where x = 1 would lower h (pinned by a
  test); the gate is asked once per sweep (up to 5 passes over the matrix). A comment
  of a step-2 test names residuals "1e8, 1, −1e8" where the test has 2²⁷, 1, 2²⁷ (the
  author's own note: a wording finding for your suite if you confirm it).
- No failing name in the suite before you; no finding file of the author.
- Your test file is `tree/Tests/ZTronLPSimplexTests/ReviewCRA01Tests.swift` (suites
  `ReviewCRA01FindingTests`, red, one test per finding, and `ReviewCRA01ConfirmationTests`,
  green).
