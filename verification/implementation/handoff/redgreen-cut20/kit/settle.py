#!/usr/bin/env python3
"""settle.py check|write [root]: the sentences that the five step reviews of group CUT-20 found
false, corrected (comments only: no code line changes). Every `old` must occur exactly once.
root defaults to the checkout; the scratch copy can be given to rehearse."""
import sys
mode = sys.argv[1]
R = (sys.argv[2] if len(sys.argv) > 2 else '/Users/admin/Documents/ZTronLPOptimizer').rstrip('/') + '/'
SRC = 'Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift'
TST = 'Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift'

EDITS = {SRC: [
    # CUT-20.1, finding 2
    ("""/// is at least 0, as in the `SubstitutedRow` it comes from. Every weight is above 0, so `s`
/// is at least 0 there.
""", """/// is at least 0, as in the `SubstitutedRow` it comes from. Every weight is above 0, so `s`
/// is at least 0 there; the one exception is a weight that is a NaN, which `relaxed` keeps
/// where a coefficient was one and for which `mirRow` gives no row.
"""),
    ("""        /// What `t` weighs in `s`: `−c′`, above 0. The row holds `−weight·t`.
""", """        /// What `t` weighs in `s`: `−c′`, above 0 (a NaN where c′ was one). The row holds
        /// `−weight·t`.
"""),
    # CUT-20.2, finding 4
    ("""    /// **What is given away.** Against the formula on the row's own numbers, each stored
    /// coefficient is not above the formula's and each weight not below it, and they differ
    /// by rounding: a few units in the last place of `β`, taken over `1 − f`, which is at
    /// least 0.05. Where every quotient and difference is a double (dyadic data, a divisor
    /// that is a power of 2), the row stored is the formula's, exactly.
""", """    /// **What is given away.** Against the formula on the row's own numbers, each stored
    /// coefficient is not above the formula's and each weight not below it, and they differ
    /// by rounding, which is not always small beside 1: a unit in the last place of the
    /// coefficient stored (`(2⁵⁰ + 0.75)x̄ ≤ 0.3` is stored with 2⁵⁰ + 0.5 where the formula
    /// has 2⁵⁰ + 0.643), and a unit in the last place of `β` or of `ā` taken over `1 − f`
    /// twice, which is at least 0.05 (5.8e-7 on the coefficient 1e9 of `a′ = 1e9/3`,
    /// `b′ = 0.25`, `δ = 1/3`). Where every quotient, difference and sum of the formula is a
    /// double (the exact rows of the tests), the row stored is the formula's, exactly.
    /// Dyadic data alone does not make it so (`0.5x̄ ≤ 0.25` has the coefficient 1/3), and
    /// numbers so small that a remainder underflows (a product below 2⁻⁹⁶⁸) are stepped to
    /// the safe side though their quotient is exact.
"""),
    # CUT-20.2, finding 3 (the reason)
    ("""    /// **The window is read on the computed f,** which is not below the exact fraction and
    /// is above it by rounding at most: a `b′/δ` with the fraction 0.95 exactly can be
    /// refused (3.95 is a double above 3.95, and its fraction is above the double 0.95).
""", """    /// **The window is read on the computed f,** which is not below the exact fraction of
    /// the doubles and is above it by rounding at most (a unit in the last place of `β`).
    /// What a decimal side loses is more than that and comes from how it is stored: 3.95 is
    /// a double above 3.95 and its fraction is above the double 0.95, so `x̄ ≤ 3.95` is
    /// refused, and so are 74 of the 100 rows `x̄ ≤ k + 0.95` with k below 100 and 74 of the
    /// 100 rows `x̄ ≤ k + 0.05` (§13.17, item 50).
"""),
    # CUT-20.2, finding 5
    ("""    /// `x / y` rounded downward, for `x ≥ 0` and `y > 0`: never above the exact quotient, and
    /// never below 0. The mirror of `Tableau.quotientUpward`: the computed quotient where the
""", """    /// `x / y` rounded downward, for `x ≥ 0` and `y > 0`: never below 0 and, where it is
    /// finite, never above the exact quotient. Where the division overflows it is `+∞`,
    /// which is above: every caller refuses what is not finite. Otherwise the mirror of
    /// `Tableau.quotientUpward`: the computed quotient where the
"""),
    # CUT-20.3, finding 2
    ("""    /// not. A term without an upper bound (`upper` is `+∞`) needs `x̄*_j > 0` alone. A value
    /// that is a NaN is not between anything. A coefficient that is 0 or not finite gives no
    /// divisor.
""", """    /// not. A term without an upper bound (`upper` is `+∞`) needs `x̄*_j > 0` alone. A value
    /// that is a NaN or infinite is not between anything. A coefficient that is 0 or not
    /// finite gives no divisor.
"""),
    ("""    /// larger `x̄*`) is the number returned. "Within 1e-9 of" is not transitive: of three
    /// coefficients 1e-9 apart in a chain, the first and the third are both returned when
    /// the first is met before the second, and only one of them when the second is met first.
""", """    /// larger `x̄*`) is the number returned. "Within 1e-9 of" is not transitive: of three
    /// coefficients in a chain, each within 1e-9 of the next and the ends not of each other,
    /// both ends are returned unless the middle one is met first, and then it alone is.
"""),
    # CUT-20.4, finding 4 (and 5)
    ("""    /// `x̄` and the `t`. `nil` where the norm is 0 (a row without a coefficient cuts nothing
    /// off) or the norm or the quotient is not finite.
""", """    /// `x̄` and the `t`. `nil` where the norm is 0 (a row without a coefficient has no
    /// distance to measure: it cuts off nothing, or with a side below 0 everything) or the
    /// norm or the quotient is not finite. The square of a number above 1.34e154 overflows,
    /// so a row with such a coefficient has no efficacy though its quotient is a double.
"""),
    # CUT-20.4, finding 6
    ("""    /// `nil`: there is no best one to take parts of. (Each divisor's fraction of `b′/δ` was
    /// outside the window, or the list was empty; a part of one of them could give a row.
    /// §6.10 has "the best of them divided by 2, 4 and 8".)
""", """    /// `nil`: there is no best one to take parts of. (The list was empty, or for each of its
    /// divisors the fraction of `b′/δ` was outside the window, a quotient was not finite, or
    /// the row had no efficacy; a part of one of them could give a row. §6.10 has "the best
    /// of them divided by 2, 4 and 8".)
"""),
    # CUT-20.5, finding 2
    ("""    /// back, and nothing else. A term the first substitution left at a multiple of the
    /// divisor gives the same cut both ways (`K5_multiple`, `K5_cut_coefficient`), and is
    /// not kept.
""", """    /// back, and nothing else. A term the first substitution left at a multiple of a divisor
    /// gives the same cut both ways for that divisor (`K5_multiple`, `K5_cut_coefficient`);
    /// its change is kept only where another divisor gains by it, as on `x̄₁ + 2x̄₂ ≤ 4.5` at
    /// (2.25, 1): turning x̄₁ leaves the cut of δ = 1 as it is and raises that of δ = 2.
"""),
    # CUT-20.5, finding 1 (the cost, said)
    ("""    /// Cost: one `bestMIRRow` for `r` and one per term strictly between its bounds.
""", """    /// Cost: one `bestMIRRow` for `r` and one per term strictly between its bounds, each of
    /// them O(terms·log terms): the square of the number of terms and more, with no cap
    /// (§13.17, item 50).
"""),
], TST: [
    # CUT-20.1, finding 4 (the sentence)
    ("""    /// and the smallest one above 0 too; a negative one stays, however small, in the order of
""", """    /// and a small one above 0 too; a negative one stays (−1e-300 here, and the smallest of
    /// all in `theSmallestNegativeCoefficientStays`), in the order of
"""),
]}

problems, texts = [], {}
for path, pairs in EDITS.items():
    s = open(R + path).read()
    for old, new in pairs:
        if s.count(old) != 1: problems.append(f'{path}: {s.count(old)} matches: {old.strip()[:70]}')
        s = s.replace(old, new)
    for n, line in enumerate(s.split('\n'), 1):
        if len(line) > 100 and any(line in new for _, new in pairs): problems.append(f'{path}: a new line of {len(line)} characters: {line[:60]}')
    texts[path] = s
if problems: sys.exit('nothing written:\n  ' + '\n  '.join(problems))
if mode == 'write':
    for path, s in texts.items(): open(R + path, 'w').write(s)
print(mode, ': ', sum(len(p) for p in EDITS.values()), 'passages in', len(EDITS), 'files')
