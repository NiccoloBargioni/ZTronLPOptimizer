// The search for a point behind an unbounded root LP (specification v0.2 §9.5; §13.17, item 69): where it
// ends, what its second run looks for, and which point proves anything (`verification/lean/NearestPoint.lean`).

import ZTronLPCore
import ZTronLPNumerics

/// How a search for a point ended (`BranchAndBound.searchForAPoint`).
struct PointSearchEnd {
    let outcome: FeasibilityOutcome
    /// The point, where the outcome is `.feasible`.
    var point: [Double]? = nil
    /// Why nothing is decided, where the search itself is the reason: its own limit, or a point that proves
    /// nothing. `nil` where a limit of the caller or a failure ended it, and beside every other outcome.
    var reason: String? = nil
}

extension BranchAndBound {
    /// The search for a point of `lp`, in three runs at most, each stopped at its first incumbent
    /// (`stopAtFirstIncumbent`), each silenced. `feasibilitySearch` says what its outcomes mean and what
    /// `byFinalCheck` is.
    ///
    /// The first run is this strategy, with its own options and workers, on `lp` with every cost set to zero. It
    /// decides nearly every model, and it need not end: with all costs zero each part of the search has the
    /// same bound, a dive goes on from the part it is in, and a column without a bound has one more to go to
    /// however far it has come (`every_part_further_out_has_a_relaxed_point`), whether the model has a point
    /// near the start or none at all. So where such a column is (`CompiledLP.openIntegerColumns`) it has a limit of its
    /// own on its nodes, so many for each integer column, beside the caller's: a count of work and not a time, so
    /// what it says does not depend on the machine.
    ///
    /// Where that limit ends it, or the point it found proves nothing (`IncumbentRule.canBeRead`), a second run goes
    /// the other way: it minimizes how far the open columns are from zero (`CompiledLP.withDistanceAsCost`). That is
    /// bounded below on every box, parts further out have a worse bound, and a part whose bound is D is split at
    /// values within D of zero (`no_split_is_further_out`). It has one worker and takes its parts by their bounds, so it is
    /// the same run every time, whatever the order was in which the workers of the first one came and went.
    ///
    /// A model with columns of both kinds can have a tree that ends, by those that have an end, and a point that is
    /// hard to find for reasons of theirs. So there the first run is made again, with a far larger limit
    /// (`pointSearchBoxedNodes`). Rows give bounds too: which columns are open is asked of the root presolve after the
    /// first run, so that a search that ends in it pays nothing.
    ///
    /// Where every integer column has an end as the problem is written, the tree ends, and the first run has no limit
    /// but the caller's (`CompiledLP.firstRunNodesOfAPointSearch`): the search is what it was before it had limits
    /// of its own, however long its tree is. A limit there would end no search that goes on for ever, and would
    /// leave open what the search decided before.
    ///
    /// Zero and not the root's point is what the distance is measured from: on the review's families both find a
    /// point wherever there is one; from zero it takes fewer LP iterations (19,184 for 22,494 on the 762 models) and nothing
    /// that hangs on how far out the vertex was where the root LP found its ray.
    ///
    /// All of it together takes no more nodes and no more time than the caller allows. Where a limit of the
    /// caller, or its cancellation, ends a run, that is the end, without a reason.
    func searchForAPoint(
        _ lp: CompiledLP, context: SolveContext, byFinalCheck: Bool = false
    ) async throws -> PointSearchEnd {
        let deadline = Deadline.after(seconds: context.timeLimit)
        let tolerances = engine.searchTolerances
        let feasibility = tolerances.primalFeasibility
        let zeroCost = lp.withObjective([Double](repeating: 0, count: lp.n))
        let long = BranchAndBoundConstants.pointSearchBoxedNodes
        let isBoxed = lp.openIntegerColumns.isEmpty
        // What is left of the caller's nodes.
        var left = nodeLimit ?? .max
        // The nodes of the runs that came to a limit of this search, and whether one found a point that proves nothing.
        var spent = 0
        var isUnreadable = false

        /// One run, of `nodes` nodes or of what is left of the caller's; without `nodes` it has the caller's limit
        /// alone, which `strategy` holds. What the search ends with after it, or `nil` where another run may say more.
        func run(
            _ strategy: BranchAndBound, on problem: CompiledLP, nodes: Int?, in context: SolveContext
        ) async throws -> PointSearchEnd? {
            var limited = strategy
            // A pure LP has no tree, and nothing here limits it.
            if lp.hasIntegerColumns, let nodes { limited.nodeLimit = Swift.min(nodes, left) }
            let answer = try await limited.solve(problem, context: context)
            if let found = answer.primal {
                let point = Array(found.prefix(lp.n))
                let isAdmitted = IncumbentRule.takes(point, on: lp, feasibility: feasibility)
                    || (byFinalCheck && FinalCheck.isTakenByTheSearch(point, on: lp, feasibility: feasibility))
                guard isAdmitted else { return PointSearchEnd(outcome: .undecided) }
                if IncumbentRule.canBeRead(point, on: lp, feasibility: feasibility) {
                    return PointSearchEnd(outcome: .feasible, point: point)
                }
                isUnreadable = true
            } else if answer.status == .infeasible {
                return PointSearchEnd(outcome: .infeasible)
            } else if answer.status.stopReason != .nodeLimit || nodes.map({ left <= $0 }) ?? true {
                // A limit of the caller, its cancellation, or a failure.
                return PointSearchEnd(outcome: .undecided)
            }
            left -= answer.nodesProcessed
            spent += nodes ?? 0
            return left > 0 ? nil : PointSearchEnd(outcome: .undecided)
        }

        var first = self
        first.stopAtFirstIncumbent = true
        // An objective to beat is one of the costs that are set to zero here.
        first.objectiveToBeat = nil
        if let end = try await run(
            first, on: zeroCost, nodes: lp.firstRunNodesOfAPointSearch, in: context.silenced()) { return end }

        // The bounds that the search works with are those its root presolve leaves.
        let bounded = rootPresolve(
            zeroCost.withSidesAsRead(feasibility: feasibility), tolerances: tolerances, as: .boundsOnly).reduced
        let open = bounded.openIntegerColumns
        if !open.isEmpty {
            var second = BranchAndBound(
                engine: engine, branching: branching, nodeSelection: .bestBoundWithPlunging(maxDepth: 32),
                heuristics: heuristics, gap: gap, seed: seed, presolveRules: presolveRules,
                boundTighteningTolerance: boundTighteningTolerance)
            second.stopAtFirstIncumbent = true
            second.splitsWithoutEnd = splitsWithoutEnd
            // Its cost is bounded below, so its root LP is not unbounded. If an engine says so all the same, no
            // search for a point starts inside this one.
            second.feasibilityOutcomeOverride = .undecided
            var alone = context.silenced()
            alone.timeLimit = deadline.remainingSeconds
            alone.threads = 1
            alone.warmStart = .none
            let nodes = Swift.min(long, BranchAndBoundConstants.nearestPointNodesPerColumn * open.count)
            if let end = try await run(second, on: lp.withDistanceAsCost(of: open), nodes: nodes, in: alone) { return end }
        }
        // The first run would come to the same point that proves nothing.
        if !isBoxed, !isUnreadable, bounded.splitIntegerColumns.count > open.count {
            var remaining = context.silenced()
            remaining.timeLimit = deadline.remainingSeconds
            if let end = try await run(first, on: zeroCost, nodes: long, in: remaining) { return end }
        }
        return PointSearchEnd(
            outcome: .undecided,
            reason: isUnreadable ? Self.unreadablePointWarning : Self.pointSearchLimitWarning(nodes: spent))
    }

