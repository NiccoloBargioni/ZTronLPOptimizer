# Review of group MPR-01 (mode `.reduceMILP`, its primal postsolve), 2026-12-22

The frozen tree `tree/` was reviewed and built in debug, one build at a time. I wrote only these files:

- `tree/Tests/ZTronLPCoreTests/ReviewMPR01FindingTests.swift`: 3 tests, all red.
- `tree/Tests/ZTronLPCoreTests/ReviewMPR01ConfirmationTests.swift`: 6 tests, all green, plus the oracle and model support enum.
- This report.
- `scratch/` and `logs/`.

**Restored byte for byte.** Each mutant's file was copied back from `scratch/orig/` and checked with `cmp` after every run ("restored" each time; see `scratch/mutants/*.log` and the runner `scratch/mutate.py`). At the end, all 105 Swift files under `tree/Sources` matched the sha1 list taken before any edit (`scratch/sources-sha-before.txt` against `scratch/sources-sha-after.txt`). Every file of `scratch/orig/` was also compared with `cmp` against the tree, and none differs.

**Timing of my two suites in debug:**

| Suite | Tests | Result | Time |
|---|---|---|---|
| Findings | 3 | 3 red | 0.003 s |
| Confirmations | 6 | 6 green | 1.24 s |

The logs are `logs/review-findings.log` and `logs/review-confirmations.log`.

## Findings, most serious first

### R1 (high): M1's crossing settlement moves a column out of its own box, and the optimum is lost by 0.05

**Where:** `PresolveRules+MILP.swift:154-158`, in `tighten`: "A crossing within the tolerance: the column takes the row's value."

**The model:**
- min −x1 + y + z
- R0: 1e6·x0 + x1 ≤ 1e6+1
- R1: x0 + y ≥ 1+5e-8
- R2: z ≥ 0.5
- x0, x1 in [0,1], y in [−1,0], z integer in [0,3]

**What happens:**
- The point (1, 1, 0, 1) misses R1 by 5e-8, which is within the tolerance. Its objective is 0.
- HiGHS returns objective 0 with x1 = 1, with presolve on and with it off (`scratch/highs/crossB.lp`, run).
- M1 reads R1 as x0 ≥ 1+5e-8 against x0 ≤ 1. It settles the crossing at the row's value, so x0 = 1.00000005, outside its box by 5e-8.
- R0 then gives x1 ≤ 0.95.
- The expanded optimum of `.reduceMILP` under `Rules.milp` is (1.00000005, 0.95, 0, 1), with objective 0.04999999993.
- Mode `.full`, which has no M1, gives 5e-8.

**How I know:** I ran it.

**Scope:**
- This is new to `.reduceMILP`, through decision 2.
- Mode `.boundsOnly` under the default rules ends with the same bound x1 ≤ 0.95. That predates the group. It is the root presolve of branch and bound, a default path, and I did not run the search on it (see "Not checked").

**Decision 5:** this answers it. A second path loses the optimum, and it needs no P2: the mover is M1's settlement, not the singleton row.

**Smallest repair:** where `tightensWhereItRemoves`, or everywhere if the owner prefers, settle a one-ended crossing within the tolerance at the column's own end (the one not replaced). That end is inside the box and misses the row by less than the tolerance. Otherwise, leave the row to be judged as the singleton-row rule judges it. This is the owner's pick: it departs from the "row's value" choice of 2026-12-14.

**Test:** `ReviewMPR01FindingTests/m1sCrossingSettlementKeepsTheOptimumInModeReduceMILP`.

### R2 (high by the brief's scale: a false claim in a doc comment; nothing reads the flag)

**The claim:** `hasDualPostsolve` is true for `.boundsOnly`, but that mode's duals do not come back as duals of the model once M1 fires.

**Where:**
- the flag is set at `PresolveWorkspace.swift:1356` (`!tightensWhereItRemoves`);
- the doc is at `Presolve.swift:470-485`;
- spec row MPR-01.6 says "true otherwise".

