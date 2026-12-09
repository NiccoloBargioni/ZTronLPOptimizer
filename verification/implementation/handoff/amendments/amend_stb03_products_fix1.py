# Second amendment of step STB-03.1 (2026-12-06), after its review (Opus 5.5 · high, 14
# findings: 7 defects, 4 test gaps, 3 design proposals). The author's; to be put to the owner
# with the step. Applied after amend_stb03_products.py.
#
# Review 1, a defect of the code as first built: a reduced cost that is not zero can sum to
# exactly zero in doubles, because the low part of the sum is itself added with rounding. On a
# column whose needed bound is missing the function then passed the column over and returned a
# number where §4.4 has none.
#   - Exact arithmetic first (owner's rule): `verification/lean/DualBound.lean`, section F.
#     `uncertain_zero_unsound`: min 2^53·x0 − 2^115·x1, x0 free, x1 = 1, rows −x0 ≥ −2^62,
#     2^-60·x0 ≥ 4, x0 ≥ 2^62 twice, y = (1, 1, 1, 2^53): the reduced cost of x0 is −2^-60, the
#     formula has no bound, the minimum is 0, and with that reduced cost read as zero the
#     formula gives 4. `sign_of_slack`, `term_slack_le`, `boundWith_slack_le`: with each
#     reduced cost known to within S_j, its sign trusted only beyond S_j and both bounds asked
#     for otherwise, the bound is above the minimum by Σ S_j·W_j at most, W_j the size of the
#     bounds met: an amount with no x in it.
#   - Red: `handoff/redgreen-stb03/stb03.1-review-red-run.txt`, the code before the fix
#     (`stb03.1-before-the-review.swift.txt`): `aReducedCostThatSumsToZeroOnlyInDoublesStillNeedsItsBound`
#     (3 issues: 4 returned on a free column, with one bound, and mirrored) and
#     `aProductTooSmallForADoubleIsNotZero` (2 issues).
#   - Built: the sum of a reduced cost keeps, beside its two parts, what the low part rounded
#     away and an allowance for a product too small for its rounding to be a double, added
#     upwards. A reduced cost no larger than that amount needs both bounds of its column.
#     Green: `stb03.1-review-green-run.txt`.
# Review 2: §4.4 said the node LP's reduced costs "give d" at O(m + n) per node. The function
# takes y alone, and a bound made from a reduced cost that a solve returned is the `boundWith`
# of `boundWith_unsound`, the failure the section opens with. The sentence now says that d is
# computed again.
# Review 3: row STB-03.2's limit for a row, tolerance·max(1, |y_i|), is met by y_i = ±∞. §4.4
# now says that a y with an entry that is not finite gives `nil` before any term is dropped,
# and row STB-03.2 says so (`whatIsNoMultiplierVectorGivesNoBound`, green now, red on the row
# as it was worded). Row STB-03.2 also says what the amount of review 1 is to the drop rule.
# Review 4 and 7: sentences that said more than the code or the numbers did. "Rounded once" and
# "half a unit in its last place" are gone: the result is not a proof, and by how much is said
# (finding B1 of the step, under a known issue: `findingB1TheBoundIsAboveTheMinimumByItsOwnRounding`,
# red without its wrapper in `stb03.1-review-red-run-findings.txt`). "Of size 10" is now the
# measured sizes; "for a y that is optimal" is what `tight_of_cs` proves.
# Review 12, 13 and 14, design proposals, not adopted: §13.17 item 13.
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# Review 7 (c): what `tight_of_cs` proves.
rep("""`verification/lean/DualBound.lean`, over the rationals: `weak_duality`, and `tight_of_cs` for a
y that is optimal). A multiplier of zero needs no bound.""",
    """`verification/lean/DualBound.lean`, over the rationals: `weak_duality`; by `tight_of_cs` it is
the objective of a feasible point in complementary slackness with y). A multiplier of zero
needs no bound.""")

