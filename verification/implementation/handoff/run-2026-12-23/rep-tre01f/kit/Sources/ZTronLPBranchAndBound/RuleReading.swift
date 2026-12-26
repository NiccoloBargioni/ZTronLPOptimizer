// The rule for incumbents takes a point that misses a side by a little; the node engines and the
// presolve call a part of the model empty by the side as it is written. What a search keeps of that
// difference, and the second search of an answer that may rest on it (specification v0.2 §13.17,
// item 75, finding F1 of the closing review of group TRE-01).

import ZTronLPCore
import ZTronLPNumerics

extension CompiledLP {
    /// This problem with its sides where the rule for incumbents reads them at `feasibility`: a
    /// side of a row moved outward by that much of the row's unit (`IncumbentRule.admits`), a
    /// bound of a continuous column by that much, a bound of an integer column to the last whole
    /// number within it, and a side of a row of integer columns alone by how such a side is read
    /// (`IntegerRow.reading`). The points that meet the sides so read are those of the result, and a
    /// bound of the result is one for all of them (`verification/lean/WiderRule.lean`,
    /// `accepted_iff_in_the_widened`, `nothing_better_than_the_answer`).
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

/// What a search keeps of the parts that it closes as empty: those that are not empty on the
/// problem as the rule for incumbents reads it.
///
/// "No point" is said of the sides as written: by the certificate of a node's LP or of a probe's, by
/// the whole solve of a leaf, and by the root presolve, which moves an end of an integer column to
/// the last whole number that the rows leave it. The rule takes points a little beyond those sides
/// (`CompiledLP.withSidesAsAdmitted`), and one of them can lie in a part that is empty by less than
/// that: −21.42 was "optimal" beside an admitted point worth −25.00, and which of two values a
/// model had was for the node engine to say (10.72 with the primal simplex, which called a node
/// empty by a certificate worth 1.1e-8, and 4.69 with the dual one, which found its point).
///
/// So the same evidence is asked on that problem: a certificate has to hold there too
/// (`verification/lean/SideRounding.lean`, `moved_certificate_proves`), and the root presolve must
/// not leave an integer column more whole numbers there. A part for which it does not hold is kept,
/// and an answer that would be `.optimal` has a second search, of those parts and of nothing else
/// (`BranchAndBound.bestAdmitted`).
///
/// It is asked no further out than 1e-6 beyond the ends that the rows leave each column at the root
/// (`RootEnds`). What the rule allows a row can be worth much more than that to a column with a small
/// entry in it, and a point out there is none that the answer is compared with: the −25.00 above lies 1.8e-7
/// beyond the ends, and an admitted 4.0733 beside the optimum 4.25 of §13.17, item 92, lies 0.0133 beyond
/// them. So a part is kept as far as it reaches within that line, and one that lies beyond it is closed
/// (`verification/lean/ClosedOnTheRule.lean`, `nothing_better_within_the_line`).
///
/// Nothing is asked of a part that is closed by its bound. That bound is of the sides as written, and
/// a point that the rule takes there can be better than the answer by what 1e-7 of those sides is
/// worth to the bound's multipliers, and by no more (`verification/lean/SideRounding.lean`,
/// `moved_certificate_value`; `verification/lean/ClosedOnTheRule.lean`,
/// `a_better_point_lies_in_a_part_closed_by_its_bound`). To go after such points would leave optima:
/// on a column that costs 1e14 the 1e-7 are worth 1e7, for a model whose optimum is 0.29.
///
/// Nothing is asked either where there is no evidence to ask about: of an engine that has no
/// certificate to show, of two bounds that cross, of what the propagation of
/// `SearchOptions.nodePropagation` and the rows of `SearchOptions.dualProofs` close. And two
/// searches keep no reading, because their LPs do not have the rows of the problem as given: one on
/// a reduced problem (`MILPPresolve.reduce`), and one with cuts kept as rows.
struct RuleReading: Sendable {
    /// The problem with its sides as the rule reads them and its columns no further than the line
    /// (`RootEnds.narrowing`), over the column bounds that the root presolve finds for it.
    let problem: CompiledLP
    private let kept = OpenParts()
    /// The whole numbers that the root presolve took from an integer column on the sides as
    /// written, and leaves it on `problem`.
    private let ends: [[BoundChange]]

    /// The parts that were closed as empty and are open on `problem`.
    var openParts: [[BoundChange]] { get async { await ends + kept.inOrder } }