    /// The warning, beside the one that the relaxation is unbounded, of an answer `.infeasibleOrUnbounded` that the
    /// search for a point gave up on by a limit of its own (`searchForAPoint`): of `nodes` nodes in all its runs.
    static func pointSearchLimitWarning(nodes: Int) -> String {
        "the search for a feasible point ended at its own limit of \(nodes) nodes: it found no point that proves the "
            + "model unbounded, and no proof that there is none"
    }

    /// The same for a search that found a point which proves nothing (`IncumbentRule.canBeRead`).
    static var unreadablePointWarning: String {
        "the search for a feasible point found only one with values so large that the rounding of a row is worth half a "
            + "step of it or more: whether the point holds that row cannot be told, and it proves nothing"
    }
}

extension CompiledLP {
    /// The integer columns that a search for a point can have to split: those that are in a row and not fixed. One in no
    /// row, with no cost, stands at a bound or at zero, and is never split.
    var splitIntegerColumns: [Int] {
        integerColumns.map { Int($0) }.filter { a.colStart[$0] < a.colStart[$0 + 1] && xl[$0] < xu[$0] }
    }

    /// Those of them that its splits need not come to the end of: without a bound on one side, or with bounds that
    /// are further apart than `pointSearchOpenRange`.
    var openIntegerColumns: [Int] {
        splitIntegerColumns.filter { xu[$0] - xl[$0] > BranchAndBoundConstants.pointSearchOpenRange }
    }

    /// How many nodes the first run of a search for a point has of its own on this problem
    /// (`BranchAndBound.searchForAPoint`): `pointSearchNodesPerColumn` for each integer column that can be split, where
    /// one of them is open. `nil` where none is: the splits of columns that all have an end come to an end, so no
    /// limit is needed for the search to end, and none is set. A tree of a million nodes is then searched as it was
    /// before the search had limits, under the caller's limits alone.
    var firstRunNodesOfAPointSearch: Int? {
        guard !openIntegerColumns.isEmpty else { return nil }
        return Swift.min(
            BranchAndBoundConstants.pointSearchBoxedNodes,
            BranchAndBoundConstants.pointSearchNodesPerColumn * splitIntegerColumns.count)
    }