# Review 1: the amount a reduced cost may be off by. Review 7 (a), (b): the sizes measured.
rep("""what each product rounds away as well (a fused multiply-add gives it exactly); a reduced cost
meets its bound with both parts of its sum. Compensating the additions alone is not enough: a
reduced cost summed from rounded products is off by a rounding of its terms, and its term by
that times the bound of its column. Measured against the bound summed over the rationals, on
problems whose bound is of size 10: summed from rounded products the bound is above it by
9.6e-6 where such columns have bounds of 1e9 and by 4.65 at 1e15; as built it is within half
a unit of its last place up to bounds of 1e12, 0.62 units at 1e15 and 42 units (2.3e-12) at
1e18 (`verification/implementation/handoff/evidence-stb03/`; `e4_rounded_product`: 0 where
the minimum is −32). The result is the double nearest to the bound of the problem's numbers,
but for terms of the second order: it is not rounded downwards, and can be half a unit in its
last place above it. A y that has not one entry per row or has an entry that is not finite,
and sums that are not finite, give `nil`; a needed bound that is not a finite number counts
as infinite. Cost O(z + m + n).""",
    """what each product rounds away as well (a fused multiply-add gives it exactly); a reduced cost
meets its bound with both parts of its sum. Compensating the additions alone is not enough: a
reduced cost summed from rounded products is off by a rounding of its terms, and its term by
that times the bound of its column. Measured against the bound summed over the rationals, on
problems whose bound is of size 10 to 100 (a few thousand at 1e18), each at the multipliers
its costs were built from: summed from rounded products the bound is above it by 9.6e-6 where
such columns have bounds of 1e9 and by 4.65 at 1e15; as built it is within half a unit of its
last place up to bounds of 1e12, 0.62 units above and 0.67 below at 1e15, and 42 units above
(2.3e-12) and 2.8 below at 1e18 (`verification/implementation/handoff/evidence-stb03/`;
`e4_rounded_product`: 0 where the minimum is −32).

What the two parts of a reduced cost's sum may still be off by is kept with them: what the
low part itself rounded away, and an allowance for a product too small for its rounding to be
a double, added upwards. A reduced cost that is no larger than that amount has no sign the
doubles can vouch for, and may be zero or not: it is taken as it reads only where its column
has both bounds, and where one is missing there is no bound. Read as zero on a free column, a
reduced cost of −2^-60 gives 4 where the minimum is 0 (`uncertain_zero_unsound`). A reduced
cost that is zero with nothing rounded away beside it needs no bound.

The result is not a proof to its last place. It is the double nearest to the sum the function
carries, which can be above the exact bound by what each reduced cost is off by times the
bound it meets (`boundWith_slack_le`), and by what the bound's own sum rounded away. Those
amounts are of the second order in the rounding unit, measured against the products that were
summed and not against the result: 4 above a minimum of 0 beside products of 2^115
(`second_order_excess`), and 1 above a minimum of 10^16 − 1 by the last rounding alone
(`e8_last_place`). Whether the function should give the double below instead is §13.17
item 13.

A y that has not one entry per row or has an entry that is not finite, and sums that are not
finite, give `nil`, before any term is dropped: a multiplier that is not finite is no small
one. A needed bound that is not a finite number counts as infinite. Cost O(z + m + n).""")

# Review 2: d is computed again at a node.
rep("""the interior point when it stops; the root bound of branch and bound; every node bound that
prunes (the reduced costs the node LP already returns give d, so the cost per node is
O(m + n)); the cut loop's bound events.""",
    """the interior point when it stops; the root bound of branch and bound; every node bound that
prunes (from the node LP's row duals: d is computed again from them, because a reduced cost as
a solve returns it is the e of `boundWith_unsound`, 0.1 above the minimum in the numbers this
section opens with; the cost per node is O(z + m + n)); the cut loop's bound events.""")

