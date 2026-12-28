# Brief: a fall thinner than the optimality measure sees (two high findings: the LP solve without presolve, and the default search)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief, its last section "Proof against regression" included. Where it
describes PKG, read instead: PKG is the repository's state at the minute you were started
(`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. The two findings are two
  pieces: hand back the ones that are finished and proven; an unfinished piece is taken
  out of the kit and described. At most 5 builds, and one more for the proof run of the
  rules.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`, 1.16.1) only after `cd` into
  `S/authors/scratch`. No sub-agents. No downloads; never call `lean`, `lake` or `elan`
  (the session compiles a Lean file you write into `S/lean`; no Mathlib).

## What the owner has said that binds this repair

- "High findings must be fixed" and "And proven to prevent regression" (2026-12-24).
- HiGHS is the reference for a numerical pick (2026-12-14). Here: HiGHS's dual
  tolerance is 1e-7 whatever the size of the terms, and it answers "unbounded" on both
  models below by each of its methods.
- A safety fix must not refuse a healthy case; weaken by the measured error
  (2026-12-03). **So the engines' test for an optimum is not to be narrowed for every
  model**: a healthy LP that is `.optimal` today stays `.optimal`, at the same point.
- On the answer that is kept in §4.2 the owner said on 2026-12-06: "limit it, but
  document this choice as potentially problematic".

## Read first

`R/SPECIFICATION-v0.2.md` §13.17 item 83 (the relaxation of `supportcase35`, unbounded,
was answered `.optimal`), item 84 and item 95 (what the certified postsolve does and
`leavesUnboundedOpen`), §4.2; `R/verification/lean/ThinRays.lean` (the loop falls for
ever; no tolerance proves an optimum; a fall survives the rounding of the costs);
`Sources/ZTronLPCore/Model/ExactRay.swift`, `RayCheck.swift`,
`Sources/ZTronLPSimplex/Simplex+UnboundedClaims.swift`; how the presolve's record
proves the fall where presolve is on (`UnboundedPresolveRecordTests`).

## The findings (do not edit their tests)

1. **`CertifiedPostsolveRepairFindingTests/withoutPresolveAFallNoEngineSeesIsNoOptimum`**
   (2 cases; high, behind `presolve: false`). `UnboundedPresolveRecordTests.pair` falls
   for ever by 7.2e-7 for each unit along (1, 1, 0), an exact ray. Both engines end
   `.optimal` with 0: the reduced cost that shows the fall is below 1e-7 in the scaled
   problem, and the measure on the problem as given allows it 3.9e-6.
2. **`ThinFallSearchFindingTests/aModelThatFallsForEverIsNotGivenABound`** (3 cases;
   high, the default search). The relaxation of `supportcase35` in small: the objective
   falls by 3·2^-26 for each unit, for ever, the model has no optimum and no bound; the
   search takes the scaled root relaxation for solved and answers `.optimal` (bound
   −4.5e-5) or `.feasible` with a bound.

## What the repair must reach

A direction along which the model can go for ever and along which the cost falls is a
proof that there is no optimum, however thin the fall, where both facts are certain:
the direction is a ray of the rows and bounds as given (exactly, or within what the
rounding of its terms can hide: `ExactRay`), and the sign of its cost is certain beyond
the rounding of the cost's terms (`the_fall_survives_the_rounding_of_the_costs`). So,
at an end that the engine calls optimal, look for such a direction among the columns
whose reduced cost has the wrong sign by less than the tolerance, and where one is
certain answer `.unbounded` with that ray (a point of the model is at hand: the
answer's own). Where the sign or the ray is not certain, the answer stays as it is
today. In the search the same holds at the root: a root that falls for ever gives no
bound (§9.5 says what the search answers behind an unbounded root; the search for a
point of group UNB-01 is another pass's and is not to be changed here).

- Say what it costs: the columns looked at for each solve and the time, on 2,000 planted
  LPs and on netlib; the look must stay under 1 % of the solve's time, so bound the
  number of columns it tries and say what the bound loses.
- Prove in Lean what is new (for example: a ray with a certain negative cost from a
  point of the model gives points below every number; the test on the rounded numbers
  implies the exact one).
- Measure on the instance if the file is there (`R/.corpora/miplib2017`,
  `supportcase35`: its relaxation without presolve, by both methods, with a limit of
  120 s; skip with a sentence where the file is missing or the limit ends it).

## What must not move

- **Healthy answers.** A seeded test that stays: 2,000 planted LPs of the families the
  tests of item 95 use (4, 6 and 8 decades), with presolve and without, both methods:
  the statuses and objectives before and after, one by one; none may become
  `.unbounded`; and 300 LPs that have an optimum and a column with a reduced cost of
  the wrong sign below the tolerance at it (build them: a degenerate vertex, a cost
  that cancels to the last places): none may become `.unbounded`.
- netlib: the files the tests solve, by both methods: the same statuses and objectives.
- Before and after, each in its own hold: the whole simplex target
  (`swift test --skip-build --filter 'ZTronLPSimplexTests\.'`; the session's list of the
  checkout is in `R/verification/implementation/handoff/run-2026-12-23/`, the newest
  `whole-simplex-after-*-names.txt`) and the filter
  `'ThinFall|UnboundedPresolveRecord|UNB01|UnboundedRelaxation|CertifiedPostsolve|CarriedMiss|SearchRepair|netlib'`
  of the search and integration targets.
- Change only `Sources/ZTronLPSimplex/Simplex+UnboundedClaims.swift`,
  `Sources/ZTronLPSimplex/Simplex.swift`, `Sources/ZTronLPSimplex/Constants.swift`, and
  for the search `Sources/ZTronLPBranchAndBound/BranchAndBound.swift` (the root only);
  say first in your report if another file was needed. No public declaration added,
  renamed or removed. The interior point is not part of this pass: say what it answers
  on the two models.

## Final message (at most 45 lines)

Your exact model id first; per finding: the cause with numbers, HiGHS's answer, the
repair with file and line ranges, red to green by test name; the cost; the counts of
"What must not move" before and after; PROOF as the rules ask; the kit
(`S/kits/REP-final`, made with `snap.sh`); every test red now that was green before; the
Lean file; what you did not check; decisions taken alone.
