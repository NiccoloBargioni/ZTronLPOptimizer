# Review of group CUT-14 (the cut loop wired into branch and bound)

Opus 5.5 · high, one agent, read-only on the checkout, 2026-12-18. 175,397 tokens, 28 tool uses,
10.6 minutes. Its final message, as returned (sub-agents cannot write report files); the brief is
`brief.md`, the diff it read `group.diff`. What the session did with each finding is at the end.

---

I read the diff and the frozen files, ran probes in the scratch copy, and ran 4 source mutants. The
source was restored afterwards: BranchAndBound.swift was copied back from review/after and `cmp`
confirmed it matches. My probe file is `ReviewCUT14ProbeTests.swift`, with suites
ReviewCUT14ProbeTests, ReviewCUT14ProbeDiagnosis and ReviewCUT14ProbeFinding.
ReviewCUT14ProbeFinding is red on purpose.

## Findings (most severe first)

1. **HIGH: turning cuts on loses the answer on healthy mixed models.** Ran it. This is a lost
   proof, not a wrong optimum.
   - **Input:** `InstanceGenerator.randomMILP(rows: 8, columns: 20, seed: 7017 or 7020,
     integerFraction: 0.5, upper: 3, integralData: false)`.
   - **Result:** with `BranchAndBound(engine: Simplex(.primal) or Simplex(.dual), cuts: .default,
     deterministic: true)` both seeds end `.numericalFailure`, which is
     `SearchFailure.unresolvedPoint` raised in TreeSearch.swift:285. With `cuts: .none` both are
     `.optimal`. For 7020 the optimum is 498.15725370201864.
   - **Frequency:** 2 of 40 such models, with both engines. A differential probe over 160 runs (40
     seeds, two integer fractions, two engines) found no other failure, status mismatch or false
     bound.
   - **Diagnosis for 7020 (ReviewCUT14ProbeDiagnosis):** at the node x8 = 3, x4 = 3 (0-based
     columns 7 and 3) of the LP with the kept cuts, the node LP point is at the optimum (objective
     −498.1572537083). One integer column fixed at [3, 3] is basic at 2.99999997, which is 3.2e-8
     below its bound and inside the engine's tolerance.
     - Rounding it to 3 makes model rows 1, 2, 5 and 6 miss by up to 6.1e-7 (coefficients up to
       18.9). The allowance is feasibility 1e-7 × min(1, largest coefficient), so the rounded
       point is refused.
     - No branchable column is left, so the search throws unresolvedPoint.
     - The two kept cut rows miss by 7.9e-8 and 6.3e-8, which is inside their allowance. So the
       refusal comes from the model's own rows, not from the cuts.
   - **Cause:** the mechanism (rounding a column that sits outside its fixed bound, then refusing)
     predates CUT-14. The LP with the kept cuts makes it reachable: it is degenerate at the
     integer optimum because the loop's bound, 498.1572538, is at the optimum and the cut rows are
     tight there.
   - **For 7017:** the failure answer even carries an incumbent off the optimum by more than 2e-4.
     I did not diagnose its path.
   - **Why the suite misses it:** the CUT-14.2 test (cutsDoNotChangeTheOptimum) uses only the
     pure-integer validity models with integral data. No mixed model with fractional data is in
     the corpus.
   - **Red test:** `ReviewCUT14ProbeFinding.cutsLoseTheAnswerOnAMixedModel`.

2. **MEDIUM, test gap: no test catches wrong root numbers handed to the tree (claim 2).** Ran both
   mutants against `BranchAndBoundCutWiringTests|theSearchRunsNoCutLoop`; both pass.
   - **M2:** keep the root LP's reduced costs instead of the loop's. The edit at
     BranchAndBound.swift:362 was `(rootBasis, rootObjective, rootX) = (state, objective, loop.x)`.
     The root then pairs the loop's objective with the reduced costs of the LP without cuts.
     Reduced-cost fixing at the children (TreeSearch.swift:387–407) then uses slack = cutoff −
     z_cut with d_root. That is not a valid fixing: it can fix more than the LP with the cuts
     allows, so it could cut off the optimum.
   - **M3:** keep the root LP's objective instead of `loop.objective`.
   - With the code as written, the fixing at the root's children is valid. It uses the loop's d
     and z, both from the LP with every cut. The cuts hold at every integer point, and dropping
     the logicals' terms only weakens the inequality. §13.17 item 47 only makes it looser, not
     wrong.

3. **MEDIUM/LOW, test gap: claim 5's "`lpIterations` does not count the loop's re-solves" is
   untested.** Ran it. Mutant M4: `var rootIterationsTotal = rootIterations +
   cutSummary.lpIterations` (BranchAndBound.swift:388) passes every wiring test. The recorded table
   only covers `cuts: .none`. theRootAnalysisIgnoresCuts does not compare lpIterations.

