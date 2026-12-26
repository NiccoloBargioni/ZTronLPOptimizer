// The rule for incumbents takes a point that misses a side by a little; the engines and the presolve close a part of the
// search by the side as it is written. What a search keeps of that difference, and the second search of an answer that
// may rest on it (specification v0.2 §13.17, item 75, finding F1 of the closing review of group TRE-01).

import Atomics
import Foundation  // KNOB
import ZTronLPCore
import ZTronLPNumerics

extension CompiledLP {
    /// This problem with its sides where the rule for incumbents reads them, at `feasibility`: a side of a row moved
    /// outward by that much of the row's unit (`IncumbentRule.admits`), a bound of a continuous column by that much,
    /// a bound of an integer column to the last whole number within it, and a side of a row of integer columns alone by
    /// how such a side is read (`IntegerRow.reading`). Every point that meets the sides as the rule reads them is a
    /// point of this problem, and a bound of this problem is one for all of them
    /// (`verification/lean/WiderRule.lean`, `accepted_iff_in_the_widened`, `nothing_better_than_the_answer`).
    ///
    /// What the rule allows for rounding, `IncumbentRule.roundoff` of the size of the terms, is not in it: that is for the
    /// error of a computed point and no room for a better one. Beside terms that cancel it is 8,000 times the rest, and an
    /// optimum that leans on it is one that no reference has.
    ///
    /// With a `share` below 1 the sides of the continuous columns and of the rows that have some are moved by that share of
    /// it only. O(nonzeros).
    func withSidesAsAdmitted(feasibility: Double, share: Double = 1) -> CompiledLP {
        let isInteger = integerMask()
        var (xl, xu, rl, ru) = (xl, xu, rl, ru)
        for j in 0..<n {
            // The 0 added makes a 0 of a −0.
            xl[j] = isInteger[j] ? (xl[j] - feasibility).rounded(.up) + 0 : xl[j] - share * feasibility
            xu[j] = isInteger[j] ? (xu[j] + feasibility).rounded(.down) + 0 : xu[j] + share * feasibility
        }
        for i in 0..<m where rl[i] > -.infinity || ru[i] < .infinity {
            let whole = IntegerRow(i, of: self, isInteger: isInteger)
            let largest = aT.values[aT.colStart[i]..<aT.colStart[i + 1]].reduce(0) { Swift.max($0, Swift.abs($1)) }
            let part = share * feasibility * (largest > 0 ? Swift.min(1, largest) : 1)
            func allowed(_ side: Double) -> Double {
                whole?.reading(on: self, at: Swift.abs(side) + 1, feasibility: feasibility) ?? part
            }
            if rl[i] > -.infinity { rl[i] -= allowed(rl[i]) }
            if ru[i] < .infinity { ru[i] += allowed(ru[i]) }
        }
        return CompiledLP(
            a: a, c: c, c0: c0, sense: sense, xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integerColumns,
            names: names, scaling: scaling, transpose: aT)
    }
}

