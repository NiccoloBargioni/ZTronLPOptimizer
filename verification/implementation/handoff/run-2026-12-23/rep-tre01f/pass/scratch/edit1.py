import pathlib
P = pathlib.Path("/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/Sources/ZTronLPBranchAndBound")
def sub(name, pairs):
    p = P / name; t = p.read_text(encoding="utf-8")
    for old, new in pairs:
        assert t.count(old) == 1, (name, t.count(old), old[:90])
        t = t.replace(old, new)
    p.write_text(t, encoding="utf-8")
sub("TreeSearch.swift", [
("    var splitsWithoutEnd = BranchAndBoundConstants.integerRowSplitsWithoutEnd\n",
 "    var splitsWithoutEnd = BranchAndBoundConstants.integerRowSplitsWithoutEnd\n    var reading: RuleReading? = nil\n    var admittedOn: AdmittedOn? = nil\n"),
("""        case .infeasible:
            guard options.dualProofs else { return Expansion(children: [], iterations: result.iterations) }
            let ray = engine.infeasibilityRay(worker)
""", """        case .infeasible:
            if reading != nil { noteEmpty(changes, ray: engine.infeasibilityRay(worker), probe: false, node: node.id) }
            guard options.dualProofs else { return Expansion(children: [], iterations: result.iterations) }
            let ray = engine.infeasibilityRay(worker)
"""),
("""            let checked = Swift.min(cut, Swift.max(node.bound, result.dualBound ?? node.bound))
""", """            let checked = Swift.min(cut, Swift.max(node.bound, result.dualBound ?? node.bound))
            if reading != nil { noteBound(changes, y: engine.lastDuals(worker)?.y, near: nil, bound: checked, node: node.id, "cutoff") }
"""),
("""                return closed(bound: bound, iterations: result.iterations)
            }
            var expansion = try await expand(
                node: node, changes: changes, objective: objective, bound: bound, x: x,
""", """                noteBound(
                    changes, y: reducedCosts.count == lp.n + lp.m ? Array(reducedCosts[lp.n...]) : nil, near: x, bound: bound,
                    node: node.id, "optimum")
                return closed(bound: bound, iterations: result.iterations)
            }
            var expansion = try await expand(
                node: node, changes: changes, objective: objective, bound: bound, x: x,
"""),
("""                if bound >= currentCutoff() { return closed(bound: subtreeBound, iterations: iterations) }
            }
""", """                if bound >= currentCutoff() {
                    noteBound(
                        changes, y: reducedCosts.count == lp.n + lp.m ? Array(reducedCosts[lp.n...]) : nil, near: x,
                        bound: subtreeBound, node: node.id, "leaf")
                    return closed(bound: subtreeBound, iterations: iterations)
                }
            }
"""),
("""                if solvedWhole {
                    return await leftUnresolved(
""", """                if solvedWhole {
                    if admittedOn != nil {
                        if bound >= currentCutoff() { return closed(bound: bound, iterations: iterations) }
                        if let objective = try await offerNearerPoint(
                            in: changes, node: node.id, state: state, gate: &gate, iterations: &iterations) {
                            let kept = Swift.min(bound, objective)
                            if kept >= currentCutoff() { return closed(bound: kept, iterations: iterations) }
                            return Expansion(children: [], iterations: iterations, pruned: kept)
                        }
                    }
                    return await leftUnresolved(
"""),
("""        case .infeasible where !hasPoint:
            let again = point == nil""", """        case .infeasible where !hasPoint:
            if let reading {
                reading.leaves.wrappingIncrement(ordering: .relaxed)
                Knob.say("leaf \\(node.id) empty by its whole solve \\(describe(changes))")
            }
            let again = point == nil"""),
("""                let down = try await engine.countedProbe(
                    &worker, changes: childChanges(candidate, up: false), parent: state, iterationLimit: limit, gate: &gate)
                let up = try await engine.countedProbe(
                    &worker, changes: childChanges(candidate, up: true), parent: state, iterationLimit: limit, gate: &gate)
""", """                let down = try await engine.countedProbe(
                    &worker, changes: childChanges(candidate, up: false), parent: state, iterationLimit: limit, gate: &gate)
                if reading != nil, down.bound == .infinity { noteEmpty(childChanges(candidate, up: false), ray: engine.infeasibilityRay(worker), probe: true) }
                let up = try await engine.countedProbe(
                    &worker, changes: childChanges(candidate, up: true), parent: state, iterationLimit: limit, gate: &gate)
                if reading != nil, up.bound == .infinity { noteEmpty(childChanges(candidate, up: true), ray: engine.infeasibilityRay(worker), probe: true) }
"""),
("""                                &own, changes: item.down, parent: state, iterationLimit: limit, gate: &ownGate)
""", """                                &own, changes: item.down, parent: state, iterationLimit: limit, gate: &ownGate)
                            if search.reading != nil, down.bound == .infinity { search.noteEmpty(item.down, ray: search.engine.infeasibilityRay(own), probe: true) }
"""),
("""                                &own, changes: item.up, parent: state, iterationLimit: limit, gate: &ownGate)
""", """                                &own, changes: item.up, parent: state, iterationLimit: limit, gate: &ownGate)
                            if search.reading != nil, up.bound == .infinity { search.noteEmpty(item.up, ray: search.engine.infeasibilityRay(own), probe: true) }
"""),
("""    func takenAsTheFinalCheckDoes(_ point: [Double], node: Int) async -> Double? {
""", """    func takenAsTheFinalCheckDoes(_ point: [Double], node: Int) async -> Double? {
        if admittedOn != nil { return nil }
"""),
("""        if let reduction {
            return isAdmitted(on: lp)
""", """        if let admittedOn { return isAdmitted(on: admittedOn.problem) }
        if let reduction {
            return isAdmitted(on: lp)
"""),
])
sub("BranchAndBound.swift", [
("    package var plantedDefenses: [DefenseEvent] = []\n", "    package var plantedDefenses: [DefenseEvent] = []\n    var admittedOn: AdmittedOn? = nil\n"),
("        let read = problem.withSidesAsRead(feasibility: tolerances.primalFeasibility)\n        var pre = rootPresolve(read, tolerances: tolerances, as: dropped == nil ? nil : .boundsOnly)\n",
 "        let read = admittedOn == nil ? problem.withSidesAsRead(feasibility: tolerances.primalFeasibility) : problem\n        var pre = rootPresolve(read, tolerances: tolerances, as: dropped == nil && admittedOn == nil ? nil : .boundsOnly)\n"),
("        var reducing = presolve == .reduce && dropped == nil\n", "        var reducing = presolve == .reduce && dropped == nil && admittedOn == nil\n"),
("""        let search = TreeSearch(
            engine: engine, lp: searchLP,""", """        var reading: RuleReading? = nil
        if Knob.mode != "off", admittedOn == nil, objectiveToBeat == nil, !stopAtFirstIncumbent, reduction == nil, searchLP.m == read.m {
            let wide = IncumbentRule.asRead(problem, feasibility: tolerances.primalFeasibility, near: rootX)
            let itsPresolve = rootPresolve(wide, tolerances: tolerances, as: .boundsOnly)
            if case .infeasible = itsPresolve.outcome {
                reading = RuleReading(widened: wide, searched: lp)
            } else {
                reading = RuleReading(
                    widened: wide.withColumnBounds(xl: itsPresolve.reduced.xl, xu: itsPresolve.reduced.xu), searched: lp)
            }
        }
        let search = TreeSearch(
            engine: engine, lp: searchLP,"""),
("""            options: self.search, given: read,
            unfreed: reduction == nil ? searchLP.givingBackFreedSides(of: read) : nil,
            splitsWithoutEnd: splitsWithoutEnd)
""", """            options: self.search, given: admittedOn?.problem ?? read,
            unfreed: reduction == nil && admittedOn == nil ? searchLP.givingBackFreedSides(of: read) : nil,
            splitsWithoutEnd: splitsWithoutEnd, reading: reading,
            admittedOn: admittedOn.map { own in
                AdmittedOn(problem: own.problem, nearer: own.nearer.map { nearer in
                    var (xl, xu) = (nearer.xl, nearer.xu)
                    for column in lp.integerColumns { (xl[Int(column)], xu[Int(column)]) = (lp.xl[Int(column)], lp.xu[Int(column)]) }
                    return nearer.withColumnBounds(xl: xl, xu: xu)
                })
            })
"""),
("""        let bound: Double? = reportedBound.isFinite ? lp.reportedObjective(reportedBound) : nil
        var relativeGap: Double? = nil
""", """        if let reading {
            if Knob.note { warnings.append("NARROW \\(reading.text)") }
            let wasRefuted = Knob.refuted && status == .feasible(stoppedBy: .searchExhausted) && incumbent.byFinalCheck
            if status == .optimal || wasRefuted, let held = point, Knob.mode == "always" || (Knob.mode == "second" && reading.isOpen),
               wasRefuted || IncumbentRule.admits(held, on: problem, feasibility: tolerances.primalFeasibility) {
                var remaining = context
                remaining.timeLimit = deadline.remainingSeconds
                let second = try await bestOfTheRule(than: held, on: problem, after: summary.nodesProcessed, context: remaining)
                if Knob.note {
                    warnings.append("SECOND \\(second.status) \\(second.objectiveValue ?? .nan) bound \\(second.bound ?? .nan) nodes \\(second.nodesProcessed) iterations \\(second.lpIterations) seconds \\(second.seconds) \\(second.warnings.joined(separator: "; "))")
                }
                if let better = second.primal {
                    let own = summary.followed(by: second)
                    return await finished(
                        second.status == .optimal ? .optimal : .feasible(stoppedBy: .searchExhausted), root: second.root,
                        objective: problem.objective(at: better), bound: second.bound, primal: better, gap: second.gap, summary: own)
                }
                if !(second.status == .infeasible && second.bound != nil), !wasRefuted {
                    status = .feasible(stoppedBy: .searchExhausted)
                }
            }
        }
        let bound: Double? = reportedBound.isFinite ? lp.reportedObjective(reportedBound) : nil
        var relativeGap: Double? = nil
"""),
("""    /// What a search for a better point of the final check's rule ended with.
""", """    /// The second search.
    func bestOfTheRule(
        than point: [Double], on problem: CompiledLP, after nodes: Int, context: SolveContext
    ) async throws -> BranchAndBoundAnalysis<Engine.Analysis> {
        let feasibility = engine.searchTolerances.primalFeasibility
        var strategy = self
        strategy.objectiveToBeat = problem.internalObjective(at: point)
        strategy.admittedOn = AdmittedOn(
            problem: problem,
            nearer: [0.95, 0.5].map { IncumbentRule.asRead(problem, feasibility: feasibility, near: point, share: $0) })
        let most = Swift.max(BranchAndBoundConstants.widerSearchNodes, BranchAndBoundConstants.widerSearchFactor * nodes)
        strategy.nodeLimit = Swift.min(most, nodeLimit.map { Swift.max(1, $0 - nodes) } ?? most)
        return try await strategy.solve(
            IncumbentRule.asRead(problem, feasibility: feasibility, near: point), context: context.silenced())
    }

    /// What a search for a better point of the final check's rule ended with.
"""),
("""extension TreeSummary {
""", """extension TreeSummary {
    func followed<Root: SolutionAnalysis>(by second: BranchAndBoundAnalysis<Root>) -> TreeSummary {
        TreeSummary(
            closeReason: closeReason, incumbent: incumbent, provenBound: provenBound, relativeGap: relativeGap,
            nodesProcessed: nodesProcessed + second.nodesProcessed, nodesOpen: second.nodesOpen,
            lpIterations: lpIterations + second.lpIterations,
            incumbentHistory: incumbentHistory + second.incumbentHistory, warnings: warnings, waiters: waiters,
            boundWithinGap: boundWithinGap, nodesClosedByPropagation: nodesClosedByPropagation)
    }

"""),
])
