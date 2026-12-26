// Dual proofs (specification v0.2 §8.9): the rows the search keeps from the node LPs it closed.

import ZTronLPCore
import ZTronLPNumerics

/// One row of the dual-proof pool, read as `Σ coefficients[t]·x[columns[t]] ≥ constant` over
/// the structural columns of the search problem (§8.9; row TRE-02.2).
///
/// **Form.** `columns` is strictly ascending and `coefficients[t]` belongs to `columns[t]`;
/// `fromRay(_:lp:)` stores no coefficient that is exactly zero.
struct DualProofRow: Sendable, Equatable {
    /// Structural columns, strictly ascending.
    var columns: [Int32]
    /// `coefficients[t]` multiplies `x[columns[t]]`; as many as `columns`.
    var coefficients: [Double]
    /// The right-hand side of the `≥`.
    var constant: Double
    /// False for the row of a Farkas ray, which holds as it stands. (True is for the rows of
    /// group TRE-03, which hold below a cutoff they read when they are used.)
    var usesCutoff: Bool
    /// The id of the node at which the row was last of use; the pool writes it.
    var lastActive: Int

    /// The row `(Aᵀy)·x ≥ Σ (y⁺·rl − y⁻·ru)` of the multipliers `y`, one for each row of `lp`:
    /// a positive multiplier takes its row's lower bound and a negative one its upper bound,
    /// the convention of `CompiledLP.farkasCheck`. `usesCutoff` is false and `lastActive` 0.
    ///
    /// **What the row is good for** (`verification/lean/DualProofs.lean`, `R1_row`): it holds
    /// at every point that satisfies the rows of `lp`, for any `y` for which it exists. No
    /// column bound enters and no certificate is asked for: whether `y` closes a box is
    /// `farkasCheck`'s question, and the caller's. With the cut rows of the search among the
    /// rows of `lp` the row holds at every integer-feasible point (`R3_with_cuts`), which is
    /// why `lp` has to be the problem the multipliers were computed on: a `y` that has not
    /// one entry for each row of `lp` gives no row (`R3b`: cut rows in the coefficients and
    /// not in the constant, or the other way round, give a row that cuts feasible points).
    ///
    /// **A multiplier on a bound the row has not** (`R1d_missing_bound`): no constant exists.
    /// One that is negligible, at most `CompiledLP.farkasNegligible` of the largest multiplier
    /// in absolute value, is set to zero first, in the coefficients and in the constant alike
    /// (the same rule and the same threshold as in `farkasCheck`, so that the row built is
    /// the row checked); any other gives `nil`. So does a multiplier that is not finite and a
    /// result that is not.
    ///
    /// **Arithmetic.** Each coefficient and the constant are compensated sums
    /// (`ZTronLPNumerics.CompensatedSum`), rounded once to a double: the stored row is the
    /// exact one up to about one unit in the last place of each number, and nothing here
    /// widens it for that. A coefficient that comes out exactly zero is not stored.
    /// O(nonzeros + m + n).
    static func fromRay(_ y: [Double], lp: CompiledLP) -> DualProofRow? {
        let (n, m) = (lp.n, lp.m)
        guard y.count == m else { return nil }
        var largest = 0.0
        for value in y {
            guard value.isFinite else { return nil }
            largest = Swift.max(largest, Swift.abs(value))
        }
        let negligible = CompiledLP.farkasNegligible * largest

        var used = y
        var constant = CompensatedSum()
        for i in 0..<m where y[i] != 0 {
            let bound = y[i] > 0 ? lp.rl[i] : lp.ru[i]
            guard bound.isFinite else {
                guard Swift.abs(y[i]) <= negligible else { return nil }
                used[i] = 0
                continue
            }
            constant.addProduct(y[i], bound)
        }
        guard constant.value.isFinite else { return nil }

        var columns: [Int32] = []
        var coefficients: [Double] = []
        for j in 0..<n {
            var sum = CompensatedSum()
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                sum.addProduct(lp.a.values[p], used[Int(lp.a.rowIndex[p])])
            }
            let coefficient = sum.value
            guard coefficient.isFinite else { return nil }
            if coefficient != 0 {
                columns.append(Int32(j))
                coefficients.append(coefficient)
            }
        }
        return DualProofRow(
            columns: columns, coefficients: coefficients, constant: constant.value, usesCutoff: false, lastActive: 0)
    }

    /// `Σ coefficients[t]·x[columns[t]]` at `x`, one value for each structural column: the row
    /// holds at `x` when this is at least `constant`. A plain sum in doubles.
    func activity(at x: [Double]) -> Double {
        var total = 0.0
        for t in columns.indices { total += coefficients[t] * x[Int(columns[t])] }
        return total
    }

    /// The largest activity over the box `lower ≤ x ≤ upper`: each term at the upper bound of
    /// its column for a positive coefficient and at the lower bound for a negative one. A
    /// plain sum in doubles, `+∞` where a term has no bound on that side. A box on which it
    /// is below `constant` holds no point of the row.
    func largestActivity(lower: [Double], upper: [Double]) -> Double {
        var total = 0.0
        for t in columns.indices {
            let a = coefficients[t]
            total += a * (a > 0 ? upper[Int(columns[t])] : lower[Int(columns[t])])
        }
        return total
    }
}
