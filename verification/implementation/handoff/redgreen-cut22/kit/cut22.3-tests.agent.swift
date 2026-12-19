
// MARK: - CUT-22.3: the cuts of the loop by enumeration

extension MIRCutTests {
    /// Model `i` of row CUT-22.3: even `i` is the small mixed model `i / 2` of CUT-21.6
    /// (`aggregationModel`: every kind of bound, two models of three with a variable upper
    /// bound, minimized, always feasible), odd `i` the small mixed model `i / 2` of CUT-19.1
    /// (`mixedModel`: fractional data, minimized or maximized, every sixth one infeasible).
    static func loopModel(_ i: Int) -> (name: String, lp: CompiledLP) {
        i % 2 == 0 ? ("aggregation \(i / 2)", aggregationModel(i / 2)) : ("mixed \(i / 2)", mixedModel(i / 2))
    }

    /// Row CUT-22.3 (§6.10 with the oracle of CUT-19). On 200 small mixed models (40 in a
    /// debug build), half of `aggregationModel` and half of `mixedModel`, with `mir` as the
    /// only family:
    ///
    /// 1. From the optimum of the relaxation, wherever it is optimal, the loop runs with every
    ///    cut kept; every cut it applied is of the family `.mir` and no point of the model
    ///    violates it by more than 1e-7 (`worstCutViolation`, over every assignment of the
    ///    integer columns).
    /// 2. `BranchAndBound` with `mir` on and with the cuts off ends `.optimal` at the objective
    ///    of `mixedOptimum` to 1e-6 where the oracle has an optimum, and `.infeasible` where it
    ///    has none.
    /// 3. On the first four models on which the loop applied a cut, twenty runs of the
    ///    deterministic search with `mir` give the same status, objective, point, node count
    ///    and cut summary (without its wall-clock time).
    ///
    /// The counts printed at the end keep the test from passing on a family that does nothing.
    @Test func mirCutsAreValidInTheLoop() async throws {
        #if DEBUG
            let models = 40
        #else
            let models = 200
        #endif
        var (solved, withCuts, cuts, worst, compared) = (0, 0, 0, -inf, 0)
        var determinismModels: [(name: String, lp: CompiledLP)] = []
        for i in 0..<models {
            let (name, lp) = Self.loopModel(i)
            // Part 1: the cuts of the loop.
            var context = SolveContext()
            context.threads = 1
            let relaxation = try await Self.simplex.solve(lp, context: context)
            if relaxation.status == .optimal, let x = relaxation.primal, let objective = relaxation.objectiveValue {
                solved += 1
                var gate = WorkGate(deadline: .none)
                let result = try await CutLoop.runCutLoop(
                    lp: lp, x: x, basis: relaxation.basis, objective: objective, options: Self.onlyMIR,
                    tolerances: Tolerances(), context: context, keepingSlackCuts: true, gate: &gate)
                if !result.cuts.isEmpty {
                    withCuts += 1
                    if determinismModels.count < 4 { determinismModels.append((name, lp)) }
                }
                for cut in result.cuts {
                    cuts += 1
                    #expect(cut.family == .mir, "\(name): a cut of the family \(cut.family)")
                    let violation = try await IntegerEnumeration.worstCutViolation(
                        columns: cut.columns, coefficients: cut.coefficients, atLeast: cut.lower, on: lp,
                        lp: Self.solveLP)
                    guard let violation else {
                        Issue.record("\(name): the oracle gives no number for a cut")
                        continue
                    }
                    #expect(violation <= 1e-7, "\(name): a cut applied by the loop is violated by \(violation) at a point of the model")
                    worst = max(worst, violation)
                }
            }
            // Part 2: the optimum is unchanged.
            let reference = try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP)
            let on = try await BranchAndBound(cuts: Self.onlyMIR).solve(lp)
            let off = try await BranchAndBound(cuts: .none).solve(lp)
            if let reference {
                compared += 1
                for (label, run) in [("mir on", on), ("mir off", off)] {
                    guard run.status == .optimal, let objective = run.objectiveValue else {
                        Issue.record("\(name), \(label): the search ends \(run.status), the oracle has \(reference.objective)")
                        continue
                    }
                    #expect(
                        abs(objective - reference.objective) <= 1e-6,
                        "\(name), \(label): the search \(objective), the oracle \(reference.objective)")
                }
            } else {
                #expect(on.status == .infeasible, "\(name), mir on: \(on.status), the oracle has no optimum")
                #expect(off.status == .infeasible, "\(name), mir off: \(off.status), the oracle has no optimum")
            }
        }
        // Part 3: twenty identical runs.
        for (name, lp) in determinismModels {
            let first = try await BranchAndBound(cuts: Self.onlyMIR, deterministic: true).solve(lp)
            for run in 1..<20 {
                let again = try await BranchAndBound(cuts: Self.onlyMIR, deterministic: true).solve(lp)
                let same =
                    again.status == first.status && again.objectiveValue == first.objectiveValue
                    && again.primal == first.primal && again.nodesProcessed == first.nodesProcessed
                    && again.cuts.withoutTime == first.cuts.withoutTime
                #expect(
                    same,
                    "\(name): run \(run) differs from run 0: \(again.status) \(String(describing: again.objectiveValue)), \(again.nodesProcessed) nodes, \(again.cuts.withoutTime) against \(first.status) \(String(describing: first.objectiveValue)), \(first.nodesProcessed) nodes, \(first.cuts.withoutTime)"
                )
            }
        }
        print(
            "mirCutsAreValidInTheLoop: \(models) models, \(solved) with an optimal relaxation, a cut applied on \(withCuts), \(cuts) cuts checked, the worst violation \(worst), \(compared) compared with the oracle, twenty runs on \(determinismModels.map(\.name))"
        )
        #expect(solved >= models * 3 / 4 && withCuts >= models / 10 && cuts >= models / 10 && compared >= models * 3 / 4,
                "\(solved), \(withCuts), \(cuts), \(compared)")
        #expect(determinismModels.count == 4, "\(determinismModels.count) models for the twenty runs")
    }
}
