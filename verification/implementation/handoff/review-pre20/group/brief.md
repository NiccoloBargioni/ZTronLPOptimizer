# Review of group PRE-20: interior-point round trips (specification v0.2 §10)

You are the reviewer the row names for this group (Opus 5.5 at medium effort; the whole
group: steps PRE-20.1 to PRE-20.4). The package is a linear and mixed-integer solver in
Swift 6 with Swift Testing. Its presolve removes rows and columns; its postsolve expands the
answer. This group is **tests only**: one new file,
`Tests/ZTronLPInteriorPointTests/PresolveRoundTripTests.swift` (suite
`InteriorPointPresolveRoundTripTests`), four tests:

- **20.1** `theInteriorPointSolvesThePlantedFamily`: `InteriorPoint()` is optimal on the
  family of PRE-19.1 (60 instances in debug, 300 in release; the builder is copied from the
  simplex target's `PresolveRoundTripTests`).
- **20.2** `interiorPointAndSimplexAgreeOnTheObjective`: to 1e-7·max(1, |objective|)
  against `Simplex(.dual)` on the family.
- **20.3** `interiorPointAndSimplexAgreeOnUniqueOptima`: the primal values agree to 1e-6
  where the optimum is unique. **The instances are not the family's**: the session
  measured that on the family the optimum is not unique (the two engines' points agree on
  106 of 300), and chose instances of its own (tall dense bases built strictly
  complementary, planted rows of every kind, planted columns of every kind but
  `duplicateProportional`). Is that choice sound, and is the claim it tests the row's?
- **20.4** `presolveKeepsTheInteriorPointAnswer`: presolve on and off agree to 1e-7
  relative, and the point of the solve with presolve violates the model as given by at
  most 1e-6.

The steps were built today by the author the rows name (one author, Sonnet 5.5 at medium
effort) in a scratch copy and applied by the session. `authors/` holds what the author
reported, with its doubts, and what the session measured before the brief: **test those
first.** `group.diff` is the whole group (one new file); `spec.md` has the design's table
and the rows as they stand.

## Where you work

Only in this folder: `/private/tmp/claude-501/s/665872153694/scratchpad/pre20/review`.

- `pkg/` is a full copy of the package with the group applied. Build, run, change and break
  it as you like; run **one swift command at a time**, each wrapped in `caffeinate -i` (the
  machine sleeps when idle). The first build is a full one (about 100 s). `pkg/.corpora`
  is a link to the project's corpus files: read, never write. Tests that are red on
  purpose (open findings kept as failing tests) are the names in
  `logs/red-before-the-group.txt`. The whole suite takes five to seven minutes: run a
  filter.

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## What to look for

1. **Would these tests notice a broken postsolve?** Break the postsolve of a rule in your
   copy (a column's value, a row's dual, a basis status) and see which test turns red. The
   interior point's light crossover runs a simplex from the expanded point: does it repair
   a wrong expanded point before any of these tests can see it? A test that stays green
   under a break is a gap: say which break, and write the test that notices it.
2. **Each test against its row**: the tolerance and what it is relative to, the family and
   its size (debug and release: run the count of 300 once in your copy and set it back),
   nothing left out, nothing skipped without a word, no claim weaker than the row's. Is the
   copied family builder the same as the simplex target's, line for line?
3. **Step 3's instances.** Is the optimum of each really unique (check it independently of
   the two engines, for example from the known primal and dual: strict complementarity and
   the rank of the active rows over the columns strictly inside)? Does the presolve remove
   something on each, and which rules fire? What does leaving out `duplicateProportional`
   lose, and is there a claim about the family's own instances the step could still make
   (for example, agreement after the duplicated columns are summed)?
4. **A round trip that fails.** Beyond the family's seeds, with `InteriorPoint(crossover:
   .none)`, other scalings, the netlib instances: does presolve on and off disagree
   anywhere beyond the row's tolerances, is any answer not optimal, does any expanded
   point violate the model? Each such case is a finding, with its seed and numbers.
5. **What the comments and printed lines say against what was measured.**

## Budget and what you hand over

About 15 minutes of work; at 25 minutes stop and report what you have (note `date` when
you start). One swift command at a time.

- Findings by severity (critical: a wrong answer of the solver; high: a claim of a row
  that does not hold, or a test that cannot fail; medium; low), each with where, what, the
  model or seed, the numbers measured, and the test. Then gaps (what no test would
  notice), each with its test. Then what you confirmed and how. Then what you did not
  look at.
- `findings/<Name>FindingTests.swift`: each finding as a bare failing test in a suite of
  its own, red on purpose, no repair. `gaps/…GapTests.swift`: green tests that close a gap.
  `confirmations/…Tests.swift`: green tests of what you confirmed, where one is worth
  keeping. Every file compiles and runs in `pkg/` (copy it into `pkg/Tests/<target>/`, say
  the filter, and paste the result lines into `logs/`). In test code: no lock of any kind,
  no `@unchecked Sendable`, no `sleep` (the project's lint refuses them); a test that waits
  on a time limit uses a model whose solve takes milliseconds; a netlib test should stay
  under about 15 s alone.
- Leave `pkg/Sources` as you found it when you end (undo every break). Repair nothing. You
  cannot write a report file: your final message is the whole report (the counts by
  severity, each finding, the gaps, what you confirmed, the files).