/// What a search keeps of the parts that it closes: whether each of them is closed on the problem as the rule for incumbents
/// reads it too.
///
/// A node LP without a point, a bound at the cutoff and an end of an integer column that the root presolve moved are claims
/// about the sides as written. The rule takes points a little beyond those (`CompiledLP.withSidesAsAdmitted`), and one of them
/// can lie in a part that was closed by less than that: −21.42 was "optimal" beside an admitted point worth −25.00, and which
/// of two such values a model had was the node engine's to say (10.72 by the primal simplex, 4.69 by the dual, because one of
/// them called a node empty whose certificate is worth 1.1e-8 and the other found its point). So the same evidence is asked on
/// that problem: a certificate has to hold there (`verification/lean/SideRounding.lean`, `moved_certificate_proves`), the
/// bound of the same multipliers has to stay at the cutoff, and the presolve must not find more whole numbers for an integer
/// column. Where all of it holds, no admitted point is better than the answer by more than the gap. Where one does not, the
/// part is open: nothing is said of it yet, and the answer has a second search (`BranchAndBound.bestAdmitted`).
///
/// An engine without a ray or without row multipliers is believed. Not asked is what is closed without either: by the
/// propagation of `SearchOptions.nodePropagation`, by a row of the dual-proof pool and by reduced-cost fixing.
struct RuleReading: Sendable {
    /// The problem with its sides as the rule reads them, over the column bounds that the root presolve finds for it.
    let problem: CompiledLP
    let ends = ManagedAtomic<Int>(0), nodes = ManagedAtomic<Int>(0), probes = ManagedAtomic<Int>(0), leaves = ManagedAtomic<Int>(0)
    let asked = ManagedAtomic<Int>(0)
    let least = ManagedAtomic<UInt64>(Double.infinity.bitPattern)
    let fall = ManagedAtomic<UInt64>(0)

    /// `searched` is the problem that the search works on after its root presolve, `problem` the same made of the sides as
    /// the rule reads them.
    init(_ problem: CompiledLP, searched: CompiledLP) {
        self.problem = problem
        for column in problem.integerColumns.map(Int.init)
        where problem.xl[column] < searched.xl[column] || problem.xu[column] > searched.xu[column] {
            ends.wrappingIncrement(ordering: .relaxed)
        }
    }

    /// Notes a part that is closed as empty: the node with the bounds `changes`, by the certificate `ray` of its LP. Without
    /// one there is nothing to ask: two bounds of the node cross, or the engine has none to show.
    func close(_ changes: [BoundChange], emptyBy ray: [Double]?, probe: Bool = false) {
        guard let ray else { return }
        asked.wrappingIncrement(ordering: .relaxed)
        if !problem.applying(changes).farkasCheck(ray).certifies { (probe ? probes : nodes).wrappingIncrement(ordering: .relaxed) }
    }

    func boundAsRead(_ changes: [BoundChange], y: [Double], near x: [Double]) -> Double {
        problem.applying(changes).dualBound(y: y, near: x, missing: problem.missingBoundsInSearch) ?? -.infinity
    }

    /// Notes a part that is closed by its bound: the node with the bounds `changes`, by the row multipliers `y` of its LP.
    func close(_ changes: [BoundChange], boundedBy y: [Double]?, near x: [Double]) {
        guard let y, y.count == problem.m else { return }
        let there = boundAsRead(changes, y: y, near: x)
        var held = least.load(ordering: .relaxed)
        while there < Double(bitPattern: held) {
            let (exchanged, original) = least.weakCompareExchange(expected: held, desired: there.bitPattern, ordering: .relaxed)
            if exchanged { break }
            held = original
        }
    }

    func branch(_ changes: [BoundChange], boundedBy y: [Double]?, near x: [Double], bound: Double) {
        guard let y, y.count == problem.m, bound.isFinite else { return }
        let there = bound - boundAsRead(changes, y: y, near: x)
        var held = fall.load(ordering: .relaxed)
        while there > Double(bitPattern: held) {
            let (exchanged, original) = fall.weakCompareExchange(expected: held, desired: there.bitPattern, ordering: .relaxed)
            if exchanged { break }
            held = original
        }
    }

    func isBelow(_ bound: Double, _ cutoff: Double, step: Double) -> Bool { step > 0 ? bound < cutoff : FinalCheck.isBelow(bound, cutoff) }

    func kinds(cutoff: Double, step: Double, proven: Double) -> String {
        var s = ""
        if ends.load(ordering: .relaxed) > 0 { s += "e" }
        if nodes.load(ordering: .relaxed) > 0 { s += "n" }
        if probes.load(ordering: .relaxed) > 0 { s += "p" }
        if leaves.load(ordering: .relaxed) > 0 { s += "l" }
        if isBelow(Double(bitPattern: least.load(ordering: .relaxed)), cutoff, step: step) { s += "b" }
        if isBelow(proven - Double(bitPattern: fall.load(ordering: .relaxed)), cutoff, step: step) { s += "f" }
        return s
    }
}

