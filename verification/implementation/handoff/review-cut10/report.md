# The review of group CUT-10 (2026-12-17; Opus 5.5 · high). The reviewer's report, as received; its scratch files are beside this one

CUT-10 review (CutPool.swift: add, ordered, precedes, select)

VERDICT
The group meets the contracts of rows CUT-10.1 to 10.4. Nothing in it can make the solver answer wrongly, because it never changes a cut and only leaves cuts out. An independent Python model agreed with the code on 1,500 generated pools (31,415 cuts) with 0 differences, and the Lean file compiles cleanly (exit 0, no sorry). The real problems are two mutants that survive the suite, a false claim that `Cut.clean` "lets none through" (it does let an infinite efficacy through, and `add` then drops that cut silently), and a cost in `add` that grows with the square of the number of distinct cuts sharing one list of columns. Everything else is low: wording, and differences from the Lean model that only matter at the last bit.

FINDINGS (most severe first)

1. Medium. Test gap: a surviving mutant that changes behaviour (M5, `add` compares only with the last stored cut on the same columns). I changed `candidates.contains(where:)` to compare only with `candidates.last`. All 309 CutTests pass. The smallest killer (ran; it passes on the real code and fails on the mutant): add (cols [0,1], coefs [1,2], ≥1, eff 0.5), then ([0,1],[1,3],≥1, eff 0.5), then ([0,1],[1,2],≥1, eff 0.4). Expected `count == 2`; the mutant gives 3. No existing test adds a cut identical to a stored cut that is not the last one on its columns.

2. Medium by the grading rules, near-equivalent in practice. Test gap: surviving mutant M3, `max` changed to `min` in `near`. The behaviour only changes when the difference falls in a window about 1e-18 relative wide, narrower than the spacing of doubles, so a random search was needed to find a case. Killer (ran): coefficient [86] then [86.000000086] on column [0], lower 1: expected `count == 1`, the mutant gives 2. The same holds with lower 86 against 86.000000086. The existing test `theToleranceOfIdenticalCutsIsRelative` uses distances of ±8e-10 and ±1.2e-9, too far from the boundary to tell the two apart.

3. Medium (a cost that grows badly). `add` scans the whole list of stored cuts on the same columns, so n distinct cuts on one support cost n(n−1)/2 calls to `areIdentical`. Measured in a debug build:
   - 20,000 distinct cuts on columns [0,1,2] (coefficients [1, 1, 1+k·1e-7]): `add` 223 s (2.0e8 comparisons); `select` 0.09 s.
   - An ordinary round, 100,000 cuts from 50,000 rows with about 6 terms each: `add` 0.13 s, `select` 0.17 s (100 chosen).
   - 300 dense cuts of 5,000 terms, all on one support: `add` 2.15 s (44,850 comparisons, plus hashing the 5,000-entry key twice per add); `select` 2.79 s for about 900 cosines.

   `cosine(with:)` recomputes both norms on every call (two passes over each cut) and, in debug builds, checks `isWellFormed` on both, so a pair costs about 5 passes where one merge would do. That is a constant factor, not quadratic: `select` is O(N·cap·terms), which is inherent to the method. My estimate (not run) for 300 dense cuts with 100 chosen is about 25,000 cosines, roughly 75 to 90 s in debug.
   - Is it realistic? A round has at most about one Gomory cut per basic integer column, so a large bucket needs a small-n model with many distinct cuts on one support. I grade it medium for the growth and low for how likely it is. I did not measure in release.

4. Low (a claim that is false). "`Cut.clean` lets none through" is in the doc comment of `add` and in the Built text of row CUT-10.1. It is false for the efficacy (ran):
   - Instance: `Cut(columns:[0], coefficients:[1e-300], atLeast:1e10, family:.knapsackCover)`, cleaned against a 1-column LP with xl 0, xu 1, at x = [0], minEfficacy 1e-5.
   - `clean` returns the cut with efficacy +inf. The `.gomory` family gives the same result.
   - `CutPool.add` then drops it: count 0, with no sign to the caller.

   The cut proves the node infeasible (x0 ≥ 1e310 with xu = 1). Dropping it is safe, but the claim is wrong. An overflowing violation (a |lower| near 1e308) reaches the same place. Neither happens on ordinary data.

5. Low (the model against the code, wording). Two things about the computed cosine, measured over 20,000 random pairs (ran):
   - `cosine(a,b)` and `cosine(b,a)` differ in the last bits for 4,791 pairs.
   - The cosine of a cut with itself is computed above 1 for 4,188 cuts.

   So S6b holds of the computed predicate `earlier.cosine(with: later) > limit`, but not of "no two chosen cuts are above the limit" read symmetrically or exactly. I found no concrete chosen pair that crosses the limit. Exact-rational cosines changed no selection in my 1,500 pools.