**What happens:**
- The doc says `.reduceMILP` owes no dual postsolve because "rule M1 tightens column bounds there and records no step". That is just as true in `.boundsOnly`, where M1 is among the default rules.
- On the author's model `boundOfM1AtTheOptimum` (min −x−y, 2x+3y ≤ 12.5, x−y ≥ −2.5, box [0,10]²), `.boundsOnly` writes x ≤ 6.25.
- The pair x = (6.25, 0), y = (−1/3, 0) is optimal for the reduced problem.
- `expandDual` returns y unchanged, and on the model the pair misses optimality by 0.3333.
- Meanwhile `hasDualPostsolve` is true.

**How I know:** I ran it.

**Effect:** nothing in Sources calls `expandDual` or `expandBasis` on a result. The search of MPR-02 will be the first reader.

**Smallest repair:** make the flag false wherever M1 fired, in `.boundsOnly` too (`statistics.fired(.boundTightening) > 0`). Or keep the value and change the row and the doc to say that `.boundsOnly` duals are those of the tightened problem.

**Test:** `ReviewMPR01FindingTests/aResultThatSaysItHasADualPostsolveExpandsOptimalDualsToDualsOfTheModel`.

### R3 (high by the brief's scale: false claims in doc comments; no wrong number)

**The claim:** five comments still say M1 runs in `.boundsOnly` only, or that its postsolve is the identity. MPR-01.3 made that false.

**Where:**
- `Presolve.swift:228`: the `Rules.all` doc, "since it runs in mode `.boundsOnly` only".
- `Presolve.swift:392`: `boundsTightened`, "rule M1, mode `.boundsOnly` only".
- `PresolveWorkspace.swift:222`: the `record()` doc, ".boundTightening ... (mode `.boundsOnly` only; no step)".
- `PresolveWorkspace.swift:1171`: the `runPasses` doc, "and in mode `.boundsOnly` only".
- `PresolveRules+MILP.swift:3-4`: the file header, "A rule of mode `.boundsOnly` ... the postsolve is the identity".

The same file's `boundTightening()` doc (line 168) and the option doc (line 361) were updated; these five were not.

**How I know:** I read them, and the test checks the five sentences in the source text.

**Smallest repair:** reword the five sentences: "modes `.boundsOnly` and `.reduceMILP`; in the latter it records no step and owes no dual postsolve".

**Test:** `ReviewMPR01FindingTests/noDocCommentSaysM1RunsInModeBoundsOnlyOnly`.

**Not reported again:** the known finding `ReduceMILPFindingTests/theExpandedOptimumHoldsTheFreedRowIn…` (P2, then a singleton row, misses R0 by 0.05). I built a variant where M1's settlement follows P2's removal of R0 (model A in `scratch/ReviewMPR01Probes.swift.txt`, `probeCrossing`). It did not miss: the singleton row took y first, and x0 stayed at 1.

## The five decisions

1. **The `.column` reading in a removing mode: agree, with a caveat.**
   - The reason holds: the `.row` reading's propagator reads the problem as given, which is wrong after P8 merges.
   - But the option is silently ignored in `.reduceMILP`, and the `.column` reading's documented cost becomes reachable there.
   - On 15000 models with tolerance-sized noise (`noisyModel`, seeds 0..<15000; logs `logs/probe-noisy2.log` and `logs/probe-noisy2b.log`), compared with brute force:

     | Run | False `.infeasible` | Lost optimum |
     |---|---|---|
     | `.reduceMILP`, `Rules.milp` | 163 | 37 |
     | `.reduceMILP`, without M1 | 139 | 27 |
     | `.full` | 139 | 27 |
     | `.boundsOnly` | 157 | 32 |

   - So M1 adds 24 false-infeasible and 10 lost answers per 15000 models.
   - Every one I took apart belongs to the known class "the snap is read in the column's units, tighter than the tolerance the search admits on a row" (`BoundTighteningToleranceFindingTests`, §13.17 item 42):
     - seeds 13591 and 14199: rows scaled by 1e-3; x0 ≥ 2.00000015 is rounded to 3. HiGHS returns 4.74999991 with and without presolve; `.reduceMILP` returns 6.75;
     - seeds 1409, 2504 and 5486: singleton-row integer rounding with `integerSnap` 1e-9 (`.full` does the same on `fixed.lp`).
   - I did not file these again. The option's doc should say that `.reduceMILP` has no remedy for them.