enum Knob {  // KNOB
    static let mode = ProcessInfo.processInfo.environment["TRE01_MODE"] ?? "second"
    static let kinds = ProcessInfo.processInfo.environment["TRE01_KINDS"] ?? "enplb"
    static let note = ProcessInfo.processInfo.environment["TRE01_NOTE"] == "1"
}

/// What the second search of an answer has beside its own problem, which is the one with the sides as the rule for
/// incumbents reads them (`BranchAndBound.bestAdmitted`).
struct Judge: Sendable {
    /// The problem as given: every point is judged on it.
    let problem: CompiledLP
    /// The problem with its sides moved out by less than the rule allows, the furthest first: where a leaf's point is looked
    /// for that an engine's own tolerance put beyond the rule (`TreeSearch.offerFromInside`).
    let inside: [CompiledLP]

    init(_ problem: CompiledLP, feasibility: Double) {
        self.problem = problem
        inside = BranchAndBoundConstants.insideShares.map { problem.withSidesAsAdmitted(feasibility: feasibility, share: $0) }
    }
}

extension TreeSearch {
    /// The row multipliers in the reduced costs that an engine reports, those of the logical columns; `nil` where it reports
    /// none.
    func multipliers(in reducedCosts: [Double]) -> [Double]? {
        reducedCosts.count == lp.n + lp.m ? Array(reducedCosts[lp.n...]) : nil
    }

    /// In a second search (`judge`), for a leaf whose point (`solution`, whole in its integer columns) the rule for
    /// incumbents refuses on the problem as given, by its whole solve too: offers the best point with the same whole values a
    /// little inside the sides as the rule reads them, and returns its objective; `nil` where there is none that the rule takes.
    ///
    /// The leaf's LP has these sides already, and an engine meets them within a tolerance of its own: the rule has nothing
    /// left to give for it. So the sides stand a little further in (`BranchAndBoundConstants.insideShares`), and
    /// the LP is asked in units that are finer (`insideUnits`), a power of two: with every bound and side multiplied by it
    /// the points are, and the engine's absolute tolerance is worth as much less.
    func offerFromInside(
        _ solution: [Double], node: Int, gate: inout WorkGate, iterations: inout Int
    ) async throws -> Double? {
        guard let judge else { return nil }
        let units = BranchAndBoundConstants.insideUnits
        for inside in judge.inside {
            try await gate.check()
            var (xl, xu) = (inside.xl, inside.xu)
            for column in lp.integerColumns { (xl[Int(column)], xu[Int(column)]) = (solution[Int(column)], solution[Int(column)]) }
            let finer = CompiledLP(
                a: inside.a, c: inside.c, c0: inside.c0, sense: inside.sense, xl: xl.map { units * $0 }, xu: xu.map { units * $0 },
                rl: inside.rl.map { units * $0 }, ru: inside.ru.map { units * $0 }, integerColumns: [], names: inside.names,
                scaling: inside.scaling, transpose: inside.aT)
            var own = context.silenced()
            own.warmStart = .none
            own.threads = 1
            own.timeLimit = gate.currentDeadline.remainingSeconds
            let analysis = try await engine.solve(finer, context: own)
            try await gate.check()
            iterations += analysis.simplexIterations
            guard analysis.status == .optimal, let x = analysis.primal, x.count == lp.n else { continue }
            var point = x.map { $0 / units }
            for column in lp.integerColumns { point[Int(column)] = solution[Int(column)] }
            guard isFeasible(point) else { continue }
            let objective = lp.internalObjective(at: point)
            await offer(objective: objective, x: point, node: node, source: "lp")
            return objective
        }
        return nil
    }
}

