
// MARK: - CUT-20.3: the divisors

/// A point in the variables of a relaxed row: the value of each `x̄` and of each `t`.
/// `MIRCuts.point(of:x:lp:)` reads one from a point of the problem.
struct MIRPoint: Sendable, Equatable {
    /// `x̄*` of each integer term, in the order of the row's `integerTerms`.
    var integer: [Double]
    /// `t*` of each slack term, in the order of the row's `slackTerms`.
    var slack: [Double]
}

extension MIRCuts {
    /// The most divisors `divisors` returns (§6.10 step 4; 6,
    /// `BranchAndBoundConstants.mirMaxDivisors`).
    static let maxDivisors = BranchAndBoundConstants.mirMaxDivisors
    /// How near two coefficients must be, relative to the larger, to be one divisor (1e-9,
    /// `BranchAndBoundConstants.mirDivisorTolerance`).
    static let divisorTolerance = BranchAndBoundConstants.mirDivisorTolerance

    /// The divisors δ to round `r` for at `point` (§6.10 step 4): the distinct `|a′_j|` of the
    /// integer terms whose `x̄*_j` is strictly between 0 and its upper bound, those of the
    /// largest `x̄*_j` first, at most `maxDivisors`.
    ///
    /// **Which terms.** `0 < x̄*_j < upper_j`, by comparisons of doubles and with no
    /// tolerance: a value of 1e-12 counts as between the bounds, a value of exactly 0 does
    /// not. A term without an upper bound (`upper` is `+∞`) needs `x̄*_j > 0` alone. A value
    /// that is a NaN is not between anything. A coefficient that is 0 or not finite gives no
    /// divisor.
    ///
    /// **The order.** By `x̄*_j`, the largest first; among equal values, by position in the
    /// row (ascending column).
    ///
    /// **Distinct.** A coefficient within `divisorTolerance`, relative to the larger of the
    /// two, of a divisor already taken is that divisor again, and the one taken first (the
    /// larger `x̄*`) is the number returned. "Within 1e-9 of" is not transitive: of three
    /// coefficients 1e-9 apart in a chain, the first and the third are both returned when
    /// the first is met before the second, and only one of them when the second is met first.
    ///
    /// **Validity.** None is at stake: every `delta > 0` gives a valid row or none (`mirRow`).
    /// The list decides which rows are tried.
    ///
    /// Cost: O(terms · log terms) for the order; each term is compared with at most
    /// `maxDivisors` numbers.
    ///
    /// - Precondition: `point.integer` has one value per integer term of `r`.
    static func divisors(_ r: RelaxedRow, at point: MIRPoint) -> [Double] {
        precondition(
            point.integer.count == r.integerTerms.count,
            "MIRCuts: a point of \(point.integer.count) values for \(r.integerTerms.count) integer terms")
        let eligible = r.integerTerms.indices
            .filter { p in
                let (value, term) = (point.integer[p], r.integerTerms[p])
                return value > 0 && value < term.upper && term.coefficient != 0 && term.coefficient.isFinite
            }
            .sorted { point.integer[$0] != point.integer[$1] ? point.integer[$0] > point.integer[$1] : $0 < $1 }
        var found: [Double] = []
        for p in eligible {
            let candidate = abs(r.integerTerms[p].coefficient)
            if found.contains(where: { abs(candidate - $0) <= divisorTolerance * max(candidate, $0) }) { continue }
            found.append(candidate)
            if found.count == maxDivisors { break }
        }
        return found
    }
}
