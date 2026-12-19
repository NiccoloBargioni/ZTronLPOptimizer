# Author of PRE-19.1 to 19.6 (Sonnet 5.5, medium): what it reported

All six steps green in about 3.5 minutes; one new file, no source change. Lines printed (the
session's run on the checkout gave the same):

- `PRE-19.1 family: 60 instances, seeds 0 to 60, passed over 1: [12]`
- `PRE-19.2 dual: 60 instances, largest relative difference 6.87e-15, presolve removed something on 60, second solves without presolve 5`
- `PRE-19.3 primal: 60 instances, largest relative difference 3.46e-15, presolve removed something on 60, second solves without presolve 5`
- `PRE-19.4 dual: asked 60, second solves 5, asked of answers without one 55, most iterations 0` (the same for primal)
- `PRE-19.5 netlib: 26 solves of 13 instances, largest relative difference 7.7e-16, presolve removed something on 26 of them, second solves 0 and 0, most iterations from the postsolved basis 0`
- `PRE-19.6 hilbert: 16 models, 32 comparisons, largest relative difference 0.0, presolve removed something on 0 of 16, second solves 0`

How each test was seen red: 19.1 by a family that accepts every seed (seed 12 lacks a
kind); 19.2, 19.3, 19.5 by adding 1e-6 to the objective with presolve; 19.4 by a cold
start instead of the postsolved basis; 19.6 by a shift of 1e-3.

The author's doubts, and what it did not test:
- **The Hilbert models: the presolve removes nothing on any of the 16**, so the test of
  19.6 compares two runs of the same model and says little about the presolve. The family
  is the row's; it was not changed.
- **The release family of 300 was not run** (debug only).
- On 5 of the 60 instances the answer came from a second solve without presolve; there the
  oracle holds trivially (the basis is that run's). The test asserts only that at least
  one answer per method is not such.
- "The presolve removed something" is counted per solve on netlib (26 = 13 × 2).
- The design's line "expanded primal feasible, expanded duals feasible and complementary"
  is not tested here: the rows ask for the objective and the oracle only.
- Status agreement beyond "both optimal" is not tested (every instance is optimal).

What the session measured before the brief (a probe, seeds 0..<300 of the recipe, debug
build): on and off agree to 4.3e-14, the oracle holds on all, 11 second solves; 14 of the
300 seeds lack a kind (1 `dominated`, 8 `duplicateDominated`, 5 `duplicateProportional`).
The family of 300 in a release build takes its seeds beyond 300; those were not probed.
