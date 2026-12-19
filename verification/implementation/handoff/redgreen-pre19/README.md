# Group PRE-19: simplex round trips and the zero-pivot basis (2026-12-14, from 22:05)

The owner's word: **"Go PRE-19"**, to "Should I go on to PRE-19 now?". It covers group
PRE-19 (six steps, tests only, and the review its row names). It is not a word on any open
finding.

No arithmetic in this group (tests of the solver from outside): no exact arithmetic, no
Lean.

## Before the build: the rows' claims, probed (22:06, a scratch copy, debug build)

`probe-before-the-brief.txt`. On the instances of PRE-17.3 (every plant at once), seeds 0
to 299, both methods: presolve on and off give the same status (optimal), objectives equal
to 4.3e-14 relative, and the basis of the solve with presolve starts a solve without
presolve that is optimal in 0 iterations, on every one. The 13 netlib instances and the 16
Hilbert models: the same (Hilbert: difference exactly 0). **Nothing fails.**

One premise of row 19.1 does not hold as written: not every instance can carry every kind.
11 of the 300 seeds lack one or two (14 kinds missing in all: 1 `dominated`, 8
`duplicateDominated`, 5 `duplicateProportional`). The family therefore keeps the first
`count` seeds whose instance lists every kind (in the brief; written into the row).
**A count of mine that was wrong:** the probe counted missing kinds, and the brief and the
row first said "14 seeds". The review found it (the builder passes over 11); corrected
here and in the row.

## The steps

One author for the six steps, as the rows name (Sonnet 5.5 at medium effort; 78,289
tokens; about 3.5 minutes on its own clock, every step under a minute). Built in
`/private/tmp/claude-501/s/665872153694/scratchpad/pre19` (`brief.md` here is its brief),
kits in `kits/` (one file each, each kit the file after its step; additions only from kit
to kit). Applied through the journal, each with the filter run on the checkout
(`filter-checkout-19.k.log`): 10 s, 8 s, 8 s, 8 s, 23 s, 23 s.

One new file, `Tests/ZTronLPSimplexTests/PresolveRoundTripTests.swift`; no source change;
no existing test edited. Printed on the checkout:

- `PRE-19.1 family: 60 instances, seeds 0 to 60, passed over 1: [12]`
- `PRE-19.2 dual: 60 instances, largest relative difference 6.9e-15, presolve removed something on 60, second solves without presolve 5`
- `PRE-19.3 primal: 60 instances, largest relative difference 3.5e-15, presolve removed something on 60, second solves without presolve 5`
- `PRE-19.4 dual` and `primal: asked 60, second solves 5, asked of answers without one 55, most iterations 0`
- `PRE-19.5 netlib: 26 solves of 13 instances, largest relative difference 7.7e-16, presolve removed something on 26 of them, second solves 0, most iterations from the postsolved basis 0`
- `PRE-19.6 hilbert: 16 models, 32 comparisons, largest relative difference 0.0, presolve removed something on 0 of 16`

## What to know

- **The Hilbert test (19.6) says little about the presolve:** the presolve removes nothing
  on any of the 16 models, so the two solves run the same model. The family is the row's.
- **The family of 300 is compiled for a release build only**, and no release build was
  run by the author. The session's probe covers seeds 0 to 299 in a debug build.
- On 5 of the 60 instances the answer comes from a second solve without presolve; there
  the oracle holds trivially. The test of 19.4 counts them (55 of 60 are answers the
  postsolve built) and asserts at least one per method.
- The design's line "expanded primal feasible, expanded duals feasible and complementary"
  is not in these rows and is not tested here (the Core tests of the rules test it).

## The whole suite with the six steps (22:21)

`whole-suite-checkout-pre19.log` (405 s, the reviewer's build beside it): **190 failing
names**: the 189 of the last run and `theCertificateSolveKeepsTheTimeLimitOfTheFirst`, the
finding test of PRE-18 that had passed there under load and has a small model since (the
190 that were to be expected). None from this group. 125 known issues.

## The group's review (Opus 5.5 at medium effort, 22:14 to 22:24, 138,251 tokens)

**No wrong answer; 0 critical, 1 high, 1 medium, 1 low; 3 gaps closed; nothing repaired.**
Report (written by the session from the reviewer's final message):
`handoff/review-pre19/group/report.md`. Its five test files are filed in the checkout as
delivered and rerun there: 16 tests, the two findings red, 14 green. Journal: 3 findings,
0 fixed. Specification §13.17 item 40.

- **High by the reviewer's scale, and the row as written:** the Hilbert test of 19.6
  cannot fail on the presolve's account (the presolve removes nothing on the 16 models).
  A version on planted Hilbert bases is kept green beside it. Offered, not done: make that
  the row's family.
- **Medium:** on four of the 60 instances (seeds 2, 41, 52, 53) a listed plant's rule
  never fires under the default presolve. Why has not been looked into.
- **Low:** the count of seeds in my brief (see above).
- **Closed by green tests:** the expanded duals (a wrong dual of a removed row passed all
  six tests of the group); the postsolved basis checked as a basis (the oracle alone does
  not see one basic too few: the loader of a starting basis fills it up); each default
  rule fires somewhere in the family.
- **Confirmed:** the family of 300 in a debug build; seeds 300 to 419; one kind at a time;
  netlib under other scalings; planted Hilbert bases. All agree, 0 iterations.

## The final state (22:32)

- Whole suite on the checkout with the review's tests, nothing building beside it
  (`whole-suite-checkout-final.log`, 349 s): **192 failing names** = the 190 + the two
  finding tests of this review; 125 known issues.
- Cost of the group's and the review's tests: the simplex target 51 s before, 64 s now;
  the whole suite 333 s before, 349 s now. The two netlib round trips take about a minute
  each inside the whole suite (15 s and 13 s alone).
- `bash Scripts/lint.sh`: its two older lines. Specification lint and `--check-order`:
  pass. `step.py status`: 256 of 952. Nothing committed.
- Costs: 22:05 to 22:33 without a stop to ask. Sub-agents: 216,540 tokens (78,289 the
  author of the six steps; 138,251 the review). Two whole-suite runs (405 s, 349 s). No
  step over its 8 minutes.

