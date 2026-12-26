// Fix, propagate, repair: the orders of the integer columns and the dive (specification §8.4).

import ZTronLPCore

/// How a dive chooses the next integer column and the bound it fixes the column at (§8.4,
/// step 1).
enum FixStrategy {
    /// The column with the fewest locks in its preferred direction first; its bound in the
    /// direction with fewer locks.
    case locks
    /// The column with the largest abs(c_j) first; the bound the objective prefers.
    case objective
    /// Binary columns first, then the column with the smallest domain; the bound nearer to
    /// zero.
    case domain
}

/// The fix-and-propagate heuristic of §8.4 on one problem: the orders in which the integer
/// columns are fixed, the bound each is fixed at, and the dive that fixes them one by one
/// with a propagation after each.
///
/// A value type that never changes after `init`: every function is a function of its
/// arguments and the problem.
struct FixPropagateRepair {
    /// The problem. Its matrix, objective, bounds and integer columns are read; it is never
    /// changed.
    let lp: CompiledLP
    /// Per column: the entries that stand in the way of lowering it (`CompiledLP.lockCounts()`).
    private let downLocks: [Int32]
    /// Per column: the entries that stand in the way of raising it.
    private let upLocks: [Int32]
    /// A propagator over the problem's own bounds on which nothing has been propagated yet:
    /// every row is queued and its work is 0. Its bounds of an integer column are integers,
    /// read as the incumbent rule reads the problem's (`LinearPropagator.init`).
    private let propagator: LinearPropagator

    /// The heuristic on `lp`. O(nonzeros + m + n): the lock counts and a propagator are built,
    /// nothing is propagated.
    ///
    /// - Parameters:
    ///   - lp: The problem.
    ///   - tolerances: The tolerances of the propagator.
    init(lp: CompiledLP, tolerances: Tolerances = .default) {
        self.lp = lp
        let locks = lp.lockCounts()
        downLocks = locks.down
        upLocks = locks.up
        propagator = LinearPropagator(lp, tolerances: tolerances)
    }

    /// Whether `strategy` fixes `column` at its lower bound (`true`) or at its upper bound
    /// (§8.4, step 1):
    /// - `.locks`: the direction with fewer locks, down when they are equal;
    /// - `.objective`: down when c_j ≥ 0 in the minimization form, the direction in which
    ///   the objective does not grow;
    /// - `.domain`: the bound nearer to zero, down when both are as near. The bounds are the
    ///   propagator's before any propagation: the problem's own, read as the incumbent rule
    ///   reads them.
    ///
    /// - Parameter column: A column of the problem, `0 ≤ column < lp.n`.
    func preferredDown(column: Int, strategy: FixStrategy) -> Bool {
        switch strategy {
        case .locks:
            return downLocks[column] <= upLocks[column]
        case .objective:
            return lp.c[column] >= 0
        case .domain:
            return Swift.abs(propagator.lower[column]) <= Swift.abs(propagator.upper[column])
        }
    }

    /// The integer columns in the order in which `strategy` fixes them (§8.4, step 1):
    /// - `.locks`: the fewest locks in the preferred direction first (the smaller of the
    ///   column's two counts);
    /// - `.objective`: the largest abs(c_j) first;
    /// - `.domain`: the binary columns first (bounds 0 and 1), then the smallest domain, the
    ///   upper bound less the lower one, with the bounds `preferredDown` reads. A column
    ///   without a bound on a side comes last.
    ///
    /// Columns that are equal in that go by ascending column when `attempt` is 0, and by
    /// ascending `mix(seed ^ UInt64(column))` in every other attempt: a permutation of the
    /// ties that depends on the seed alone. `mix` is a bijection, so no two columns are
    /// equal in it. The order is a function of the problem and the arguments, and holds
    /// every integer column once.
    ///
    /// - Parameters:
    ///   - attempt: Which attempt of the strategy the order is for; 0 is the first.
    ///   - seed: The seed of the attempts after the first; not read when `attempt` is 0.
    func order(strategy: FixStrategy, attempt: Int, seed: UInt64) -> [Int32] {
        // The sort key of every integer column: the smaller key goes first. A key that is
        // not a number (a cost or a bound that is NaN) goes last, so that the keys order
        // the columns whatever the data.
        var key = [Double](repeating: 0, count: lp.n)
        for column in lp.integerColumns {
            let j = Int(column)
            let value: Double
            switch strategy {
            case .locks:
                value = Double(Swift.min(downLocks[j], upLocks[j]))
            case .objective:
                value = -Swift.abs(lp.c[j])
            case .domain:
                let binary = propagator.lower[j] == 0 && propagator.upper[j] == 1
                value = binary ? -.infinity : propagator.upper[j] - propagator.lower[j]
            }
            key[j] = value.isNaN ? .infinity : value
        }
        // What decides between equal keys: the column itself, or its mixed word.
        var tie = [UInt64](repeating: 0, count: lp.n)
        for column in lp.integerColumns {
            let word = UInt64(column)
            tie[Int(column)] = attempt == 0 ? word : Self.mix(seed ^ word)
        }
        return lp.integerColumns.sorted { first, second in
            let a = key[Int(first)]
            let b = key[Int(second)]
            return a != b ? a < b : tie[Int(first)] < tie[Int(second)]
        }
    }

    /// The finalizer of SplitMix64 (Steele, Lea and Flood, 2014): a bijection of the 64-bit
    /// words that spreads a difference in any bit over the whole word.
    private static func mix(_ word: UInt64) -> UInt64 {
        var z = word &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
