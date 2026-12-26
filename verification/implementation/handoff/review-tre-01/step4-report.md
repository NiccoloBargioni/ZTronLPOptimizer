# Review of step TRE-01.4 (reduced-cost fixing into the global bounds)

Reviewer model: `claude-opus-5-6`. Paths are under `MINE/tree/Sources/ZTronLPBranchAndBound/`
unless said otherwise. "Ran" = seen in a debug run in this tree; "read" = from the source only.

## Findings

### 1. CRITICAL (option on): the reduced costs and the checked bound are not of the same multipliers, and the search returns a wrong `.optimal`

Where: `TreeSearch.swift` `rootFixings(below:)` (633-646) with `BranchAndBound.swift` 680, 761
and 795-798.

What the code computes, for an integer column at its lower bound:

- d_j = c_j - (A^T y)_j with the engine's y as it ended (`SimplexEngine.makeOutcome`).
- z = min(objective, `CompiledLP.dualBound(y:near:missing:)`)
  (`Sources/ZTronLPCore/Model/ImpliedColumnBounds.swift`). Its step 1 first sets every y_i to 0
  that leans on a side its row does not have. z is the weak-duality value of the cleaned y',
  with d' = c - A^T y'.
- new upper = l_j + floor((cutoff - z)/d_j + 1e-9).

So d_j = d'_j - sum of a_ij y_i over the dropped y_i. Where a dropped term makes d_j > d'_j the
rule is tighter than N4 allows. `N4_rule_lower_below` and `N5_safe_rule` do not cover it (they
need D <= d(y)_j for the y of z); it is N5's second half,
`N5_bound_of_other_multipliers_cuts_the_optimum`. y' = y, and N4 covers the rule, exactly when no
row multiplier has the wrong sign on a one-sided row.

Whole search (ran): 7 columns, 4 rows, `Simplex(.primal, scaling: .none)`, heuristics `.none`,
deterministic, every other setting the default.

| | status | objective | bound |
|---|---|---|---|
| option off | `.optimal` | -0.2280 (x = 1e6, the optimum) | |
| option on | `.optimal` | -0.2140 | -0.2141, above the optimum |

The error is 0.014, about 140 times the default gap. The last row (lower side only) has the
multiplier -5.5e-8; x's reduced cost is reported as 2.97e-7 and is 7.75e-8 under y'. The
incumbent -0.2140 then fixes x <= 480,000 globally.

How often (ran, random models built to provoke it, so no measure of ordinary models):

- That family, 1,500 seeds, option on, heuristics `.none`: 2 wrong `.optimal` with the unscaled
  primal engine (seeds 391, 1175); 0 with the unscaled dual; 0 with the default primal.
- Attribution: with `rootFixings` returning nothing, 0 wrong; with the repair below, 0 wrong.
  The other counts did not move.
- Rule alone, DEFAULT engines and scaling, integer ranges of 1e4 and more and a penalty cost of
  1e5, 30,000 models: for some cutoff the fixing shut out the optimum by more than 2e-4 on 155
  models (dual) and 176 (primal), by up to about 0.01 in the cases I looked at. With a penalty
  cost of 1: none. I saw no whole search with default scaling end with a wrong `.optimal`.

Smallest repair (ran as a temporary mutant): where `runSearch` builds `rootState`, take
y_i = `rootReducedCosts[n + i]`, and for every wrong-sided y_i add a_ij y_i back to d_j. It is
one place, since `rootState.reducedCosts` is read only by `rootFixings`. With it the finding's
test and the 27 tests of `NodePropagationTests` pass. I did not rerun the 30,000 rule-level
models with it. The repair relies on the package's own engines: `NodeLPResult.dualBound` does not
tell an engine written by a user that its bound must be of the multipliers of `reducedCosts`, and
a better valid bound from elsewhere would cut the optimum too. That sentence belongs in its doc.

Sentences false until then: `NodeState.checkedBound` ("from the same multipliers",
`SearchTree.swift` 22) and `rootFixings` ("Each is valid below `cutoff`").

Test: `theGlobalFixingReadsTheReducedCostsOfTheCheckedBound`.

### 2. OLDER CODE, critical in itself, option OFF: the rule of the nodes returns a wrong `.optimal`

Where: `TreeSearch.swift` 539 (`slack = cutoff - parent.objective`). Not caused by this step;
found while attributing finding 1, and it needs the owner's eye because no option has to be on. It does take
`scaling: .none`, which is not the default.

The author reported this N5 gap as not shown in a search. It is shown here (ran): the model of
finding 1, `Simplex(.primal, scaling: .none)`, every search default, heuristics included, option
off: `.optimal` at -0.2140 against -0.2280. In 400 models of the family, the unscaled primal
engine with default heuristics gave 277 wrong `.optimal` (pseudocosts) and 208 (most fractional);
the unscaled dual 53 and 35. With default scaling I saw none.

Repair: the rule needs the checked bound and the matching reduced costs of the parent, as at the
root. Not tried.

Test: `theFixingAtTheNodesKeepsTheOptimumWithTheOptionOff`.

### 3. MEDIUM: the option's documentation promises a fixing that cuts switch off

