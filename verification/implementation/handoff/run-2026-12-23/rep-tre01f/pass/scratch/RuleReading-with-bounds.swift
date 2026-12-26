// The rule for incumbents takes a point that misses a side by a little; the node engines and the
// presolve close a part of the search by the side as it is written. What a search keeps of that
// difference, and the second search of an answer that may rest on it (specification v0.2 §13.17,
// item 75, finding F1 of the closing review of group TRE-01).

import Atomics
import ZTronLPCore
import ZTronLPNumerics

extension CompiledLP {
    /// This problem with its sides where the rule for incumbents reads them at `feasibility`: a
    /// side of a row moved outward by that much of the row's unit (`IncumbentRule.admits`), a
    /// bound of a continuous column by that much, a bound of an integer column to the last whole
    /// number within it, and a side of a row of integer columns alone by how such a side is read
    /// (`IntegerRow.reading`). A point that meets the sides so read is one of the result, and a
    /// bound of the result is one for all of them (`verification/lean/WiderRule.lean`,
    /// `accepted_iff_in_the_widened`, `the_optimum_as_written_bounds_no_accepted_point`).
    ///
    /// What the rule adds for rounding (`IncumbentRule.roundoff` times the size of the terms) is
    /// not in it. That is for the error of a computed point, and no room for a better one: beside
    /// terms that cancel it is thousands of times the rest, and an optimum that leans on it is one
    /// that no reference has.
    ///
    /// With a `share` below 1 the bounds of the continuous columns and the sides of the rows that
    /// have some are moved by that share of it only. O(nonzeros).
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

/// What a search keeps of the parts that it closes: whether they are closed on the problem as the
/// rule for incumbents reads it too.
///
/// A node LP without a point, a bound at the cutoff and an end of an integer column that the root
/// presolve moved are claims about the sides as written. The rule takes points a little beyond
/// those (`CompiledLP.withSidesAsAdmitted`), and one of them can lie in a part that was closed by
/// less than that: −21.42 was "optimal" beside an admitted point worth −25.00, and which of two
/// values a model had was for the node engine to say (10.72 with the primal simplex, which called a
/// node empty by a certificate worth 1.1e-8, and 4.69 with the dual one, which found its point).
///
/// So the same evidence is asked on that problem. A certificate has to hold there
/// (`verification/lean/SideRounding.lean`, `moved_certificate_proves`), the bound of the same row
/// multipliers has to reach the cutoff there, and the root presolve must not leave an integer
/// column more whole numbers there. Where all of this holds, no point within the sides so read is below
/// the cutoff (`verification/lean/ClosedOnTheRule.lean`, `no_accepted_point_is_better`). Where one
/// of these fails the part is open: nothing is said of it yet, and the answer has a second search
/// (`BranchAndBound.bestAdmitted`).
///
/// Not asked: an engine that has no certificate or no row multipliers to show is believed, and so
/// is what is closed without them, by the bound of the parent alone, by reduced-cost fixing, by the
/// propagation of `SearchOptions.nodePropagation` and by the rows of `SearchOptions.dualProofs`.
/// (With the default options a second search after every answer, on 3,800 seeded models with both
/// methods of the simplex, found nothing that these marks had missed.) And two searches keep no
/// reading, because their LPs do not have the rows of the problem as given: one on a reduced
/// problem (`MILPPresolve.reduce`) and one with cuts kept as rows. Their `.optimal` is that of the
/// sides as the engines meet them.
struct RuleReading: Sendable {
    /// The problem with its sides as the rule reads them, over the column bounds that the root
    /// presolve finds for it.
    let problem: CompiledLP
    private let isMarked: ManagedAtomic<Bool>
    /// The least bound on `problem` of a part that was closed by its bound, as a bit pattern.
    private let least = ManagedAtomic<UInt64>(Double.infinity.bitPattern)

    /// `searched` is the problem of the search after its root presolve, `problem` the same made of
    /// the sides as the rule reads them.
    init(_ problem: CompiledLP, searched: CompiledLP) {
        self.problem = problem
        isMarked = ManagedAtomic(problem.integerColumns.map(Int.init).contains {
            problem.xl[$0] < searched.xl[$0] || problem.xu[$0] > searched.xu[$0]
        })
    }

    /// Marks that a part was closed which is open on `problem`.
    func leaveOpen() { isMarked.store(true, ordering: .relaxed) }

    /// Asks about a part that is closed as empty: the node with the bounds `changes`, by the
    /// certificate `ray` of its LP. Without one there is nothing to ask: two bounds of the node
    /// cross, or the engine has none to show.
    func close(_ changes: [BoundChange], emptyBy ray: [Double]?) {
        guard let ray, !isMarked.load(ordering: .relaxed) else { return }
        if !problem.applying(changes).farkasCheck(ray).certifies { leaveOpen() }
    }

