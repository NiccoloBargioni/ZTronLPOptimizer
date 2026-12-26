# Brief: the certified postsolve loses healthy answers (the high findings of the group review of DEF-01)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state at
the minute you were started (`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. At most 5 builds in all.
  H1 green and in a kit is a good hand-back; say what of the rest is left.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`) only after `cd` into `S/authors/scratch`.
  No sub-agents. No downloads; never call `lean`, `lake` or `elan` (the session compiles
  a Lean file you write into `S/lean`; no Mathlib).

## Read first

`R/SPECIFICATION-v0.2.md` §13.17 item 84 whole (the group, its repair pass with the
decisions A to F, and at its end the group review of 2026-12-24), rows DEF-01.1 to .8
(grep `^| DEF-01\.`), §4.1 and §4.2. The review's report with its evidence:
`R/verification/implementation/handoff/run-2026-12-23/grp-def01/report.md` (sections
"High", "The rows against the code", "The decisions taken alone, each judged"). Its tests
are in PKG: `Tests/ZTronLPSimplexTests/ReviewDEF01GroupTests.swift`,
`Tests/ZTronLPInteriorPointTests/ReviewDEF01GroupTests.swift` (suites
`ReviewDEF01GroupFindingTests`, red, and `ReviewDEF01GroupConfirmationTests`, green). Do
not edit a finding test; it goes green by the code.

## First, fifteen minutes: three failing tests that the review left out

The owner's rule is a failing test for every finding. Into
`Tests/ZTronLPSimplexTests/ReviewDEF01GroupOwedTests.swift`, suite
`ReviewDEF01GroupOwedFindingTests`, bare, no repair:
- M3: `R/SPECIFICATION-v0.2.md` says of `supportcase35` "The relaxation's optimum is
  −76,800" (near line 601); HiGHS says "Unbounded" three ways and the code answers
  unbounded with a ray. A test that reads the document (as the tests named
  `theRowsOfTheSpecification…` do) and is red while the sentence stands.
- L4: the hook of DEF-01.5 has no fault at seven step kinds
  (`Presolve.restoredDualRow(of:)` is nil for `fixedColumn`, `emptyColumn`, `emptyRow`,
  `relaxedRowSide`, `dominatedColumn`, `mergedColumn`, `slackColumn`).
- L5: no replay where the presolve has a doubleton step (under the `.milp` rules a planted
  fault that the solve sees and repairs gets no step name).
Run them once with your first build; say their red lines in the report.

## H1 (high, in the default LP solve): the second solve loses healthy answers

Tests: `ZTronLPSimplexTests.ReviewDEF01GroupFindingTests/aHealthyAnswerIsNotLostToTheSecondSolve(chunk:)`
(8 cases) and
`ZTronLPInteriorPointTests.ReviewDEF01GroupFindingTests/aHealthyInteriorAnswerIsNotLostToTheSecondSolve`.

Of 800 healthy seeded LPs with a known optimum whose coefficients spread over 6 and 8
decades, 45 are measured as a violation and solved a second time; **17 of the 45 end
without an answer** (16 at the iteration limit, 1 as a failure), all over 8 decades. On 15
of the 17 the first answer, thrown away, has the known optimum to 1e-9 and misses nothing
by the checker's rule (1e-6 · max(1, |bound|)); `Simplex(method, presolve: false)` answers
15 of the 17 right. Of the 28 that return an answer 2 return as optimal a point that the
checker's rule refuses (by 0.0034 and 2.95e-5) where the first answer missed nothing. On
44 of the 45 the measured `complementarity` on the problem as given is digit for digit
what the reduced answer violates on the reduced problem: the postsolve added nothing.

What the review read as the cause, for you to confirm with numbers before you change code:
- `Simplex.accounts(_:for:)` (`Simplex+UnscaledCheck.swift` near 202) holds the measured
  `complementarity` against `carriedMissFactor · carried.dual`; the carried answer's dual
  part is 0 here and its miss is in its own complementarity part, so the gate that
  decision E built ("the postsolve added no more than was there") does not open. It is
  also asked only where the first answer is near and the reduced problem has no scaling of
  its own.
