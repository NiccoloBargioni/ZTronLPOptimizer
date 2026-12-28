# Brief: under the presolve audit a healthy solve ends as a failure that names a postsolve step (finding H2 of the group review of DEF-01; high, behind the audit option)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief, its last section "Proof against regression" included. Where it
describes PKG, read instead: PKG is the repository's state at the minute you were started
(`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. At most 4 builds, and one
  more for the proof run of the rules.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`) only after `cd` into `S/authors/scratch`.
  No sub-agents. No downloads; never call `lean`, `lake` or `elan` (the session compiles
  a Lean file you write into `S/lean`; no Mathlib).

## Read first

`R/SPECIFICATION-v0.2.md` §13.17 item 84 (the group review of DEF-01: finding H2 and what
it says of the audit), item 95 (the repair of H1 and H3, in PKG: `Presolve.carriedMisses`
and the measure with `carried` in `Sources/ZTronLPCore/Model/OptimalityCheck.swift`, the
gate in `Simplex.certifiedAfterPostsolve`), rows `DEF-01.8` and its neighbours (grep
`^| DEF-01\.`), `Sources/ZTronLPCore/Model/Presolve+Audit.swift` (`auditedExpand`),
`R/verification/lean/CarriedMiss.lean`. The pass before you tried H2 once and took it out
again. Its folder of that try (`h2.diff`, `before.swift`, `after.swift`, a test) was in a scratch
folder that a restart of the machine emptied on 2026-12-28. What is left, read only:
`R/verification/implementation/handoff/run-2026-12-23/rep-def01g/h2-proposal/patch5.py.txt`
(the script by which that pass made its change, recovered from its transcript: one changed
call in `Simplex+UnscaledCheck.swift`, the reduced answer handed to the replay with reduced
costs made from its duals, and the test `theAuditNamesNoStepForWhatWasCarried`). By
its account that form turned 6 of the 8 seeds green and named a step for nothing on 2 of
125 other seeds.

## The finding

`ReviewDEF01GroupFindingTests/theAuditNamesNoStepOfAHealthySolveOverEightDecades` (8 seeds,
red; `Tests/ZTronLPSimplexTests/ReviewDEF01GroupTests.swift`; do not edit it). Under
`SolveContext.audit` with `.presolve`, healthy LPs over 8 decades end as a numerical
failure that names a postsolve step: 8 of the 60 such LPs of the review's 300. What the
failure quotes is, digit for digit, what the reduced answer violates on the reduced
problem, and the step named is the one the replay undoes first on 6 of the 8. The
review's reading: `auditedExpand` asks the reduced answer with the engine's reduced costs
and every problem after it with reduced costs made afresh from the duals, so what the
reduced answer carries is laid on the first step.

## What the repair must reach

The replay asks each step what **it** added, as the gate of item 95 asks the whole
postsolve: the answer of the reduced problem is measured once with the reduced costs its
duals give (`MeasuredAnswer`, as `carriedMisses` does), and a step is faulty only where
the answer after it misses more than the answer before it did, place by place and with
the sign, by more than the allowance (the measure with `carried`, or the same comparison
between consecutive states if that is what the replay holds). A place that a step brings
back carries what the place it is made of carried (`carriedMisses` has the five step
kinds; a dominated column carries nothing).

- Healthy: no step named on the 8 seeds, on the review's 300 LPs, and on 1,000 LPs of
  other seeds over 4, 6 and 8 decades (a seeded test that stays; before: count them).
- Faults are still found: the hook's planted faults (`Presolve.Options.postsolveFault`) are
  named at the same step as today on every instance where they are named today (the
  review counted 237 of 237 under the default rules and 33 of 271 under `.milp`); a
  planted fault that the replay named before and no longer names is a finding against your
  repair. The owner's rule: a defense must not refuse a healthy case, and the repair must
  not blind the defense.
- The three owed tests of the pass before you are in PKG, red
  (`ReviewDEF01GroupOwedTests`): if your change turns
  `theReplayNamesTheFaultyStepBesideADoubletonEquation` green, say so; do not edit them.
- Put the test `theAuditNamesNoStepForWhatWasCarried` of the pass before you into your own
  test file if it says what your repair does; otherwise say why not.

## What must not move

- Before and after, each in its own hold: the whole simplex target
  (`swift test --skip-build --filter 'ZTronLPSimplexTests\.'`; the session's list of the
  checkout is `R/verification/implementation/handoff/run-2026-12-23/whole-simplex-after-def01g-names.txt`)
  and the filter `'CarriedMiss|ReviewDEF01Group|Audit|PostsolveFault|netlibIsNotSolvedAgain'`.
- Without the audit nothing changes: the tests of item 95 (`CarriedMissTests`,
  `CarriedMissInteriorPointTests`) and the three finding tests it turned green stay green.
- Change only `Sources/ZTronLPCore/Model/Presolve+Audit.swift`,
  `Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift` and, for the interior point's
  audit, `Sources/ZTronLPInteriorPoint/InteriorPoint+CertifiedPostsolve.swift`; say first
  if another file is needed. Nothing in the presolve's rule files or in
  `Sources/ZTronLPBranchAndBound`. No public declaration added, renamed or removed.

## Final message (at most 40 lines)

Your exact model id first; the cause confirmed with the numbers of two seeds; the repair
with file and line ranges; red to green by test name; the counts (steps named on healthy
LPs before and after; planted faults named before and after, by rule set); PROOF as the
rules ask; the kit (`S/kits/REP-final`, made with `snap.sh`); every test red now that was
green before; a Lean file if there is new mathematics; what you did not check; decisions
taken alone.

## Added 2026-12-28 (this brief was written on 2026-12-24 and is started four days later: part of it)

- PKG holds §13.17 items 96 to 116 of the specification beside what this brief names. Line
  numbers and counts above are of 2026-12-24. Before you change anything, read the ends of a
  solve as they are now (`Simplex.swift`, `Simplex+UnscaledCheck.swift`,
  `InteriorPoint+CertifiedPostsolve.swift`) and the items that the specification says changed
  them: 107 (`Simplex.pastTheCertificate`), 112 (a second solve without presolve where rule P3
  gave up a slack), 115 (`Simplex.unlessItFallsForEver`), 116 (where a mapped certificate
  passes, the problem is not solved again). Keep each of those steps, and say in your report
  whether your change moves what any of them sees.
- The lists of before are the ones your start message names, not
  `whole-simplex-after-def01g-names.txt`.
- The review's counts of planted faults (237 of 237 under the default rules, 33 of 271 under
  `.milp`) and the 8 of 60 are of 2026-12-24, and the default rules have changed since (item
  106: `nearDuplicateColumns` is `.left`). Take every count again on PKG before you change
  anything; "before" in your report is your own count of today.
- The test `theAuditNamesNoStepForWhatWasCarried` of the pass before you is in the file named
  under "Read first" (`patch5.py.txt`), not in a folder of its own.