2. **M1 in `.reduceMILP` on an LP too: agree.**
   - It follows the row, and the replacement test of row 1 is honest.
   - Exact models: 0 wrong answers in 3000.
   - The cost under noise is the class above, plus R1.
3. **M1 in front of P6, guarded by `impliedFreePromisesHold()`: could not break it.**
   - I read it: the guard re-checks every promise over the final box, which holds M1's bounds, and P6's τ is ≤ 1e-7/|a|.
   - P6 fired on 402 of 3000 exact models with no disagreement.
   - P6 fired on 26 of 400 noisy models; the worst miss of the expanded point was 3e-8 (confirmation test).
   - "Not proved with tolerances" is a fair statement.
4. **`integerSnap` judges, `.infeasible` only for fixed columns: agree.**
   - I found no path by which an integer column leaves at a value that is not whole:
     - the rules that can remove an integer column are fixed, forcing, dominated and empty columns, and all of them pass `leavingValue`;
     - P5, P6 and P8 are gated by `allows`;
     - `normalizeBounds` runs before P4 and before the empty-column rule.
   - Every expanded point was exactly integral on 3000 exact and 15000 noisy models.
   - The stricter judgement means 2+5e-7 fixed is `.infeasible` where `Tolerances.integrality` would admit it. That is consistent with rule 6.
5. **Known P2 finding: not reported again.** Another path loses the optimum: R1, through M1's settlement, with no P2. No other path that loses a row was found.

## Checked and found sound

- **Item 1, `.full` on an LP and `.boundsOnly` are unchanged bit for bit.**
  - Method: fingerprint over 3440 models (200 planted LPs, 200 planted MILPs, 3000 seeded mixed models, 40 `leavingInstance`s). The fingerprint covers outcome, mapping, the whole reduced problem with its matrix, statistics, the unbounded record, and `expandPrimal`, `expandDual` and `expandBasis` of fixed vectors.
  - It was taken on this tree, then with the group's source hunks reversed (`scratch/before/`, copied in for one run and restored, `cmp` clean).
  - Runs `.full`/default, `.boundsOnly`/default and `.boundsOnly`/`Rules.milp` are identical in all 3440 × 3 lines.
  - Only `.full` without `.integerRounding`, which is not a default, differs (386 models): those are the MPR-01.4 paths.
  - Pinned in debug on a 420-model subset by `theDefaultPathsAreThoseOfBeforeTheGroupBitForBit` (FNV constant). It kills the "M1 in `.full`" and "P8 with one continuous column" mutants.
- **Item 2, who calls `.full` on a problem with integers.**
  - The engines (`Simplex.swift`, `InteriorPoint.swift`) call `relaxed()` before `.full`.
  - Branch and bound uses `.boundsOnly`.
  - The only caller is the MIPLIB panel runner, `Scripts/miplib/Sources/Runner/main.swift:251`, which only counts.
  - With default rules `.full` on a MILP is unchanged (fingerprint), so no caller gets a different answer.
- **Item 3, validity.**
  - 3000 seeded mixed models: `.reduceMILP`/`milp`, `.full` and `.boundsOnly` all agree with brute force (exact rational-free oracle: integer enumeration plus vertex enumeration), with 0 disagreements.
  - Of these, 2062 have an optimum, 362 are infeasible and 576 unbounded.
  - Rules that fired: M1 2123, P2 1108, P3 79, P4 2121, P5 632, P6 402, P8 214, fixed 734, singleton rows 1910.
  - Pinned on 300 at 1e-9 by `reduceMILPKeepsTheMixedIntegerOptimumOfSeededModels`.
- **Item 4, the postsolve maps.**
  - `expandPrimal` on `.reduceMILP` gives whole integer columns and stays within 1e-9 of the model on exact models. Under noise it stays within the feasibility tolerance, not 1e-9: M1's settlement, P2's τ and P6's τ each allow up to 1e-7. This is by design and was there before in kind.
  - `expandDual`, `expandBasis` and `expandPrimalRay` return the original's shapes (m duals; n+m statuses with m basic; n entries) on 200 models (`thePostsolveMapsOfAReduceMILPResultHaveTheShapeOfTheModel`). Their values where M1 fired are the author's two open findings.
  - `hasDualPostsolve` is false for every `.reduceMILP` result. As a warning it is enough only if MPR-02 reads it. It does not cover `.boundsOnly` (R2).
