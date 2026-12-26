# Repair pass rep-limit3, third part (written by the session, 2026-12-25, 10:25 UTC)

**HAND BACK BY 12:40 UTC** with whatever is finished.

Same PKG, same S (`N/rep-limit3c`), same lock name, same rules (`N/briefs/RULES-repair.md`). Nothing goes into the
repository. The owner's words that bind this pass: "High findings must be fixed", "And proven to prevent regression",
"12 running tasks are too many. Run one at a time", and: a safety fix must not refuse a healthy case.

## What the session read and decided

**Piece A (REP-3c): taken as built.** The source was read line by line; nothing to change. The new reading of
`RowSideRoundingTests.thePassDoesNotProveWhatNeitherMethodCould` stays ("infeasible" by a proof with nothing left out is
exact arithmetic's answer and HiGHS's by default). Read the old test again in the kit, do not leave it red:
- its expectation becomes `answer.status == .infeasible`, with `Simplex.claimIsWithinRoundingWarning` and
  `Simplex.proofPastTheClaimWarning` both among the warnings;
- the old expectation (`answer.status != .infeasible`; the solve ended in the failure `uncertifiedInfeasibility`) and the
  two sentences of the comment that said so stay in a comment dated 2026-12-25, with "§13.17 item 108" and the twin's name;
- the test keeps its name: the pass still does not prove it, the run past the claim does.

**Piece B (REP-3d): not taken as built.** Your own logs say why (`B-ways.txt` crossed with `B-exact.txt`):
- of the 151 solves whose "unbounded" came with a refused point, 105 have a ray with no whole ray near it;
- of the 43 models, 20 have an optimum over the points that the checker accepts (14 are infeasible as given: 756, 2238,
  3455, 4286, 6680, 6898, 7038, 7470, 7830, 12782, 14089, 14343, 20726, 20888; 6 have an optimum as given: 2851, 9417,
  9804, 13004, 13064, 18960). "Unbounded" is wrong on these in both readings.
- REP-3d hands 54 of those solves a point that the checker accepts and keeps the first ray. Before the kit the checker
  refused these answers; with it the checker accepts a wrong "unbounded". The brief asked for "a proving ray"; a ray that
  holds within a tolerance proves nothing here. Where a whole ray exists (46 solves), no model has an optimum in either
  reading: that is the condition that separates.

## Piece B, second cycle (the last one for this finding): kit `REP-3e` = REP-3c + the test read again + this

The trigger stays: an "unbounded" whose point the checker refuses (`missByTheCheck` above 1), nothing else. What the
step may return:

- R1. "Unbounded" at a point that the checker accepts ONLY with a ray that holds with no tolerance
  (`CompiledLP.wholeRay(near:)`, of the answer's ray or of a later run's). The answer carries that whole ray.
- R2. "Optimal" ONLY at a point that the checker accepts, from a basis that holds with no tolerance
  (`holdsWithNoTolerance(_:on:isOptimal:)`) on the problem that the run with the costs solved: the problem as given, or
  the one with every bound moved out by a share below the limit. The warning names the share. The solve's own measure
  has nothing against it (`ownViolation`), as in `pastTheCertificate`.
- R3. "Infeasible" only by `proofThatNonePasses` with `exactZeros`, as built.
- R4. In every other case the answer AS IT WAS: status, the refused point, the ray. One warning that names the miss, says
  how the runs ended, and ends in "the answer is as it was, and is not proved". The refused point is not replaced: the
  checker has to keep refusing what is not proved.
- R5. No status becomes a failure. No "optimal" changes. An "unbounded" whose point the checker accepts is not touched
  and nothing is solved again for it.

How you get there is yours (your measurement suggests: the point without costs as built, then from that basis on with the
costs at 1e-9). Keep `checkedRuns`-like limits: a bounded number of runs of at most 500 iterations.

Measure, inside the lock, on the same 114,390 solves and the planted models: how each of the 151 (and 190) ends, and
every moved answer judged in exact arithmetic in both readings (as given; over the points that the checker accepts). No
answer that the step gives may be wrong in both. Iterations before and after. State what is left "not proved" by class.

Tests: `anUnboundedAnswerHasAPointThatTheCheckerAccepts` has to turn green unedited in its body (330 by R1; 756 by R2 if
the run reaches it; if 756 stays, say so first in the report and do not bend anything). You may correct the one sentence
of its comment that is wrong on 756, comment only, and say so. The family test with its fault corrected
(`further-models-test.diff`), pins read again with old values kept, one bare red test file for the models left not proved
(status wrong in both readings), with HiGHS 1.16.1's default call per model in its comment (run HiGHS only after `cd`
into your scratch folder). Proof as in the rules: finding test red before, green after; the entry taken out: red again;
names before and after for the simplex target, the interior-point target, your search filter and netlib. At most 4 builds.

## A measurement beside it (no repair in this pass)

`logs/B-auto-B.txt` has model 1254: the default says "unbounded" at a point with miss 0.0, no warning, and you found
that it has an optimum in exact arithmetic. So the same wrong status exists where the point is accepted, and the step
never looks. Measure on the 1,500 nearly parallel models, default `Simplex()`, both methods: for every "unbounded"
answer (93 and 92 by the pins) the exact status as given and over the accepted points, the miss, whether a whole ray is
near the answer's ray, and HiGHS's default call. A table by class in the report, and one bare red test file
(`UnboundedByAToleranceRayFindingTests`, simplex tests) that names the models where the point is accepted and the
model is unbounded in neither reading, HiGHS's call per model in the comment. Also one number for the healthy families:
of their "unbounded" answers in the 34,390 solves, how many have a whole ray near the answer's (the cost of a wider
trigger, should the owner want one). If this takes more than 15 minutes, hand back what you have.

## Piece C: the interior point's "unbounded" (your finding 2): kit `REP-3f` = REP-3e + this

Graded high by the session, as the simplex twin (a wrong status in the default above 4,000 rows). Repair it by the same
step, with the rules R1 to R5 (your offered patch sends the answer through `Simplex.withinTheCheck`: fine, with the
second cycle's step behind it). `UnboundedAnswerPointInteriorFindingTests` has to turn green unedited. Add one test
through `Automatic()` on planted models beside 4,001 healthy rows if one such solve is under 10 s, otherwise say what it
costs and leave it as a recorded probe. Measure the 4,608 solves before and after, every moved answer judged in exact
arithmetic in both readings; the cost on an answer whose point is accepted (it has to be one pass over the matrix).
Proof as in the rules, the fix taken out: red again. At most 3 builds. Files outside `ZTronLPSimplex` and
`ZTronLPInteriorPoint` are not touched; nothing in `Sources/ZTronLPCore`.

## Hand back

Kits `S/kits/REP-3e` and `S/kits/REP-3f` with `files.txt` and `time.txt`; report `S/authors/report-2.md`, at most 150
lines, "say first" on top; PKG left with the last kit's sources and built. If the time is up, hand back what is finished
and say what is not: a finished REP-3e without REP-3f is worth more than two half kits.

What the session will not take: a kit that turns an answer into a failure, changes an "optimal", gives an answer that is
wrong in both readings, or lets the checker accept an "unbounded" that nothing proves.
