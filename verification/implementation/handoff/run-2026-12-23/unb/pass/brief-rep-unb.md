# Brief: the search for a point behind an unbounded root (group UNB-01; three high findings of the default search, and one that HiGHS answers as the package does)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief, its last section "Proof against regression" included. Where it
describes PKG, read instead: PKG is the repository's state at the minute you were started
(`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. Hand back the pieces that
  are finished and proven; an unfinished piece is taken out of the kit and described. At
  most 5 builds, and one more for the proof run of the rules.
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
- HiGHS is the reference for a numerical pick ("we make the same pick", 2026-12-14).
- A safety fix must not refuse a healthy case (2026-12-03): a model that the search
  answers rightly today keeps its answer.
- An open choice gets a switch only when the owner asks for one: build one way, say
  which other ways you measured.

## Read first

`R/SPECIFICATION-v0.2.md` §13.17 item 69 (the group's findings (a) to (e) and the
author's open choices), the rows `UNB-01.*` (grep `^| UNB-01\.`), §9.5,
`R/verification/lean/UnboundedInteger.lean`, `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`
(`feasibilitySearch`, line 1314, and where a root's "unbounded" is handed to it),
`Sources/ZTronLPCore/Model/RayCheck.swift`. What HiGHS answers on two of the models:
`R/verification/implementation/handoff/run-2026-12-23/highs-unb01/RESULT.txt`.

## The findings (do not edit their tests)

1. **`ReviewUNB01Step3…/theSearchForAPointEndsOnItsOwnOnAModelWithoutAnIntegerPoint`
   (high).** min −x, 2x − 2y + s = 1, x and y integer without upper bounds, s in
   [0, ½]: no integer point, the relaxation unbounded, every branch leaves a box
   without an upper bound, and the search for a point has no limit of its own: without
   a limit of the caller `BranchAndBound().solve` does not return. HiGHS: "Infeasible"
   with its presolve, "Primal infeasible or unbounded" without, after 1 node, 0.01 s.
   Before the group the answer was `.infeasibleOrUnbounded` in under a millisecond.
2. **`ReviewUNB01Step2…/theSearchForAPointFindsThePointOfAFeasibleModel` (high).** With
   every cost zero every node's bound is 0, the plunge goes outward along the integer
   columns without upper bounds: on `Step2Models.wandering` (a point at (4, 8, 5, 5, 9))
   24,856 nodes in 10 s without a point; the same rows under min Σ x_j are solved in 59
   nodes. A second witness of 2026-12-24: the default search on 2x − 2y − w = 1
   (`theSearchForAPointFindsThePointOfParityModels`, green alone in 0.02 s, 13 of 13)
   ended `.undecided` after its 10 s once when the machine was loaded: the result
   depends on the order in which the workers take the nodes.
3. **`ReviewUNB01GroupFindingTests/withCutsAPointNear1e15DoesNotMakeAnOrdinaryModelWithoutIntegerPointsUnbounded`
   (high; `cuts: .default`, not the strategy's default).** A model without an integer
   point (HiGHS: "Infeasible") is answered `.unbounded` at a "point" near 1e15, where
   the row −0.1·x0 + 0.3·x4 + 0.4·x5 = −1.15 reads −1.4375 and the rounding of its terms
   is as large as the row's step. Still red after the repairs of items 91 and 93 (rows
   of integer columns are read within 1e-6 there): find by which way the point is
   taken today.
4. **`ReviewUNB01GroupFindingTests/aRayThatIsOneOnlyWithinTheToleranceDoesNotMakeABoundedModelUnbounded`
   (the review: high).** A model that is bounded only by a coefficient that differs by
   1e-11 is answered `.unbounded`. **HiGHS answers "Unbounded" on it without presolve and
   "Primal infeasible or unbounded" with it** (`highs-unb01/RESULT.txt`): the package
   makes HiGHS's pick, so this is **not to repair**. The session graded it down by the
   owner's rule. Leave the test as it is, and write a twin beside it, green, that says
   what holds: for δ from 1e-11 to 1e-14 the answer is one of HiGHS's two, for δ ≥ 1e-10
   it is `.optimal` at −δ⁻¹·1e-6.

## What the repair must reach

- **The search for a point ends on its own**, by a limit that counts work (nodes, LP
  iterations), not time, so that a deterministic search gives the same answer on every
  machine. Where it ends without a point and without a proof that there is none the
  answer is `.infeasibleOrUnbounded` with a warning that says so: what HiGHS answers,
  and what the package answered before the group. The number goes into the constants
  file with where it comes from: measure, on the review's families, the work of every
  search that finds a point today, and take a limit that loses none of them.
- **It is steered.** Give it something to minimise that is bounded below on the box
  (the distance of the integer columns without bounds from the root's point, or from
  zero: measure both on `Step2Models` and the review's family A, and say which you
  took and why), so that a point near the start is found first and the answer does not
  depend on the order of the workers. Prove in Lean, in exact arithmetic, what is new
  (for example: a point of least distance exists where a point exists, and a node
  whose bound on the distance is above the best point's holds no nearer one).
- **A point proves `.unbounded` only where its rows can be read at its size**: a point
  at which the rounding of a row's terms (about 2^-52 of the sum of their sizes) is as
  large as what the rule for incumbents allows there is no proof of a point.
- A model that the root presolve or the search decides today keeps its answer.

## What must not move

- The review's families (item 69: 158 models with an unbounded root of family A, and
  the others it names): status and objective model by model, before and after, with the
  default search, with `deterministic: true`, with 1 and 8 workers. Every answer that
  changes is listed with HiGHS's answer beside it; `.unbounded` or `.optimal` or
  `.infeasible` that was right and is lost is a finding against the repair. The time:
  no healthy search more than 20 % slower.
- Before and after, each in its own hold, the filter
  `'UNB01|UnboundedRelaxation|UnboundedRoot|SearchRepair|ReviewTRE01Group|ReviewDEF04Group|LargeSidesRepair|HandedOnEnds'`
  of the search target, and
  `'AutomaticBesideBranchAndBound|Unbounded'` of the optimizer target (the facade
  runs the same search). The session's list of the whole search target of the checkout:
  `R/verification/implementation/handoff/run-2026-12-23/whole-bb-after-def01g-names.txt`.
- Change only `Sources/ZTronLPBranchAndBound/BranchAndBound.swift` (the search for a
  point and what hands a root to it) and `Sources/ZTronLPBranchAndBound/Constants.swift`;
  a new file of your own in that folder is welcome for the new parts. Nothing in the
  presolve, the engines or the rule for incumbents. No public declaration added,
  renamed or removed (a new case of a package enumeration is to be said first in your
  report).

## Final message (at most 45 lines)

Your exact model id first; per finding: the cause with numbers, HiGHS's answer, the
repair with file and line ranges, red to green by test name; the limit and the measure
it comes from; the counts of "What must not move" before and after; PROOF as the rules
ask; the kit (`S/kits/REP-final`, made with `snap.sh`); every test red now that was
green before; the Lean file; what you did not check; decisions taken alone.
