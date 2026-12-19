#!/usr/bin/env python3
"""settle.py check|write [root]: the sentences that the five step reviews of group CUT-21 found
false or silent, corrected (comments only: no code line changes). Every `old` must occur exactly
once. root defaults to the checkout; the scratch copy can be given to rehearse."""
import sys
mode = sys.argv[1]
R = (sys.argv[2] if len(sys.argv) > 2 else '/Users/admin/Documents/ZTronLPOptimizer').rstrip('/') + '/'
SRC = 'Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift'
TST = 'Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift'

EDITS = {SRC: [
    # CUT-21.1, finding L7
    ("""    /// fractional: by more than this (1e-6, `BranchAndBoundConstants.mirMinFractionality`,
    /// the default integrality tolerance of the search).
""", """    /// fractional: by more than this (1e-6, `BranchAndBoundConstants.mirMinFractionality`,
    /// the default integrality tolerance of the search; a search that was given another
    /// tolerance is not asked for it: §13.17, item 51 (b)).
"""),
    # CUT-21.1, findings M1 and L5
    ("""    /// `rowTightness · max(1, |rhs|)`. The test has one side: a base that `x` violates is
    /// tight too, by however much. A slack that is a NaN is not tight.
""", """    /// `rowTightness · max(1, |rhs|)`. The test has one side: a base that `x` violates is
    /// tight too, by however much, and so one that an infinite value violates without end.
    /// A slack that is a NaN is not tight. The tolerance reads the side alone, not the size
    /// of the terms: on a row with terms of 1e10 and a side of 0 the rounding of the point
    /// is larger than it, and the row is not tight at the best point there is (§13.17,
    /// item 51 (a)).
"""),
    # CUT-21.1, finding L6
    ("""    /// Cost: O(n + m + nnz): one pass over the rows for the bases and their slacks, and a
    /// sort of those kept.
""", """    /// Cost: O(n + m + nnz) for one pass over the rows, their bases and their slacks, and
    /// O(k·log k) for the sort of the k sides that are kept (k ≤ 2m).
"""),
    # CUT-21.2, finding M1
    ("""    /// y fractional is strictly between its simple bounds and is cancelled, though the
    /// substitution of `mirCut` would have measured it from that bound (§13.17, item 51).
""", """    /// y fractional is strictly between its simple bounds and is cancelled, though the
    /// substitution of `mirCut` would have measured it from that bound (§13.17, item 51 (c):
    /// HiGHS measures the distance from the variable bound it chose and passes over a
    /// column that is on it).
"""),
    # CUT-21.3, finding M1
    ("""    /// A row has one side that cancels, so an equality that `x` satisfies always qualifies,
    /// by that side (`A4_one_side`), and an inequality only where its one side is
    /// the cancelling one.
""", """    /// A row has one side that cancels, so an equality that `x` satisfies qualifies, by
    /// that side (`A4_one_side`), and an inequality only where its one side is the
    /// cancelling one. An equality that `x` misses by more than the tolerance, on the side
    /// that does not cancel, has slack on the one that does and is passed over, though
    /// §6.10 reads "an equality or tight at x*" (§13.17, item 51 (d)).
"""),
    # CUT-21.3, findings M2 and M3
    ("""    /// **Which of them.** The one with the fewest entries that are not 0; among equal
    /// counts the lower row.
    ///
    /// **The multiplier** is `|a_base| / |a_row|`, above 0, and rounded to a side where the
    /// quotient is no double. With the multiplier as it is stored the column keeps a residue
""", """    /// **Which of them.** The one with the fewest entries that are not 0; among equal
    /// counts the lower row. Nothing else is weighed: not the size of the multiplier (a row
    /// that holds the column with a tiny entry is taken for its count: §13.17, item 51 (f)),
    /// and not, on a column without a bound, whether the quotient is a double (item 51 (e)).
    ///
    /// **The multiplier** is `|a_base| / |a_row|`, above 0, and rounded to a side where the
    /// quotient is no double; it is stepped to that side without asking where the remainder
    /// of the division is not to be trusted (a quotient that is subnormal, or whose product
    /// with `a_row` is below `Tableau.smallestCertifiedProduct`), though the quotient may
    /// then be exact. With the multiplier as it is stored the column keeps a residue
"""),
    # CUT-21.5, finding M1 (and CUT-21.4, finding L3)
    ("""    /// A column of the base alone keeps its coefficient, exactly. Where `c_j` is a double it
    /// is stored as it is. Where it is not, it is stored on a side and the right-hand side
""", """    /// A column of the base alone keeps its coefficient, exactly. Where `c_j` is a double it
    /// is stored as it is, also where it is what a rounded multiplier left of a column that
    /// cancels on paper (2⁻⁵³ where −1 met 3 times the double above 1/3): nothing is dropped
    /// for being small, and `columnToCancel` can name such a column next (§13.17,
    /// item 51 (g)). Where it is not, it is stored on a side and the right-hand side
"""),
    # the readings of CUT-21.5, with their letter
    ("""    /// named (the next farthest column is not tried: §13.17, item 51), or an aggregate that
    /// cannot be stored. The rows used are the start row and each row added; none is added
    /// twice.
""", """    /// named (the next farthest column is not tried: §13.17, item 51 (h)), or an aggregate
    /// that cannot be stored (item 51 (e)). The rows used are the start row and each row
    /// added; none is added twice.
"""),
], TST: [
    # CUT-21.1, finding L5
    ("""        // A value that is not finite makes its rows not tight, and nothing traps.
""", """        // A value that is a NaN makes its rows not tight, and nothing traps. (An infinite one
        // is read as the slack it gives: `anInfiniteValueIsReadAsTheSlackItGives`.)
"""),
    # CUT-21.5, finding L4
    ("""    /// Two aggregations through the stock (`E6_two_periods`). The model above at the point
""", """    /// Two aggregations through the stock. (`E6_two_periods` is the cut of this aggregate in
    /// the textbook's form, `2y₁ + y₂ ≥ 2` here; the rounding below gives `y₁ + y₂ ≥ 1`,
    /// which that one implies for binaries and the theorem does not state.) The model above
    /// at the point
"""),
]}
ok = True
for path, edits in EDITS.items():
    text = open(R + path).read()
    code_before = [l for l in text.splitlines() if not l.strip().startswith('//')]
    for old, new in edits:
        n = text.count(old)
        if n != 1: print(path, ': found', n, 'times:', old.splitlines()[0][:70]); ok = False
        text = text.replace(old, new)
    code_after = [l for l in text.splitlines() if not l.strip().startswith('//')]
    if code_before != code_after: print(path, ': a code line changed'); ok = False
    print(path, ':', len(edits), 'passages', '(written)' if mode == 'write' and ok else '')
    if mode == 'write' and ok: open(R + path, 'w').write(text)
sys.exit(0 if ok else 1)