6. Low (a theorem cited for something it does not say). The `add` doc says "Where no two different cuts are identical the order has no effect (`S7`)". S7 is about `select(sort(addAll …))`. What `add` stores, `pool.cuts`, is in insertion order, so the order does affect it: add A, B versus B, A gives different `cuts` arrays. The right citation for "the same set is stored" is S5a/S5b.

7. Low (−0.0). A lower of 0.0 and one of −0.0 count as identical, and which one stays depends on the order of insertion. This only shows in printed fields ("-0.0"; `selectionFields` compares strings). It is reachable through `Cut(atMost: 0)`, for example a cover with |C| = 1; I reasoned that, did not run it. No effect on the solver.

8. Low (wording):
   - `areIdentical` doc, "the selection skips the second for that": false at `maxParallelism` ≥ 1, where both a cut and its multiple are chosen.
   - The registry's "Protects: … two rows that differ by rounding alone": at limits below 1 the parallelism filter already skips such rows (their cosine is about 1). The identity test decides only what is stored and which twin leads; it protects the LP only when the filter is off, and then multiples go through anyway.

9. On the known finding (first stays): I weighed whether it is worse than low. When |lower| is much larger than the violation, the kept twin's efficacy can be several times below the one dropped. Instance: x0 ≥ 1e6 and x0 ≥ 1e6 + 9e-4 are identical at 1e-9; at x*0 = 1e6 − 2e-4 their efficacies are 2e-4 and 1.1e-3. The difference is inside the scale of the LP's feasibility tolerance, so I still grade it low and do not count it as a new finding.

ANSWERS

1. The code against the rows and §6.7: `add`, `ordered`, `precedes` and `select` do what the rows say for every finite cut (confirmed by the model comparison in 3). The choices where the row is silent:
   - Not storing a cut that is not finite is sound; such cuts are safe to drop. But the "clean lets none through" premise is false (finding 4), and the drop is silent.
   - Not comparing the family is sound (it is the known order-dependence).
   - Reading the options through `normalized` is sound. NaN or a value of 0 or below becomes 0; at 0, cosine 0 is kept and cosine > 0 is skipped.
   - The filter off at 1 is needed, because computed cosines exceed 1 (4,188 of 20,000 self-cosines).
   - The cap is checked before the filter, so skipped cuts take no place under it.

2. The code against the proof:
   - Tolerance: the double 1e-9 is 0x1.12e0be826d695p-30, not 1/10^9, and both p−q and tol·max are rounded. `near` can differ from the exact relation only within about 1 ulp of the boundary. The S4 instance holds in doubles (ran: ABC gives 2 cuts, BAC gives 1).
   - S5a, S5b and S7 use only reflexivity of `identical` (`identical_refl`). The double `near` is reflexive and symmetric for finite numbers, so these theorems carry over to the code.
   - S1/S2: on finite doubles, `<` and `==` give a strict total order in which −0.0 equals 0.0. Two cuts that compare equal in all five fields by `==` are `areIdentical`, so no two stored cuts tie, and Swift's `sorted(by:)` meets S7's hypotheses (hperm, hsort).
   - Underflow: below about 1e-314, tol·max becomes 0, so only exactly equal numbers count as identical. Overflow: p−q = inf for huge numbers of opposite sign gives "not near", as the exact relation would. Both are unreachable in practice.
   - Cosine: S6a, b and c are stated for any `tp`, so they hold of the computed one-direction predicate, not of the exact cosine (finding 5).
   - Dictionary: identical cuts need equal columns, so the bucket is exactly the set the model scans.
   - `zip` against `nearList`: equal columns imply equal lengths for well-formed cuts.
   - The model leaves out more than "a NaN" (row CUT-10.2): ±inf, −0.0 and rounding as well. All are harmless as argued above.
   - I found no concrete instance where a cited theorem fails of the code. The citations that do not fit are findings 5 and 6.

