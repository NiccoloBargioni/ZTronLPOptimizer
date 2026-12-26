# Brief: the group review of DEF-04: the portfolio's final check and two rules of the verdicts

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the tree the group
reviewer of DEF-04 worked in: the repository's state of 2026-12-23, 13:57 UTC (the final
check of §13.4 in the search and in the portfolio, the independent checker and the
verdict scripts under `Scripts/miplib`, both repair passes of the group), with the
reviewer's four test files in it.

- PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (built in debug; the
  release runner under `PKG/Scripts/miplib/.build` is built: **do not rebuild it**),
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-def04c` (`S/base` = PKG now:
  `Sources`, `Tests`, `Scripts`). Kits with
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap_scripts.sh <S> <PKG> <name>`
  (it takes `Sources`, `Tests` and `Scripts`).
- The review's tests are ALREADY in PKG (step (1) of the rules is then: run them, keep
  the red names): `Tests/ZTronLPOptimizerTests/ReviewDEF04GroupTests.swift`,
  `Tests/ZTronLPBranchAndBoundTests/ReviewDEF04GroupTests.swift`,
  `Scripts/miplib/selftest/test_review_def04_group_findings.py` and
  `…_confirmations.py` (`python3 -I <file>`; they find the scripts in the folder above).
- Read: the review,
  `/private/tmp/claude-501/s/149215044765/scratchpad/def04/review/group/report.md`
  (section 1: every number below is its measurement; each finding names the smallest
  repair its reviewer saw, NOT built; its tools in `…/group/tools/`, its output in
  `…/group/review.log`); `R/SPECIFICATION-v0.2.md` §13.4 (line 5928), rows DEF-04.7 and
  DEF-04.10, and §13.17 item 80 (grep `^80\. `).
- Whole targets for "what must not move": `ZTronLPOptimizerTests`; the Python tests
  `Scripts/miplib/selftest/test_*.py` (run each with `python3 -I`; the list of failing
  names before is yours to take first: 30 older finding tests are red by design) and
  `Scripts/miplib/selftest-check.sh` (40 of 40). Finding file for what you meet:
  `Tests/ZTronLPOptimizerTests/PortfolioRepairFindingTests.swift`, or
  `Scripts/miplib/selftest/test_rep_def04c_findings.py`.
- **Finding F1 of the review is NOT yours** (the final check in the search and the
  search's point on rows whose terms cancel: another agent has it, in
  `FinalCheck.swift`, `BranchAndBound.swift` and `TreeSearch.swift`): do not touch those
  three files. Another agent has changes to `Portfolio.swift` waiting in another copy
  (its last block, where the record of defenses is built): small contiguous hunks, and
  the line ranges of each in your report.

**The owner's two rules decide the direction.** (1) A defense must not refuse a healthy
case: it is weakened by the measured error instead. (2) A wrong answer, or a wrong
verdict, must not leave as right.

## High

**F2. The portfolio checks a point whatever the winner's status** (`Portfolio.swift`
near line 226, `if let point = winner.primal`): `Portfolio([Simplex(.dual)])`,
`Portfolio([Simplex(.primal)])` and `Portfolio([Automatic()])` turn a right `.infeasible`
into the numerical failure "the returned point failed its final check", and a member
stopped by its iteration limit too. Tests:
`anInfeasibleLPStaysInfeasibleThroughAPortfolioOfTheSimplex`,
`aMemberStoppedByItsIterationLimitStaysStoppedThroughAPortfolio`. The check is for an
answer that claims a point of the problem (`.optimal`, `.feasible`): say for every
status of the package what the portfolio does with its point now, and why (an
`.unbounded` answer's point and ray; a `.noSolution` with a point; a `.failed` one).

**F5. `verdict.py` near line 197:** an LP engine's "unbounded" on an integer model the
reference proves infeasible is called a contradiction ("✗"); the relaxation of an
infeasible integer model may have no best point: "?" there, as the same file says for
an optimum of the relaxation. Test:
`test_an_lp_engines_unbounded_on_an_integer_model_proved_infeasible_is_no_contradiction`.

**F6. `verdict.py` near line 217:** a relaxation's optimum beyond a known point is
ticked "✓ bound" when the reference is `=best=` (107 against a known point worth 100).
A false tick. Test: `test_a_relaxations_optimum_beyond_a_known_point_is_not_a_tick`.
Check every other place of `verdict.py` where `=opt=` and `=best=` are told apart for
the same slip, both senses (minimize, maximize), and the table of verdicts the row
gives: a test by name for each cell you touch, and
`…/group/tools/enum_verdicts.py` (the reviewer's enumeration of the rule) before and
after, with every cell that changes listed.

## Medium and low (the session's choice: repair, they are cheap and in the same lines)

**F3.** A stopped race whose best point is refused loses the healthy point of the other
member (`aStoppedRaceWhoseBestPointIsRefusedKeepsTheHealthyPointOfTheOtherMember`): in a
race that the limit stopped, the members' points are checked in the order of their
objectives and the first that passes is returned; the refusal of the better one stays
in the record of defenses.
**F4.** The same point passes its search's final check and fails the portfolio's,
because the portfolio checks at `Tolerances().primalFeasibility` whatever its members
use (`aPointThatPassedItsSearchsFinalCheckPassesThePortfolios`; 1 of 599 at a tolerance
scale of 100). An answer whose member ran its own final check (`finalChecks > 0` in its
record) is not checked again with another tolerance; one that ran none is checked as
today. No new public parameter (a `tolerances:` parameter of `Portfolio` is an open
choice for the owner: name it in the report, do not build it).
**F7.** The 40 cases of `selftest-check.sh` let 9 of 12 more broken checkers through
(`test_the_forty_cases_turn_red_for_five_more_broken_checkers`; the reviewer's
`tools/mutants.py`, `mutants2.py`): add the cases that catch them (the count the script
prints changes: say the new one first in the report; the older tests that pin "40 of
40" are left as they are, with a twin for the new count).
**F8.** An `optimal` record that came with no point is "✓" on its objective alone
(`test_an_optimum_that_came_with_no_point_is_not_a_tick`): no tick without a point that
was checked.

## Kits

`REP-portfolio` (F2, F3, F4), `REP-verdict` (F5, F6, F8), `REP-selftest` (F7), then
`REP-final` holding all. After `REP-final`: `ZTronLPOptimizerTests` against before
(build once, `swift test --skip-build --filter ZTronLPOptimizerTests`); every Python
test file and `selftest-check.sh`, every red name accounted for; the reviewer's chain on
its six real instances is NOT to be rerun (it needs the panel): instead run
`python3 -I Scripts/miplib/verdict.py` over the records the reviewer left
(`…/group/` holds them; its `tools/chain_read.py` reads them) and say whether any
verdict of those real records changes with your rules, and which.
