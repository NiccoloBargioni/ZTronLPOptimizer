# Closing review of group STB-03 (checked dual bounds, STB-03.1 to STB-03.6)

*Saved by the session that built STB-03.6, from the reviewer's final message: the reviewer's own
write of this file was refused by the harness (sub-agents return their findings as text). The
text below the next rule is the reviewer's, unchanged. Notes by the saving session are at the
end, under "Added by the saving session".*

---

Fable 5.2 · xhigh, as the row names; 2026-12-08; read-only. Nothing was built or run (`swift` was not used); numbers were checked with `python3 -I` where one is given. Every scenario is a trace through the code as it stands in the working tree; none was executed. Line numbers are the working tree's. "Known" means recorded in a per-step review, in `NOTES.md` or in a finding suite.

**Counts.** 10 findings (5 defects, 1 unsound claim, 2 test gaps, 2 wording): 9 new, 1 known in part and worse than recorded. Known and confirmed: 11, one line each at the end; one of them (the tolerance case of STB-03.6) is traced in answer 1a because the question asks for it. No path was found on which a bound passes the minimum inside `DualBound.swift`, the simplex or the interior point beyond what is recorded; the new defects are all in the branch-and-bound layer, where the layers meet.

## Findings, most severe first

**1. NEW · defect. Under an objective step a search that runs its tree empty reports the incumbent's objective as its bound, whatever the tree proved.**
`BranchAndBound.swift:376-380` (`if hasIncumbent, search.objectiveStep > 0 { boundValue = incumbent.objective }`), against `TreeSearch.swift:193-200` and `:279-282`.
The override is older than the group and rested on its comment, "nothing that was closed improves on the incumbent". The fix of items 1 and 2 of the review of STB-03.5 made that false: a node the engine stops at the cutoff, and an integral leaf, now hand over a finite checked bound below the cutoff, exactly where the checked bound does not confirm what the engine's unchecked objective claims ("the subtree may hold a point better than the incumbent", the doc of `aNodeStoppedAtTheCutoffUnderAnObjectiveStepHandsOverNoMoreThanItsCheckedBound`). The tree keeps that bound, the events and a search stopped by a limit report it, and `.complete` replaces it.
Scenario (that test's numbers, carried to the end): step 1, incumbent 2.5, cutoff 1.5 + 2.5e-9. A node answers `.cutoff` with `dualBound` 1 → `Expansion(pruned: 1)` → `provenBound` 1, no `gapReached` (2.5 − 1 > slack). The tree runs empty → `.complete` → the answer is `.optimal`, bound 2.5, gap 0. Nothing checked excludes a point at 1.5. It should report at most 1, as the slack regime does for the same tree. The same holds for a leaf with no checked bound: it hands over its parent's bound and the answer says gap 0.
Sure: shown by trace. No test reaches `.complete` after such a hand-over (the two tests under a step assert `expansion.pruned` only). This is the regime of every model whose costs sit on integer columns with a common divisor, and there the check of STB-03.6 is off as well.

**2. NEW · unsound claim. The bound "held" after a refusal can rest on the very bound the refusal discredits.**
`SearchTree.swift:468-478` (`heldBound = lastAcceptedBound`; the property's doc, `:185`: "what the tree holds as proven in its place"); asserted by `AcceptedBoundTests.swift:59-75`.
`checkBound` reads the minimum of the parts only. A part whose bound contradicts the incumbent is invisible while a smaller part exists, and a minimum accepted meanwhile is a bound of the whole problem only if that part's bound is right.
Scenario (the test's own numbers): parts A = 9 and B = 9.5, incumbent 10. A finishes with a child at 10.5: parts {10.5, 9.5}, 9.5 accepted. B finishes with a child at 10.6: parts {10.5, 10.6}, refused, held at 9.5. If the incumbent's point lies in A's part, the 10.5 was already false when 9.5 was accepted, and all that is known of A's part is its own 9: the minimum may be 9.2, below the 9.5 the search then reports (`.optimal`, bound 9.5, gap 0.05; `progressEvents` can still emit it). If the point lies in B's part, 9.5 holds. The tree cannot tell which.
It should not present 9.5 as proven; the −∞ branch of the same function is the sound answer here. Sure: shown by trace. Before the step this tree reported bound 10, gap 0: the step is an improvement, the claim is what is wrong.

**3. NEW · defect (a weakening, never unsound). A node's checked bound replaces the bound it came with, also when it is lower.**
`NodeLPStrategy.swift:51-54`; `TreeSearch.swift:198`, `:227`, `:317`.
`nodeBound` returns `min(objective, dualBound)` and reads `parent` only without a checked bound; the children take `max(bound, probed)`, never the node's own inherited bound, which stays valid for the node (its box lies inside its parent's). A node with a weak checked bound is worse off than a node with none.
Scenario: a node comes with 9.0, its parent's checked bound, and the tree has emitted `.boundImproved(9.0)`. Its LP: objective 9.6, `dualBound` 2.0 (valid and weak; row STB-03.3 measured −5010 beside an objective of −10). `nodeBound` is 2.0, the children carry 2.0, and the smallest part falls from 9.0 to 2.0; with `dualBound == nil` the same node keeps 9.0. What follows: the proven bound is no longer monotone (before the group a child carried `max(objective, probe)`), so the final `bound` can be below the last `.boundImproved` event (`progressEvents` reports rises only), the gap reopens, and the cutoff tests at `:228` and `:294` fail for the whole subtree. It should never fall below `node.bound`.
Sure: shown by trace; how often is not measured. It is one cause of the cost on healthy cases that item 5(b) of the review of STB-03.5 suspects, and that item does not name it.

**4. Known in part, worse than recorded · defect. A tree run empty is `.optimal` whatever its gap, and with an engine that gives no checked bound the gap never closes under the slack cutoff.**
`BranchAndBound.swift:376-377`; `TreeSearch.swift:269`, `:279-282`.
Before the group every part closed under the slack cutoff handed over at least its cutoff, so `.complete` implied a gap within the slack. Now a leaf and a `.cutoff` node hand over their checked bound, or the inherited one, and `.complete → .optimal` is unchanged. Known: the note on STB-03.6 ("−∞ beside `.optimal`"), item 5 of the review of STB-03.5. Not recorded: with `dualBound == nil` the incumbent's own leaf hands over `min(−∞, z)` = −∞, so every solved model ends `.optimal` with `bound == nil` and `gap == .infinity` (with probes: the gap down to the last probed ancestor). `NOTES.md` on STB-03.5 says "its gap stays open until the tree is exhausted": it closes then only under an objective step, through the override of finding 1. Before the group: bound = optimum, gap 0. No test asserts the final bound or gap of such an engine (`IncumbentRuleTests`, `L5LimitRetryTests`, `L7MemoryBudgetTests` read the status). Sure: shown by trace.

**5. NEW · test gap. `AcceptedBoundTests`: changes to the new code that its tests let through.**
- `checkBound()` moved below `checkGap()` in `absorb` (`SearchTree.swift:269-272`). The one assertion that speaks of the gap there, `:74` (`closeReason != .gapReached`), cannot fail: after the second `finish` nothing is open or in flight and `checkGap` returns at its guard (`:523`), with or without the step. A case that sees the order: `begin` [9, 10.5], offer 10, take 9, `finish` without children. As built the bound is held at 9 and the tree stays open; with the order swapped it closes by `.gapReached` at bound 10.
- `heldBound = nil` dropped on acceptance (`:474`): no test goes from refused to accepted (`begin` [9, 10.5], take 9, offer 8.5 → held at −∞; `finish` with a child at 8.2 → 8.2).
- The second branch after a first refusal (held at 9.5, then an incumbent of 9.4 → −∞) and the boundary of `lastAcceptedBound <= limit` are not run.
- The two numbers of the warning swapped (`contains("10.5") && contains("10.0")` both hold).
- No negative incumbent (every one is 10), so `incumbent + slack` against a relative rule, and a maximizing model's numbers, are not seen.
- No part is in flight when a check decides under the slack cutoff: `inFlightBounds` could be left out of the check's minimum.
- Nothing above the tree: no test runs `BranchAndBound.solve` to a refused bound, so the warning's way into `analysis.warnings` and the status, bound and gap of such an answer (answer 1b) are asserted nowhere.

**6. NEW · test gap (the group). No test carries a bound through the layers.**
Each step's tests stop at its own layer: `CheckedDualBoundTests` at the outcome, `CheckedBoundTests` at the interior point's record, `CheckedNodeBound…` at one `process` call or a scripted engine, `AcceptedBoundTests` at the tree. `boundEventsNeverPassTheOptimum` runs real engines on healthy instances and was green before every step. Nothing shows the case §4.4 opens with (an engine objective above the minimum on a column with a wide range) ending in a final `bound` and events at most the optimum; nothing runs a search to `.complete` after a finite hand-over (findings 1 and 4), on a maximizing model, or with c0 ≠ 0 through the tree.

**7. NEW · wording. Sentences that say more than was built, or are no longer true.**
- §4.4, "A bound above the incumbent's objective by more than the gap is a contradiction and is reported as a warning, not used", has no condition. Built: the smallest bound of the tree's parts only, under the slack cutoff only, after the root is recorded only; not in the pure-LP path, not for one node's bound, not under an objective step. Row STB-03.6 has no "Built:" text (rows STB-03.2 to STB-03.5 each have one).
- `SearchTree.swift:444`, "the bound or the incumbent's objective is wrong": not so for an incumbent admitted within a tolerance (answer 1a).
- `SearchTree.swift:464`, "Under an objective step what is closed at the cutoff hands over nothing": true of the workers' `closed` only. The tree's own prunes (`push`, `pop`, `removeBestBound`, `nothingLeftToProcess`) record the node's bound in both regimes, and since STB-03.5 a `.cutoff` node and a leaf hand over a finite bound under a step too. The conclusion (no check at `absorb`) stands.
- `BranchAndBound.swift:378-379`, "nothing that was closed improves on the incumbent": false since the fix of STB-03.5 (finding 1).
- `SearchTree.swift:51`, `Node.bound`: "Parent LP objective (valid lower bound for min)", and `NodeLPStrategy.swift:23`, `.cutoff`: "Bound proven ≥ cutoff": both stale since STB-03.5 (`TreeSearch.swift:194-195` says the opposite of the second).
- §4.4 lists "the cut loop's bound events" among the users: the search has no cut loop (`BranchAndBound.swift:148`), and no row of STB-03 builds one.

**8. NEW · defect (low). With a best bound of −∞ no worker dives.**
`SearchTree.swift:419-420`: `best + 0.1 * max(abs(best), 1e-9)` is −∞ + ∞ = NaN for `best == -∞`, and `child.bound <= NaN` is false. Since STB-03.5, −∞ is the bound of a root and of every node without a checked bound: an engine that gives none never plunges under `.bestBoundWithPlunging`, the default; with `Simplex`, not while any open or in-flight node is still at −∞. Sure: by reading and arithmetic; the effect on node counts is not measured.

**9. NEW · defect (low, suspected). An unfinished probe's weak checked bound is recorded as a pseudocost observation of zero gain.**
`NodeLPStrategy.swift:176` → `TreeSearch.swift:611-627`. At `.iterationLimit` (probes stop at 50 iterations) the probe's bound is now the checked bound of whatever y the engine holds; before the group it was the objective of a dual feasible, unperturbed basis, or `nil`. A valid bound below the node's objective gives `max(0, bound − objective)` = 0, recorded with its count, so a column can reach its reliability on zeros. Sure: the path by reading; how often a probe's bound falls below the node's objective is not measured.

**10. NEW · wording. The warning names both numbers in the internal minimization form.**
`SearchTree.swift:452-454`. For a maximizing model with incumbent 10 and bound 9.5 it reads "a proven bound of -9.5 is above the incumbent's objective of -10.0"; every other number the search reports is in the model's sense. It says so in brackets; the tree has no `flip`. It reaches `analysis.warnings` only, not the listener.

## Answers to the questions on STB-03.6

**1a. Can a search whose node bounds are all valid trip the check under the slack cutoff?**
In exact arithmetic, no: the parts partition the root's box, every part carries a lower bound of its own points, and what is dropped without a bound holds no feasible point. With tolerances, yes. Path by path ("yes" = the part that holds the incumbent's point carries a bound of at most its objective plus the slack):

| Path | What enters the accounting | Incumbent's part represented |
|---|---|---|
| `process`, `node.bound >= cut` | `pruned = node.bound` | yes |
| reduced-cost fixing, `fixedAway` | `cut` = z − slack | yes, also when the incumbent itself is fixed away |
| `.infeasible`; `chooseBranch` nil; one child | nothing for what is dropped | exact: yes. T3 below |
| `.cutoff` | `min(cut, checked)` | yes (at most the cutoff) |
| `.unbounded` | nothing, a warning | no: the dropped box can hold it. Older than the group |
| `.limit` | a retry child at `node.bound`; third time `abandon(closing:)` | yes |
| `.optimal`, bound ≥ cutoff | `closed(bound)` | exact: yes. T2 |
| integral leaf, rounding moved nothing | `min(bound, pointObjective)` | yes, by construction |
| integral leaf, rounding moved the point | `bound`, not the smaller of the two (`:269-270`) | only if bound ≤ z + slack: T1 |
| `offIntegerColumns`, branching | children at `max(bound, probed)` | yes, if the probe's bound is valid (known K2) |
| heuristics, dives | the incumbent; its node is in flight at its inherited bound | exact: yes. T2 |
| `push`, `pop`, `removeBestBound`, `nothingLeftToProcess`, `abandon`, `checkMemory` | a bound moves between open, in flight and `prunedBound` | yes: the set of bounds is unchanged |
| tree closed before `begin` | `rootPruned` = the root's bound | yes |
| several workers | `inFlightBounds` set in `next`, `wake`, `absorb` (dive), cleared in `finish`, `abandon` | yes |

Tolerance effects (known in general: the note on STB-03.6, "not measured"):
- **T1, the integral leaf whose rounding moved the point** (`TreeSearch.swift:258-270`). The LP point is integral within 1e-6, the rounded point is admitted (rows within 1e-7 of their own unit) and its objective is below the LP's by Σ c_j·(x_j − round x_j). Numbers: c0 = 3000, cost −1000 on an integer column at 2.9999995, in a row with coefficient 0.1 beside a coefficient 1 and upper bound 0.29999995. The LP's objective and checked bound are 5.0e-4; the point (3, …) has row activity 0.3 ≤ 0.29999995 + 1e-7 and objective 0; the slack at 0 is 1e-4. The leaf hands over 5.0e-4 > 0 + 1e-4. At a root: `begin` refuses, nothing was accepted before, the bound is held at −∞, and the answer is `.optimal`, no bound, gap ∞, one warning. Before the step: `.optimal`, bound 0, gap 0. (The tree's part is traced; that presolve and the LP deliver exactly this point is not.)
- **T2, a heuristic's point** admitted within 1e-7 on a row with a large dual price lies below its own node's LP minimum by price × violation.
- **T3, a box declared infeasible** (a node, both sides of a probe, one child) that holds a point admitted within the tolerance.
- The incumbent's objective is a plain sum (`internalObjective`), the bound a compensated one: they differ by a rounding of Σ|c_j·x_j|, which passes the slack only under heavy cancellation.

**1b. Is `heldBound` ever stale? What does a search report while a bound is held?**
Not stale. The set of the parts' bounds changes in `absorb` alone (`finish` removes the in-flight entry in the same turn), the incumbent in `offerIncumbent` alone; both call `checkBound` before anything reads `provenBound`, and the actor has no suspension point in between. `next`, `wake`, `pop`, `push`, `abandon`, `removeBestBound`, `nothingLeftToProcess` and `checkMemory` move a bound without changing the set. Readers: `checkGap` (`:524`), `relativeGap`, `progressEvents` (no event at −∞), `summary`, `BranchAndBound.swift:373`.
What ends: `.complete` → `.optimal`, bound = the held one (`nil` at −∞), gap = (z − held) / max(1, |z|) or ∞; a limit → `.feasible(stoppedBy:)` with the same bound and gap; `.gapReached` only if the held bound is within the slack of the incumbent. The prunes the refused bounds made stand; only the reported bound and the gap test change. The same trees before the step: `.optimal`, bound = incumbent, gap 0, and an incumbent arriving below every open node closed the search at once by `.gapReached`.

**1c. What is not covered.**
- Objective step, at `absorb`: the comment is right. `AcceptedBoundTests`' own numbers: leaf at 9 in flight, 12.5 open, incumbent 10; the leaf is closed and hands over +∞; the parts left are {12.5}; a check would refuse at the end of a healthy search.
- Objective step, at `offerIncumbent`: the finding test's claim is right in exact arithmetic. After `begin` every offer comes from a node in flight (`TreeSearch.offer` is called from `expand`, the rounding and the dive of the node being processed), whose inherited bound is among the parts and at most the objective of a point in its box; a part closed earlier under a step cutoff holds only points at or above the incumbent of that time, which the new one beats. Caveats: T1 to T3 as above; the test builds a state no search produces (an offer with nothing in flight).
- Under a step nothing is checked at all, and finding 1 replaces the bound at the end.
- The pure-LP path (`BranchAndBound.swift:286-296`): no check, and the bound is the objective (known K4). A root that is not expanded: covered, the check runs in `begin` on the closed tree with the root's bound as its only part; a root without a checked bound has −∞.
- A contradiction in one part while a smaller part exists (finding 2).

**1d. Does the change alter an answer when nothing is refused?** No. Before: `min(prunedBound, incumbent, best open, in flight)`; after: `min(heldBound ?? partsBound, incumbent)`, the same expression while `heldBound` is `nil`, and it is set only on a refusal, which always warns. Under a step and before the root is recorded `checkBound` returns at its guard. Cost only: `partsBound` is computed once more per finished node and per incumbent, which under `.depthFirst` and in deterministic mode scans every open node (`:486`).

**1e. The tests against their names.** Traced by hand, each asserts what its name says, with the exception of the last assertion of `aFinishedNodeThatPutsEveryPartAboveTheIncumbentRaisesNoBound` (finding 5). `anIncumbentBelowEveryPartLeavesNoBound` is the one that sees the gap test: before the step that tree closed by `.gapReached` at bound 10. Removing either guard of `checkBound`, either call, the update of `lastAcceptedBound`, or either arm of the choice between it and −∞ is caught; `>` for `>=` and the slack of the bound for the slack of the incumbent are caught by the edge test (10.001 and its `nextUp`).

## Known, confirmed (one line each)

- K1. An incumbent admitted within a tolerance trips the check (note on STB-03.6); traced in 1a.
- K2. An optimal probe's objective becomes a child's bound and prunes (review STB-03.5, item 3).
- K3. Reduced-cost fixing reads the engine's reduced costs and the parent's objective and hands `cut` to the proven bound (row STB-03.5, "Not changed"): the "e of `boundWith_unsound`".
- K4. A pure LP's answer keeps its objective as its bound (row STB-03.5).
- K5. An `.optimal` analysis reports its objective as its bound: `Simplex.postsolved`, `SimplexEngine.analysis`, the interior point (review STB-03.3, finding 2; row STB-03.4).
- K6. The drop rule and the last place (§13.17 item 13 (a), (b)); every caller reads `.bound` and none `droppedMultipliers` (note on STB-03.2).
- K7. `restoreTrueData` leaves y of the perturbed costs: few bounds under perturbation (review STB-03.3, finding 3).
- K8. Infeasible and failed outcomes carry a bound (`CheckedDualBoundFindingTests`).
- K9. Interior point: no bound for a stop in set-up; the crossover's branch of `stoppedBound` never runs (finding 8 of that review, decided by the owner).
- K10. Under an objective step the parts are not checked (`AcceptedBoundFindingTests`).
- K11. A `nil` bound on the unscaled problem for an optimum within the scaled tolerance (review STB-03.5, item 5(b)).

Beside the group, older than it: an `.unbounded` node is dropped without a bound (`TreeSearch.swift:202-204`); under a step the tree's own prunes record a finite bound where the workers' hand over +∞.

## Checked and found sound

- **Sense and sign.** The tree is in the minimization form throughout; `flip` is applied in `progressEvents` and `reportedObjective` at `BranchAndBound.swift:372`, `:394` and nowhere twice. c0 is in `internalObjective` and in `dualBound`, so the incumbent and the bounds share it.
- **`nil` and −∞.** `result.dualBound ?? node.bound` (`:198`) and `nodeBound` read `nil` as "keep what you had"; a probe's `nil` stays "no bound" and a checked bound is never +∞ (the function refuses a sum that is not finite), so it is not read as "infeasible". −∞ passes `relativeGap` (∞), `progressEvents` (no event) and the final answer (`bound == nil`). Exception: finding 8.
- **The node's problem.** `problemAsGiven()` holds the node's bound changes, the ones reduced-cost fixing added included, so a node's checked bound is of the tightened box and the part fixed away is handed over beside it (`process`, `:172`). The interior point as a node engine solves its root again by the dual simplex and goes through `nodeResult`.
- **`.cutoff` and the leaf.** What is handed over is at most the cutoff and at most the checked bound; `closed` is reached only by a checked bound at the cutoff.
- **The face.** `faceInPlace` is true exactly between `applyFace` and `resetBoundsToProblem`; a throw in `pushDuals` comes after the reset.
- **`acceptedBound`.** Without an incumbent `∞ > ∞` is false and every bound is returned; a bound that is not a number is returned as it was before the step; one warning, the first refused pair.
- **A tree closed before `begin`**, several workers, a dive that never starts: the in-flight entries are set and cleared in the same turn as the counter.

## Not done

No mutation run and no test was written (read-only). `DualBound.swift` was read against its two reviews and the review of STB-03.2 and nothing was added to them. The simplex and interior-point layers were read for what crosses into the tree, not line by line again. `NOTES.md` was being edited by another session during the review (its line numbers moved), so it is cited by phrase, not by line.

---

## Added by the saving session (2026-12-08)

- Cost of the review: one agent, about 314k tokens, 45 tool calls, 23 minutes.
- Read against the code by the saving session, no run: finding 1 (`BranchAndBound.swift`, the
  override under `.complete`), finding 3 (`NodeLPResult.nodeBound` returns
  `min(objective, dualBound)` and reads `parent` only without a checked bound), finding 8
  (`python3`: −∞ + 0.1·∞ is NaN, and the comparison is false), and the first point of finding 5
  (in the red run of the step, `stb03.6-red-run.txt`, the assertion on `closeReason` of
  `aFinishedNodeThatPutsEveryPartAboveTheIncumbentRaisesNoBound` did not fail). Finding 2 is
  right as traced: the session's own design of the held bound claims more than it proves.
- Changed since the reviewer read it: row STB-03.6 now has its "Built:" text (written while
  the review ran), so that sentence of finding 7 no longer holds; the rest of finding 7 stands.
- Nothing is fixed and no finding has a test yet.
