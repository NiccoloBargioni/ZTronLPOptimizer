# Brief: "unbounded" by a ray that holds within a tolerance only, at a point that the checker accepts (row 19 of the open high findings; the default LP solve; written by the session, 2026-12-25)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is part of this
brief, its last section "Proof against regression" included. Where it describes PKG, read instead: PKG is
the repository's state at the minute you were started (`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started you.
- **Hand back by that clock time with whatever is finished** (the owner's word: a pass must not run for
  hours). At most 4 builds of the package, and one more for the proof run of the rules. Measurement runners
  of your own are compiled apart with `swiftc`, inside the lock.
- No sub-agents. No downloads; never call `lean`, `lake` or `elan`. HiGHS (`/opt/homebrew/bin/highs`,
  1.16.1) only after `cd` into `S/authors/scratch`.

## What the owner has said that binds this repair

- "High findings must be fixed" and "And proven to prevent regression" (2026-12-24).
- A safety fix must not refuse a healthy case; weaken by the measured error (2026-12-03). Here that means:
  **no "unbounded" that is right may change its status or its point**, and what the repair costs on right
  answers (runs, iterations, time, warnings) is measured and reported per family before anything else.
- HiGHS is the reference for a numerical pick (2026-12-14); its calls on these models are in the table
  named below. It has the optimum on none of the 33 by default.

## The finding

`ZTronLPSimplexTests` `UnboundedByAToleranceRayFindingTests/aModelWithAnOptimumIsNotCalledUnbounded` (33
models of the first 1,500 nearly parallel rows; bare, red on all 33; do not edit it). The default `Simplex()`
calls each "unbounded" at a point that the checker of §13.4 accepts, without a warning. None is unbounded,
as given or over the points that the checker accepts: 28 have an optimum as given, 5 have no point as given
and an optimum over the accepted points. The direction crosses a row or a bound by at most 3.6e-10 of its
size, `CompiledLP.rayCheck` lets it pass, and no ray in whole numbers is near it
(`CompiledLP.wholeRay(near:)` is nil). No "unbounded" with such a ray near has an optimum in either reading.

**Graded by the session:** high on 40, 242, 687, 914, 1277 (HiGHS says "Infeasible", which is right as
given; the package is wrong in both readings) and on 1416 (its optimum as given is 7.6 at a point with no
entry above 7.2); medium on the other 27.

Read, in this order:
- `R/SPECIFICATION-v0.2.md` §13.17 items 109 and 110 (grep `^109\. ` and `^110\. `): the step that this
  pass widens, its rules, and what was measured;
- `PKG/Sources/ZTronLPSimplex/Simplex+UnboundedPoint.swift` (all of it) and `withinTheCheck` in
  `Simplex+UnscaledCheck.swift`; `PKG/Sources/ZTronLPCore/Model/ExactRay.swift`;