Where: `BranchAndBound.swift` 97-99, against 749. The sentence says the global bounds are
tightened "by reduced-cost fixing at every improving incumbent". After one finished cut round
`rootCheckedBound` is nil and nothing is fixed globally for the rest of the search (ran:
`theFixingIsSkippedAfterAFinishedCutRound`). The author's reading 4b says so; the user's doc
does not.

The skip is safe, and wider than it must be: the root LP before the cuts has a valid pair over the
same columns and box, and the last re-solve returns n + m reduced costs, from which y and a bound
can be had (read). Repair: say it in the sentence, or compute the bound there.

Test: `theOptionSaysThatCutsSwitchTheGlobalFixingOff` (reads the source).

### 4. LOW: the global fixing is quadratic in the columns it fixes

Where: `merge` (`TreeSearch.swift` 517-523), called once per fixing on a list that starts empty:
k^2/2 comparisons at every improving incumbent. Ran, debug, thread CPU: 0.025 s for 800 fixed
columns, 0.40 s for 3,200 (16 times for 4 times the columns). The node rule shares the helper.
Repair: append in `rootFixings`, where each column occurs once.

Test: `theCostOfTheGlobalFixingGrowsWithItsColumns` (asks for at most 8 times).

## Checked and found sound

- Row as worded: starting from the checked bound and not the root's objective (4a) is the right
  departure, given N5; finding 1 is what is still missing from it.
- The +1e-9 inside the floor only loosens the rule; it cannot cut a point (read).
- The upper-bound side, its edge, and the refusal of a bound that is not whole (ran, new test).
- Continuous columns are not touched (read).
- The cutoff is the one the nodes prune with. Points exactly at it need not be kept (read).
- 60 small models with whole data, each with up to 12 cutoffs: no better point lost (ran, new test).
- The rule is applied at the root LP's own bounds, and the tree intersects (read).
- `globalCutoff` only falls, whatever the order of the writes (ran, new test).
- A crossed or empty node hands over the cutoff. Under an objective step that gives `.optimal` at
  the incumbent; without one the bound is the cutoff, within the gap. "Infeasible" cannot come
  from a fixing, since one is written only after an accepted incumbent (read).
- The incumbent is never tested against the global bounds (read).
- Determinism: one worker, and the write is awaited before its next node. With several workers the
  bounds, cutoff and pruned bound are written in one actor turn, so a race changes speed only
  (read). Four workers gave the optimum of the search without the option on 12 models (ran, new
  test); that is no proof of the absence of a race.
- Option off: this step's path in `offer` is one flag test (read).
- To know, no test: after a fixing `prunedBound` is at most the cutoff, so the reported bound is
  the cutoff, and the STB-03.6 contradiction check cannot fire for that incumbent.

## Mutants

| Mutant | Group's tests | My tests | How |
|---|---|---|---|
| m1: `rootCheckedBound = rootObjective` in `runSearch` (680) | survives | killed by `theSearchHandsTheFixingTheEnginesCheckedBound` | ran |
| m2: `rootCheckedBound = nil` after the cuts dropped (749) | survives | killed by `theFixingIsSkippedAfterAFinishedCutRound` | ran |
| m3: `from` always the lower bound in `rootFixings` | survives | killed by `theRuleAtAnUpperBound` | ran |
| m4: `globalCutoff = cutoff` without `min` | survives | killed by `theSmallestCutoffOfTheWritesStays` | ran |
| m5: reported objective as z inside `rootFixings` (THE mutant) | killed by `theGlobalFixingStartsFromTheCheckedBound` | also killed | ran |
| the pruned bound not lowered; the option's guard; objective in place of cutoff | killed | | read |

The first two models I gave the test for m2 let it pass, probably because an
earlier incumbent had already fixed the columns (not checked). The model in the file (capacity 13) was picked from a scan of 72 with and without the
mutant.

Not run as mutants: the sign of d, and the floor.

`TreeSearch.swift`, `SearchTree.swift` and `BranchAndBound.swift` were edited for mutants and are
back byte for byte; `cmp` of these three and `Constants.swift` against `MINE/scratch/` is clean.

## Test file

`ReviewTRE01Step4Tests.swift`: 10 tests, 4 red (one per finding), 6 green. Last run: 4.7 s of
tests; 9.7 s user + 1.7 s system CPU for the whole `swift test` command. Output in
`MINE/review.log`. `NodePropagationTests` ran on the restored source: 27 green.

## Not checked

- No release build, no corpus model, no whole target.
- No whole search with a cut family on beyond the skip test; no `InteriorPoint` run (read only).
- The repair of finding 1 on the 30,000 rule-level models; any repair of findings 2 to 4.
- Columns with a missing bound, where z stands on the reach (§13.17 item 45 (a)).
- Reduce-mode searches with the option on (read only).

## For other steps

- For step 6 (F1): F1 is not only its continuous half. With the option on, heuristics `.none` and
  default engines and scaling, the family of finding 1 ends `.numericalFailure` on about 150 to
  170 of 400 models where the search without the option is `.optimal`; the message names an
  integer bound one unit loose (x1 >= 9,999,999 for 1e7). Unchanged with `rootFixings` returning
  nothing, so it is not step 4's. With default heuristics and scaling: 0.
