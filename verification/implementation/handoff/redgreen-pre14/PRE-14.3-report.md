# PRE-14.3 — the author's report of the step (its own word; 2 min 58 s by its clock)

Built: `duplicateDualGoesToRemoved(_:lowerFromRemoved:upperFromRemoved:)` and the full
case in `expandDual` (y > 0 leans on the lower end, y < 0 on the upper; if that end is the
removed row's, `y_removed = y/ratio`, `y_kept = 0`; same for a ray). Docs cite
`dual_objective`, `dual_sign_*`, `complementarity`, `dual_reduced_cost`.

Test `theDualGoesToTheRowThatSuppliedTheBound`: passed. Six pairs by hand (lower and upper
end, λ = 2 and −2, no end from row 1, the other end from row 1): duals exactly as
expected, optimality violation 0, dual objective equal to the optimum, ray form identical,
dual 0 gives two zeros. On the 100 instances, all three rule sets: 601 merges, 16 with an
end from the removed row, 11 removed rows with a dual, worst optimality violation of a
postsolved pair 5.684341886080802e-14 (limit 1e-7).

Decisions the brief did not take: a NaN dual stays on the kept row; an infinite dual moves
like any other.

Found: the brief's sentence "the planted duplicates never supply an end" is not what the
merge finds: 15 of the 600 planted duplicates supply an end (plus 1 pair among a base's
own rows). Cause not examined.

Not checked: an engine on a reduced problem; which seeds supply an end and why.
