import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPInteriorPoint
@testable import ZTronLPSimplex

// The vertex crossover-lite returns goes through the engine's refinement pass and the residual
// correction that ends it (specification v0.2 §4.3, step STB-04.8).
//
// `InteriorPoint.runCrossover` ends in `SimplexEngine.run` with no cutoff and no iteration
// limit, the call that ends in `refine` and, since STB-04.7, in `refineResidual`. The step
// added no call: the path does not leave the pass out. These tests hold it there.
//
// The family is the Hilbert family of `RefinementTests`: orders 6 to 10 in the four forms, 20
// models. On every one of them the interior point stalls and the simplex finishes from its
// last iterate, so the answer of `InteriorPoint()` is the crossover's vertex.

private func bits(_ x: [Double]?) -> [UInt64] { (x ?? []).map(\.bitPattern) }

/// One crossover of `InteriorPoint()` on `lp`, three ways: as `runCrossover` runs it, and by the
/// same steps on an engine of the test's own, with the pass and (`faults.skipRefinement`)
/// without it. `nil` when presolve leaves nothing to iterate on.
private struct Crossed {
    let viaRunCrossover: SimplexAnalysis
    let refined: SimplexAnalysis
    let unrefined: SimplexAnalysis

    static func crossover(of lp: CompiledLP) async throws -> Crossed? {
        let strategy = InteriorPoint()
        let original = lp.relaxed()
        guard let pre = Presolve.run(original, tolerances: strategy.tolerances, mode: .full, stop: { false }),
              case .reduced = pre.outcome,
              let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling, stop: { false })
        else { return nil }
        var gate = WorkGate(deadline: .none)
        let interior = try await strategy.runInteriorPoint(on: scaled, context: SolveContext(), sink: nil, gate: &gate)
        let viaRunCrossover = try await strategy.runCrossover(
            on: scaled, outcome: interior, presolve: pre, original: original, context: SolveContext(), sink: nil,
            gate: &gate)

        // The body of `runCrossover`, with the engine handed to `configure` before it runs.
        func byHand(_ configure: (inout SimplexEngine) -> Void) async throws -> SimplexAnalysis {
            let reduced = pre.reduced
            var face: [BoundChange] = []
            for column in interior.restingAtLower {
                let j = Int(column)
                let bound = j < reduced.n ? reduced.xl[j] : reduced.rl[j - reduced.n]
                if bound.isFinite { face.append(BoundChange(column: column, lower: bound, upper: bound)) }
            }
            for column in interior.restingAtUpper {
                let j = Int(column)
                let bound = j < reduced.n ? reduced.xu[j] : reduced.ru[j - reduced.n]
                if bound.isFinite { face.append(BoundChange(column: column, lower: bound, upper: bound)) }
            }
            var engine = strategy.crossoverSimplex.engine(on: scaled, given: reduced, context: SolveContext(), sink: nil)
            configure(&engine)
            var gate = WorkGate(deadline: .none)
            let outcome = try await engine.run(
                method: .primal, warmStart: .primalPoint(interior.x), cutoff: nil, iterationLimit: nil, gate: &gate,
                face: face, faceDuals: interior.y)
            return Simplex.postsolved(outcome, presolve: pre, original: original, seconds: 0, warnings: [])
        }
        return Crossed(
            viaRunCrossover: viaRunCrossover, refined: try await byHand { _ in },
            unrefined: try await byHand { $0.faults.skipRefinement = true })
    }
}

/// The Hilbert family: orders 6 to 10, every form. 20 models.
private func onTheHilbertFamily(_ body: (String, CompiledLP) async throws -> Void) async throws {
    for order in 6...10 {
        for form in HilbertForm.allCases {
            try await body("order \(order), \(form.rawValue)", InstanceGenerator.hilbert(order: order, form: form).lp)
        }
    }
}

