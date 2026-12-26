# The forcing-rows repair, third pass: the agent's final message (received 17:33 UTC, 2026-12-24)

A sub-agent's report, kept as it arrived. It is model output, not the owner's word, and nothing
in it has been checked by the session at the time of this copy. Kit: `N/rep-pre08/kits/REP-2`
(5 files); logs `N/rep-pre08/logs/p3-*`; Lean draft `N/rep-pre08/lean/ForcingSlack2.lean`.

---

**claude-opus-5-6 (Opus 5.6).** PRE-08 rule P3, third pass, 17:33 UTC. Kit `S/kits/REP-2`: 5 files against `S/base`, whose Sources equal the checkout's at 17:32 UTC. I used 4 builds and the proof build.
All three items are repaired, and no test of your three lists is red now that was green before. Know these first:
- **Finding 1's own test stays red, at its line 32 only.** It expects `.reduced`; right is `.solved` at (1000, 5e-11, 0), objective 0. Its twin `theModelsWhoseSlackAnotherRowMultipliesKeepTheirPoints` is green.
- **One wrong answer is left, older than the kit, as a bare failing test:** `aSlackOfTheSizeOfRoundingIsNotGivenUpWhereAnotherRowMultipliesIt`. For `min −v` over `0.1x + y ≤ 100.00000000000004`, x ≥ 1000, `v ≤ 5e14·y`, `Simplex()` returns `.optimal` 0. The optimum in these doubles is −18.54; HiGHS with presolve gives −21.3. I grade it medium (constructed, a slack of 2.6 units in the last place); by your measure for the chain it is high.
- **That one can be closed in the postsolve, which I may not edit.** The row's dual times its slack is what the answer lost: 18.54 there, against at most 1.7e-12 of the objective over the 4,314 forcing rows of the 1,986 planted LPs that solve. My proposal is to solve again without `.forcingRows` where that product exceeds the gap tolerance.

**1. The regression.** Each row kit 1 left alone is a planted forcing row whose side is the plain double sum of 2 to 4 products; its slack is the rounding of that sum. A neighbouring row told every time, never the cost. The fixing really takes nothing: the planted optimum has every column on that bound to the bit. "Units" are units in the last place of the row's own terms.

| Model, row | Slack | Units | Slack/σ | Slack/ρ | What told: its loss, what kit 1 held it to |
|---|---|---|---|---|---|
| 146, 11 | 9.2e-16 | 0.26 | 4.6e-5 | 1.6e-6 | row 2: 1.4e-6, 2.1e-10 |
| 170, 16 | 3.5e-15 | 0.98 | 1.5e-4 | 2.9e-5 | row 5: 0.53, 2.8e-5 |
| 921, 14 | 3.1e-16 | 0.35 | 6.5e-5 | 9.4e-7 | row 7: 2.4e-7, 1.2e-10 |
| 1370, 15 | 2.0e-15 | 0.56 | 7.5e-5 | 1.0e-5 | row 0: 0.37, 1e-7 |
| 1420, 15 | 4.8e-16 | 0.54 | 6.4e-5 | 1.6e-6 | row 2: 2.6e-6, 7.0e-11 |
| 2021, 16 | 2.7e-16 | 0.60 | 8.2e-5 | 1.5e-6 | row 7: 2.6e-6, 1e-7 |
| 2122, 17 and 18 | 3.5e-16, 2.0e-16 | 0.39, 0.45 | 6.2e-5, 5.2e-5 | 2.3e-6, 2.5e-6 | row 2: 7.3e-6, 2.1e-9; row 5: 7.8e-3, 5.8e-8 |
| 2296, 12 | 8.4e-16 | 0.47 | 5.3e-5 | 4.2e-6 | row 8: 6.3e-10, 8.7e-15 |
| 2796, 14 | 7.8e-16 | 0.44 | 5.8e-5 | 3.1e-6 | row 13: 7.8e-9, 5.9e-11 |

