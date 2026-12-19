# The changes to §13.17 item 51 that the closing review asks for: (old, new) pairs, each found once.
EDITS = [
 ("""    terms (§4.3); HiGHS takes a slack within its feasibility tolerance, absolute. The other
    way: the tolerance times the larger of the side and that sum.
""", """    terms (§4.3), and the expectation stands on that alone: HiGHS takes a slack within its
    feasibility tolerance, absolute, and would pass over the reviewer's row too. The other
    way: the tolerance times the larger of the side and that sum.
"""),
 ("""    function). HiGHS tries one more column, the best of the other sign, then ends.
    `whenTheFarthestColumnHasNoRowTheAggregationEnds` pins what is built, on a model in which
    the next column gives a cut.
""", """    function). HiGHS tries one more column, the best of the other sign, then ends. The
    closing review would have this among the open findings: a continuous column that the
    start row alone holds (overtime, a backlog, a slack) ends an aggregation at once.
    `whenTheFarthestColumnHasNoRowTheNextIsTried`;
    `whenTheFarthestColumnHasNoRowTheAggregationEnds` pins what is built, on the same model,
    in which the next column gives a cut.
"""),
 ("""    fractionality); of one row the upper side comes before the lower; tight has one side (a
    side that the point violates is tight); among equal counts of entries the lower row is
""", """    fractionality), and that unit is the Gomory window's (`fractionSlack`), whose registry
    entry now says so; of one row the upper side comes before the lower; tight has one side
    (a side that the point violates is tight, and of an equality that the point misses only
    that side starts, where row CUT-21.1 has "both sides of an equality"); `aggregate` takes
    any multiplier above 0, not the quotient alone, and drops what is left on the column for
    its price; among equal counts of entries the lower row is
"""),
 ("""    constants of the group are in `Sources/ZTronLPBranchAndBound/Constants.swift`, a file
    that the group's line did not name.
""", """    constants of the group are in `Sources/ZTronLPBranchAndBound/Constants.swift`, a file
    that the group's line did not name.
    (j) *The lower bound pays wherever the column has one, whatever that costs* (the closing
    review, finding 7). A coefficient that is no double is stored downward and paid for by
    the lower bound where it is finite, and `partner` rounds its multiplier for the lower
    bound likewise; the upper bound is asked only where there is no lower one. On a column
    in [−1e15, 5] the price is 4·2⁻⁵⁶·1e15 = 0.056 where the upper bound would pay 2.8e-16,
    and on a column in [−1e9, 0] it is 5.6e-8 where the upper bound pays nothing. Valid
    either way; a cut that is violated by less than the price is lost. The other way: the
    cheaper of the two bounds, for a coefficient in `aggregate` and for the direction of the
    multiplier in `partner`. `theCheaperBoundPaysForWhatIsRounded`.
"""),
]