    /// `searched` is the problem of the search after its root presolve, `problem` the same made of
    /// the sides as the rule reads them, within the line. A bound of `searched` within `feasibility` of a
    /// whole number stands for it, as in the search.
    init(_ problem: CompiledLP, searched: CompiledLP, feasibility: Double) {
        self.problem = problem
        ends = problem.integerColumns.flatMap { column in
            let j = Int(column)
            let (least, most) = (problem.xl[j].rounded(.up), problem.xu[j].rounded(.down))
            let first = (searched.xl[j] - feasibility).rounded(.up), last = (searched.xu[j] + feasibility).rounded(.down)
            var parts: [[BoundChange]] = []
            if least < first {
                parts.append([BoundChange(column: column, lower: least, upper: Swift.min(first - 1, most))])
            }
            if last < most {
                parts.append([BoundChange(column: column, lower: Swift.max(last + 1, least), upper: most)])
            }
            return parts
        }
    }

    /// Asks about a part that is closed as empty: the node with the bounds `changes`, by the
    /// certificate `ray` of its LP. Without one there is nothing to ask.
    func close(_ changes: [BoundChange], emptyBy ray: [Double]?) async {
        guard let ray, let part = withinTheLine(changes) else { return }
        if !problem.applying(part).farkasCheck(ray).certifies { await kept.add(part) }
    }

    /// Keeps a part that was closed as empty, for the second search.
    func leaveOpen(_ changes: [BoundChange]) async {
        if let part = withinTheLine(changes) { await kept.add(part) }
    }

    /// What `problem` has of the part with the bounds `changes`, which stand in place of its own; `nil`
    /// where a column has no value left, and no point of the part is one that is asked about.
    private func withinTheLine(_ changes: [BoundChange]) -> [BoundChange]? {
        let part = changes.map {
            BoundChange(
                column: $0.column, lower: Swift.max($0.lower, problem.xl[Int($0.column)]),
                upper: Swift.min($0.upper, problem.xu[Int($0.column)]))
        }
        return part.allSatisfy { $0.lower <= $0.upper } ? part : nil
    }

    /// The parts that the workers of one search keep.
    private actor OpenParts {
        private var parts: [[BoundChange]] = []

        func add(_ changes: [BoundChange]) { parts.append(changes) }

        /// In an order that does not depend on which worker or probe came first (rule C9).
        var inOrder: [[BoundChange]] {
            func key(_ part: [BoundChange]) -> [Double] { part.flatMap { [Double($0.column), $0.lower, $0.upper] } }
            return parts.sorted { key($0).lexicographicallyPrecedes(key($1)) }
        }
    }
}

/// What the second search of an answer has beside its own problem, whose sides stand where the rule
/// for incumbents reads them (`BranchAndBound.bestAdmitted`).
struct AdmittedPoints: Sendable {
    /// The problem as given: every point is judged on it.
    let problem: CompiledLP
    /// The parts that the first search closed as empty, each by the bounds of a node. The search
    /// looks in them and nowhere else.
    let parts: [[BoundChange]]
    /// The ends of `problem` at the root. No point further out than their line is one of the search's.
    let ends: RootEnds
    /// The problem with its sides moved out by less than the rule allows, and its columns by as much less
    /// than the line, the furthest first (`TreeSearch.offerFromInside`).
    let inside: [CompiledLP]

    init(of problem: CompiledLP, in parts: [[BoundChange]], feasibility: Double) {
        self.problem = problem
        self.parts = parts
        let ends = RootEnds(of: problem)
        self.ends = ends
        inside = BranchAndBoundConstants.insideShares.compactMap {
            ends.narrowing(problem.withSidesAsAdmitted(feasibility: feasibility, share: $0), share: $0)
        }
    }