extension BranchAndBound {
    /// The best point that the rule for incumbents takes on `problem`, if it is worth more than `point`, the answer of a search
    /// that left a part open (`RuleReading`): this strategy, with its own options, on the problem with its sides as the rule
    /// reads them (`CompiledLP.withSidesAsAdmitted`), with the objective of `point` to beat (`objectiveToBeat`) and every
    /// point judged on `problem` (`Judge`).
    ///
    /// - `.optimal`: its point is the optimum of what the rule takes, by the gap.
    /// - `.infeasible` with a bound: nothing that the rule takes beats `point`, which is that optimum itself
    ///   (`verification/lean/WiderRule.lean`, `nothing_better_than_the_answer`). Without a bound it is a claim from before the
    ///   tree, which `point` contradicts: it says nothing.
    /// - Anything else is no proof: a limit, a leaf whose point lies in the last share of the tolerance.
    ///
    /// It works on the rows and columns of the problem as given, with the root presolve of `.boundsOnly`. It takes at most
    /// `BranchAndBoundConstants.widerSearchFactor` times the nodes of the first search (`nodes`), as
    /// `nothingBetterPassesTheFinalCheck` does, and what is left of the strategy's node limit and of the time in `context`.
    /// It is silent.
    func bestAdmitted(
        better point: [Double], on problem: CompiledLP, after nodes: Int, context: SolveContext
    ) async throws -> BranchAndBoundAnalysis<Engine.Analysis> {
        let feasibility = engine.searchTolerances.primalFeasibility
        var strategy = self
        strategy.objectiveToBeat = problem.internalObjective(at: point)
        strategy.judge = Judge(problem, feasibility: feasibility)
        strategy.nodeLimit = nodesOfASecondSearch(after: nodes)
        return try await strategy.solve(problem.withSidesAsAdmitted(feasibility: feasibility), context: context.silenced())
    }

    /// How many nodes a second search may take after one of `nodes` nodes.
    func nodesOfASecondSearch(after nodes: Int) -> Int {
        let most = Swift.max(BranchAndBoundConstants.widerSearchNodes, BranchAndBoundConstants.widerSearchFactor * nodes)
        return Swift.min(most, nodeLimit.map { Swift.max(1, $0 - nodes) } ?? most)
    }

    /// The warning of an answer whose point the second search found, in place of one worth `first` in the model's sense.
    static func admittedPointWarning(_ first: Double) -> String {
        "the point misses sides of the model by what the rule for incumbents allows (1e-7 of a row's unit), and is the best "
            + "of all such points: the first search ended with \(first), and had closed a part of the model by less than that"
    }

    /// The warning of an answer whose second search did not end.
    static var openPartWarning: String {
        "a part of the search was closed by less than the rule for incumbents allows a point to miss a side by, and a "
            + "second search, over the sides as that rule reads them, ended before it had shown that no better point is there: "
            + "the point is not called optimal"
    }
}

extension TreeSummary {
    /// This summary with the points, nodes and iterations of a second search whose point is the answer, `seconds` after the
    /// start of the first.
    func followed<Root: SolutionAnalysis>(by second: BranchAndBoundAnalysis<Root>, seconds: Double) -> TreeSummary {
        let later = second.incumbentHistory.map {
            IncumbentEvent(objective: $0.objective, node: nodesProcessed + $0.node, seconds: seconds + $0.seconds, source: $0.source)
        }
        return TreeSummary(
            closeReason: closeReason, incumbent: incumbent, provenBound: provenBound, relativeGap: relativeGap,
            nodesProcessed: nodesProcessed + second.nodesProcessed, nodesOpen: second.nodesOpen,
            lpIterations: lpIterations + second.lpIterations, incumbentHistory: incumbentHistory + later, warnings: warnings,
            waiters: waiters, boundWithinGap: boundWithinGap, nodesClosedByPropagation: nodesClosedByPropagation)
    }
}
