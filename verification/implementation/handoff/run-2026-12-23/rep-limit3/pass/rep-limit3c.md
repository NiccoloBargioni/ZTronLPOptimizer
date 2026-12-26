# Brief: second part of the pass rep-limit3 (the same agent, resumed)

Your kit `REP-3b` was audited by the session (source read line by line, the Lean file
compiled without a warning or an error), proven in the second lane and is in the
repository. This is the continuation. `RULES-repair.md` and `rep-limit3.md` stay part of
it, with these changes:

- PKG, S, the lock name and the clock time to hand back by are in the message that
  resumed you. `S/base` is the repository's state at that minute: your kit `REP-3b` is in
  it. Your old folder (`…/rep-limit3`) stays as it is, for its logs and scripts; write
  nothing new into it.
- At most 5 builds for piece A and 4 for piece B, the proof builds included. Everything
  that compiles or tests goes inside the lock, the measurement runner too (in your first
  part one module was "compiled apart": if that was outside the lock, do not do it
  again).
- Two pieces, **in this order, each a kit of its own** (`S/kits/REP-3c`, then
  `S/kits/REP-3d` on top of it), each with its own proof and its own section of
  `S/authors/report.md`. **Write the kit and the report section of piece A before you
  start piece B.** If the time does not reach for B, hand back A alone and say how far B
  is.

## Piece A: the step after a claim that nothing proves (kit REP-3c)

Your `S/authors/unproven-claims.diff` of the first part (in the old folder), as a kit:

1. `Simplex.pastTheCertificate` also looks at an answer that ended in the failure
   `Simplex.uncertifiedInfeasibility` ("infeasibility was concluded, but no dual ray
   proves it"). What the run ends at is taken as in `REP-3b` for "optimal" and
   "unbounded" (the basis holds with no tolerance; a whole ray), and "infeasible" only by
   a whole proof (`provesWithNothingLeftOut` on the bounds that the rows show). In every
   other case the answer is the failure it was, with the same status text, word for word
   (tests and callers compare that text).
2. Its own warnings: the three texts of `REP-3b` speak of a certificate that leaves a
   column out, and here there is none. Say what happened in the words of the others.
3. Measure again with the kit built, inside the lock: the 32,790 solves of the families,
   the 1,600 of the near multiples (`SeededNearMultiples`, both methods and the interior
   point), and the 80,000 further nearly parallel ones. Every status that moves is judged
   in exact arithmetic (`exactlp.py`, never the package's answer). The counts of failures
   by family and method, before and after. No "optimal" may change, nothing may become a
   failure, and a failure may become "infeasible" only where exact arithmetic says so.
4. Pins that move are measurements: read them again with the old value kept in a comment
   (`onTheSeededNearMultiplesTheDefaultAnswersAsWithoutPresolve` in both targets, 75, 72
   and 21 today; the counts in your `LeftOutColumnsFamiliesTests`; any other that the
   whole lists show).
5. The finding test of this piece exists and must turn green unedited:
   `RepairPRE15SimplexFindingTests.aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered`
   (both methods). Add tests of your own for the new path: a failure that becomes the
   optimum, one that becomes "infeasible" by a whole proof, one that stays the failure
   word for word, and that healthy input is not touched.
6. One more test file, bare and red, for what the first part left: the 17 models of the
   1,500 that have a point (or are unbounded) in exact arithmetic and are still called
   infeasible (60, 146, 157, 176, 388, 474, 614, 730, 846, 923, 941, 1073, 1211, 1218,
   1287, 1300, 1414), in a suite of its own, with the nearest point's size in the comment.
   The session grades them medium: HiGHS 1.16.1 says "Infeasible" on 16 of them and
   "Unbounded" on 474. If piece A reaches some of them, leave those out and say which.
7. Proof as in the rules: the finding test red on `S/base` and green on the kit; the
   extension taken out and red again; the whole simplex target, the whole interior-point
   target and the search filter of `rep-limit3.md` before and after, name by name; netlib
   before and after.

No Lean is needed if nothing of the mathematics is new (a whole proof is
`certificate_proves`); say so in one line, or write the file if something is.

## Piece B: the point that comes with "unbounded" (kit REP-3d)

Your finding `UnboundedAnswerPointFindingTests/anUnboundedAnswerHasAPointThatTheCheckerAccepts`
(models 330 and 756). **The session grades it high**: the default `Simplex()` gives an
"unbounded" whose point its own checker refuses, without a word, where exact arithmetic
and HiGHS say "infeasible"; the same defect on an optimum was high and was repaired
(`withinTheCheck`, §13.17 items 99 and 102), and in the search an "unbounded" by a point
that is none was high too (item 105). The owner's rule for high findings applies:
repaired and proven.

1. Measure first: on all your families, both methods, presolve on and off, how many
   "unbounded" answers come with a point that misses the checker's limit
   (`missByTheCheck` above 1), by how much, what exact arithmetic says of each model, and
   whether the checker accepts a point of it at all (exact arithmetic on the problem with
   every bound moved out by what the checker allows, `withEveryBoundMovedOut`).
2. The way to try first is the one that an optimum already has: the loop of
   `Simplex.withinTheCheck` for an answer that is "unbounded" (a run without scaling from
   the basis of the answer; where it ends in a certificate, the sides moved out by the
   share that undoes it). Take from it
   - "unbounded" at a point that the checker accepts, with a ray that proves it as the
     first one did (a ray that passes at the tolerance, or a whole ray);
   - "infeasible" only where it is proved that the checker accepts no point
     (`proofThatNonePasses`), as item 102 does for an optimum;
   - otherwise the answer as it was, with a warning that names the miss.
   No status becomes a failure; a healthy "unbounded" keeps its status, its point and its
   ray, and is not solved again (the trigger is the miss above 1 alone).
3. On 330 and 756 the checker accepts points (the nearest at 0.82 and 0.92 of its
   allowance, your numbers), so "unbounded" at such a point is the expected answer there,
   and the finding test is green by it. If the run cannot find such a point there, say
   what it finds; do not widen a tolerance to get it.
4. Cost on healthy input, measured: how many solves of the families run the loop, the
   iterations before and after, and that no answer moves but those of the list of step 1.
5. Proof as in the rules: the finding test red on `S/base` (which has REP-3c in it for
   this piece: take the before-lists after piece A) and green on the kit, unedited; the
   fix taken out and red again; the same whole lists; a seeded test that stays (on the
   families, no "unbounded" of `Simplex()` comes with a point that the checker refuses,
   or the count that is left, pinned, with its seeds).

Files you may change: `Sources/ZTronLPSimplex/*` and test files, as before. Not
`Sources/ZTronLPCore/*`.

## What the session will not take

- A kit that turns an answer into a failure, or that changes an "optimal".
- A kit with a high finding of its own that is not repaired in it.
- An "infeasible" that exact arithmetic does not have, on any model of the families.

Your final message: at most 45 lines, in the form the rules give, piece A first.
