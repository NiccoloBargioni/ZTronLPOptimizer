import pathlib, re
D = pathlib.Path("/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/Sources/ZTronLPBranchAndBound")
def sub(name, pairs):
    p = D / name; t = p.read_text(encoding="utf-8")
    for a, b in pairs:
        assert t.count(a) == 1, (name, t.count(a), a[:90])
        t = t.replace(a, b)
    p.write_text(t, encoding="utf-8")

# ---- RuleReading.swift
p = D / "RuleReading.swift"; t = p.read_text(encoding="utf-8")
a = t.index("/// What a search keeps of the parts that it closes:"); b = t.index("extension TreeSearch {")
t = t[:a] + '''/// What a search keeps of the parts that it closes as empty: those that are not empty on the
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
/// (`BranchAndBound.bestAdmitted`; `verification/lean/ClosedOnTheRule.lean`,
/// `a_better_point_has_the_whole_numbers_of_an_open_or_a_solved_part`).
///
/// Nothing is asked of a part that has a point as written. Its optimum is compared with the answer,
/// and a point a hair beyond its sides can be worth more only by what a side is worth. That is no
/// flaw of the answer, and no solver counts it: on a column that costs 1e14 the 1e-7 are worth 1e7,
/// for a model whose optimum is 0.29.
///
/// Nothing is asked either where there is no evidence to ask about: of an engine that has no
/// certificate to show, of two bounds that cross, of what the propagation of
/// `SearchOptions.nodePropagation` and the rows of `SearchOptions.dualProofs` close. And two
/// searches keep no reading, because their LPs do not have the rows of the problem as given: one on
/// a reduced problem (`MILPPresolve.reduce`), and one with cuts kept as rows.
struct RuleReading: Sendable {
    /// The problem with its sides as the rule reads them, over the column bounds that the root
    /// presolve finds for it.
    let problem: CompiledLP
    private let kept = OpenParts()
    /// The whole numbers that the root presolve took from an integer column on the sides as
    /// written, and leaves it on `problem`.
    private let ends: [[BoundChange]]

    /// The parts that were closed as empty and are open on `problem`.
    var openParts: [[BoundChange]] { get async { await ends + kept.inOrder } }

    /// `searched` is the problem of the search after its root presolve, `problem` the same made of
    /// the sides as the rule reads them.
    init(_ problem: CompiledLP, searched: CompiledLP) {
        self.problem = problem
        ends = problem.integerColumns.flatMap { column in
            let j = Int(column)
            var parts: [[BoundChange]] = []
            if problem.xl[j] < searched.xl[j] {
                parts.append([BoundChange(column: column, lower: problem.xl[j], upper: searched.xl[j] - 1)])
            }
            if problem.xu[j] > searched.xu[j] {
                parts.append([BoundChange(column: column, lower: searched.xu[j] + 1, upper: problem.xu[j])])
            }
            return parts
        }
    }

    /// Asks about a part that is closed as empty: the node with the bounds `changes`, by the
    /// certificate `ray` of its LP. Without one there is nothing to ask.
    func close(_ changes: [BoundChange], emptyBy ray: [Double]?) async {
        if let ray, !problem.applying(changes).farkasCheck(ray).certifies { await leaveOpen(changes) }
    }

    /// Keeps a part that was closed as empty, for the second search.
    func leaveOpen(_ changes: [BoundChange]) async { await kept.add(changes) }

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
    /// The problem with its sides moved out by less than the rule allows, the furthest first
    /// (`TreeSearch.offerFromInside`).
    let inside: [CompiledLP]

    init(of problem: CompiledLP, in parts: [[BoundChange]], feasibility: Double) {
        self.problem = problem
        self.parts = parts
        inside = BranchAndBoundConstants.insideShares.map {
            problem.withSidesAsAdmitted(feasibility: feasibility, share: $0)
        }
    }

    /// Whether `point`, whole in its integer columns, lies in one of the parts.
    func isInAPart(_ point: [Double]) -> Bool {
        parts.contains { $0.allSatisfy { $0.lower <= point[Int($0.column)] && point[Int($0.column)] <= $0.upper } }
    }
}

''' + t[b:]
a = t.index("    /// The row multipliers in the reduced costs that an engine reports"); b = t.index("    /// In a second search (`admittedOn`), for a leaf whose point")
t = t[:a] + '''    /// In a second search (`admittedOn`), the parts that it is asked about as the children of the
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

''' + t[b:]
a = t.index("    /// The best point that the rule for incumbents takes on `problem`, if it is better than"); b = t.index("    /// How many nodes a second search may take after one of")
t = t[:a] + '''    /// The best point that the rule for incumbents takes on `problem` in one of `parts`, those that a
    /// search closed as empty and that are not empty as the rule reads the sides (`RuleReading`), if
    /// it is better than `point`, the answer of that search: this strategy, with its own options, on
    /// the problem with its sides as the rule reads them (`CompiledLP.withSidesAsAdmitted`), from the
    /// parts as the children of its root, with the objective of `point` to beat (`objectiveToBeat`)
    /// and every point judged on `problem` (`AdmittedPoints`).
    ///
    /// - `.optimal`: its point is the best of the parts, by the gap.
    /// - `.infeasible` with a bound: no point of them beats `point`, by the gap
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
        better point: [Double], in parts: [[BoundChange]], on problem: CompiledLP, after nodes: Int, context: SolveContext
    ) async throws -> BranchAndBoundAnalysis<Engine.Analysis> {
        let feasibility = engine.searchTolerances.primalFeasibility
        var strategy = self
        strategy.objectiveToBeat = problem.internalObjective(at: point)
        strategy.admittedOn = AdmittedPoints(of: problem, in: parts, feasibility: feasibility)
        strategy.nodeLimit = nodesOfASecondSearch(after: nodes)
        return try await strategy.solve(
            problem.withSidesAsAdmitted(feasibility: feasibility), context: context.silenced())
    }

''' + t[b:]
for a, b in [
("""// The rule for incumbents takes a point that misses a side by a little; the node engines and the
// presolve close a part of the search by the side as it is written. What a search keeps of that
// difference, and the second search of an answer that may rest on it (specification v0.2 §13.17,
// item 75, finding F1 of the closing review of group TRE-01).

import Atomics
""", """// The rule for incumbents takes a point that misses a side by a little; the node engines and the
// presolve call a part of the model empty by the side as it is written. What a search keeps of that
// difference, and the second search of an answer that may rest on it (specification v0.2 §13.17,
// item 75, finding F1 of the closing review of group TRE-01).

"""),
("""    /// (`IntegerRow.reading`). A point that meets the sides so read is one of the result, and a
    /// bound of the result is one for all of them (`verification/lean/WiderRule.lean`,
    /// `accepted_iff_in_the_widened`, `the_optimum_as_written_bounds_no_accepted_point`).
""", """    /// (`IntegerRow.reading`). The points that meet the sides so read are those of the result, and a
    /// bound of the result is one for all of them (`verification/lean/WiderRule.lean`,
    /// `accepted_iff_in_the_widened`, `nothing_better_than_the_answer`).
"""),
("""        "the point is that of a second search, over the sides as the rule for incumbents reads them (up to 1e-7 of a "
            + "row's unit beyond the model's): the first search ended with \\(first), and had closed the part of the "
            + "model that holds this better point by less than that"
""", """        "the point is that of a second search, over the sides as the rule for incumbents reads them (up to 1e-7 of a "
            + "row's unit beyond the model's): the first search ended with \\(first), and had called the part of the "
            + "model that holds this better point empty by less than that"
"""),
("""        "a part of the search was closed by less than the rule for incumbents allows a point to miss a side by (1e-7 "
            + "of a row's unit), and a second search, over the sides as that rule reads them, ended before it had "
            + "shown that no better point is there: the point is not called optimal"
""", """        "a part of the model was called empty by less than the rule for incumbents allows a point to miss a side by "
            + "(1e-7 of a row's unit), and a second search, over the sides as that rule reads them, ended before it "
            + "had shown that no better point is there: the point is not called optimal"
"""),
]:
    assert t.count(a) == 1, a[:80]; t = t.replace(a, b)
