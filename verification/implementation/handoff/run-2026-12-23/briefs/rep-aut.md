# Brief: the default facade answers by whichever member is first (two findings of group AUT-01, §13.17 item 62 (a))

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state at
the minute you were started.

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you (`S/base` = PKG then). PKG needs one nearly whole build first.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** One finding repaired, built, run and kitted is a good
  hand-back. Read the clock with `date -u`. At most 5 builds in all. The machine is slow
  (another project runs simulators on it; a build takes 10 to 25 minutes): plan each build.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take aut`
  and `… release aut`** (take waits up to 9 minutes and prints `WAIT`: call it again; Bash
  timeout 600000; release at once; nothing of yours compiles or tests after the release;
  debug builds only). HiGHS (`/opt/homebrew/bin/highs`) only after `cd` into
  `S/authors/scratch`. No sub-agents. No downloads; never call `lean`, `lake` or `elan`
  (the binary is `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean`, no Mathlib).
- Read first (R is the repository): `R/SPECIFICATION-v0.2.md` §13.17 item 62 (grep
  `^62\. `), all of (a); the papers `R/verification/implementation/handoff/review-aut-01/`
  and `redgreen-aut-01/`; `R/Sources/ZTronLPBranchAndBound/IncumbentRule.swift` (the rule
  by which the search admits a point) and the header of
  `R/verification/lean/RowTolerance.lean`; §13.4 (the independent checker).

Since AUT-01 (2026-12-22) `Automatic()` runs a portfolio of branch and bound and CP-SAT on
pure-integer models that CP-SAT accepts, with two threads or more, and takes the first
conclusive answer. Both findings are in
`Tests/ZTronLPOptimizerTests/ReviewAUT01Tests.swift`, suite `ReviewAUT01FindingTests`.

**(a1) Critical by its review: one model, two answers, by which member is first.**
`automaticAnswersARowWithinTheFeasibilityToleranceAsBranchAndBoundDid`: `x + y = 5 − 4e-9`
over x, y in 0…5, maximize x + 2y. Branch and bound answers `.optimal` 10 at (0, 5), a
point its rule for incumbents and the checker admit (the oracle `IntegerEnumeration`
agrees, with its allowance of 5e-9); CP-SAT rounds a fractional side inward with an
absolute snap of 1e-9 (`CPModel.boundSnap`, `scaledFloor` in `CPModel.swift`), reads
x + y ≤ 4 and x + y ≥ 5, and answers `.infeasible` at load; with the row as `≤` it answers
`.optimal` 8 where branch and bound gives 10. **The test asks the right answer of
`CPSAT(deterministic: true)` alone too, not only of the facade.** What the
repair must reach: **the two members read one model**, so `Automatic()` gives the same
answer in 100 of 100 solves at 2 and at 8 threads, and it is the answer of the package's
stated rule: a model with a point that the rule for incumbents admits is not
"infeasible". The direction to verify before you rely on it: CP-SAT reads a side of a row
with whole coefficients as the set of whole activities that the incumbent rule admits for
that row (the same allowance, in the row's unit, not an absolute 1e-9), no more and no
less; say in exact arithmetic which integer points each member admits before and after
(a Lean statement if the claim is new; look in `RowTolerance.lean` first). Run HiGHS on
every model whose answer you move and write its answer beside it. **A model that has no
point within the rule's allowance stays infeasible for both members:** two tests by name,
one each way.

**(a2) High: the optimum of a large integer box is lost.**
`automaticGivesTheOptimumOfALargeIntegerBoxAsBranchAndBoundDid` and the older
`LargeIntegerBoundsTests` (red in 2 of 3 runs today, a different model each time): "max
x, x integer in [1e10, 1e10 + 100]" is answered `.optimal` at 1e10 + 1. CP-SAT stops at
incumbent − bound ≤ 1e-4·|incumbent| (`Sources/ZTronLPCPSAT/Portfolio.swift`, `relativeGap`,
`gapReached`) and the facade's portfolio (`Sources/ZTronLPOptimizer/Portfolio.swift`,
`Automatic.swift`) takes the first conclusive answer. The documented gap allows such an
answer, but the default before AUT-01 gave the exact optimum and HiGHS gives it. **The
test asks the exact optimum of `CPSAT(deterministic: true)` alone too.** If your repair
changes what the documented gap means (README, risk 10; the specification's rows of
AUT-01 and of CP-SAT), list the sentences that are no longer true in your report and leave
them as they are: they are the owner's. What the repair must reach: both tests green in 20 of 20 runs at 2 and at 8 threads, and no model
of `ReviewAUT01Tests`, `AutomaticTests`, `AutomaticPortfolioTests` answered worse than
branch and bound alone answers it. Decide where the rule belongs (an exact member that
has not closed its gap is not yet conclusive while the other member can still improve;
or CP-SAT does not stop on a relative gap while whole objective values lie between its
incumbent and its bound) and say why; **measure what it costs**: the time of
`ZTronLPIntegrationTests` `cpSatClosesEveryPureIntegerInstance` and
`cpSatWithoutTheLPPropagator` before and after, run alone.

## What must not move
- Whole targets before and after: `ZTronLPOptimizerTests` (115 tests; the session's list
  of red names is named in the message that started you) and `ZTronLPCPSATTests` (116
  tests, 1 red name). Every name that is new or gone is yours to explain; a test that
  reads a clock is rerun alone before it is counted.
- `ReviewAUT01ConfirmationTests.theRowThreeModelsAreWhatTheAuthorSays` is red by design
  (item 62's pin): leave it.
- No public declaration added, renamed or removed without saying so first in the report.
- Do not change `Sources/ZTronLPBranchAndBound` or `Sources/ZTronLPSimplex`: another pass
  works there.

## Final message (at most 40 lines)
Your exact model id first; per finding: cause (confirmed how), repair with file and line
ranges, red to green by test name with the number of runs, HiGHS beside every moved
answer, what it costs; the kit (`S/kits/REP-final`, made with `snap.sh`); every test red
now that was green before, with its twin; what you did not check; decisions taken alone.