@Suite struct CrossoverRefinementTests {
    /// The row's test. On the Hilbert family the answer of `InteriorPoint()` is the vertex of
    /// its crossover, and the row violation its record reports is at most 1e-6 or the largest
    /// rounding floor of the problem as given at that point.
    ///
    /// This test does not see the pass: without it the largest violation of the family is
    /// about 1.4e-8 (the demonstration below), which is under 1e-6 as well.
    @Test func theCrossoverVertexIsRefined() async throws {
        var runs = 0
        try await onTheHilbertFamily { name, lp in
            runs += 1
            let analysis = try await InteriorPoint().solve(lp)
            #expect(analysis.status == .optimal, "\(name): \(analysis.status)")
            #expect(analysis.crossover?.status == .optimal, "\(name): the answer is not a crossover's vertex")
            guard let violation = analysis.violation, let x = analysis.primal else {
                Issue.record("\(name): a run without a point or without a violation")
                return
            }
            let floor = lp.relaxed().roundingFloors(at: x).max() ?? 0
            #expect(
                violation.rows <= max(Violation.reportThreshold, floor),
                "\(name): \(violation.rows), the floor is \(floor)")
        }
        #expect(runs == 20)
    }

    /// The crossover ends in the engine's pass. The vertex `runCrossover` returns is, bit for
    /// bit, the one an engine run by the same steps returns with the pass, and it is not the
    /// one that engine returns under `faults.skipRefinement`; the answer of the public solve
    /// is that vertex. Red against a crossover whose engine skips the pass.
    @Test func theCrossoverEndsInTheEnginesRefinementPass() async throws {
        var runs = 0
        try await onTheHilbertFamily { name, lp in
            guard let crossed = try await Crossed.crossover(of: lp) else {
                Issue.record("\(name): presolve left nothing to iterate on")
                return
            }
            runs += 1
            #expect(crossed.viaRunCrossover.status == .optimal, "\(name): \(crossed.viaRunCrossover.status)")
            #expect(
                bits(crossed.viaRunCrossover.primal) == bits(crossed.refined.primal),
                "\(name): the crossover's vertex is not the refined engine's")
            #expect(
                bits(crossed.refined.primal) != bits(crossed.unrefined.primal),
                "\(name): the pass moved nothing, so this model cannot tell the two engines apart")
            let solved = try await InteriorPoint().solve(lp)
            #expect(bits(solved.primal) == bits(crossed.viaRunCrossover.primal), "\(name): the solve's answer is another point")
            #expect(solved.violation == crossed.viaRunCrossover.violation, "\(name)")
        }
        #expect(runs == 20)
    }

    /// What the pass is worth on this path, measured. Without it the crossover's vertex misses
    /// a row of the problem as given by more than 1e-10 on several models of the family (the
    /// equality forms of orders 7 to 10: 9.0e-10 to 1.4e-8); the answer of the solve misses no
    /// row by more than 1e-12 on any of the 20.
    @Test func demonstration_withoutThePassTheCrossoverVertexMissesRowsTheAnswerMeets() async throws {
        var missedWithoutThePass = 0
        try await onTheHilbertFamily { name, lp in
            guard let crossed = try await Crossed.crossover(of: lp) else { return }
            let solved = try await InteriorPoint().solve(lp)
            let refined = solved.violation?.rows ?? .infinity
            let plain = crossed.unrefined.violation?.rows ?? .infinity
            #expect(refined <= 1e-12, "\(name): \(refined) with the pass")
            #expect(plain.isFinite, "\(name): the engine without the pass returned no point")
            if plain > 1e-10 { missedWithoutThePass += 1 }
        }
        #expect(missedWithoutThePass >= 1, "on no model of the family does the unrefined vertex miss a row by more than 1e-10")
    }

    /// Where the violation stays above the largest rounding floor it is still far under the
    /// reporting threshold: order 10 in the two equality forms, about 3.0e-13 against a floor
    /// of 1.8e-15. It is the simplex's own case (`ResidualRefinementTests`,
    /// `demonstration_whereTheViolationStaysAboveTheFloorTheResidualIsUnderIt`): a basic
    /// logical outside its bound by less than the tolerance, which a correction of the
    /// residual does not reach. The row's test reads `max(1e-6, floor)` and passes on it.
    @Test func demonstration_onSomeModelsTheAnswerStaysAboveTheFloorAndFarUnderTheThreshold() async throws {
        var above = 0
        try await onTheHilbertFamily { name, lp in
            let analysis = try await InteriorPoint().solve(lp)
            guard let violation = analysis.violation, let x = analysis.primal else { return }
            let floor = lp.relaxed().roundingFloors(at: x).max() ?? 0
            guard violation.rows > floor else { return }
            above += 1
            #expect(violation.rows <= 1e-11, "\(name): \(violation.rows), the floor is \(floor)")
            #expect(violation.bounds == 0, "\(name): \(violation.bounds)")
        }
        #expect(above >= 1, "on no model of the family does the answer's violation stay above the floor")
    }
}

