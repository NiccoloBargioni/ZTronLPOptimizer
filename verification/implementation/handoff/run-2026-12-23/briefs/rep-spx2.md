# Brief: the engine calls models infeasible that have a point (rows of very large numbers; second repair pass of the simplex's verdicts)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state at
the minute you were started (everything of the run of 2026-12-23).

- PKG and S are named in the message that started you (`S/base` = PKG then; PKG needs one
  whole build). The finding tests are ALREADY in PKG: build, run them, keep the red names
  before you change a line.
- **Machine rules of today (the owner's word, three times): every `swift` command goes
  between `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take spx2`
  and `… release spx2`** (take waits; never build outside it; release at once after the
  command; debug builds only; at most 8 builds in all). HiGHS (`/opt/homebrew/bin/highs`)
  only after `cd` into `S/authors/scratch`. No sub-agents. No downloads; never call
  `lean`, `lake` or `elan` (the binary is
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean`, no Mathlib).
- Read first: `R/verification/implementation/handoff/run-2026-12-23/rep-pre2/REPORT.md`,
  section "First", points 3, 5, 6, 10, 11, 12 (the pass that met these and left them red,
  with its probes under `/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre2/authors/scratch/`
  and logs under `…/rep-pre2/logs/`); `R/verification/lean/RowTolerance.lean` and
  `FinalCheckAcceptance.lean` (headers: what a row's side is known to, and what the
  checker of §13.4 accepts); `R/SPECIFICATION-v0.2.md` §13.4 and §13.17 item 80 (the open
  choice on rows that cancel: refuse or widen).

## The findings, in the order to repair them
All in `Tests/ZTronLPBranchAndBoundTests/PresolveGrowthRepairFindingSearchTests.swift`
unless a file is named.

**A. Critical: the default search calls a planted model with a point infeasible.**
`theDefaultSearchFindsThePointOfAMaximisedModel`: rows of 2.7e9, maximised (seed 30,111
of the PRE-21 generator); the planted point misses one row by 3.1e-7, less than one unit
in the last place of that row's side, and nothing else; HiGHS: Optimal, presolve on and
off. `Simplex(.primal)` at the nodes says "infeasible" with the default presolve rules
and with none; `Simplex(.dual)` with none. Find which proof of infeasibility says it
(the phase-one verdict, the Farkas check, the unscaled check) and what it reads as a
violation; the repair is in what that proof is allowed to call a violation of a row
whose side is known to no better than its last place: **weaken by the measured error
(the owner's rule: a defense must not refuse a healthy case), do not add a refusal**.
Lean before the change where the rule is new mathematics (exact arithmetic over Rat;
write it to `S/lean`, compile with the binary above, no sorry, no import).

**B. High, `presolve: false`:** `theEngineFindsThePointOfACancelledRow`: both simplex
methods call `1e-5*x_0 + 79759*x_1 = 159518.00002`, x_1 = 2, x_0 <= 2 infeasible; (2, 2)
misses the row by a quarter of a unit in the last place of its side. Probably A's cause.

**C. High, behind `presolveRules` without P2, P3, P4:**
`theSearchWithoutM2FindsThePointOfAModelOfATrillion` (a row of 1.2e12; the root LP is
called infeasible at 1e-9).

**D. High: a failure in the default:**
`theDefaultLPSolveAnswersTheModelWithACancelledSideAtAHundredth` (lpwide 66:
`numericalFailure`; HiGHS "Infeasible" with presolve, "Optimal" without).

**E. To measure and NOT to repair without a rule that follows from A:**
`theDefaultLPSolveFindsThePointOfAModelWithACancelledSide` (lpbig 66): HiGHS says
"Infeasible" with presolve and without, as the package does, and the checker of §13.4
accepts an optimum. The owner's standing rule is that HiGHS is the reference for such
picks, so this one stays red for the owner unless A's rule decides it by itself; say
which. The same for `anOptimumOfTheDefaultLPSolveIsWithinTheCheckersLimit` (1.049e-6
where the checker allows 1e-6: the final check's place, red by decision).

**F. If builds are left:** `aModelBeyondTheCheckersLimitIsStillCalledInfeasible` (a right
"infeasible" that is a `numericalFailure` since the presolve repair, 1 of 1,500; its
report, point 10, says why the obvious change is wrong: three right optima become
"infeasible" again). A proof that keeps both, or leave it red and say so.

## What must not move
- No model that is truly infeasible beyond the checker's limit may get a point: the
  presolve repair's 300 models "further than 1e-5 from a point" (its `logs/`, generator
  in its tests) stay infeasible; `aModelWithoutAPointIsStillCalledInfeasible` stays green.
- The pins of the simplex (`DualLoopTests`, `NetlibSimplexTests`,
  `ScalingOptimalityTests`) stay green; a pin may be re-read in place, the old value in a
  comment, only when every moved answer is shown right.
- Red names of the whole Simplex target before you:
  `R/verification/implementation/handoff/run-2026-12-23/whole-simplex-after-def01-names.txt`
  (91; run the whole target before and after, explain every name that moves).
- No public declaration added, renamed or removed without saying so first in the report.

## Final message (at most 40 lines)
Model id; per letter: cause, repair with file and line ranges, red to green by test
name, counts measured, HiGHS beside it; the kit (`S/kits/REP-final`); every test red now
that was green before, with its twin; what you did not check; decisions taken alone.
