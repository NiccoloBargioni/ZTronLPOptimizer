# Review of group PRE-19: simplex round trips and the zero-pivot basis (specification v0.2 §10)

You are the reviewer the row names for this group (Opus 5.5 at medium effort; the whole
group: steps PRE-19.1 to PRE-19.6). The package is a linear and mixed-integer solver in
Swift 6 with Swift Testing. Its presolve removes rows and columns; its postsolve expands the
answer, the basis included. This group is **tests only**: one new file,
`Tests/ZTronLPSimplexTests/PresolveRoundTripTests.swift`, six tests:

- **19.1** `theFamilyIsPlanted`: the family `plantedFamily(count:)` (60 instances in debug,
  300 in release), each with every planted row kind and column kind.
- **19.2, 19.3** `presolveKeepsTheObjectiveDual`, `…Primal`: presolve on and off agree to
  1e-9·max(1, |objective|) on the family.
- **19.4** `thePostsolvedBasisIsOptimalInZeroIterations`: the basis of the solve with
  presolve, given as the start of a solve without presolve, is optimal in 0 iterations.
- **19.5** `netlibRoundTrips`: the same two claims on the 13 netlib instances.
- **19.6** `hilbertRoundTrips`: on and off agree to 1e-6 relative on the Hilbert family.

The steps were built today by the author the rows name (one author, Sonnet 5.5 at medium
effort) in a scratch copy and applied by the session. `authors/` holds what the author
reported, with its doubts: **test those first.** `group.diff` is the whole group (one new
file); `spec.md` has the design's table and the rows as they stand.

## Where you work

Only in this folder: `/private/tmp/claude-501/s/665872153694/scratchpad/pre19/review`.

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
   copy (a basis status, a column's value, a row left out of the basis) and see which test
   turns red, rule by rule where you can in the time. A test that stays green under a
   break is a gap: say which break, and write the test that notices it. Is the oracle
   asked of bases the postsolve really built, or mostly of answers that came from a second
   solve without presolve, or of instances the presolve does not touch?
2. **Each test against its row**: the tolerance and what it is relative to, both methods,
   the family and its size (debug and release), nothing left out, nothing skipped without
   a word, no claim weaker than the row's. Does the family's builder stay the recipe of
   `EveryPlantAtOnceEngineTests`, and does every plant kind in it make its rule fire?
   The family of 300 (the release count) has not been run by anyone: set the count to 300
   in your copy, run the three family tests once, and report (then set it back).
3. **A round trip that fails.** Beyond the family's seeds (higher seeds, larger bases,
   other option mixes, the planted generators with one kind only), the netlib set with
   options other than the default, Hilbert orders the row does not name: does presolve on
   and off disagree anywhere, or does a postsolved basis need iterations? Each such case
   is a finding, with its seed and numbers.
4. **What the comments and printed lines say against what was measured.**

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
  on a time limit uses a model whose solve takes milliseconds.
- Leave `pkg/Sources` as you found it when you end (undo every break). Repair nothing. You
  cannot write a report file: your final message is the whole report (the counts by
  severity, each finding, the gaps, what you confirmed, the files).
