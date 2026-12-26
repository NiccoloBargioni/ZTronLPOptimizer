import pathlib, re
P = pathlib.Path("/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/Sources/ZTronLPBranchAndBound")
def sub(name, pairs):
    p = P / name; t = p.read_text(encoding="utf-8")
    for old, new in pairs:
        assert t.count(old) == 1, (name, t.count(old), old[:90])
        t = t.replace(old, new)
    p.write_text(t, encoding="utf-8")
sub("Constants.swift", [
("""    /// `BranchAndBound.nothingBetterPassesTheFinalCheck`: how many nodes the second search may take,
    /// in nodes of the first, which found the point that it tries to beat.
""", """    /// `BranchAndBound.nothingBetterPassesTheFinalCheck` and `bestAdmitted`: how many nodes the second
    /// search may take, in nodes of the first, which found the point that it tries to beat.
"""),
("""    /// `TreeSearch.offerFromInside`: how far the sides of a leaf stand out, as shares of what the rule for incumbents allows,
    /// where its point is looked for that an engine put beyond all of it.
    /// Protects: a point that the rule takes from being lost to the engine's own tolerance. The first
    /// leaves a twentieth, 5e-9 of a unit, several times what an engine misses a side by in units of `insideUnits`; the
    /// second is for an engine that does worse. The numbers are chosen, not derived.
    static let insideShares = [0.95, 0.5]

    /// The same solve: the factor on every bound and side, a power of two, so that no number of them is rounded. An
    /// engine's absolute tolerance of 1e-7 is then worth 7.8e-10 of the leaf's own units.
    /// Protects: as `insideShares`. A larger one would bring large values nearer to what a double can hold beside 1e-7.
    static let insideUnits = 128.0
""", """    /// `TreeSearch.offerFromInside`: how far the sides of a leaf stand out, as shares of what the
    /// rule for incumbents allows, where its point is looked for that an engine put beyond all of it.
    /// Protects: a point that the rule takes from being lost to the engine's own tolerance. The first
    /// leaves a twentieth, 5e-9 of a unit, six times that tolerance in the units of `insideUnits`; the
    /// second is for an engine that does worse. The numbers are chosen, not derived.
    static let insideShares = [0.95, 0.5]

    /// The same solve: the factor on every bound and side, a power of two, so that none of them is
    /// rounded by it. An absolute tolerance of 1e-7 is worth 7.8e-10 of the leaf's own units then.
    /// Protects: as `insideShares`. A larger one would bring large values nearer to where a double
    /// has no place left for 1e-7.
    static let insideUnits = 128.0
"""),
])
sub("TreeSearch.swift", [
("""    /// What the search keeps of its closings for the rule for incumbents (`RuleReading`); `nil` where nothing is kept. A `var`
    /// with a default for the same reason as `reduction`.
    var reading: RuleReading? = nil
    /// In the second search of an answer (`BranchAndBound.bestAdmitted`), what its points are judged on in place of `lp`,
    /// which has its sides moved out; `nil` in every other. A `var` with a default for the same reason as `reduction`.
    var judge: Judge? = nil
""", """    /// What the search keeps of its closings for the rule for incumbents (`RuleReading`); `nil` where
    /// nothing is kept. A `var` with a default for the same reason as `reduction`.
    var reading: RuleReading? = nil
    /// In the second search of an answer (`BranchAndBound.bestAdmitted`), what its points are judged
    /// on in place of `lp`, whose sides are moved out; `nil` in every other. A `var` with a default
    /// for the same reason as `reduction`.
    var admitted: AdmittedPoints? = nil
"""),
("        reading?.branch(changes, boundedBy: multipliers(in: reducedCosts), near: x, bound: bound)  // KNOB\n", ""),
("                    if judge != nil, bound < currentCutoff(),\n", "                    if admitted != nil, bound < currentCutoff(),\n"),
("""                        // As in `leftUnresolved`: the leaf is worth what its bound says, and at most the point's objective.
""", """                        // As in `leftUnresolved`: the leaf is worth what its bound says, and at most
                        // the point's objective.
"""),
("            reading?.leaves.wrappingIncrement(ordering: .relaxed)\n", "            reading?.leaveOpen()\n"),
("                if down.bound == .infinity { reading?.close(below, emptyBy: engine.infeasibilityRay(worker), probe: true) }\n",
 "                if down.bound == .infinity { reading?.close(below, emptyBy: engine.infeasibilityRay(worker)) }\n"),
("                if up.bound == .infinity { reading?.close(above, emptyBy: engine.infeasibilityRay(worker), probe: true) }\n",
 "                if up.bound == .infinity { reading?.close(above, emptyBy: engine.infeasibilityRay(worker)) }\n"),
("search.reading?.close(item.down, emptyBy: search.engine.infeasibilityRay(own), probe: true)", "search.reading?.close(item.down, emptyBy: search.engine.infeasibilityRay(own))"),
("search.reading?.close(item.up, emptyBy: search.engine.infeasibilityRay(own), probe: true)", "search.reading?.close(item.up, emptyBy: search.engine.infeasibilityRay(own))"),
("    /// Not in a second search, whose points are those of the rule for incumbents (`judge`).\n", "    /// Not in a second search, whose points are those of the rule for incumbents (`admitted`).\n"),
("        guard judge == nil else { return nil }\n", "        guard admitted == nil else { return nil }\n"),
("""    /// the rule is asked on the problem as given (`judge`), whose sides are not those of `lp`.
""", """    /// the rule is asked on the problem as given (`admitted`), whose sides are not those of `lp`.
"""),
("        if let judge { return isAdmitted(on: judge.problem) }\n", "        if let admitted { return isAdmitted(on: admitted.problem) }\n"),
])
p = P / "TreeSearch.swift"; t = p.read_text(encoding="utf-8")
print("multipliers", t.count("multipliers(in: reducedCosts)")); t = t.replace("boundedBy: multipliers(in: reducedCosts)", "boundedBy: rowMultipliers(in: reducedCosts)")
p.write_text(t, encoding="utf-8")
sub("BranchAndBound.swift", [
("""    /// Where it is set, this is the second search of an answer, on a problem with its sides moved out, and points are judged
    /// here (`Judge`). `nil`, and in no initializer: only `bestAdmitted` sets it, on a copy of the strategy.
    var judge: Judge? = nil
""", """    /// Where it is set, this is the second search of an answer, on a problem with its sides moved
    /// out, and its points are judged here. `nil` by default and in no initializer: only
    /// `bestAdmitted` sets it, on a copy of the strategy.
    var admitted: AdmittedPoints? = nil
"""),
("""        // (`CompiledLP.withSidesAsRead`). The answer is judged on `problem`. In a second search the
        // sides have been moved as far as they go (`judge`).
        let read = judge == nil ? problem.withSidesAsRead(feasibility: tolerances.primalFeasibility) : problem
        var pre = rootPresolve(read, tolerances: tolerances, as: dropped == nil && judge == nil ? nil : .boundsOnly)
""", """        // (`CompiledLP.withSidesAsRead`). The answer is judged on `problem`. In a second search the
        // sides have been moved already, as far as they go, and points are judged on the problem as
        // given (`admitted`).
        let read = admitted == nil ? problem.withSidesAsRead(feasibility: tolerances.primalFeasibility) : problem
        var pre = rootPresolve(read, tolerances: tolerances, as: dropped == nil && admitted == nil ? nil : .boundsOnly)
"""),
("        var reducing = presolve == .reduce && dropped == nil && judge == nil\n", "        var reducing = presolve == .reduce && dropped == nil && admitted == nil\n"),
("""            options: self.search, given: judge?.problem ?? read,
            unfreed: reduction == nil && judge == nil ? searchLP.givingBackFreedSides(of: read) : nil,
            splitsWithoutEnd: splitsWithoutEnd,
            reading: reduction == nil && searchLP.m == read.m ? reading(of: problem, searched: lp) : nil, judge: judge)
""", """            options: self.search, given: admitted?.problem ?? read,
            unfreed: reduction == nil && admitted == nil ? searchLP.givingBackFreedSides(of: read) : nil,
            splitsWithoutEnd: splitsWithoutEnd,
            // The rows of the problem as given, in the search and in its reading: not with a reduced
            // problem, and not with cuts, which are rows of their own.
            reading: reduction == nil && searchLP.m == read.m ? ruleReading(of: problem, searched: lp) : nil,
            admitted: admitted)
"""),
])
p = P / "BranchAndBound.swift"; t = p.read_text(encoding="utf-8")
a = t.index("        // The rule for incumbents takes points a little beyond the sides as written, and `.optimal` is said of them all\n")
b = t.index("        let bound: Double? = reportedBound.isFinite ? lp.reportedObjective(reportedBound) : nil\n", a)
t = t[:a] + """        // The rule for incumbents takes points a little beyond the sides as written, and `.optimal` is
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
                var remaining = context
                remaining.timeLimit = deadline.remainingSeconds
                let elapsed = secondsSince(started)
                let second = try await bestAdmitted(
                    better: held, on: problem, after: summary.nodesProcessed, context: remaining)
                // A node limit is that search's own as well as the caller's, and a failure has no reason.
                let reason = second.status.stopReason ?? .searchExhausted
                let unproven = SolveStatus.feasible(stoppedBy: reason == .nodeLimit ? .searchExhausted : reason)
                if let better = second.primal {
                    let both = summary.followed(by: second, seconds: elapsed)
                    for found in both.incumbentHistory.dropFirst(summary.incumbentHistory.count) {
                        await sink.emit(
                            .newIncumbent(objective: found.objective, node: found.node, source: found.source))
                    }
                    // What was said of the first point is not said of this one.
                    warnings = said + [Self.admittedPointWarning(problem.objective(at: held))]
                    if second.status != .optimal { warnings.append(Self.openPartWarning) }
                    return await finished(
                        second.status == .optimal ? .optimal : unproven, root: second.root,
                        objective: problem.objective(at: better), bound: second.bound, primal: better,
                        gap: second.gap, summary: both)
                }
                if status == .optimal, second.status != .infeasible || second.bound == nil {
                    status = unproven
                    warnings.append(Self.openPartWarning)
                }
            }
        }
""" + t[b:]
a = t.index("    /// What a search of `problem` keeps of its closings (`RuleReading`), where `searched` is what its root presolve\n")
b = t.index("    /// What a search for a better point of the final check's rule ended with.\n", a)
t = t[:a] + t[b:]
old = """/// and `gap` say what is proven. The bound comes from the checked bounds of the node LPs
/// (`NodeLPResult.dualBound`), so a user-defined engine that gives none proves nothing.
///
"""
assert t.count(old) == 1
t = t.replace(old, old + """/// The points that count are those that the rule for incumbents takes on the problem as given: 1e-7
/// of a row's unit beyond a side, or of a bound (`IncumbentRule.admits`). A search that closed a part
/// of the model by less than that looks a second time, over the sides as that rule reads them
/// (`RuleReading`, which says where nothing is asked), before it calls its point optimal. Where that search finds a better
/// point, that point is the answer, `root`, `bound` and `gap` are its own, and the nodes, the
/// iterations and the history are those of both; where it ends without a proof the answer is
/// `.feasible(stoppedBy: .searchExhausted)`.
///
""")
p.write_text(t, encoding="utf-8")
for f in ("BranchAndBound.swift", "TreeSearch.swift", "RuleReading.swift", "Constants.swift"):
    x = (P / f).read_text(encoding="utf-8")
    print(f, "KNOB" in x, "Knob" in x, re.findall(r"\bjudge\b", x)[:3], [i + 1 for i, l in enumerate(x.split("\n")) if len(l) > 130][:8])
