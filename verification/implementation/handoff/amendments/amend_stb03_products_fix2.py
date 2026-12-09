# Third amendment of step STB-03.1 (2026-12-06), after the short second review of its fixes
# (Opus 5.5 · high: the new mechanism holds on 600,000 fuzzed problems; 2 sentences that were
# false, 7 test gaps, 1 design proposal). The author's; to be put to the owner with the step.
# Applied after amend_stb03_products_fix1.py. Text only: no rule of §4.4 changes.
#
# Second review 5: "of the second order" is not true of a product too small for its rounding
# to be a double: there what a reduced cost may be off by is as large as the product
# (`e18_tiny_product`; `findingB1AProductTooSmallForADoubleLeavesItsTermOut`, under a known
# issue). And the last rounding of the result is a matter of its own, half a unit in its last
# place: the sentence now keeps the two apart.
# Second review 6: "a multiplier of zero needs no bound" is true of a row's multiplier, and of
# a reduced cost only where nothing was rounded away beside it.
# Second review 8, a design proposal, not adopted, and the cost that comes with the fix of the
# first review's finding 1 (the owner's rule: a defense that refuses a healthy case is reported
# with numbers): finding B2 of the step. A reduced cost no larger than what it may be off by
# needs both bounds, and that refuses reduced costs the formula has no quarrel with: one that
# is exactly zero by terms that cancel in pairs (`e17_cancelling_pairs`), one that leans on a
# bound that is there (`refused_one_bound`). Both under known issues
# (`findingB2AReducedCostThatCancelsExactlyIsRefused`,
# `findingB2AReducedCostInDoubtIsRefusedBesideTheBoundItNeeds`), red without their wrappers in
# `handoff/redgreen-stb03/stb03.1-review2-red-run-findings.txt`. §13.17 item 13 (d).
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# Second review 6: which zeros need no bound.
rep("""the objective of a feasible point in complementary slackness with y). A multiplier of zero
needs no bound.""",
    """the objective of a feasible point in complementary slackness with y). A row's multiplier of
zero needs no bound, and neither does a reduced cost that is zero with nothing rounded away
beside it.""")

# Second review 6 and 8: what the rule on a reduced cost in doubt refuses.
rep("""reduced cost of −2^-60 gives 4 where the minimum is 0 (`uncertain_zero_unsound`). A reduced
cost that is zero with nothing rounded away beside it needs no bound.""",
    """reduced cost of −2^-60 gives 4 where the minimum is 0 (`uncertain_zero_unsound`). The rule
refuses more than it must: also a reduced cost that is exactly zero, or one that leans on a
bound that is there, when something was rounded away beside it (`e17_cancelling_pairs`,
`refused_one_bound`; §13.17 item 13 (d)).""")

# Second review 5: the last rounding, the second order, and where it is the first.
rep("""The result is not a proof to its last place. It is the double nearest to the sum the function
carries, which can be above the exact bound by what each reduced cost is off by times the
bound it meets (`boundWith_slack_le`), and by what the bound's own sum rounded away. Those
amounts are of the second order in the rounding unit, measured against the products that were
summed and not against the result: 4 above a minimum of 0 beside products of 2^115
(`second_order_excess`), and 1 above a minimum of 10^16 − 1 by the last rounding alone
(`e8_last_place`). Whether the function should give the double below instead is §13.17
item 13.""",
    """The result is not a proof to its last place. It is the double nearest to the sum the function
carries, half a unit in its last place from it at most (`e8_last_place`: 1 above a minimum of
10^16 − 1). And that sum can be above the exact bound by what each reduced cost is off by
times the bound it meets (`boundWith_slack_le`), and by what the bound's own sum rounded
away. Those amounts are of the second order in the rounding unit, measured against the
products that were summed and not against the result (`second_order_excess`: 4 above a
minimum of 0 beside products of 2^115); for a product too small for its rounding to be a
double they are as large as the product (`e18_tiny_product`). Whether the function should
give the double below instead is §13.17 item 13.""")

# Row STB-03.1: which zeros, and the findings' tests.
rep("""A reduced cost no larger than that amount needs both bounds of its column. A multiplier of zero needs no bound. In this step""",
    """A reduced cost no larger than that amount needs both bounds of its column. A row's multiplier of zero needs no bound, and neither does a reduced cost that is zero with nothing rounded away beside it. In this step""")
rep("""`findingB1TheBoundIsAboveTheMinimumByItsOwnRounding`, under a known issue (§13.17 item 13). Filter: `DualBoundTests`. |""",
    """`whatTheLowPartLosesIsKeptWhicheverAddendLosesIt`, `whatAProductsErrorLosesInTheLowPartIsKept`, `whatMayBeOffAddsUpEveryLoss`, `aProductAboveTheFloorIsTakenAsItIs`. Under known issues (§13.17 item 13): three tests named `findingB1…` (the bound is above the minimum by its own rounding) and two named `findingB2…` (a reduced cost in doubt is refused where it need not be). Filter: `DualBoundTests`. |""")

# §13.17 item 13: the test names of (a), and (d).
rep("""    (a) The bound is the nearest double to the sum the function carries, not a proof
    (`findingB1TheBoundIsAboveTheMinimumByItsOwnRounding`, under a known issue): 1 above a
    minimum of 10^16 − 1, and 4 above a minimum of 0 beside products of 2^115. The function""",
    """    (a) The bound is the nearest double to the sum the function carries, not a proof (finding
    B1, three tests under known issues): 1 above a minimum of 10^16 − 1, 4 above a minimum of
    0 beside products of 2^115, and 2^-100 above a minimum of 0 where a product is too small
    for a double. The function""")
rep("""    A precondition would tell it, by stopping the process; and a `tolerance` without a
    default would make each caller pass its strategy's.
    To decide: each of the three, before STB-03.2 and STB-03.5 are built on them.
""",
    """    A precondition would tell it, by stopping the process; and a `tolerance` without a
    default would make each caller pass its strategy's.
    (d) What the rule on a reduced cost in doubt refuses (finding B2, two tests under known
    issues). The rule answers a defect of the first build, which read such a reduced cost as
    zero and returned 4 where the formula has no bound. It also refuses a reduced cost that is
    exactly zero because its terms cancel in pairs, on a free column, and one that leans on a
    bound that is there while the other is missing. Measured by the second review on a port of
    the function: of 12,000 ordinary columns (decimals, whole numbers) none is in doubt; of
    200,000 free columns whose reduced cost is zero by cancelling pairs of decimal products,
    157,914 are refused. Before the fix those whose two parts cancelled gave their bound
    (the case of the test did). Row STB-03.2 turns such a
    refusal into a drop that is reported with a magnitude near 1e-36 where nothing was dropped
    in exact arithmetic. The alternative that refuses nothing: sum a reduced cost in doubt
    again, exactly (a sum of doubles that keeps every rounding as a further double), which
    gives its sign and its value, also removes the excess of (a) on such columns, and runs
    only on the columns in doubt; a product too small for its rounding to be a double would
    stay in doubt.
    To decide: each of the four, before STB-03.2 and STB-03.5 are built on them.
""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
