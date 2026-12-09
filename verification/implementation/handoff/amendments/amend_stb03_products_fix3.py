# Fourth amendment of step STB-03.1 (2026-12-07). Text only: no rule changes. The owner's
# answer to the report of the step, 2026-12-06: "For the moment document everything you find
# with a test". Nothing is repaired; what the step had reported from scripts, recorded runs and
# notes now has a test in the suite, and the specification names those tests where it states
# what they show. Applied after amend_stb03_products_fix2.py.
#
#   - §4.4: the sentence on scaling names its proof (`scaling_invariance`) and its test.
#   - Row STB-03.1: the measured tests (`DualBoundTests+Measured.swift`, against the formula
#     with no rounding, `DualBoundOracle.exactBound`), and the findings under known issues.
#   - Row STB-03.2: which tests change when the row is built.
#   - §13.17 item 13: (a) the measured form of B1; (b) its proof and its test; (c) its
#     demonstration; (d) the numbers measured in the suite beside the review's.
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

rep("""engine's scaled problem is a bound for the problem as given: scaling changes neither the
feasible set nor the objective value. A node whose LP yields no checked bound keeps its
parent's bound.""",
    """engine's scaled problem is a bound for the problem as given: scaling changes neither the
feasible set nor the objective value (`scaling_invariance`: with the multipliers divided by
the row factors the bound is the same number; with factors that are powers of two the
function returns the same double, `scalingByPowersOfTwoLeavesTheBoundAsItIs`). A node whose
LP yields no checked bound keeps its parent's bound.""")

rep("""Under known issues (§13.17 item 13): three tests named `findingB1…` (the bound is above the minimum by its own rounding) and two named `findingB2…` (a reduced cost in doubt is refused where it need not be). Filter: `DualBoundTests`. |""",
    """Measured against the formula with no rounding (`DualBoundOracle.exactBound`, checked on the numbers of the proofs by `theOracleReadsTheNumbersOfTheProofs`): `theBoundIsTheDoubleNearestToTheExactOne` (1,000 problems shaped like a basis, bounds up to 1e12), `theFunctionGivesANumberExactlyWhereTheFormulaHasOne` (20,000 problems across eighty binary orders, bounds missing or not), `theRepairOfTheReviewChangesNoAnswerOnOrdinaryNumbers` (6,000 problems, against the function as first built), `theRowAsFirstWordedIsOffByARoundingTimesTheBound` and `theRowAsFirstWordedOnTheNumbersOfTheProofs` (against the row as first worded), `theFunctionAsFirstBuiltReadsAReducedCostInDoubtAsItStands`, `scalingByPowersOfTwoLeavesTheBoundAsItIs`, `whatIsPassedOverMustNotPutTheBoundAboveTheMinimum`. Under known issues (§13.17 item 13): four tests named `findingB1…` (the bound is above the minimum by its own rounding; measured, more than half a unit off in 5 of 200 problems at bounds of 1e15 and 49 of 200 at 1e18), three named `findingB2…` (a reduced cost in doubt is refused where it need not be; measured, 1,195 of 2,000 columns built to cancel), and two that wait for STB-03.2 (`findingTheOptimalMultipliersOfAnOpenProblemGiveNoBoundYet`, `findingTheDefaultToleranceIsNotReadYet`). Filter: `DualBoundTests`. |""")

rep("""A reduced cost that is no larger than what it may be off by (STB-03.1) counts, on either bound that is missing, with that amount added to its magnitude. |""",
    """A reduced cost that is no larger than what it may be off by (STB-03.1) counts, on either bound that is missing, with that amount added to its magnitude. When this row is built, three tests of STB-03.1 stop recording their known issue and lose their wrapper (`findingTheOptimalMultipliersOfAnOpenProblemGiveNoBoundYet`, `findingTheDefaultToleranceIsNotReadYet`, `findingB2AReducedCostThatCancelsExactlyIsRefused`), and `whatIsPassedOverMustNotPutTheBoundAboveTheMinimum` turns red on the rule as written (§13.17 item 13 (b)). |""")

rep("""    a free column. The alternatives: drop only against""",
    """    a free column (`e19_drop_grows_with_cost`: 2^29 above a minimum of −2^53). The test that
    the rule as written turns red is there, green while nothing is dropped
    (`whatIsPassedOverMustNotPutTheBoundAboveTheMinimum`); and the limit of a row as written
    is the tolerance itself (`row_limit_is_the_tolerance`). The alternatives: drop only against""")

rep("""    forgets the multipliers of appended rows then keeps its parent's bound and is not told.""",
    """    forgets the multipliers of appended rows then keeps its parent's bound and is not told
    (`aYWithoutTheMultipliersOfAppendedRowsGivesNoBound`).""")

rep("""    157,914 are refused. Before the fix those whose two parts cancelled gave their bound
    (the case of the test did). Row STB-03.2 turns such a""",
    """    157,914 are refused. Before the fix those whose two parts cancelled gave their bound
    (the case of the test did). Measured again in the suite, on generated problems: of 2,000
    columns built to cancel 1,195 are refused, 386 of them already as first built, whose
    parts did not cancel (`findingB2ColumnsBuiltToCancelAreRefused`); of some 27,000 ordinary
    columns in 6,000 problems none changes its answer, and of 20,000 problems across eighty
    binary orders none is refused (`theRepairOfTheReviewChangesNoAnswerOnOrdinaryNumbers`,
    `theFunctionGivesANumberExactlyWhereTheFormulaHasOne`). Row STB-03.2 turns such a""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