3. Independent model (Python, replicating `cosine`'s order of operations, plus a variant with exact-rational cosines): 1,500 pools and 31,415 cuts.
   - What the pools held: 10,330 cuts dropped as identical, 21,085 stored, 9,231 efficacy ties among stored cuts, 5,157 selected. Cuts were perturbed by k·1e-10, scaled by 2, 0.5, 3, 1.1 and 1/3, negated, given the other family, repeated, and some lowers were −0.0.
   - Options: limits {0.9, 0.5, 0, 1, 0.99, NaN, −1, 2, 0.95, 0.999999, −0.0} and caps {100, 3, 0, 1, 5, −2, 7}.
   - Result: 0 differences in stored cuts, order or selection, and 0 pools where exact cosines would select differently.

4. Cost: see finding 3. Ordinary rounds are cheap. The bucket scan in `add` is quadratic in the cuts sharing one support, which need not be (rounding before hashing, as HiGHS does). `select` repeats norm passes by a constant factor.

5. Mutants: 21 run (about 14 s each), `CutPool.swift` restored after each (checked with `cmp`).

   | Mutant | Failing tests |
   |---|---|
   | M1a: drop `cut.isFinite` | `aCutThatIsNotFiniteIsNotStored` |
   | M1b: drop `efficacy.isFinite` | `aCutThatIsNotFiniteIsNotStored` |
   | M2: `<=` to `<` in `near` | `theToleranceOfIdenticalCutsIsRelative` (the −0.0 case) |
   | M3: `max` to `min` | **survives** (finding 2) |
   | M4: tolerance 1e-8 | `cutsThatDifferAreAllStored`, `theToleranceOfIdenticalCutsIsRelative` |
   | M4b: tolerance 1e-10 | `theToleranceOfIdenticalCutsIsRelative` |
   | M5: bucket, last stored only | **survives** (finding 1) |
   | M6: efficacy ascending | 8 tests |
   | M7: family order reversed | `theOrderIsEfficacyThenTheTiesOfTheRow` |
   | M8: columns order reversed | `theOrderIsEfficacyThenTheTiesOfTheRow` |
   | M9: lower descending | `theOrderIsEfficacyThenTheTiesOfTheRow` |
   | M10: no coefficient tie-break | `thePoolOrderIsTotal`, `theOrderIs…`, `selectionDoesNotDepend…` |
   | M11: cap `>` instead of `>=` | `selectionIsCapped`, `skippedCuts…`, `selectionDoesNotDepend…` |
   | M12: cosine `>=` instead of `>` | `theParallelismFilterIsOffAtOne` (only through the NaN-read-as-0 case) |
   | M13: compare with the last chosen only | `aCutIsComparedWithEveryCutChosenAndNoOther`, `selectionDoesNotDepend…` |
   | M14: absolute value of the cosine | `oppositeCutsAreBothChosen`, `selectionDoesNotDepend…` |
   | M15: `normalized` left out | `theParallelismFilterIsOffAtOne` |
   | M16: filter always on | `theParallelismFilterIsOffAtOne` |
   | M17: lower not compared | 5 tests |
   | M18: cap counts the cuts looked at | `skippedCutsDoNotCountTowardsTheCap`, `selectionDoesNotDepend…` |
   | M19: no dedupe | `identicalCutsAreOneCut`, `theToleranceOfIdenticalCutsIsRelative` |

   - Two killers for the survivors are given in findings 1 and 2.
   - One more killer, which only strengthens the suite (nothing survives without it): `select(Cuts(maxParallelism: -1))` on x0 ≥ 1 (eff 0.5) and −x0 + 1.7320508075688772·x1 ≥ 1 (eff 0.4, cosine −0.5) must choose 2. It kills M14 and M15.
   - None of the 21 mutants is equivalent. M3 is nearly so.

6. False sentences, or theorems cited for what they do not say:
   - (a) "`Cut.clean` lets none through", in the `add` doc and the CUT-10.1 Built text. False (finding 4).
   - (b) "the order has no effect (`S7`)" in the `add` doc. The wrong theorem for what is stored (finding 6).
   - (c) "the selection skips the second for that" in the `areIdentical` doc. Not true when the filter is off (finding 8).
   - (d) "the one number it leaves out, a NaN" in the CUT-10.2 Built text. It also leaves out ±inf, −0.0 and rounding.
   - (e) "No two chosen cuts are above the limit (`S6b`)" in the CUT-10.3 Built text. True only of the computed cosine in one direction (finding 5).
   - (f) The registry's "Protects" sentence. It overstates what the identity test does (finding 8).
   - (g) "A round adds its cuts in a fixed order" in the `add` doc. It is a claim about CUT-12, which is not built yet, so it cannot be checked.
   - The tests' comments and the other Built texts checked true, including the 25.8° limit, the tie neighbours in `selectionTies`, and the 50/10 and 10/4 counts.

NOT CHECKED
- Timings in a release build.
- The CUT-12 caller (not built).
- The HiGHS table (not run).
- A concrete chosen pair that crosses the limit through the cosine's asymmetry.
- That a cover with |C| = 1 really produces a lower of −0.0.
- `CutReviewFindingTests` was not run.
- The Lean file was compiled only for a clean result; I did not re-read every proof step.

Files (scratch only; the package copy is restored):
- /private/tmp/claude-501/s/759367450788/scratchpad/review/CUT-10-group/work/model.py
- /private/tmp/claude-501/s/759367450788/scratchpad/review/CUT-10-group/work/pools.txt
- /private/tmp/claude-501/s/759367450788/scratchpad/review/CUT-10-group/work/mutants.py
- /private/tmp/claude-501/s/759367450788/scratchpad/review/CUT-10-group/work/mutants.out
- /private/tmp/claude-501/s/759367450788/scratchpad/review/CUT-10-group/work/ZZReviewScratchTests.swift (the probes, pool dump and killers; moved out of pkgr10)