- **`allows` and the gates.** P5 (`SlackColumns.swift:116`), P6 (`FreeColumnSingletons.swift:383`) and P8 (both columns, `DuplicateColumns.swift:141,161,216`) all ask `allows`.
- **HiGHS runs.** HiGHS was run on the R1 model, on seed 13591 and on the fixed-column singleton model (`scratch/highs/`).

## Mutants

Each mutant was run against the group's tests (filter `PresolveMILPTests|PresolveReviewFindingTests|ReduceMILPFindingTests`: 115 tests, 27 red at baseline), and its kill was judged by new failures against that baseline. The survivors were then run against my confirmation suite. Every file was restored and checked with `cmp` after each run.

| Mutant (file) | Group's tests | Killed by |
|---|---|---|
| P8 allowed when one column of the pair is continuous (DuplicateColumns: loop filter dropped, `&&` → `\|\|`) | killed | `integerColumnsAreNotSubstituted` and 2 more; also my `reduceMILPKeeps…` and `theDefaultPaths…` |
| M1 gate lets `.full` run (MILP) | killed | 6, e.g. `inModeFullTheRuleDoesNothing`; also my `theDefaultPaths…` |
| `leavingValue` judges with `integrality` (Workspace) | killed | `aFixedIntegerColumnLeavesAtAWholeValueOrTheRunIsInfeasible` |
| `.row` fallback removed (MILP) | killed | `inARemovingModeM1TakesTheColumnReading` |
| `hasDualPostsolve` true in `assemble` (Workspace) | killed | `reduceMILPHasNoDualPostsolve` |
| `hasDualPostsolve` true in `infeasible()` (Presolve) | killed | `reduceMILPHasNoDualPostsolve` |
| `leavingValue` returns the value (no snap) | killed | 7, e.g. `integerColumnsLeaveAtIntegers` |
| forcing rows: whole value not substituted | killed | `aForcingRowIsLeftAloneWhereAnIntegerColumnWouldLeaveAtAFraction` |
| forcing rows: `guard whole` dropped | killed | the same |
| empty columns: unbounded record before the guard | killed | `anIntegerColumnWithoutRowsIsNotTakenAtABoundThatIsNotWhole` |
| `tightensWhereItRemoves` true in `.full` | killed | 7 |
| M1 in `.reduceMILP` only with integer columns | killed | `m1RunsInThePassOfReduceMILPAndStaysOutOfModeFull` and 2 more |
| **`allows` as `!S.isSuperset(of: rule)`** | **survived** | my `aSetOfSeveralMembersIsAllowedOnAnIntegerColumnOnlyWithoutTheThree` (the doc's multi-member rule) |
| **fixed columns: no `setBounds` to the whole value** | **survived** | my `aFixedIntegerColumnWithinTheSnapIsFixedAtTheWholeNumberFirst` (the doc's "fixed at that number first") |

Twelve of 14 were killed by the group's tests. My tests kill the 2 survivors. Both survivors give the same reduced problem in every path I found: they break documented behaviour, not answers.

## Not checked

- **Branch and bound on the R1 model in `.boundsOnly`.** This is a default path, and the bound x1 ≤ 0.95 is there before the group. I may write tests only in `ZTronLPCoreTests`, and the search was not run. If the search answers 0.05, it is a critical in code older than the group, for the owner.
- **Release build.** Everything here is debug.
- **Lean.** I read `lean/REPORT.md` and did not compile anything.
- **HiGHS source.** I did not read `HPresolve.cpp`. HiGHS was used only as a binary.
- **The `.row` reading.** Its behaviour in `.boundsOnly`, and the measurement that would choose between the readings.
- **Dual and basis values.** Their values on `.reduceMILP` beyond the author's two open findings, and `expandPrimalRay` beyond its shape.
- **MIPLIB and netlib corpora.** The `.corpora` link was not set up in the copy.
- **Seeds left unopened.** Each noisy disagreement belongs to a known class by the seeds I took apart (13591, 14199, 1409, 2504, 5486, 3434) and by their pattern across the four runs. I did not open all of them. 3434 was an oracle artefact: an optimal face reaching the artificial box, read as "unbounded"; the other "reduced-unbounded" seeds were not opened.