p.write_text(t, encoding="utf-8")

# ---- TreeSearch.swift
sub("TreeSearch.swift", [
("            reading?.close(changes, emptyBy: engine.infeasibilityRay(worker))\n", "            await reading?.close(changes, emptyBy: engine.infeasibilityRay(worker))\n"),
("""            if reaches(checked, cut) {
                reading?.close(changes, boundedBy: engine.lastDuals(worker)?.y, near: rootState.values)
                return closed(bound: cut, iterations: result.iterations)
            }
""", """            if reaches(checked, cut) { return closed(bound: cut, iterations: result.iterations) }
"""),
("""                        cutoff: currentCutoff())
                }
                reading?.close(changes, boundedBy: rowMultipliers(in: reducedCosts), near: x)
                return closed(""", """                        cutoff: currentCutoff())
                }
                return closed("""),
("""                await offer(objective: pointObjective, x: solution, node: node.id, source: "lp")
                reading?.close(changes, boundedBy: rowMultipliers(in: reducedCosts), near: x)
""", """                await offer(objective: pointObjective, x: solution, node: node.id, source: "lp")
"""),
("""        if bound >= currentCutoff() {
            reading?.close(changes, boundedBy: rowMultipliers(in: reducedCosts), near: x)
            return closed(bound: bound, iterations: iterations)
        }
""", """        if bound >= currentCutoff() { return closed(bound: bound, iterations: iterations) }
"""),
("            reading?.leaveOpen()\n", "            await reading?.leaveOpen(changes)\n"),
("""            if bound >= currentCutoff() {
                reading?.close(changes, boundedBy: rowMultipliers(in: reducedCosts), near: x)
                return closed(bound: bound, iterations: whole.iterations)
            }
""", """            if bound >= currentCutoff() { return closed(bound: bound, iterations: whole.iterations) }
"""),
("if down.bound == .infinity { reading?.close(below, emptyBy: engine.infeasibilityRay(worker)) }", "if down.bound == .infinity { await reading?.close(below, emptyBy: engine.infeasibilityRay(worker)) }"),
("if up.bound == .infinity { reading?.close(above, emptyBy: engine.infeasibilityRay(worker)) }", "if up.bound == .infinity { await reading?.close(above, emptyBy: engine.infeasibilityRay(worker)) }"),
("search.reading?.close(item.down, emptyBy: search.engine.infeasibilityRay(own))", "await search.reading?.close(item.down, emptyBy: search.engine.infeasibilityRay(own))"),
("search.reading?.close(item.up, emptyBy: search.engine.infeasibilityRay(own))", "await search.reading?.close(item.up, emptyBy: search.engine.infeasibilityRay(own))"),
("        if let admittedOn { return isAdmitted(on: admittedOn.problem) }\n", "        if let admittedOn { return admittedOn.isInAPart(point) && isAdmitted(on: admittedOn.problem) }\n"),
])