- The second solve runs without presolve **and without scaling**, with the default
  iteration limit, on models that the scaled solve does in a few hundred iterations.

What the repair must reach, by the owner's rule (**a defense must not refuse a healthy
case: weaken it by the measured error**):
1. A miss that the reduced answer already carried is not the postsolve's and starts no
   second solve: like against like, part by part. Say what the gate is after your change
   and prove what it claims (the place of `beyond_the_carried_part` in
   `R/verification/lean/PostsolveQuotients.lean`; a new theorem goes into
   `S/lean/CarriedMiss.lean`).
2. A second solve that still runs is given what the first had (scaling), and **its
   failure does not take away a first answer that the independent rule accepts**: where
   the second solve ends without an answer, or with a point that the checker's rule
   refuses where the first answer's point passed, the first answer is returned with a
   warning that says both. Decision D of the repair pass ("a far first answer is not
   returned") stays for a first answer that the checker's rule refuses: say exactly where
   the line is after your change, with counts on both sides of it.
3. The planted faults stay caught: every confirmation test of the group that counts
   seen and repaired faults (`ReviewDEF01GroupConfirmationTests`, the suites of the step
   reviews, `SimplexOlderFindingTests.noNodeIsCutOffBelowItsCutoff`) is green before and
   after with the same counts. A fault that your wider gate lets through is a finding
   against the repair.

## H3 (high, beside the group, same solves): "an unbounded ray could not be verified"

Test: `…/aHealthyModelIsNotLeftWithoutAnAnswerForARayThatProvesNothing(s:)` (seeds 47,
397, 1422, 1747). 6 of the 2,000 healthy LPs, all over 8 decades: the engine calls a
bounded reduced problem unbounded, its ray does not pass the check on the problem as
given, and the solve ends as a numerical failure, where `presolve: false` answers the
optimum. A claim that its own certificate refuses proves nothing: find why the path that
solves again without presolve after a refused ray (`Simplex.refusedPresolveRay`) is not
taken here, and take it or its like. Reach: the four seeds answer the known optimum; a
model that is unbounded still says so (the group's tests on `supportcase35` and the
unbounded seeds stay green).

## H2 (high, only with the `.presolve` audit on): only if H1 and H3 are in a kit

Test: `…/theAuditNamesNoStepOfAHealthySolveOverEightDecades(s:)` (8 cases). The audit lays
what the reduced answer carried on the first step it undoes. If the gate of H1 is where
this is decided too, say so; otherwise leave it and say what you saw.

## What must not move

- Before and after, your own lists, each in its own hold:
  `swift test --skip-build --filter 'ReviewDEF01|CertifiedPostsolve|PostsolvedBasis|PostsolvedCrossoverBasis|PresolveCertificate|UnscaledResolve|UnscaledViolation|InfeasibilityCertificateGate|SimplexOlderFinding'`
  and the whole simplex target once at the end against
  `R/verification/implementation/handoff/run-2026-12-23/whole-simplex-after-spx2-names.txt`
  (86 red names then; the review's tests came after it; in two parts if a part would hold the lock for more than 20 minutes). Every name new
  or gone is yours to explain; a test that reads a clock is rerun alone before it is
  counted.
- The netlib tests of the simplex target answer as before (no second solve on the 13
  files: the review counted 26 optimal solves, none solved twice).
- No public declaration added, renamed or removed. Change only
  `Sources/ZTronLPSimplex`, `Sources/ZTronLPInteriorPoint` and, where the measure itself
  must change, `Sources/ZTronLPCore/Model/OptimalityCheck.swift`. Nothing in
  `Sources/ZTronLPBranchAndBound` (another pass works there tonight).

## Final message (at most 40 lines)

Your exact model id first; for H1: the cause confirmed with its numbers, the gate before
and after, the counts of the 800 LPs before and after (second solves, lost, refused by the
checker's rule), where decision D's line is now; H3 and H2 likewise or "not reached"; red
to green by test name; the three owed tests with their red lines; planted faults caught
before and after; the kit (`S/kits/REP-final`, made with `snap.sh`; `S/kits/REP-H1`
earlier if H1 is green before the rest); every test red now that was green before; the
Lean file and its theorems; what you did not check; decisions taken alone.