// MARK: - The closing review of group STB-04, finding 4 (2026-12-09)

/// The crossover of `InteriorPoint()` on `lp`, by the steps of `Crossed.crossover(of:)`'s
/// engine, with `configure` applied to the engine before it runs and `after` after it: the
/// record made from the run's outcome, and the engine's own iterates (the scaled space) as
/// `after` leaves them. `nil` when presolve leaves nothing to iterate on.
private func crossoverEngine(
    of lp: CompiledLP, configure: (inout SimplexEngine) -> Void, after: (inout SimplexEngine) -> Void
) async throws -> (analysis: SimplexAnalysis, iterates: [Double])? {
    let strategy = InteriorPoint()
    let original = lp.relaxed()
    guard let pre = Presolve.run(original, tolerances: strategy.tolerances, mode: .full, stop: { false }),
          case .reduced = pre.outcome,
          let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling, stop: { false })
    else { return nil }
    var gate = WorkGate(deadline: .none)
    let interior = try await strategy.runInteriorPoint(on: scaled, context: SolveContext(), sink: nil, gate: &gate)
    let reduced = pre.reduced
    var face: [BoundChange] = []
    for column in interior.restingAtLower {
        let j = Int(column)
        let bound = j < reduced.n ? reduced.xl[j] : reduced.rl[j - reduced.n]
        if bound.isFinite { face.append(BoundChange(column: column, lower: bound, upper: bound)) }
    }
    for column in interior.restingAtUpper {
        let j = Int(column)
        let bound = j < reduced.n ? reduced.xu[j] : reduced.ru[j - reduced.n]
        if bound.isFinite { face.append(BoundChange(column: column, lower: bound, upper: bound)) }
    }
    var engine = strategy.crossoverSimplex.engine(on: scaled, given: reduced, context: SolveContext(), sink: nil)
    configure(&engine)
    let outcome = try await engine.run(
        method: .primal, warmStart: .primalPoint(interior.x), cutoff: nil, iterationLimit: nil, gate: &gate,
        face: face, faceDuals: interior.y)
    after(&engine)
    return (Simplex.postsolved(outcome, presolve: pre, original: original, seconds: 0, warnings: []), engine.x)
}

extension CrossoverRefinementTests {
    /// The closing review of group STB-04, finding 4: the residual loop, alone, on the crossover
    /// path. The crossover's engine run with the loop left out (`faults.skipResidualRefinement`,
    /// the rest of the pass kept) and then the loop by hand ends on the iterates of the run with
    /// the loop, bit for bit; on some models of the family the loop moved them; and the answer
    /// of the public solve is the record of the run with the loop, not of the one without it.
    /// Both sides of `theCrossoverEndsInTheEnginesRefinementPass` run the same engine code, so a
    /// mutant of the engine's call sites is the same on both; this test compares the engine with
    /// itself less the loop (`records/mutants.tsv`).
    @Test func aCrossoverThatKeepsItsBasisEndsOnTheRefinedVertex() async throws {
        var runs = 0
        var moved = 0
        try await onTheHilbertFamily { name, lp in
            let leaveOut: (inout SimplexEngine) -> Void = { $0.faults.skipResidualRefinement = true }
            let nothing: (inout SimplexEngine) -> Void = { _ in }
            guard let with = try await crossoverEngine(of: lp, configure: nothing, after: nothing),
                  let without = try await crossoverEngine(of: lp, configure: leaveOut, after: nothing),
                  let byHand = try await crossoverEngine(
                      of: lp, configure: leaveOut,
                      after: { engine in
                          engine.faults.skipResidualRefinement = false
                          engine.refineResidual()
                      })
            else {
                Issue.record("\(name): presolve left nothing to iterate on")
                return
            }
            runs += 1
            #expect(bits(with.iterates) == bits(byHand.iterates), "\(name): the run does not end on the loop")
            let solved = try await InteriorPoint().solve(lp)
            #expect(bits(solved.primal) == bits(with.analysis.primal), "\(name): the solve's answer is another point")
            if bits(without.iterates) != bits(with.iterates) {
                moved += 1
                #expect(bits(solved.primal) != bits(without.analysis.primal), "\(name): the answer is the one without the loop")
            }
        }
        #expect(runs == 20)
        #expect(moved > 0, "the loop moved no crossover's vertex of the family")
    }
}