    /// Asks about a part that is closed by its bound: the node with the bounds `changes`, by the
    /// row multipliers `y` of its LP, near whose point `x` a missing bound is read. The cutoff may
    /// fall later, so the bound is kept and compared at the end (`isOpen`).
    func close(_ changes: [BoundChange], boundedBy y: [Double]?, near x: [Double]) {
        guard let y, y.count == problem.m, !isMarked.load(ordering: .relaxed) else { return }
        let bound = problem.applying(changes).dualBound(y: y, near: x, missing: problem.missingBoundsInSearch) ?? -.infinity
        var held = least.load(ordering: .relaxed)
        while bound < Double(bitPattern: held) {
            let (exchanged, now) = least.weakCompareExchange(
                expected: held, desired: bound.bitPattern, ordering: .relaxed)
            if exchanged { return }
            held = now
        }
    }

    /// Whether a part was closed that is open on `problem`, beside an answer whose cutoff is
    /// `cutoff` (`TreeSearch.cutoff(for:)`). Without an objective step (`step` 0) a bound is below
    /// it only by more than the checker lets two objectives of one answer differ.
    func isOpen(below cutoff: Double, step: Double) -> Bool {
        let bound = Double(bitPattern: least.load(ordering: .relaxed))
        return isMarked.load(ordering: .relaxed) || (step > 0 ? bound < cutoff : FinalCheck.isBelow(bound, cutoff))
    }
}

/// What the second search of an answer has beside its own problem, whose sides stand where the rule
/// for incumbents reads them (`BranchAndBound.bestAdmitted`).
struct AdmittedPoints: Sendable {
    /// The problem as given: every point is judged on it.
    let problem: CompiledLP
    /// The problem with its sides moved out by less than the rule allows, the furthest first
    /// (`TreeSearch.offerFromInside`).
    let inside: [CompiledLP]

    init(of problem: CompiledLP, feasibility: Double) {
        self.problem = problem
        inside = BranchAndBoundConstants.insideShares.map {
            problem.withSidesAsAdmitted(feasibility: feasibility, share: $0)
        }
    }
}

extension TreeSearch {
    /// The row multipliers in the reduced costs that an engine reports, those of the logical
    /// columns; `nil` where it reports none.
    func rowMultipliers(in reducedCosts: [Double]) -> [Double]? {
        reducedCosts.count == lp.n + lp.m ? Array(reducedCosts[lp.n...]) : nil
    }

    /// In a second search (`admittedOn`), for a leaf whose point (`solution`, whole in its integer
    /// columns) the rule for incumbents refuses on the problem as given, by its whole solve too:
    /// offers the best point with the same whole values a little inside the sides as the rule reads
    /// them, and returns its objective; `nil` where there is none that the rule takes.
    ///
    /// The leaf's LP has these sides already, and an engine meets them within a tolerance of its
    /// own, for which the rule has nothing left. So the sides stand a little further in here
    /// (`BranchAndBoundConstants.insideShares`), and the LP is asked in units `insideUnits` times
    /// finer: with every bound and every side multiplied by that number the points of the LP are
    /// multiplied by it too, and an absolute tolerance is worth as much less
    /// (`verification/lean/ClosedOnTheRule.lean`, `a_miss_in_finer_units`, `from_inside_is_admitted`).
    func offerFromInside(
        _ solution: [Double], node: Int, gate: inout WorkGate, iterations: inout Int
    ) async throws -> Double? {
        guard let admittedOn else { return nil }
        let units = BranchAndBoundConstants.insideUnits
        for inside in admittedOn.inside {
            try await gate.check()
            var (xl, xu) = (inside.xl, inside.xu)
            for column in lp.integerColumns.map(Int.init) { (xl[column], xu[column]) = (solution[column], solution[column]) }
            let finer = CompiledLP(
                a: inside.a, c: inside.c, c0: inside.c0, sense: inside.sense,
                xl: xl.map { units * $0 }, xu: xu.map { units * $0 },
                rl: inside.rl.map { units * $0 }, ru: inside.ru.map { units * $0 }, integerColumns: [],
                names: inside.names, scaling: inside.scaling, transpose: inside.aT)
            var own = context.silenced()
            own.warmStart = .none
            own.threads = 1
            own.timeLimit = gate.currentDeadline.remainingSeconds
            let analysis = try await engine.solve(finer, context: own)
            try await gate.check()
            iterations += analysis.simplexIterations
            guard analysis.status == .optimal, let x = analysis.primal, x.count == lp.n else { continue }
            var point = x.map { $0 / units }
            for column in lp.integerColumns.map(Int.init) { point[column] = solution[column] }
            guard isFeasible(point) else { continue }
            let objective = lp.internalObjective(at: point)
            await offer(objective: objective, x: point, node: node, source: "lp")
            return objective
        }
        return nil
    }
}

extension BranchAndBound {
    /// What a search of `problem` keeps of its closings (`RuleReading`), where `searched` is what
    /// its root presolve made of it: the problem with its sides as the rule for incumbents reads
    /// them has the same presolve. `nil` in a search that is itself the second one of an answer, or
    /// that looks for any point. It costs a second bounds-only presolve.
    func ruleReading(of problem: CompiledLP, searched: CompiledLP) -> RuleReading? {
        guard admittedOn == nil, objectiveToBeat == nil, !stopAtFirstIncumbent, feasibilityOutcomeOverride == nil
        else { return nil }
        let tolerances = engine.searchTolerances
        let asRead = problem.withSidesAsAdmitted(feasibility: tolerances.primalFeasibility)
        let pre = rootPresolve(asRead, tolerances: tolerances, as: .boundsOnly)
        if case .infeasible = pre.outcome { return RuleReading(asRead, searched: searched) }
        // Only the column bounds are taken over. The sides that rule P2 frees stay: a certificate
        // may lean on them, and the bounds imply them.
        return RuleReading(asRead.withColumnBounds(xl: pre.reduced.xl, xu: pre.reduced.xu), searched: searched)
    }