    /// This problem with the distance of the integer columns `open` from zero as its cost to minimize, Σ|xⱼ|.
    ///
    /// A column that zero is not inside the bounds of is its own distance, with the cost 1 or −1. Another gets a column
    /// d ≥ 0 with the cost 1 and the rows x − d ≤ 0 and −x − d ≤ 0, after the columns and rows of this problem: d is
    /// then |x| at least, and |x| where it is as small as it can be (`the_extra_column_is_at_least_the_distance`). The
    /// points without the new columns are the points of this problem (`the_extra_columns_keep_the_points`), so
    /// where the one has none the other has none.
    func withDistanceAsCost(of open: [Int]) -> CompiledLP {
        var (cost, lower, upper) = ([Double](repeating: 0, count: n), xl, xu)
        var (rowLower, rowUpper) = (rl, ru)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<n {
            for p in a.colStart[j]..<a.colStart[j + 1] { entries.append((Int(a.rowIndex[p]), j, a.values[p])) }
        }
        for j in open {
            if xl[j] >= 0 {
                cost[j] = 1
            } else if xu[j] <= 0 {
                cost[j] = -1
            } else {
                for sign in [1.0, -1] {
                    entries.append((rowUpper.count, j, sign))
                    entries.append((rowUpper.count, cost.count, -1))
                    rowLower.append(-.infinity)
                    rowUpper.append(0)
                }
                cost.append(1)
                lower.append(0)
                upper.append(.infinity)
            }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rowUpper.count, cols: cost.count, entries), c: cost, xl: lower, xu: upper,
            rl: rowLower, ru: rowUpper, integerColumns: integerColumns)
    }
}

extension IncumbentRule {
    /// Whether the rows of `point`, a point that the rule takes on `lp`, can be read at the size of its values: a
    /// point proves a model unbounded only then (`BranchAndBound.searchForAPoint`).
    ///
    /// The rule allows a row what its sum can round by (`IntegerRow.rounding`). For an incumbent that is right: the
    /// alternative is to lose a point of the model. As one half of a proof it is not enough. At terms of 4.5·10¹⁴ a row
    /// in tenths is allowed 0.50 for it. The side is −1.15, which no whole values give: the point gives −1.1, as good
    /// as any other, and the model has no point at all (seed 434 of the review's family A with its cuts; HiGHS: infeasible).
    ///
    /// What whole values give a row is a whole multiple of its step (`IntegerRow.step`; for coefficients that no power
    /// of ten makes whole, `partsOfTheLeast`). Where the sum rounds by less than half a step, one multiple is within
    /// the rounding, and that is the activity (`one_multiple_is_near`): it is held against the sides with no allowance
    /// for rounding. Where it rounds by more, the row says nothing (`half_a_step_says_nothing`), unless the sum is
    /// inside both sides by more than that (`well_inside_is_inside`). A row of whole numbers below 2⁵³ does not
    /// round, and one whose coefficients have no step has no multiples to tell apart: the rule's word stands.
    static func canBeRead(_ point: [Double], on lp: CompiledLP, feasibility: Double) -> Bool {
        guard lp.hasIntegerColumns else { return true }
        let isInteger = lp.integerMask()
        return (0..<lp.m).allSatisfy { i in
            guard lp.rl[i] > -.infinity || lp.ru[i] < .infinity,
                let row = IntegerRow(i, of: lp, isInteger: isInteger)
                    ?? IntegerRow(mixed: i, of: lp, isInteger: isInteger, feasibility: feasibility)
            else { return true }
            let sum = row.sum(on: lp) { column, _ in point[column].rounded() }
            let rounding = row.rounding(size: sum.size)
            guard rounding > 0,
                [1.0, -1].contains(where: { row.excess(of: sum.activity, beyond: $0, on: lp) > -rounding }),
                let step = row.step(on: lp).map({ $0.whole / $0.scale }) ?? row.partsOfTheLeast(on: lp)
            else { return true }
            guard 2 * rounding < step else { return false }
            let activity = (sum.activity / step).rounded() * step
            return row.side(on: lp, beyondAt: (activity, 0), feasibility: feasibility) == nil
        }
    }
}

extension IntegerRow {
    /// The step of a row that no power of ten makes whole, where its coefficients are whole multiples of a part of the
    /// least of them, up to the rounding of a division: ⅓ for ⅔x + 5/3y. `nil` where no part down to a hundredth is one.
    func partsOfTheLeast(on lp: CompiledLP) -> Double? {
        let sizes = entries.filter { lp.aT.values[$0] != 0 && isOwn($0, in: lp.aT) }.map { Swift.abs(lp.aT.values[$0]) }
        guard let least = sizes.min() else { return nil }
        return (1...BranchAndBoundConstants.pointRowParts).lazy.map { least / Double($0) }.first { step in
            sizes.allSatisfy { size in
                let count = (size / step).rounded()
                return Swift.abs(size - count * step) <= 4 * Double.ulpOfOne * size
            }
        }
    }
}