- the report of the pass before you,
  `/private/tmp/claude-501/s/149215044765/scratchpad/rep-limit3c/authors/report-2.md`, sections "The
  measurement beside it" and "A choice, measured on a copy and not built", and its logs in
  `…/rep-limit3c/logs/`: `C-rays-table.txt` (the 33 models one by one, with HiGHS's call),
  `C-rays-judged.txt`, and **`C-rays-T-judged.txt`: how every "unbounded" of the 1,500 ends with the wider
  trigger, judged in exact arithmetic** (dual: 14 of the 33 get their optimum, among them 40, 242, 687 and
  1416; 19 are left, among them 914 and 1277; 17 right answers are left without a proof too). Its runners
  and scripts are in `…/rep-limit3c/authors/` and `authors/scratch/` (`srcT` is the copy of the sources it
  measured; `exactlp.py` and the judging scripts): read and copy from there, write only in your own S.

## The repair to build

Widen the trigger of `Simplex.unboundedWithinTheCheck`, and nothing else about what it may return:

- T1. An "unbounded" at a point that the checker accepts, beside which a ray in whole numbers is near
  (`wholeRay(near:)` of the answer's ray): **not touched, nothing solved again, no warning.** Its cost is
  the one pass that looks for that ray; measure it.
- T2. An "unbounded" at an accepted point with no such ray: the step goes on from the answer's basis as it
  does today from a found point (the runs with the costs, `behindTheRayPivot`, the shares), and returns
  - "unbounded" only beside a ray in whole numbers of one of those runs, at an accepted point (R1);
  - "optimal" only at a point that the checker accepts, from a basis that holds with no tolerance on the
    problem that the run solved, where the solve's own measure has nothing against it (R2); the warning
    names the share;
  - "infeasible" only by `proofThatNonePasses` with `exactZeros` (R3);
  - in every other case **the answer as it was, status, point, ray and basis**, with one warning that says
    that the ray holds within a tolerance only and that the claim is not proved (R4). Word it so that it
    is true of a right answer too: it is what 17 right answers of the family will carry.
- T3. An "unbounded" at a refused point: as today.
- R5 as before: no status becomes a failure, no "optimal" changes, no new numerical failure; the interior
  point reaches the step through `Simplex.withinTheCheck` already (check that its three ways still do what
  item 110 pins, and that its accepted "unbounded" answers take the same T1/T2).

**Measure before you build the tests** (inside the lock; runners apart), and put the table first in your
report:
1. The 1,500 models, both methods, with and without presolve: every "unbounded" before and after, each
   moved answer judged in exact arithmetic in both readings. No answer that the step gives may be wrong in
   both. It should reproduce `C-rays-T-judged.txt`; say where it does not.
2. The 34,390 solves of the healthy families and the 80,000 further ones of the pass before you (its
   runner and its lists of before are in its folder): every line that moves, judged. Iterations before and
   after.
3. Healthy unbounded models, **the cost on right answers**: the 1,000 generated ones of the pass before
   you (seed 20261225), and a family of your own of at least 500 unbounded models whose coefficients are
   typed in decimals (tenths and hundredths), where a ray in whole numbers is rarely near. For each
   family: how many answers take T2, how many end with the warning of R4 though they are right, the
   iterations and the processor time before and after, the largest single solve. **If more than a third
   of the right answers of the decimal family end with that warning, look for a cheaper proof first and
   say what you tried** (for example: the answer's own ray decided in exact arithmetic where every row it
   meets is an inequality that it leaves strictly inside; you may not edit `Sources/ZTronLPCore`, so a
   helper of that kind lives in the simplex target). Build the trigger all the same and report the number.
4. The interior point on the 1,500 (default): its 20 wrong ones of the 33 before and after.

## Tests

- The finding's test stays as it is. It will be green on the models that get their optimum and red on the
  ones that are left: say the counts by method. Do not split or edit it.
- Your own, in new files: (1) by model, the optima that the step now gives on the 33, each against the
  exact optimum of the problem that was solved (the share in the comment); (2) every one of the 33 is not
  "unbounded" or carries the warning of R4, and none of the 1,500 is "unbounded" without a ray in whole
  numbers and without that warning (seeded, pinned counts, both methods, with and without presolve);
  (3) healthy input: a right "unbounded" with a ray in whole numbers is not solved again (no warning, the
  same iterations), and a right one without keeps status, point and ray; (4) the decimal family's counts
  pinned; (5) one bare red test file `UnboundedByAToleranceRayLeftFindingTests` that names the models of
  the 33 that are left by the default with the grade "medium (the answer says that it is not proved)" and
  HiGHS's call per model; 914 and 1277 first if they are among them.
- Pins of items 108 to 110 that move (`UnboundedPointFamiliesTests`, `LeftOutColumnsFamiliesTests`,
  `WithinTheCheckFamiliesTests`, the interior point's) are read again with the old value kept in a
  comment and listed.

## What must not move

Before: the lists that your start message names are the lists of before for the whole simplex target, the
whole interior-point target and the search target; take your own filter before you change anything
(`UnboundedPoint|UnboundedAnswerPoint|UnboundedByAToleranceRay|UnboundedNotProved|WithinTheCheckFamilies|LeftOutColumns|UnprovenClaim`).
After your last change: the whole simplex target, the whole interior-point target, the search's suites on
an unbounded root (the filter of the pass before you: its `E-unbounded.log`) and `NetlibCorpusTests` of the
integration target. Every name that is new or gone is yours to explain.

## The proof the session will ask for (rules, last section)

Your tests (1) to (4) red with the trigger put back (one build: the kit with the one condition of the
trigger as `S/base` has it) and green on the kit; the lists above name by name; the pinned seeded tests.
No high finding of your own: a right answer that changes its status, a new failure, or an answer of the
step that is wrong in both readings is one.

Files you may change: `Sources/ZTronLPSimplex/Simplex+UnboundedPoint.swift`, `Simplex+UnscaledCheck.swift`,
`Simplex.swift`, `Constants.swift` of that target, `Sources/ZTronLPInteriorPoint/InteriorPoint.swift` only
if its entry needs it, and test files (new ones of your own; existing ones only as the rules allow).
Nothing in `Sources/ZTronLPCore`, nothing in the search.

Kit name: `REP-19`. Your final message: at most 45 lines, in the form the rules give, the table of
measurement 3 in it.
