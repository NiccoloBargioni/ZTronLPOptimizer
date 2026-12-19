# Group PRE-20: interior-point round trips (2026-12-14, from 22:46)

The owner's word: **"Pre-20"**, to "Should I go on to PRE-20 now?". It covers group PRE-20
(four steps, tests only, and the review its row names). It is not a word on any open
finding.

No arithmetic in this group (tests of the solver from outside): no exact arithmetic, no
Lean.

## Before the build: the rows' claims, probed (22:47 to 22:50, a scratch copy, debug build)

`probe-before-the-brief.txt` (three probes).

- On the family of 300 (seeds 0 to 311, 12 passed over): `InteriorPoint()` is optimal on
  all, with and without presolve; no "did not converge" warning; 12 second solves without
  presolve; its objective and the dual simplex's differ by at most 2.8e-14; presolve on and
  off by at most 1.7e-14; the point of the solve with presolve violates the model as given
  by at most 2.3e-13. **Rows 20.1, 20.2 and 20.4 hold as written.**
- **Row 20.3's premise does not hold on the family.** The two engines' points agree to
  1e-6 on 106 of the 300; each equals the generator's known point on 14. On the family's
  bases without plants: 113 agree, 43 equal the known point. `ConstructedOptions` has no
  switch for a unique optimum: without `degenerate` the generator's pair is strictly
  complementary, but the point is unique only when the active rows determine the columns
  strictly between their bounds, and the family's bases are wide (8 to 16 rows, 20 to 32
  columns). A planted `duplicateProportional` column also breaks it (on tall bases with
  that one kind planted, the known point is returned on 1 of 100).
- **My choice for step 3, not the owner's:** instances of its own. Bases of 30 to 38 rows
  and 14 to 20 columns at density 0.5 with `degenerate` off, six planted rows of every
  kind, twelve planted columns of every kind but `duplicateProportional`. Measured on
  seeds 0 to 299: both engines within 6.4e-14 of the known point on all 300; the presolve
  removes something, with rules beyond v0.1, on all 300. (`duplicateDominated` could be
  planted on 238 of the 300; every other kind on all.)
- **A second choice of mine:** the family's builder is copied into the new test file. The
  group's note says "into this target's `Support`"; the target has no support file, and
  the row's file list names the test file only.

## The steps

One author for the four steps, as the rows name (Sonnet 5.5 at medium effort; 80,921
tokens; about 2 minutes on its own clock, every step under a minute). Built in
`/private/tmp/claude-501/s/665872153694/scratchpad/pre20` (`brief.md` here is its brief),
kits in `kits/` (one file each, additions only from kit to kit). Applied through the
journal, each with its filter run on the checkout (`filter-checkout-20.k.log`): 8 s, 6 s,
7 s, 36 s.

One new file, `Tests/ZTronLPInteriorPointTests/PresolveRoundTripTests.swift` (suite
`InteriorPointPresolveRoundTripTests`); no source change; no existing test edited. Printed
on the checkout:

- `PRE-20.1 interior point: 60 instances, optimal 60, did not converge warnings 0, second solves without presolve 5`
- `PRE-20.2 objective: 60 instances, largest relative difference 5.5e-15`
- `PRE-20.3 unique optima: 60 instances, largest difference between the engines 4.2e-14, from the known point: interior point 4.0e-14, simplex 3.9e-14, presolve removed something on 60`
- `PRE-20.4 presolve on and off: 60 instances, largest relative difference 1.1e-14, largest violation 1.4e-14, presolve removed something on 60, second solves without presolve 5`
- The whole interior-point target: 117 tests, the 6 failing names it had.

## What to know

- The counts of 300 belong to a release build, and no release build was run by the
  author. My probes cover the 300 of the family and seeds 0 to 299 of step 3's recipe in a
  debug build.
- On 5 of the 60 family instances the answer comes from a second solve without presolve.

## The whole suite with the four steps (23:02)

`whole-suite-checkout-pre20.log` (432 s, the reviewer's build beside it): **192 failing
names**, the same as before the group; none new; 125 known issues.

## The group's review (Opus 5.5 at medium effort, 22:55 to 23:08, 115,921 tokens)

**No wrong answer of the solver; 0 critical, 1 high, 1 low; 1 gap closed; nothing
repaired.** Report (written by the session from the reviewer's final message):
`handoff/review-pre20/group/report.md`. Its three test files are filed in the checkout as
delivered and rerun there: 7 tests, the finding red (5 issues), 6 green. Journal: 2
findings, 0 fixed. Specification §13.17 item 41.

- **High, against my choice for step 3:** on 12 of the 300 seeds of the recipe (3, 6, 36,
  37, 42 among the 60 of a debug build) the optimum is not unique. A planted `dominated`
  column with reduced cost 0 under the known duals can move by 0.25 to 1.5 over the
  optimal face. The step's test passes there because the presolve fixes that column in
  both engines; without presolve the engines do not return the known point on those
  seeds. The comment's "shows the optimum is the unique one" is false there.
  **The mistake was in my probes:** they asked both engines with the presolve on.
  Offered, not done: keep an instance only where a check without the presolve finds the
  optimum unique (the reviewer's passes on the other 288), or leave `dominated` out too;
  and correct the comment.
- **Low:** answers from a second solve without presolve count as round trips (5 of 60).
- **Closed by a green test:** no test of the group read the duals (a wrong dual of a
  forcing row or a singleton row passed all four).
- **Confirmed:** the counts of 300 in a debug build; the copied builder line for line;
  the round trip without crossover (inside the tolerances by a factor of about 10).

## The final state (23:15)

- Whole suite on the checkout with the review's tests, nothing building beside it
  (`whole-suite-checkout-final.log`, 350 s, as before the group): **193 failing names** =
  the 192 + the review's finding test; 125 known issues. The interior-point target: 113
  tests in 19.0 s before the group, 120 tests in 20.6 s now.
- `bash Scripts/lint.sh`: its two older lines. Specification lint and `--check-order`:
  pass. `step.py status`: 260 of 952. Nothing committed.
- **Gate G3 (LP presolve) cannot start:** it needs gate G0, which has not been run
  (`Scripts/gate.sh` does not exist). The next group of the lane is PRE-21 (bound
  tightening by activity on mixed-integer models: sources, and arithmetic, so the Lean
  rule applies). The review of PRE-18 noted that the infeasible plant of PRE-18.1 survives
  the presolve only while that rule is not among the defaults.
- Costs: 22:46 to 23:16 without a stop to ask. Sub-agents: 196,842 tokens (80,921 the
  author of the four steps; 115,921 the review). Two whole-suite runs (432 s, 350 s). No
  step over its 8 minutes.

