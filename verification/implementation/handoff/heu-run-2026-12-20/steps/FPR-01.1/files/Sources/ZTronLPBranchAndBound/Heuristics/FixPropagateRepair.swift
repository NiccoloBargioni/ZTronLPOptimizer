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
}
