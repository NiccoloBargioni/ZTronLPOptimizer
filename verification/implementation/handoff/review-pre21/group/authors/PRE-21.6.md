# The author's report: PRE-21.6 (Fable 5.2 at high effort), and what the session did after it

Saved by the session from the author's final message. 85,674 tokens, 14 tool calls;
23:49:52 to 23:53:56 on its clock.

**Result: built; the row's own test green; but the filter `PresolveMILPTests` as a whole
was not: three older tests of that suite failed by the change, and two more older Core
tests. The author repaired none, as the brief says, and made the kit.**

Files changed by the author:
- `Sources/ZTronLPCore/Model/Presolve.swift`: `.all` gains `.boundTightening`; doc comments
  of `.all`, `Rules.boundTightening`, `Mode.boundsOnly`, `Statistics.boundsTightened`.
- `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`: the doc comment of
  `record(_:rule:boundsTightened:)` only.
- `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`: `tighteningFindsSomethingOnMostInstances`
  and `theDefaultRunInModeFullIsTheRunWithoutM1` (seeds 0 to 7).
- `Tests/ZTronLPSimplexTests/ReviewPRE18SimplexGapTests.swift`: the test renamed to
  `theInfeasiblePlantSurvivesTheLPPresolveBecauseM1RunsOnlyWhereRowsStay`, comment and
  expectations brought up to date.

Red run (before `.all` changed): `M1 fired on 0 of 40 instances in the default run of mode
.boundsOnly`. Green: 33 of 40, 71 bounds tightened; on 200 (debug build, count set and set
back): 174 of 200, 355 bounds. The plant of PRE-18.1 in mode `.boundsOnly`, measured:
`infeasible("row c10 cannot hold: its activity is at most 1.5, below its lower bound 3.0")`;
in mode `.full` still `.reduced`.

The five older tests that failed by the change (none in the list of 193):
1. `PresolveMILPTests/tighteningIsGatedByItsRule()`: loops over `[Rules.all, Rules.v01, []]`
   as rule sets without the member.
2. `PresolveMILPTests/aRunCountsWhatM1Tightened()`: `rules: .all` is its run "without".
3. `PresolveMILPTests/tighteningThatCrossesBoundsIsInfeasible()`: the same.
4. `PresolveTests/forcingRowsAreInTheDefaultRules()`: spells `Rules.all` out without the
   member.
5. `ReviewPRE14GroupGapTests/inBoundsOnlyTheRuleNeitherMergesNorGivesAVerdict()`: expects
   the default run in mode `.boundsOnly` to give no verdict on a duplicate-row pair whose
   ranges do not meet; it now gets "row c1 cannot hold: its activity is at most 4.0, below
   its lower bound 5.0". **A change of behaviour, not only of a rule-set literal: the root
   presolve of branch and bound now decides that model.**

Decisions of the author: the kit made although the suite filter was red; the plant's
outcome asserted by pattern, not by its reason string; the second test's name and seeds.
A slip: one command would have written a log outside the allowed folders; it was denied
before anything ran, and the measurement was redone without it.

Not checked by the author: a release build; the whole suite; `ZTronLPBranchAndBoundTests`
("what M1 at the root does to branch and bound's tests is unmeasured").

## What the session did after the report (23:55, in the scratch copy, then the kit cut again)

The session, not an author, brought the five tests up to date; each is a test that names
the default rule set, and the step changes that set:

- 1 to 3 and two neighbours that mean the same (`PresolveMILPTests`, 6 places): a new
  `static let withoutM1 = Rules.all.subtracting(.boundTightening)` stands where `.all`
  stood for "the rules without M1".
- 4 (`PresolveTests.swift`): `.boundTightening` added to the spelled-out set, with a
  comment line.
- 5 (`ReviewPRE14GroupGapTests.swift`): the claim on the duplicate-rows rule is tested
  with the default rules without M1, as before in substance; added after the loop: with
  the default rules as they stand, the pairs that merge or move are left as before, and
  the pair whose ranges do not meet (x + 2y ≥ 5 against x + 2y ≤ 4, a model without a
  feasible point) is `.infeasible`.

After that: the Core target with the PRE-18 gap suite, 903 tests, 63 failing names, all
among the 193 of before the group; `PresolveMILPTests` passes (19 tests). The author's kit
is kept as `kits/PRE-21.6.as-the-author-left-it`. **Judge whether each of the five is a
test brought up to date and not a test bent to pass.**
