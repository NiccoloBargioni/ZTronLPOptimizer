# Brief as it was sent to the author agent on 2026-12-03 (the agent was stopped before it changed any file)

The review of PRP-01.6 and of your fix pass is in; it changes the tolerance rule of the propagator, and §8.2 and rows PRP-01.4, 01.5, 01.6 and 01.8 are amended for it. Please do the fix pass below, then record the review, then stop and report (do not start PRP-01.7).

Read first:
- the review: /private/tmp/claude-501/-Users-admin--claude-spares-spare-ly6HcU/52b60b27-4c21-4eac-9d79-ec4ade6f342a/scratchpad/review-prp01/6/REVIEW.md (8 findings: 2 high, 3 medium, 3 low; the reviewer's probes are beside it);
- §8.2 of SPECIFICATION-v0.2.md as it is now (the paragraph "What the propagator promises" and the `propagate` and `setBounds` bullets) and rows PRP-01.4, PRP-01.5, PRP-01.6 and PRP-01.8;
- Sources/ZTronLPBranchAndBound/IncumbentRule.swift (`admits`), which is the rule the propagator now answers to.

Your three questions: (1) row PRP-01.4 was amended to your deciding cases, and is now amended again, see below; (2) and (3) are settled by the new rule: there is no clamp any more, on any column.

The decision. The two high findings come from three tolerance rules that do not agree (exact implied bounds, an absolute τ in the row test, two clamps). The search's own test of a point is `IncumbentRule.admits`: integer columns integral, continuous columns within τ + r·abs(bound) of their bounds, rows within τ·min(1, largest abs coefficient) + r·Σ abs(a_ij·x_j), r = 1e4 ulp. The propagator now promises exactly this: it never excludes a point that rule admits. So:

1. `LinearPropagator.roundoff` = 1e4 × `Double.ulpOfOne` (the same number as `IncumbentRule.roundoff`; that one is in another module, so write it again and say so).
2. `rowAllowance(row:atMinimum:without:)`: E = (1 + 3r)·τ·(u_i + Σ abs(a_ij) over the continuous columns among the entries summed) + 3r·Σ abs(a_ij·b_j) over the entries summed, b_j the bound that activity uses for column j, u_i = min(1, the row's largest abs(a_ij)), 1 for a row with no coefficient; summed upward; infinite when a b_j is. `without:` leaves one entry out (for an implied bound); `nil` sums all (for the row test). One pass over the row.
3. Implied bounds (`impliedBounds`, `offered`): for a = a_ik > 0 the upper bound is (ru + E − L′)/a with L′ the outward minimum activity without the entry and E without the entry; the numerator N is widened by 2r·abs(N) before the division; everything rounded outward. The other three cases are the mirrors. Integer columns are then rounded inward with the integrality tolerance, as now.
4. Nothing is clamped and no column is fixed for a crossing. `settled`, `crossesByRounding`, the row-units measure, the judging of an integer bound before rounding, and the initializer's clamp of a continuous column all go. A bound that passes the column's other bound is set as it is (it is still "taken whatever the threshold").
5. `propagate`: a row is infeasible when its outward minimum activity is above ru + E or its maximum below rl − E (E over all entries; an infinite activity decides nothing). Sides contradict when `ru == −∞`, `rl == +∞` or `rl − ru > 2·τ·u_i + 2r·(abs(rl) + abs(ru))`. A column is crossed when `lower − upper > (τ + r·abs(lower)) + (τ + r·abs(upper))` for a continuous column, `lower > upper` for an integer one, `lower == +∞` or `upper == −∞` for either. A continuous column crossed by less is no finding and is used as it stands. Order of the checks in a call, `crossingRow`, the work counting and `.limit` stay as they are.
6. `setBounds`, `fix`, the initializer: integer bounds rounded inward as now; continuous bounds as given.
7. Findings 5 to 8 of the review: the tests for the two boundaries (sides at 2τ·u, the row test at E), the lower side of "outward rounding does not queue the row", an integrality tolerance of 0.5 or more treated as invalid in `roundedInward` (say in the doc what the propagator then does; a precondition is fine), the `bitPattern` comparison in the test helper, and every doc sentence listed. Lines 483–484, 740–742 and 766–767 are rewritten for the new rule in any case.

Why E has that form, so you can check me rather than trust me: for an admitted point p, with d_j the distance of p_j from the bound b_j the minimum uses (d_j ≥ −c_j, c_j = τ + r·abs(b_j) for a continuous column, 0 for an integer one), Σ a_j·p_j = L + Σ abs(a_j)·d_j and Σ abs(a_j·p_j) ≤ M + Σ abs(a_j)·abs(d_j). The rule gives Σ a_j·p_j ≤ ru + τ·u + r·Σ abs(a_j·p_j). A d_j ≥ 0 only helps (−d + r·d ≤ 0); a d_j in [−c_j, 0) costs at most (1 + r)·abs(a_j)·c_j. That leaves L ≤ ru + (1 + r)·τ·(u + S_c) + (2r + r²)·M, which E covers. For an implied bound the same with k left out, plus k's own term r·abs(a_k·p_k), which the 2r·abs(N) covers. If you find a hole in this, stop and tell me before building.

Row values. I worked these by hand; the code decides, and a value that does not come out is to be reported, not bent:
- `x ≤ −1e-12` (a row) with x continuous in [0, 1]: upper becomes 1e-7 − 1e-12 to 1e-15; `x ≤ −1e-3`: −1e-3 + 1e-7 to 1e-12, and the column is crossed.
- `0.05 ≤ x ≤ 1` with x continuous in [0, 100]: [0.05 − 1e-7, 1 + 1e-7] to 1e-11.
- `0.01·x ≤ 0.029999985`, x integer in [3, 10]: [3, 2]. `0.01·x ≤ 0.0299999995`: [3, 3]. `x ≤ 2.9999999`, x integer in [3, 10]: stays at 3.
- x integer fixed at 2e7 with `x ≤ 2e7 − 1`: [2e7, 2e7 − 1].
- `0.50000005 ≤ x ≤ 0.5` and `0.50000015 ≤ x ≤ 0.5`, x in [0, 1]: `.consistent`, x in [0.49999995, 0.5000001] and [0.50000005, 0.5000001] to 1e-11; `0.5000003 ≤ x ≤ 0.5`: `.infeasible(row: 0)`.
- `1e-3·x ≤ 3e-3 − 5e-8` with the row `x ≥ 3`, x continuous in [0, 10]; `0.01·x ≤ 0.029999985` with `x ≥ 3`, x integer in [0, 10]: `.infeasible` in both orders of the rows.
- `1000·x ≤ 300` with x given as [0.3 + 5e-8, 0.3]: `.consistent`, bounds as given, by the initializer and by `setBounds` in either order.
- The sides cases of `aRowWhoseSidesContradictIsReported` (`1e7 + 0.5 ≤ x ≤ 1e7 + 0.4`, `1 ≤ x + y ≤ 0.5`, `1 ≤ x + y ≤ 0` over free columns, `0.6 ≤ x ≤ 0.4`) should all still be `.infeasible(row: 0)` with work 0.
- The integer cases (`2x + 3y ≤ 6`, `3u + 2v = 10`, the creeping row with work 10,004 and 3,999,994, `aCrossingMadeByTighteningIsReported` with work 5) should be unchanged; tell me if one moves.
- `theRowTestReadsOutwardActivities`: with r in the allowance a one-ulp difference no longer decides a row. Keep what still holds (`.consistent` at a feasibility tolerance of 0) and tell me whether the mutant "nearest activities in the row test" can still be killed by any test; if not, say so plainly, do not invent a test.

PRP-01.8 (not now) gains `noAdmittedPointIsExcluded`; if writing a small version of it in your scratch copy helps you check the fix pass, do, and report what it found.

Process, as before: this is a fix pass, not a step, so no `start`. Work in your four files only (Propagation.swift, PropagationTests.swift, RowActivity.swift, RowActivityTests.swift); a failure in a file that is not yours: wait 90 s, retry up to three times, never touch it (the cuts lane is editing Tableau.swift, GomoryCuts.swift, Cut.swift and CutTests.swift). Run `swift build`, `swift test --filter PropagationTests` and `--filter RowActivityTests`, each with `; echo "exit $?"`, never piped. Run your mutant sets again on the final files in the scratch copy, with the reviewer's three survivors added. Then record the review: `python3 -I Scripts/step.py review PRP-01.6 --by "Opus 5.5" --effort high --findings 8 --fixed <n>; echo "exit $?"`, and list anything left open. Commit nothing.

Report: what you built, each row value that came out and each that did not, the mutant table, the exit codes, and anything in the rule you believe is wrong.
