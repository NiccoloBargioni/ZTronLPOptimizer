# Brief: cuts that healthy rows lose (two findings of the cut reviews graded high; `cuts: .default` is not the strategy's default)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief, its last section "Proof against regression" included. Where it
describes PKG, read instead: PKG is the repository's state at the minute you were started
(`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. Hand back the pieces that are finished and proven; an unfinished piece is
  taken out of the kit and described. At most 5 builds, and one more for the proof run of the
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
- Non-standard mathematics is proved in Lean, in exact arithmetic, before it is built
  (the owner's permanent rule): **finding 1 below needs its Lean proof first; write it
  into `S/lean`, hand its path to the session in a message with the words "Lean file
  ready" and go on with finding 2 while it compiles; build finding 1 only on a proof
  that the session says compiles.**
- A cut that is not valid is worse than no cut: no repair may return a cut that cuts off
  a feasible point. Where you are not sure, the row keeps its refusal.

## Read first

`R/SPECIFICATION-v0.2.md` §6.5 (step 4: how free columns are paid) and §6.7 (cleaning a
cut: raise or drop), §13.17 items 43 to 48 (what the cut groups leave open) and the
rows `CUT-05.*`, `CUT-06.*`; `R/verification/lean/GomoryFreeColumn.lean`,
`CutAccounting.lean`; `Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift`,
`GomorySeparation.swift`, `Cut.swift` (`clean(against:…)`);
`Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift` (the findings' texts).

## The findings (do not edit their tests)

1. **`CutReviewFindingTests/freeColumnsThatOnlyTwoRowsTogetherCanPayKeepTheirCut`
   (high).** Where free columns share rows, 112 of 2,387 accepted candidate rows at the
   product's optimum are refused as `.unbounded` (4.7 %); 33 of them (235 of 841 over
   all bases) have no order of single pays at all, and in 226 of the 235 the sided rows
   have full column rank on the free columns: a combination of rows could pay. The
   reviewer's problem 48: two rows hold both free columns, whichever is paid first
   takes the only rows of the other. A repair the reviewer reasons to be sound, not
   proved and not built: one joint pay of the free columns with the targets ĉ + Mᵀμ,
   μ ≥ |M⁻ᵀ|·E componentwise, rounded outward. Prove it (or the way you find) in Lean
   over the rationals first: the cut after the joint pay holds at every feasible point
   whose integer columns are whole; what the outward rounding of the pay costs; where it
   stops (a singular or badly conditioned M: the row keeps its refusal).
2. **`CutReviewFindingTests/coefficientsRaisedForNothingDoNotCostTheCutItsSupport`
   (low at its step; the closing review of the group: high, with the rule of §6.7).**
   One coefficient of 1 and 100 of 1e-15: all 100 are raised, the cut has 101 terms, one
   more than the support limit, and it is refused, where dropping the 100 gives
   x₀ ≥ 0.5 − 1e-13. What should hold: a cut that has a cleaning within the support
   limit is returned. The rule of §6.7 stays the first one tried (which rule is the
   default is the owner's to choose): where its result is over the support limit, the
   terms that cost least to drop are dropped instead, each with its cost taken from the
   right side, until the cut is within the limit or the cost is more than the row
   allows; prove in Lean what a drop costs if `CutAccounting.lean` does not have it.

(`aFiniteSumWithATermAtTheLargestDoubleIsMeasured` of the same suite stays as it is:
low by the session's grade.)

## What must not move

- **No invalid cut.** The seeded validity tests of the cut groups (5,000 models: every
  cut holds at every integer point found by enumeration) before and after, and the same
  count on 2,000 models with free columns that share rows (the reviewer's family of
  finding 1): 0 cuts that cut off a point, before and after. The cuts that are new are
  counted and each checked the same way.
- Before and after, each in its own hold, the filter
  `'Cut|Gomory|MIR|Clique|Knapsack|Tableau'` of the search target (the session's list
  of the whole search target of the checkout: the newest `whole-bb-after-*-names.txt`
  in `R/verification/implementation/handoff/run-2026-12-23/`). A pinned count of cuts
  that moves because a row keeps its cut now is re-read with the old value in a comment
  and listed in your report; an objective or a status that moves is a finding against
  the repair.
- The time of the separation on the cut groups' benchmark models: no more than 5 %
  slower.
- Change only files in `Sources/ZTronLPBranchAndBound/Cuts/` and
  `Sources/ZTronLPBranchAndBound/Constants.swift`; say first in your report if another
  file was needed. No public declaration added, renamed or removed.

## Final message (at most 45 lines)

Your exact model id first; per finding: the cause with numbers, the repair with file
and line ranges, red to green by test name; the counts of "What must not move" before
and after (rows that keep their cut now, of how many); PROOF as the rules ask; the kit
(`S/kits/REP-final`, made with `snap.sh`); every test red now that was green before; the
Lean files; what you did not check; decisions taken alone.

## Added 2026-12-28 (this brief was written on 2026-12-24, lost with a scratch folder, rebuilt from the session's transcript and started four days later: part of it)

- PKG holds every item of §13.17 that the specification lists as in the checkout, the ones
  after item 95 among them (the newest is the last item of the list). Line numbers and counts
  above are of 2026-12-24: take every count again on PKG before you change anything; "before"
  in your report is your own count of today.
- The lists of before are the ones your start message names, not a
  `whole-bb-after-*-names.txt`. The three tests of `CutReviewFindingTests` named above were red
  in the list of the search target of 2026-12-26.
- **The Lean proof of finding 1: there is no way to send the session a message during a
  pass now, so the words "Lean file ready" are void.** Compile your file yourself, as the rules
  say, with `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean <file>` (never `lean`,
  `lake` or `elan`), from the folder `S/lean`; it is no build and needs no lock. Build finding 1
  only on a file that compiles with no error, no warning and no `sorry`, and that ends with
  `#print axioms` on its headline theorems. Keep the compiler's output as
  `S/lean/<Name>.compile.log`. The session compiles the file again at the hand-back. A source
  comment cites the file as `verification/lean/<Name>.lean`: the session puts it there.
- The two findings are two pieces. If the time is not enough for both, finish and prove one
  and describe the other; say which first in your final message.
- A build of the search target and its lists are the slowest of the package: ask the filter of
  "What must not move", not the whole target, unless a step of the rules needs the whole list.