# Row STB-03.1: what is built after the review, and its tests.
rep("""a reduced cost meets its bound with both parts of its sum. A multiplier of zero needs no bound. In this step a needed bound that is not finite returns `nil` and `tolerance` is not read; a y of the wrong length and sums that are not finite return `nil` as well. |""",
    """a reduced cost meets its bound with both parts of its sum, and its sum keeps what those two parts may be off by (what the low part rounded away, and an allowance for a product too small for its rounding to be a double). A reduced cost no larger than that amount needs both bounds of its column. A multiplier of zero needs no bound. In this step a needed bound that is not finite returns `nil` and `tolerance` is not read; a y of the wrong length or with an entry that is not finite, and sums that are not finite, return `nil` as well. |""")
rep("""the bound is −32, −2^-55 and 0, where sums of rounded products give 0, 0 and 1. Filter: `DualBoundTests`. |""",
    """the bound is −32, −2^-55 and 0, where sums of rounded products give 0, 0 and 1. `aReducedCostThatSumsToZeroOnlyInDoublesStillNeedsItsBound`: on the problem of `uncertain_zero_unsound`, free, with one bound and mirrored, there is no bound (4 was returned, the minimum is 0); `aReducedCostBeyondWhatItMayBeOffByNeedsOneBound`, `whatMayBeOffIsNeverCountedForLessThanItIs`, `aReducedCostWhosePartsCancelExactlyNeedsNoBound`, `aProductTooSmallForADoubleIsNotZero`. `findingB1TheBoundIsAboveTheMinimumByItsOwnRounding`, under a known issue (§13.17 item 13). Filter: `DualBoundTests`. |""")

# Row STB-03.2: what is never dropped, and what the amount of review 1 is to the rule.
rep("""is dropped and its magnitude added to `droppedMultipliers`; a larger one returns `nil`. |""",
    """is dropped and its magnitude added to `droppedMultipliers`; a larger one returns `nil`. A multiplier that is not finite is never dropped (a row's limit as written is met by y_i = ±∞). A reduced cost that is no larger than what it may be off by (STB-03.1) counts, on either bound that is missing, with that amount added to its magnitude. |""")

# §13.17: the questions the review leaves to the author.
rep("""    nor proved, and it is finite only where the ranges are. To decide: keep the limit, change
    the number, or replace the limit by such a bound.
""",
    """    nor proved, and it is finite only where the ranges are. To decide: keep the limit, change
    the number, or replace the limit by such a bound.
13. **What a checked bound is worth in doubles** (§4.4; STB-03.1, built, and its review). Three
    things the section leaves as they are, each with what it costs to change.
    (a) The bound is the nearest double to the sum the function carries, not a proof
    (`findingB1TheBoundIsAboveTheMinimumByItsOwnRounding`, under a known issue): 1 above a
    minimum of 10^16 − 1, and 4 above a minimum of 0 beside products of 2^115. The function
    already measures what it may be off by: for each column what its reduced cost may be off
    by times the bound it meets, and what the bound's own sum rounded away. Taking that off
    and giving the double below would make `bound ≤ minimum` hold in doubles, but for
    products too small for a double. It costs every bound one or two units in its last place
    (the first of the two cases would read 9,999,999,999,999,998), and the amounts measured
    where there are any.
    (b) Row STB-03.2 drops a small multiplier on a missing bound and reports its magnitude.
    The magnitude does not bound what the drop does: the term dropped is the multiplier times
    x_j, and x_j has no limit there. On the problem of `uncertain_zero_unsound` the rule as
    written answers 4, above the minimum 0, with 2^-60 reported as dropped; and the limit of a
    column grows with its cost, so that at a cost of 2^53 a reduced cost of 9e8 is dropped on
    a free column. The alternatives: drop only against a range that the rows imply for x_j
    and report the multiplier times that range, or give no bound. Either gives fewer bounds
    where columns are free.
    (c) A y that has not one entry per row gives `nil`, as "no bound" does. A caller that
    forgets the multipliers of appended rows then keeps its parent's bound and is not told.
    A precondition would tell it, by stopping the process; and a `tolerance` without a
    default would make each caller pass its strategy's.
    To decide: each of the three, before STB-03.2 and STB-03.5 are built on them.
""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
