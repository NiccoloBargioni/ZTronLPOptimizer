
# Review of group PRE-22 (P2, P3 and P4 as bound changes in mode `.boundsOnly`)

**Findings: 1 critical, 1 high, 1 medium, 1 low.** The low one is older than the group.

S = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22`. Every test named below is in my copy `S/review/pkg`. Logs are in `S/review/logs`, HiGHS models and runs in `S/review/highs` (`runs.txt`), scripts in `S/review/scripts`. Nothing was written outside `S/review`. Every source mutant was put back, checked with `cmp`, and `diff -rq` of my `Sources` against `S/pkg/Sources` is empty. Everything ran as a debug build.

## Findings

### 1. Critical: P3 cuts off an integer point that satisfies the model exactly, in the default search
**What should hold:** the root presolve keeps every integer point that satisfies the model exactly. At the very least it keeps the optimum.

**What happens:** `forcingSide(row:)` lets a slack of rounding size count as forcing:
- σ = 1e-12 × the row's magnitude;
- ρ = 1e-10 × the smallest |a_ij|·max(1, |b_j|).

For an integer column with |b_j| ≥ 1e10 and |a_j| ≤ 1e-7, that slack is a whole integer step or more. `forcingRowsAsBounds()` then fixes the column at its bound and drops the other value.

**Smallest model** (`ReviewPRE22Models.forcingWithinRoundingOfAnIntegerColumn`):
- minimise `−x + y + (2e10 − 1e5)`
- subject to `5e-8·x + y ≤ 101000 + 9e-8`
- x an integer in [2e10, 2e10 + 1]; y in [1e5, 1e5 + 5e-4].

**Exact arithmetic** (`S/review/scripts/p3_integer_room.py`, `fractions.Fraction`):
- d = −9.0004e-8; σ = 1.01e-7; ρ = 1e-7. Both tests pass.
- The slack is 1.80 units of x.
- x = 2e10 + 1, y = 1e5 satisfies the row exactly, 4.0e-8 below the bound.

**Why P3 gets the row:**
- M1 leaves x alone: its implied bound 2e10 + 1.8 rounds to the bound x already has.
- M1 leaves y alone: the improvement, 5e-4, is below M1's threshold.
- So P2 does not free the row first, and P3 fires in the default run.

**Results:**
- Default presolve: x fixed at 2e10.
- Default search: "optimal", objective 0.
- Search without the three members: "optimal", objective −1.
- HiGHS 1.16.1, with and without its presolve: optimal, −1 at x = 2e10 + 1 (`S/review/highs/p3-integer-room-default.lp`).

**Test:** `ReviewPRE22SearchFindingTests/p3KeepsAnIntegerPointThatTheRowsRoundingSizeSlackAdmits` (`Tests/ZTronLPBranchAndBoundTests/ReviewPRE22SearchFindingTests.swift`). Red output: `S/review/logs/red-search-findings.log` (presolve xu 2e10; objective 0.0).

When x's range is 3 instead of 1, M1 tightens first and the answer is right (−1). The defect needs M1's improvement threshold to keep M1 off.

### 2. High: a default answer outside the tolerances — P2 frees a row, then a later rule moves a column outside the box P2 judged
**What should hold:** the default search's point satisfies the model as given within the feasibility tolerance, as the search without the three members does.

**What happens:**
- P2 frees a row in pass 1.
- In the same pass, after P2, the singleton-row rule gives a column the row's value, outside its bound (gap 5e-8, within the tolerance).
- The freed row is missed by |a|·gap.
- The search applies `IncumbentRule` to the presolved problem, where the freed row has infinite sides, so nothing checks it.

**Smallest model** (`ReviewPRE22Models.freedThenLoosened`):
- minimise `−x1 + x2 + x3`
- R0: `1e6·x0 + x1 ≤ 1e6 + 1`
- R1: `1000·x0 ≥ 1000·(1 + 5e-8)`
- R2: `x2 + x3 ≥ 1.5`
- x0, x1 in [0, 1]; x2 an integer in [0, 3]; x3 ≥ 0.

**Results:**
- Default search: "optimal", 0.5, x = [1.00000005, 1, 1, 0.5], reported violation rows 0.04999999993.
- Without the three members: "optimal", 0.55, with R0 held (row violation 1.2e-10).
- The miss grows with the coefficient (it is big·eps), so no limit holds it.
- HiGHS: "infeasible" with its presolve; "optimal", 0.55 with R0 held, without it (`S/review/highs/freed-then-loosened.lp`).

**Test:** `ReviewPRE22SearchFindingTests/aRowFreedByP2StaysHeldWhenALaterRuleMovesAColumnOutOfTheBox`. Red output: `S/review/logs/red-search-findings.log`.

**Answer to brief A:**
- Yes, through the singleton-row value.
- The midpoint of `normalizeBounds` does not come after P2 in a pass: it runs at the start of the pass, so I found no path that way.
- M1's crossing comes before P2 in the same pass, so it can only do this from a later pass. I did not construct that case.
- The documented `.full` limit ("missed by at most |a_ij|·g", `PresolveRules+RedundantRows.swift:59-82`) is now unguarded in the search.

### 3. Medium: the incumbent rule no longer sees a row P2 freed
**What should hold:** a point the search may take as an incumbent satisfies every row of the problem as given within the rule's allowance.

**What happens:**
- Model: `1e6·x0 + x1 ≤ 1e6 + 1`, x0, x1 in [0, 1] (`plainRedundantRow`). Nothing in the data is off by a hair.
- Point: x0 = 1 + 0.9e-7, x1 = 1. The row as given is missed by 0.09.
- `IncumbentRule.admits` on the default presolved problem: true.
- On the problem as given: false.
- On the presolved problem without the three members: false. That was the search's problem before the group.

**Test:** `ReviewPRE22SearchFindingTests/theIncumbentRuleStillGuardsARowThatP2Freed`. Red output: `S/review/logs/red-search-findings.log`.

**Not shown end to end:** a node engine returning a column outside its bound by up to its tolerance. I did not construct one, hence medium.

### 4. Low, older than the group: the passes take turns to `maxPasses`
**What should hold:** the passes stop once the bounds stop moving.

**What happens** on an integer x in [2, 3] with the row `x ≥ 3 + 1.6e-9`:
- The singleton-row rule writes xl = 3 + 1.6e-9 in every pass.
- The integer rounding rounds it back to 3 at the start of the next pass.
- The bounds are final after one pass, but the run goes to 20 passes: 20 firings each, 40 bounds counted; at 21 passes, 21 firings.
- The same happens without the three members.

**Test:** `ReviewPRE22FindingTests/theSingletonRowAndTheRoundingDoNotTakeTurnsForever` (`Tests/ZTronLPCoreTests/ReviewPRE22FindingTests.swift`). Red output: `S/review/logs/red-core-findings.log`.

I found no test or specification line that files it.

## Confirmations (green: `S/review/logs/green-search-confirmations.log`, `S/review/logs/green-core-confirmations.log`)

- **C, the session's "kind 3" answer.**
  - The mechanism (`ReviewPRE22ConfirmationTests/theKind3ChainIsM1ThenP2ThenP4ThenP2`):
    - Pass 1: M1 fixes x1 at 1.00000005. P2 frees rows 0, 1, 3 and the equation's lower side. P4 fixes x0 and x2 at 0.
    - Pass 2: P2 frees the equation's upper side, reached at 1 + 5e-8, within τ = 1e-7.
    - Totals: M1 2, P2 5, P3 0, P4 2.
  - Why M1's second pass does not report a crossing on x2 (the authors' open point): the problem is 5e-8 in the row's units, inside the tolerance, and the side that held x2 up is freed in that pass.
  - The point is admitted by `IncumbentRule` on the problem as given (`theKind3AnswerIsWithinTheIncumbentRule`).
  - HiGHS (`S/review/highs/runs.txt`), all claims of `PresolveM2AnswerTests` confirmed:
    - mixed model: optimal, 2.5, with and without its presolve, at x1 = 1 (the row missed by 5e-8; ours misses the bound by 5e-8 instead);
    - LP: infeasible with its presolve, optimal without.
  - The file the test cites, `handoff/redgreen-pre22/highs/misses-by-5e-8.lp`, exists.
  - A larger miss through P2 and P4 alone cannot happen: it stays below τ in the row's units, which is the incumbent rule's own row allowance. With a later loosening it can (finding 2).
- **C, other points.**
  - Maximised models: 150, P4 fired on 116, no difference with and without the three members (`maximisedModelsAnswerAsWithoutM2`).
  - P4's integer guard and the order inside the function: covered by the authors' tests and by mutant MF (below). Swapping the integer check and the equal-bounds skip is equivalent.
  - The record of a column that improves forever has no reader in this mode. Only two `.boundsOnly` runs exist in Sources (`BranchAndBound.swift:262` and `:628`), and both read only `outcome` and `reduced`. Nothing can answer "unbounded" from it.
- **H, the default search against the search without the three members.**
  - 600 mixed models (300 with every coefficient ≥ 1, seeds 10 000 on; 300 down to 1e-6, seeds 20 000 on), primal and dual node engines.
  - P2 fired on 474, P3 on 67, P4 on 424. 538 answered optimal by default.
  - One model differs, with both engines: seed 20 234. The default answers "optimal", −4980588008.537953. Without the three members it answers "infeasible": M1 alone makes x1's bounds cross, an M1 problem like seed 119 of the PRE-21 review.
  - The default is right: the model's own anchor is admitted. HiGHS with its presolve gives −4980588008.54, without it −4980587998.4 (`S/review/highs/h-20234.mps`).
  - Test: `theDefaultSearchAnswersAsWithoutM2OnMixedModels`, pinned to [20234].
  - The authors' "P3 never fires in a default run" does not hold here: it fired on 67 of 600 models. Finding 1 is one such row.
- **F.**
  - The default presolve, P4 in, keeps the optimum: 1500 dyadic pure-integer models, P4 fired on 1156, no optimum lost, none wrongly infeasible (`theDefaultPresolveKeepsTheOptimumOnDyadicData`). That fills the gap left when the "every point" tests took `.dominatedColumns` out.
  - The tree still refuses the point of aggregation 11 on the default problem (`theTreeStillRefusesThePointOfAggregation11`).
  - The updated tests I read are honest. Taking P4 out of the "every point" tests is what `fix_lower_drops_points` asks for. `boundsOnlyKeepsEveryRowAndColumn` still checks m, n and the identity mapping. I found no comparison that passes only because both sides now do the same thing.
- **D, the passes end.** On 280 models (both families of `PresolveMILPTests` and 200 nearly crossed models):
  - the bounds are final after at most 5 passes;
  - 20 passes and 200 give the same bounds everywhere;
  - 3 models keep firing past 20 passes, with or without the three members: finding 4, which predates the group (`thePassesEndOnTheFamilies`).
- **E, mode `.full` is what it was.** By reading the diff: `redundantSides(row:)` is a verbatim move. `forcedColumns` returns nil where the old loop gave up, with the same effect. `dominance(column:)` is the old body. The gates and order of `.full` are unchanged. I did not run a differential against a base build.
- **I, cost** (debug, best of 3, `ReviewPRE22CostTests`):

| model | default | without the three members | difference at 100 passes |
|---|---|---|---|
| 3000 rows × 3000 columns | 0.43–0.54 s | 0.30–0.40 s (about +40 %) | none |
| MIPLIB 3, 10 models | 0.7 to 9 ms | 0.3 to 7 ms (up to 2.2× on lseu) | none |

## Test gaps (mutants run against the six suites of the group: `S/review/logs/mutant-*.log`, `S/review/scripts/mutate.py`)

| Mutant | Change | Result |
|---|---|---|
| MA | `redundantRows()` before `boundTightening()` in `runPasses` | **Survives every test of the group**; killed only by my `m1RunsBeforeP2InThePass` and `theKind3ChainIsM1ThenP2ThenP4ThenP2` |
| MC | P3's crossing guard removed | killed by `aRowWithCrossedBoundsIsNotForced` |
| ME | P2 bounds form with `rowCount ≥ 1` | killed by `aRedundantRowOfOneColumnIsLeftAlone` and `boundsOnlyKeepsEveryRowAndColumn` |
| MF | P4's integer guard removed | killed by `anIntegerColumnIsFixedAtAWholeBoundOrLeftAlone` |

- Equivalent, by argument: P3 counting `replaced += 1` instead of `ends`.
- The enumeration tests of 22.4 and 22.5 use integer data and whole bounds. They cannot see MF, any tolerance mutant, finding 1 or finding 2.
- The group has no test where a bound is loosened after P2, none with integer bounds ≥ 1e10, and no search test except the session's one.

## Sentences

- `Tests/ZTronLPCoreTests/PresolveMILPTests.swift:726-728, 939-941, 1211-1213`: "and in mode `.boundsOnly` that function still does nothing". The bodies now assert the hand-over.
- `PresolveMILPTests.swift:1256`: "The three rules of 22.1 to 22.3 are not in the presolve's pass yet (that is 22.5)". Stale.
- `Sources/ZTronLPBranchAndBound/TreeSearch.swift:423`: "`IncumbentRule`, on the problem as given". It is the presolved problem, with rows freed (finding 3).
- `Sources/ZTronLPBranchAndBound/BranchAndBound.swift:257-260`: "integer bounds rounded inward and singleton rows turned into bounds … (and the root analysis describes the problem as given)". Stale: rows are freed and columns fixed.
- `BranchAndBound.swift:621-623`, `rootCuts`: "(all of the feasible ones)". False since P4, which keeps an optimum and not every feasible point.
- `Tests/ZTronLPBranchAndBoundTests/RowAgainstABoundEngineTests.swift:276-279`: "the three without presolve and the branch and bound answer 'infeasible'". False for `merge(5e-8)` since PRE-22.5.
- `Sources/ZTronLPCore/Model/PresolveRules+ForcingRows.swift:139`, "Integer columns (the rule is MILP-safe)", and `PresolveRules+MILP.swift:403-404` and `:432`, "admits rounding and no tolerance". Both are false in effect where |b_j| ≥ 1e10 (finding 1). Line 139 is older text; the group makes it matter by running P3 on mixed models by default.

## Not checked

- No release build of my tests; no whole-suite run; lint not run on my files.
- No differential run of mode `.full` against the base.
- No end-to-end case for finding 3 (an engine leaving a column outside its bound).
- No loosening through M1's crossing in a later pass after P2.
- No other mutants beyond MA, MC, ME and MF.
- No Lean: the arithmetic rests on the Python script.
- Whether finding 4 is filed elsewhere under other words: I searched only the repository's tests and the specification.