    /// The best point that the rule for incumbents takes on `problem`, if it is better than
    /// `point`, the answer of a search that left a part open (`RuleReading`): this strategy, with
    /// its own options, on the problem with its sides as the rule reads them
    /// (`CompiledLP.withSidesAsAdmitted`), with the objective of `point` to beat (`objectiveToBeat`)
    /// and every point judged on `problem` (`AdmittedPoints`).
    ///
    /// - `.optimal`: its point is the best of those within the sides so read, by the gap.
    /// - `.infeasible` with a bound: none of them beats `point`, by the gap
    ///   (`verification/lean/WiderRule.lean`, `nothing_better_than_the_answer`). Without a bound it
    ///   is a claim from before the tree, which `point` contradicts, and proves nothing.
    /// - Anything else is no proof: a limit, or a leaf whose point the rule refuses however it is
    ///   looked for (`TreeSearch.offerFromInside`).
    ///
    /// It works on the rows and columns of the problem as given, with a root presolve of
    /// `.boundsOnly`, whatever the strategy says. It takes at most
    /// `BranchAndBoundConstants.widerSearchFactor` times the nodes of the first search (`nodes`),
    /// and what is left of the strategy's node limit and of the time in `context`. It is silent.
    func bestAdmitted(
        better point: [Double], on problem: CompiledLP, after nodes: Int, context: SolveContext
    ) async throws -> BranchAndBoundAnalysis<Engine.Analysis> {
        let feasibility = engine.searchTolerances.primalFeasibility
        var strategy = self
        strategy.objectiveToBeat = problem.internalObjective(at: point)
        strategy.admittedOn = AdmittedPoints(of: problem, feasibility: feasibility)
        strategy.nodeLimit = nodesOfASecondSearch(after: nodes)
        return try await strategy.solve(
            problem.withSidesAsAdmitted(feasibility: feasibility), context: context.silenced())
    }

    /// How many nodes a second search may take after one of `nodes` nodes.
    func nodesOfASecondSearch(after nodes: Int) -> Int {
        let most = Swift.max(BranchAndBoundConstants.widerSearchNodes, BranchAndBoundConstants.widerSearchFactor * nodes)
        return Swift.min(most, nodeLimit.map { Swift.max(1, $0 - nodes) } ?? most)
    }

    /// The warning of an answer whose point the second search found, in place of one worth `first`
    /// in the model's sense.
    static func admittedPointWarning(_ first: Double) -> String {
        "the point is that of a second search, over the sides as the rule for incumbents reads them (up to 1e-7 of a "
            + "row's unit beyond the model's): the first search ended with \(first), and had closed the part of the "
            + "model that holds this better point by less than that"
    }

    /// The warning of an answer whose second search ended without a proof.
    static var openPartWarning: String {
        "a part of the search was closed by less than the rule for incumbents allows a point to miss a side by (1e-7 "
            + "of a row's unit), and a second search, over the sides as that rule reads them, ended before it had "
            + "shown that no better point is there: the point is not called optimal"
    }
}

extension TreeSummary {
    /// This summary with the points, nodes and iterations of a second search whose point is the
    /// answer; it began `seconds` after the first.
    func followed<Root: SolutionAnalysis>(by second: BranchAndBoundAnalysis<Root>, seconds: Double) -> TreeSummary {
        let later = second.incumbentHistory.map {
            IncumbentEvent(
                objective: $0.objective, node: nodesProcessed + $0.node, seconds: seconds + $0.seconds, source: $0.source)
        }
        return TreeSummary(
            closeReason: closeReason, incumbent: incumbent, provenBound: provenBound, relativeGap: relativeGap,
            nodesProcessed: nodesProcessed + second.nodesProcessed, nodesOpen: second.nodesOpen,
            lpIterations: lpIterations + second.lpIterations, incumbentHistory: incumbentHistory + later,
            warnings: warnings, waiters: waiters, boundWithinGap: boundWithinGap,
            nodesClosedByPropagation: nodesClosedByPropagation + second.nodesClosedByPropagation,
            proofsAdded: proofsAdded, proofRaysRejected: proofRaysRejected, cutoffProofsAdded: cutoffProofsAdded,
            nodesClosedByCutoffProofs: nodesClosedByCutoffProofs)
    }
}