**The rule now** (`PresolveRules+ForcingRows.swift` 583–612 and 681–818, verdict flag 331, header 86–115 and 134–143; two doc lines in `PresolveWorkspace.swift`). A row within σ and ρ is forcing where its slack is (a) or (b):
- (a) Rounding of its own numbers: up to max(4, entries) units in the last place of the sum of its terms (none where every number is stored exactly), half a unit of the bound, what substitutions rounded, and how far this run itself moved the columns' ends.
- (b) More than that, but nothing else loses: no column's way to its bound leads away from a finite side of another active row or from where the cost leads.
- Result: all 1,995 statuses equal `planted-statuses-before-the-kit.txt`, and the nine keep their planted objective (`aPlantedProblemWithARoundedForcingRowKeepsItsOptimum`). P3 takes 4,331 rows there, one more than before. My harder families leave 0 rows alone; kit 1 left 5, 133, 130 and 192.

**2. The chain.** Above (a), a neighbouring row may lose nothing at all, so a chain of any length has nothing to multiply. On chains of 1, 2, 3, 4, 6 and 12 rows `Simplex()` now answers between 90 and 100, the range the rows' tolerances allow (HiGHS with presolve: 90.04 at each length). Only (a) can bring the defect back, with one row as well as many, once the product of the coefficients behind the row times the size of its terms passes about 1e8. The failing test above is that case.

**3. The equation.** The forced point may miss the row's other side by the rounding of the row's numbers in (a), at most by P1's tolerance. 40 of 2,000 equations were refused within σ and ρ; now 0, in five families.

**4. Also repaired, high, older than the kit: the cost alone can multiply a slack.** `min −x + y + z` over `5e-8x + y ≤ 101000 + 9e-8`, x in [2e10, 2e10 + 1], y ≥ 1e5, z = 2e10 was answered with 100000; now 99999, as HiGHS (`whatTheObjectiveMakesOfAStatedSlackIsNotLost`). The cost may still lose 1e-10 of an objective whose value is known, which `modeFullOnTheLinearProgramIsUnchanged` needs.

**Proof** ("before" is the base's two source files with my tests). Red before and now: Core 144 and 123 of 1,612; simplex 97 and 93 of 951; your filter 31 and 30 of 177; interior-point presolve tests (my addition) 14 and 14 of 59. Green before and red now: none.
- 24 tests are red without the repair and green with it (21 Core, 3 simplex), among them `aRowOfLargeTermsWithinBothMeasuresIsForcing`, the chain and the equation. `theWidePlantedModelsKeepTheirOptima` and `whatHoldsByTheCheckersRuleIsAnOptimalPair` are green, unedited. No netlib test changed. Netlib presolve takes 89.7 ms, 99.3 with the old rule, on a loaded machine.
- Three names are red before and now but not in your lists: `rowDEF014…` and `rowDEF015…` (PKG's specification copy is of 22 December), and `theBoundOfASearchIsNotAboveThePointOfAnother` (50 s limit per search; red in four of your logs).
- My first build of this rule turned seven existing Core tests red. All are green again, unedited: it had not counted how far a run moves the ends, nor allowed the cost anything.

**Lean.** `S/lean/ForcingSlack2.lean` is new and not compiled (T1–T5, refuted R6 and R7); the Swift docs cite it. In `ForcingSlack.lean` two header passages describe kit 1 and are no longer true: "The repaired rule asks every other row…" and the last sentence of S4. No theorem there changes.

**Not checked:** a release build; the whole branch-and-bound, integration, CP-SAT and interior-point targets; MIPLIB with the new rule (on the old one, no row of the MIPLIB 3 files passes σ and ρ). §7.2 P3 of the specification needs the new rule's text.

**Decided alone:** no tolerance on neighbours; the 4 units and the cost's 1e-10 are existing constants; one unit counts as a stated slack where every number is exact; "infeasible" after a row taken with slack is checked again without the rule, in mode `.full` only; I rewrote my own kit 1 tests that asserted the neighbour tolerance. Logs: `S/logs/p3-*`.