4. **LOW: the `lpIterations` doc versus the infeasible-loop answer.** Read only. On
   `loop.infeasible`, the answer has `lpIterations == 0` (`finished(.infeasible, root:)` passes no
   summary), although the root LP was solved. The doc of `lpIterations` says the root is counted.
   anInfeasibleLoopEndsTheSearchBeforeTheTree asserts `lpIterations == 0`, which locks this in.
   The same holds for the earlier returns that predate CUT-14 (an infeasible root).

5. **LOW, docs that say more than the code.** Read only.
   - The `BranchAndBoundAnalysis.cuts` doc says `rootBoundBefore` is "`root.objectiveValue` up to
     rounding". With a root that has no checked bound (`dualBound == nil`), rootBound is −∞.
     `runCutLoop` then reports `rootBoundBefore = reportedObjective(−∞)` = ±∞ whenever a round
     finishes.
   - The same doc lists when the summary is `.empty` but misses one case: an engine whose state is
     not a `Basis` (the loop is skipped).
   - The comment at BranchAndBound.swift:335–336 says "the gate says so again at the root's
     expansion". `expand` never checks the gate itself. Only the engine runs inside dive and the
     probes do. With `heuristics: .none` and `.mostFractional`, or at an integral root, the root is
     expanded and can be closed with an incumbent after a deadline that fell inside the loop. The
     first check is the worker loop's `gate.tick()`. The answer stays correct (an integral root
     closes as proved), but the sentence is stronger than the code.

6. **LOW: events before a fallback that is never taken today.** Read only. Round events are
   emitted, and `tree.lastBound` raised, before checking `loop.basis as? Engine.State` and
   `loop.reducedCosts != nil`. If either fails, the tree starts from the old rootBound on `lp`. The
   final `analysis.bound` can then be below a `.boundImproved` already sent. That is not false,
   since every event is still a bound, but it is inconsistent. For Simplex and InteriorPoint
   (State == Basis, d of length n + m) the fallback is unreachable, so this matters only for a
   third-party engine.

## Checked and found sound

- **Lengths:** `outcome.d` is n + m of the re-solved LP. `droppingSlackCuts` keeps n + m + kept,
  matching `searchLP`. The tree reads only `prefix(lp.n)` (TreeSearch.swift:309, NodeState). The
  dropped basis has m + kept basic entries, because every kept cut logical is nonbasic and every
  dropped one was basic.
- **Fresh worker at the root's expansion:** every engine run uses `prepare(.incremental)` =
  `loadBasis(parent)`, independent of earlier state. Multi-worker and private probe engines are
  built on `search.lp` = `searchLP`. `rootAnalysis` is taken before the worker is replaced.
- **Bound validity:** `loop.bound` ≥ `rootBound`, and children use `max(parent, …)`.
  `objectiveStep(of: lp)` is unaffected, since the costs are the same.
- **Incumbent test on the LP with the cuts:** over 119 models whose loop made a round, the optimum
  found without cuts was admitted on `loop.lp` every time. The worst cut miss was ≤ 0. I could not
  construct a refusal caused by a cut row.
- **Events:** the refactored `progressEvents` is identical to before. Round events are strictly
  increasing, then the tree continues from the last one without repeating it. An infeasible round
  gets no event (its bound equals the previous one).
- **`cuts: .none`:** the loop is skipped, and `searchLP`, `rootBasis` and the numbers are those of
  the root. The recorded table test covers it.
- **Edge cases:** `maxRounds: 0` gives `.optimal` with an empty summary plus seconds. The interior
  point ran 2 rounds, kept 2 cuts and proved the knapsack in 1 node. `kept == 0` was checked by
  reading: `searchLP == lp` with no cut rows and d of length n + m. A maximization goes through
  the minimization form consistently, including `loop.objective` and `flip`.
- **Mutant M1** (drop `rootBound = loop.bound`) is caught by 7 tests.

## Not checked

- A stop inside the loop at run time: my short time limits all fired before the root LP finished.
  That part is reasoned only (finding 5).
- An engine without `dualBound` at run time.
- The diagnosis of seed 7017.
- Event mutants (for example, emitting without going through `tree.boundEvent`).
- Release builds.
- The Lean files.

---

## What the session did with it (2026-12-18)

- **Finding 1**: run again by the session with the reviewer's probe
  (`reviewer-files/finding-1-rerun-by-the-session.log`): both seeds fail with both engines, 6
  issues; the diagnosis of 7020 prints as reported. Kept as a failing test,
  `CutWiringReviewFindingTests.cutsLoseNoAnswerOnAMixedModel` (6 issues in the checkout:
  `../redgreen-cut14/cut14-findings-checkout.log`). **Not repaired**: put to the owner (§13.17
  item 48).
- **Findings 2 and 3**: see `../redgreen-cut14/README.md`, "After the review".
- **Findings 4, 5, 6**: the sentences were corrected in `BranchAndBound.swift` (doc of
  `lpIterations`, doc of `cuts`, the comment on the gate, a comment on the conditions that always
  hold). No behaviour changed.
- The reviewer's probe file is `reviewer-files/ReviewCUT14ProbeTests.swift.txt`. It is not in the
  test target.
