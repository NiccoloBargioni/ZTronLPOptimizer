import pathlib
P = pathlib.Path("/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/Sources/ZTronLPBranchAndBound")
def sub(name, pairs):
    p = P / name; t = p.read_text(encoding="utf-8")
    for old, new in pairs:
        assert t.count(old) == 1, (name, t.count(old), old[:90])
        t = t.replace(old, new)
    p.write_text(t, encoding="utf-8")
sub("Constants.swift", [
("    static let widerSearchNodes = 100\n", """    static let widerSearchNodes = 100

    /// `TreeSearch.offerFromInside`: how far the sides of a leaf stand out, as shares of what the rule for incumbents allows,
    /// where its point is looked for that an engine put beyond all of it.
    /// Protects: a point that the rule takes from being lost to the engine's own tolerance. The first
    /// leaves a twentieth, 5e-9 of a unit, several times what an engine misses a side by in units of `insideUnits`; the
    /// second is for an engine that does worse. The numbers are chosen, not derived.
    static let insideShares = [0.95, 0.5]

    /// The same solve: the factor on every bound and side, a power of two, so that no number of them is rounded. An
    /// engine's absolute tolerance of 1e-7 is then worth 7.8e-10 of the leaf's own units.
    /// Protects: as `insideShares`. A larger one would bring large values nearer to what a double can hold beside 1e-7.
    static let insideUnits = 128.0
"""),
])
sub("TreeSearch.swift", [
("    var splitsWithoutEnd = BranchAndBoundConstants.integerRowSplitsWithoutEnd\n",
 """    var splitsWithoutEnd = BranchAndBoundConstants.integerRowSplitsWithoutEnd
    /// What the search keeps of its closings for the rule for incumbents (`RuleReading`); `nil` where nothing is kept. A `var`
    /// with a default for the same reason as `reduction`.
    var reading: RuleReading? = nil
    /// In the second search of an answer (`BranchAndBound.bestAdmitted`), what its points are judged on in place of `lp`,
    /// which has its sides moved out; `nil` in every other. A `var` with a default for the same reason as `reduction`.
    var judge: Judge? = nil
"""),
("""        case .infeasible:
            guard options.dualProofs else { return Expansion(children: [], iterations: result.iterations) }
            let ray = engine.infeasibilityRay(worker)
""", """        case .infeasible:
            // Asked about the node's own bounds, as below.
            reading?.close(changes, emptyBy: engine.infeasibilityRay(worker))
            guard options.dualProofs else { return Expansion(children: [], iterations: result.iterations) }
            let ray = engine.infeasibilityRay(worker)
"""),
("""            if reaches(checked, cut) { return closed(bound: cut, iterations: result.iterations) }
""", """            if reaches(checked, cut) {
                reading?.close(changes, boundedBy: engine.lastDuals(worker)?.y, near: rootState.values)
                return closed(bound: cut, iterations: result.iterations)
            }
"""),
("""                        cutoff: currentCutoff())
                }
                return closed(bound: bound, iterations: result.iterations)
""", """                        cutoff: currentCutoff())
                }
                reading?.close(changes, boundedBy: multipliers(in: reducedCosts), near: x)
                return closed(bound: bound, iterations: result.iterations)
"""),
("""                await offer(objective: pointObjective, x: solution, node: node.id, source: "lp")
                // The subtree's bound""", """                await offer(objective: pointObjective, x: solution, node: node.id, source: "lp")
                reading?.close(changes, boundedBy: multipliers(in: reducedCosts), near: x)
                // The subtree's bound"""),
("""                if solvedWhole {
                    return await leftUnresolved(
""", """                if solvedWhole {
                    if judge != nil, bound < currentCutoff(),
                       let objective = try await offerFromInside(solution, node: node.id, gate: &gate, iterations: &iterations) {
                        // As in `leftUnresolved`: the leaf is worth what its bound says, and at most the point's objective.
                        let kept = Swift.min(bound, objective)
                        if kept >= currentCutoff() { return closed(bound: kept, iterations: iterations) }
                        return Expansion(children: [], iterations: iterations, pruned: kept)
                    }
                    return await leftUnresolved(
"""),
("""                node: node, changes: changes, x: x, state: state, worker: &worker, gate: &gate)
        }
        if bound >= currentCutoff() {
            return closed(bound: bound, iterations: iterations)
        }
""", """                node: node, changes: changes, x: x, state: state, worker: &worker, gate: &gate)
        }
        if bound >= currentCutoff() {
            reading?.close(changes, boundedBy: multipliers(in: reducedCosts), near: x)
            return closed(bound: bound, iterations: iterations)
        }
"""),
("""        // What the children's reduced-cost fixing reads. The bounds of the LP hold every point of
""", """        reading?.branch(changes, boundedBy: multipliers(in: reducedCosts), near: x, bound: bound)  // KNOB
        // What the children's reduced-cost fixing reads. The bounds of the LP hold every point of
"""),
("""        case .infeasible where !hasPoint:
            let again = point == nil""", """        case .infeasible where !hasPoint:
            // The engine has two answers for the leaf: a point that the rule for incumbents refuses, and none.
            reading?.leaves.wrappingIncrement(ordering: .relaxed)
            let again = point == nil"""),
("""            let bound = whole.nodeBound(objective: objective, parent: bound)
            if bound >= currentCutoff() { return closed(bound: bound, iterations: whole.iterations) }
""", """            let bound = whole.nodeBound(objective: objective, parent: bound)
            if bound >= currentCutoff() {
                reading?.close(changes, boundedBy: multipliers(in: reducedCosts), near: x)
                return closed(bound: bound, iterations: whole.iterations)
            }
"""),
("""                let down = try await engine.countedProbe(
                    &worker, changes: childChanges(candidate, up: false), parent: state, iterationLimit: limit, gate: &gate)
                let up = try await engine.countedProbe(
                    &worker, changes: childChanges(candidate, up: true), parent: state, iterationLimit: limit, gate: &gate)
""", """                let (below, above) = (childChanges(candidate, up: false), childChanges(candidate, up: true))
                let down = try await engine.countedProbe(
                    &worker, changes: below, parent: state, iterationLimit: limit, gate: &gate)
                if down.bound == .infinity { reading?.close(below, emptyBy: engine.infeasibilityRay(worker), probe: true) }
                let up = try await engine.countedProbe(
                    &worker, changes: above, parent: state, iterationLimit: limit, gate: &gate)
                if up.bound == .infinity { reading?.close(above, emptyBy: engine.infeasibilityRay(worker), probe: true) }
"""),
("""                                &own, changes: item.down, parent: state, iterationLimit: limit, gate: &ownGate)
""", """                                &own, changes: item.down, parent: state, iterationLimit: limit, gate: &ownGate)
                            if down.bound == .infinity {
                                search.reading?.close(item.down, emptyBy: search.engine.infeasibilityRay(own), probe: true)
                            }
"""),
("""                                &own, changes: item.up, parent: state, iterationLimit: limit, gate: &ownGate)
""", """                                &own, changes: item.up, parent: state, iterationLimit: limit, gate: &ownGate)
                            if up.bound == .infinity {
                                search.reading?.close(item.up, emptyBy: search.engine.infeasibilityRay(own), probe: true)
                            }
"""),
("""    /// of defenses says for each such incumbent what it misses and by how much.
    func takenAsTheFinalCheckDoes(_ point: [Double], node: Int) async -> Double? {
""", """    /// of defenses says for each such incumbent what it misses and by how much.
    ///
    /// Not in a second search, whose points are those of the rule for incumbents (`judge`).
    func takenAsTheFinalCheckDoes(_ point: [Double], node: Int) async -> Double? {
        guard judge == nil else { return nil }
"""),
("""    /// `isFeasible` without the rows with continuous columns; in a search on a reduced problem with them.
""", """    /// `isFeasible` without the rows with continuous columns; in a search on a reduced problem with them. In a second search
    /// the rule is asked on the problem as given (`judge`), whose sides are not those of `lp`.
"""),
("""        if let reduction {
            return isAdmitted(on: lp)
""", """        if let judge { return isAdmitted(on: judge.problem) }
        if let reduction {
            return isAdmitted(on: lp)
"""),
])
sub("BranchAndBound.swift", [
("""    /// taken, as beside an incumbent worth that much. `.infeasible` then says that nothing beats
    /// it, not that the model has no point. A package option, `nil` by default and in no
    /// initializer: only `nothingBetterPassesTheFinalCheck` sets it, on a copy of the strategy.
""", """    /// taken, as beside an incumbent worth that much. `.infeasible` then says that nothing beats
    /// it, not that the model has no point. A package option, `nil` by default and in no
    /// initializer: only `nothingBetterPassesTheFinalCheck` and `bestAdmitted` set it, on a copy of the strategy.
"""),
("    package var plantedDefenses: [DefenseEvent] = []\n", """    package var plantedDefenses: [DefenseEvent] = []
    /// Where it is set, this is the second search of an answer, on a problem with its sides moved out, and points are judged
    /// here (`Judge`). `nil`, and in no initializer: only `bestAdmitted` sets it, on a copy of the strategy.
    var judge: Judge? = nil
"""),
("""        // (`CompiledLP.withSidesAsRead`). The answer is judged on `problem`.
        let read = problem.withSidesAsRead(feasibility: tolerances.primalFeasibility)
        var pre = rootPresolve(read, tolerances: tolerances, as: dropped == nil ? nil : .boundsOnly)
""", """        // (`CompiledLP.withSidesAsRead`). The answer is judged on `problem`. In a second search the
        // sides have been moved as far as they go (`judge`).
        let read = judge == nil ? problem.withSidesAsRead(feasibility: tolerances.primalFeasibility) : problem
        var pre = rootPresolve(read, tolerances: tolerances, as: dropped == nil && judge == nil ? nil : .boundsOnly)
"""),
("        var reducing = presolve == .reduce && dropped == nil\n", "        var reducing = presolve == .reduce && dropped == nil && judge == nil\n"),
("""        let search = TreeSearch(
            engine: engine, lp: searchLP,""", """        let search = TreeSearch(
            engine: engine, lp: searchLP,"""),
("""            options: self.search, given: read,
            unfreed: reduction == nil ? searchLP.givingBackFreedSides(of: read) : nil,
            splitsWithoutEnd: splitsWithoutEnd)
""", """            options: self.search, given: judge?.problem ?? read,
            unfreed: reduction == nil && judge == nil ? searchLP.givingBackFreedSides(of: read) : nil,
            splitsWithoutEnd: splitsWithoutEnd,
            reading: reduction == nil && searchLP.m == read.m ? reading(of: problem, searched: lp) : nil, judge: judge)
"""),
("""        let bound: Double? = reportedBound.isFinite ? lp.reportedObjective(reportedBound) : nil
        var relativeGap: Double? = nil
""", """        // The rule for incumbents takes points a little beyond the sides as written, and `.optimal` is said of them all
        // (`RuleReading`). Where a part was closed by less than that, or the point is one of the wider
        // rule and was not shown to be the best of its kind, a second search looks for the best point that the rule for
        // incumbents takes, if there is one better than the point in hand: that one is the answer then. Where it shows
        // that there is none the answer is what it was; where it shows nothing, the point is no optimum.
        if let reading = search.reading, let held = point {
            let feasibility = tolerances.primalFeasibility
            let isAdmitted = !incumbent.byFinalCheck || IncumbentRule.admits(held, on: problem, feasibility: feasibility)
            let kinds = reading.kinds(cutoff: search.cutoff(for: incumbent.objective), step: search.objectiveStep, proven: boundValue)
            if Knob.note { warnings.append("NARROW kinds=\\(kinds) asked=\\(reading.asked.load(ordering: .relaxed))") }
            let isOpen = Knob.mode == "always" || kinds.contains { Knob.kinds.contains($0) }
            if status == .optimal ? isAdmitted && isOpen : !isAdmitted && summary.closeReason == .complete {
                var remaining = context
                remaining.timeLimit = deadline.remainingSeconds
                let elapsed = secondsSince(started)
                let second = try await bestAdmitted(
                    better: held, on: problem, after: summary.nodesProcessed, context: remaining)
                if Knob.note {
                    warnings.append("SECOND \\(second.status) \\(second.objectiveValue ?? .nan) bound \\(second.bound ?? .nan) nodes \\(second.nodesProcessed) iterations \\(second.lpIterations) seconds \\(second.seconds) \\(second.warnings.joined(separator: "; "))")
                }
                var ended = StopReason.searchExhausted
                if let reason = second.status.stopReason, reason != .nodeLimit { ended = reason }
                if let better = second.primal {
                    let own = summary.followed(by: second, seconds: elapsed)
                    for found in own.incumbentHistory.dropFirst(summary.incumbentHistory.count) {
                        await sink.emit(.newIncumbent(objective: found.objective, node: found.node, source: found.source))
                    }
                    warnings.append(Self.admittedPointWarning(problem.objective(at: held)))
                    if second.status != .optimal { warnings.append(Self.openPartWarning) }
                    return await finished(
                        second.status == .optimal ? .optimal : .feasible(stoppedBy: ended), root: second.root,
                        objective: problem.objective(at: better), bound: second.bound, primal: better, gap: second.gap, summary: own)
                }
                if status == .optimal, !(second.status == .infeasible && second.bound != nil) {
                    status = .feasible(stoppedBy: ended)
                    warnings.append(Self.openPartWarning)
                }
            }
        }
        let bound: Double? = reportedBound.isFinite ? lp.reportedObjective(reportedBound) : nil
        var relativeGap: Double? = nil
"""),
("""    /// What a search for a better point of the final check's rule ended with.
""", """    /// What a search of `problem` keeps of its closings (`RuleReading`), where `searched` is what its root presolve
    /// made of it: the problem with its sides as the rule for incumbents reads them has the same presolve. `nil`
    /// in a search that is itself the second one of an answer or looks for any point.
    func reading(of problem: CompiledLP, searched: CompiledLP) -> RuleReading? {
        guard judge == nil, objectiveToBeat == nil, !stopAtFirstIncumbent, feasibilityOutcomeOverride == nil else { return nil }
        let tolerances = engine.searchTolerances
        let admitted = problem.withSidesAsAdmitted(feasibility: tolerances.primalFeasibility)
        let pre = rootPresolve(admitted, tolerances: tolerances, as: .boundsOnly)
        if case .infeasible = pre.outcome { return RuleReading(admitted, searched: searched) }
        // The sides that rule P2 frees are given back: the bounds imply them, and a certificate may lean on them.
        return RuleReading(admitted.withColumnBounds(xl: pre.reduced.xl, xu: pre.reduced.xu), searched: searched)
    }

    /// What a search for a better point of the final check's rule ended with.
"""),
("""        let most = Swift.max(BranchAndBoundConstants.widerSearchNodes, BranchAndBoundConstants.widerSearchFactor * nodes)
        strategy.nodeLimit = Swift.min(most, nodeLimit.map { Swift.max(1, $0 - nodes) } ?? most)
        let feasibility""", """        strategy.nodeLimit = nodesOfASecondSearch(after: nodes)
        let feasibility"""),
])
