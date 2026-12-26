import pathlib
D = pathlib.Path("/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/Sources/ZTronLPBranchAndBound")
def sub(name, pairs):
    p = D / name; t = p.read_text(encoding="utf-8")
    for a, b in pairs:
        assert t.count(a) == 1, (name, t.count(a), a[:90])
        t = t.replace(a, b)
    p.write_text(t, encoding="utf-8")
sub("TreeSearch.swift", [("        if bound >= currentCutoff() { return closed(bound: bound, iterations: iterations) }\n\n        if astray {",
"        if bound >= currentCutoff() {\n            return closed(bound: bound, iterations: iterations)\n        }\n\n        if astray {"),
("""            // The engine has two answers for the leaf: a point that the rule for incumbents refuses,
            // and none.
""", """            // The engine has two answers for the leaf: a point, which the rule for incumbents refused,
            // and none.
"""),
("""    /// What the search keeps of its closings for the rule for incumbents (`RuleReading`); `nil` where
    /// nothing is kept. A `var` with a default for the same reason as `reduction`.
""", """    /// What the search keeps of the parts that it calls empty (`RuleReading`); `nil` where nothing is
    /// kept. A `var` with a default for the same reason as `reduction`.
"""),
("""    /// In the second search of an answer (`BranchAndBound.bestAdmitted`), what its points are judged
    /// on in place of `lp`, whose sides are moved out; `nil` in every other. A `var` with a default
    /// for the same reason as `reduction`.
""", """    /// In the second search of an answer (`BranchAndBound.bestAdmitted`), the parts it looks in, and
    /// what its points are judged on in place of `lp`, whose sides are moved out; `nil` in every
    /// other. A `var` with a default for the same reason as `reduction`.
"""),
("""    /// In a second search the rule is asked on the problem as given (`admittedOn`), whose sides are not
    /// those of `lp`.
""", """    /// In a second search the rule is asked on the problem as given (`admittedOn`), whose sides are not
    /// those of `lp`, and a point outside the parts that it looks in is none of its points.
"""),
])
sub("BranchAndBound.swift", [
("""/// The points that count are those that the rule for incumbents takes on the problem as given: 1e-7
/// of a row's unit beyond a side, or of a bound (`IncumbentRule.admits`). A search that closed a part
/// of the model by less than that looks a second time, over the sides as that rule reads them
/// (`RuleReading`, which says where nothing is asked), before it calls its point optimal. Where that
/// search finds a better point, that point is the answer: `root`, `bound` and `gap` are of that
/// search, and the nodes, the iterations and the history are those of both. Where it ends without a
/// proof the answer is `.feasible(stoppedBy: .searchExhausted)`.
""", """/// The rule for incumbents takes a point up to 1e-7 of a row's unit beyond a side
/// (`IncumbentRule.admits`), so a choice of whole numbers can have such points where it has none as
/// written. A search that called a part of the model empty by less than that looks in it once more,
/// over the sides as the rule reads them (`RuleReading`, which says where nothing is asked), before
/// it calls its point optimal. Where it finds a better point there, that point is the answer:
/// `root`, `bound` and `gap` are of the second search, and the nodes, the iterations and the history
/// are those of both. Where that search ends without a proof the answer is
/// `.feasible(stoppedBy: .searchExhausted)`. For whole numbers that have a point as written,
/// `.optimal` is said of the sides as written.
"""),
("""        // The rule for incumbents takes points a little beyond the sides as written, and `.optimal` is
        // said of those too. Where a part was closed by less than that (`RuleReading`), or where the
        // point is one of the wider kind above and not the best of it, a second search looks for the
        // best point that the rule for incumbents takes and that is better than the one in hand. If
        // there is one, it is the answer. If that search shows that there is none, the answer is what
        // it was. If it shows neither, the point is not called optimal.
        if wasOptimal, let reading = search.reading, let held = point {
            let isAdmitted = !incumbent.byFinalCheck
                || IncumbentRule.admits(held, on: problem, feasibility: tolerances.primalFeasibility)
            if isAdmitted
                ? reading.isOpen(below: search.cutoff(for: incumbent.objective), step: search.objectiveStep)
                : status != .optimal {
""", """        // The rule for incumbents takes points a little beyond the sides as written, and a part of the
        // model that is empty as written can hold some. Where the search closed one that is empty by
        // less than the rule allows (`RuleReading`), a second search looks there for the best point that
        // the rule takes and that is better than the one in hand. If there is one, it is the answer. If
        // that search shows that there is none, the answer is what it was. If it shows neither, the
        // point is not called optimal.
        //
        // A point of the wider kind above that is still `.optimal` has been compared with all of its
        // kind, and those of the rule are among them.
        let isShown = incumbent.byFinalCheck && status == .optimal
            && !(point.map { IncumbentRule.admits($0, on: problem, feasibility: tolerances.primalFeasibility) } ?? true)
        if wasOptimal, !isShown, let held = point {
            let parts = await search.reading?.openParts ?? []
            if !parts.isEmpty {
"""),
("""                    better: held, on: problem, after: summary.nodesProcessed, context: remaining)
                // A node limit""", """                    better: held, in: parts, on: problem, after: summary.nodesProcessed, context: remaining)
                // A node limit"""),
("""            let expansion = try await search.expand(
                node: rootNode, changes: [], objective: rootObjective, bound: rootBound, x: rootX,
                reducedCosts: rootReducedCosts,
                state: rootBasis, worker: &worker, gate: &gate, scratch: &rootScratch,
                // As for a node (`NodeLPResult.isUnproven`), with what the cut loop made of the two.
                unproven: rootBound.isFinite && FinalCheck.isBelow(rootBound, rootObjective))
            rootChildren""", """            // A second search begins with the parts that it is asked about (`bestAdmitted`).
            var expansion = search.openParts(bound: rootBound, objective: rootObjective)
            if expansion == nil {
                expansion = try await search.expand(
                    node: rootNode, changes: [], objective: rootObjective, bound: rootBound, x: rootX,
                    reducedCosts: rootReducedCosts,
                    state: rootBasis, worker: &worker, gate: &gate, scratch: &rootScratch,
                    // As for a node (`NodeLPResult.isUnproven`), with what the cut loop made of the two.
                    unproven: rootBound.isFinite && FinalCheck.isBelow(rootBound, rootObjective))
            }
            guard let expansion else { fatalError() }
            rootChildren"""),
])
