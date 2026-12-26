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
    /// ties that depends on the seed alone. Two columns whose mixed words were equal would
    /// go by ascending column. The order is a function of the problem and the arguments,
    /// and holds every integer column once.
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
            if a != b { return a < b }
            let c = tie[Int(first)]
            let d = tie[Int(second)]
            return c != d ? c < d : first < second
        }
    }

    /// The finalizer of SplitMix64 (Steele, Lea and Flood, 2014): the word by which `order`
    /// arranges the columns with equal keys in the attempts after the first.
    private static func mix(_ word: UInt64) -> UInt64 {
        var z = word &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// One dive of `strategy` (§8.4, step 2): the rows are propagated once, and then every
    /// column of `order(strategy:attempt:seed:)` that the propagation has not fixed yet is
    /// fixed at its bound in the preferred direction (`preferredDown`), each fixing followed
    /// by a propagation. The bound is the propagator's at that moment, so a column is fixed
    /// inside whatever the fixings before it have left; where the column has no bound in
    /// that direction it is its other bound, and 0 where it has none at all.
    ///
    /// **A fixing that fails.** When the propagation shows that no point is left within the
    /// bounds, the fixing and what followed from it are taken back, and the column is fixed
    /// at its other bound and propagated once more. When that fails too it is taken back
    /// as well, and the dive goes on in repair mode. A column that has no other bound to
    /// try (it has none on that side, or its first value was that bound already) has
    /// failed with its first value.
    ///
    /// **Repair mode** (§8.4, step 2) is the state in which columns are set without
    /// propagation. The dive goes into it when a column has failed at both bounds, when
    /// the first propagation, before any fixing, does not end `.consistent`, and when the
    /// work limit ends a propagation or leaves nothing for the next. From there on nothing
    /// is fixed or propagated: every integer column that is not fixed, the one that failed
    /// included, gets its bound in the preferred direction, read from the bounds as they
    /// then stand. What was fixed before stays as it is.
    ///
    /// **The limit.** `workLimit` bounds the propagator's work of the whole dive, counted in
    /// matrix nonzeros (`LinearPropagator.work`: fixings, propagations and what an undo puts
    /// back). Each propagation is handed what is left of it, and no column is fixed once
    /// nothing is left. It can be passed by the fixing of one column and by the row a
    /// propagation was at when it passed it (`LinearPropagator.propagate(workLimit:)`).
    ///
    /// The dive changes nothing in `self` and is a function of the problem and its
    /// arguments. Out of repair mode the propagation found nothing wrong with the fixings;
    /// that is not a statement that the rows hold at the assignment.
    ///
    /// - Parameters:
    ///   - strategy: The order and the direction of the fixings.
    ///   - attempt: Which attempt of the strategy it is (`order(strategy:attempt:seed:)`).
    ///   - seed: The seed of the attempts after the first.
    ///   - workLimit: The propagation work the dive may do.
    /// - Returns: `assignment` has `lp.n` entries, every one finite. An integer column
    ///   holds the integer it was fixed at, by the dive or by a propagation, or the one it
    ///   was set to in repair mode. A continuous column holds a value from the bounds the
    ///   dive ended with, the lower one when it is finite, else the upper one, else 0: a
    ///   place to start from and not a solution, which the caller has to find for the
    ///   continuous columns. `repairMode` says whether the dive ended in repair mode.
    func dive(
        strategy: FixStrategy, attempt: Int, seed: UInt64, workLimit: Int
    ) -> (assignment: [Double], repairMode: Bool) {
        var working = propagator
        let workAtStart = working.work
        // Before the first mark, so that no mark is taken with rows queued: they would be
        // queued again by every undo to it.
        var repairMode = working.propagate(workLimit: workLimit) != .consistent
        for column in order(strategy: strategy, attempt: attempt, seed: seed) {
            if repairMode { break }
            let j = Int(column)
            if working.lower[j] == working.upper[j] { continue }
            if working.work - workAtStart >= workLimit {
                repairMode = true
                break
            }
            let mark = working.mark()
            let down = preferredDown(column: j, strategy: strategy)
            let first = Self.bound(down: down, lower: working.lower[j], upper: working.upper[j])
            working.fix(column: j, value: first)
            var result = working.propagate(workLimit: workLimit - (working.work - workAtStart))
            if case .infeasible = result {
                working.undo(to: mark)
                let other = down ? working.upper[j] : working.lower[j]
                if other.isFinite && other != first {
                    working.fix(column: j, value: other)
                    result = working.propagate(workLimit: workLimit - (working.work - workAtStart))
                    if case .infeasible = result { working.undo(to: mark) }
                }
            }
            if result != .consistent { repairMode = true }
        }
        var assignment = [Double](repeating: 0, count: lp.n)
        for j in 0..<lp.n {
            assignment[j] = Self.bound(down: true, lower: working.lower[j], upper: working.upper[j])
        }
        for column in lp.integerColumns {
            let j = Int(column)
            let down = preferredDown(column: j, strategy: strategy)
            assignment[j] = Self.bound(down: down, lower: working.lower[j], upper: working.upper[j])
        }
        return (assignment, repairMode)
    }

    /// The bound of a column in one direction, as a value the column can be given: `lower`
    /// when `down`, else `upper`; the other of the two when that one is not finite; 0 when
    /// neither is.
    private static func bound(down: Bool, lower: Double, upper: Double) -> Double {
        let preferred = down ? lower : upper
        if preferred.isFinite { return preferred }
        let other = down ? upper : lower
        return other.isFinite ? other : 0
    }
}