    /// Whether `point`, whole in its integer columns, lies in one of the parts.
    func isInAPart(_ point: [Double]) -> Bool {
        parts.contains { $0.allSatisfy { $0.lower <= point[Int($0.column)] && point[Int($0.column)] <= $0.upper } }
    }
}

extension TreeSearch {
    /// In a second search (`admittedOn`), the parts that it is asked about as the children of the
    /// root, whose LP has the bound `bound` and the objective `objective`: in place of what the
    /// root's own point says to branch on.
    func openParts(bound: Double, objective: Double) -> Expansion<State>? {
        admittedOn.map {
            Expansion(
                children: $0.parts.map {
                    NodeDraft(changes: $0, bound: bound, depth: 1, estimate: objective, parentState: nil, branch: nil)
                },
                iterations: 0)
        }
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
    /// them, no further out than the line of `RootEnds`, has the same presolve. `nil` in a search that is
    /// itself the second one of an answer, or that looks for any point, and where a column has no value
    /// within the line: there is nothing to compare an answer with then. It costs a second bounds-only
    /// presolve, and the ends.
    func ruleReading(of problem: CompiledLP, searched: CompiledLP) -> RuleReading? {
        guard admittedOn == nil, objectiveToBeat == nil, !stopAtFirstIncumbent, feasibilityOutcomeOverride == nil
        else { return nil }
        let tolerances = engine.searchTolerances
        let wide = problem.withSidesAsAdmitted(feasibility: tolerances.primalFeasibility)
        guard let asRead = RootEnds(of: problem).narrowing(wide) else { return nil }
        let pre = rootPresolve(asRead, tolerances: tolerances, as: .boundsOnly)
        // "Infeasible" says nothing beside a search that has a point: no end is read from it.
        if case .infeasible = pre.outcome {
            return RuleReading(asRead, searched: asRead, feasibility: tolerances.primalFeasibility)
        }
        // Only the column bounds are taken over. The sides that rule P2 frees stay: a certificate
        // may lean on them, and the bounds imply them.
        return RuleReading(
            asRead.withColumnBounds(xl: pre.reduced.xl, xu: pre.reduced.xu), searched: searched,
            feasibility: tolerances.primalFeasibility)
    }

    /// The best point that the rule for incumbents takes on `problem` in one of `parts`, those that a
    /// search closed as empty and that are not empty as the rule reads the sides (`RuleReading`), if
    /// it is better than `point`, the answer of that search: this strategy, with its own options, on
    /// the problem with its sides as the rule reads them (`CompiledLP.withSidesAsAdmitted`) and its columns
    /// no further than the line of `RootEnds`, from the parts as the children of its root, with the
    /// objective of `point` to beat (`objectiveToBeat`) and every point judged on `problem` and by that
    /// line (`AdmittedPoints`).
    ///
    /// - `.optimal`: its point is the best of the parts within the line, by the gap.
    /// - `.infeasible` after at least one node: no point of them within the line beats `point`, by the gap
    ///   (`verification/lean/WiderRule.lean`, `nothing_better_than_the_answer`), with a bound or
    ///   without. After no node it is a claim from before the tree, that there is no point at all: a proof,
    ///   but where `point` lies within the line itself and contradicts it.
    /// - Anything else is no proof: a limit, or a leaf whose point the rule refuses however it is
    ///   looked for (`TreeSearch.offerFromInside`).
    ///
    /// It works on the rows and columns of the problem as given, with a root presolve of
    /// `.boundsOnly`, whatever the strategy says. It takes at most
    /// `BranchAndBoundConstants.widerSearchFactor` times the nodes of the first search (`nodes`),
    /// and what is left of the strategy's node limit and of the time in `context`. It is silent.
    func bestAdmitted(
        better point: [Double], in parts: [[BoundChange]], on problem: CompiledLP, after nodes: Int, context: SolveContext
    ) async throws -> BranchAndBoundAnalysis<Engine.Analysis> {
        let feasibility = engine.searchTolerances.primalFeasibility
        var strategy = self
        strategy.objectiveToBeat = problem.internalObjective(at: point)
        let admitted = AdmittedPoints(of: problem, in: parts, feasibility: feasibility)
        strategy.admittedOn = admitted
        strategy.nodeLimit = nodesOfASecondSearch(after: nodes)
        let wide = problem.withSidesAsAdmitted(feasibility: feasibility)
        // A reading has no parts where nothing lies within the line (`ruleReading`).
        return try await strategy.solve(admitted.ends.narrowing(wide) ?? wide, context: context.silenced())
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
            + "row's unit beyond the model's): the first search ended with \(first), and had called the part of the "
            + "model that holds this better point empty by less than that"
    }

    /// The warning of an answer whose second search ended without a proof.
    static var openPartWarning: String {
        "a part of the model was called empty by less than the rule for incumbents allows a point to miss a side by "
            + "(1e-7 of a row's unit), and a second search, over the sides as that rule reads them, ended before it "
            + "had shown that no better point is there: the point is not called optimal"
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
