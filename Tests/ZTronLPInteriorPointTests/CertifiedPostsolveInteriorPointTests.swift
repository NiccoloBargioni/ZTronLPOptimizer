// Step DEF-01.6 (specification v0.2 §13.1, defense D1): the interior point measures the answer
// its postsolve returns on the problem as given, a crossover vertex with its basis and any
// other point by the primal and dual parts, and solves again with the dual simplex where the
// answer does not hold.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct CertifiedPostsolveInteriorPointTests {
    /// The step of `pre` whose restored dual is the largest: the one whose turning moves the
    /// expanded duals of the reduced optimum most, as `CertifiedPostsolveTests
    /// .aFlippedDualIsRepaired` takes it (step 0 of a planted instance is a redundant row or a
    /// relaxed side of one, which restores no dual). `nil` where no step moves a dual by more than 1e-6.
    static func stepWithTheLargestDual(_ pre: Presolve, of lp: CompiledLP) async throws -> Int? {
        let flip: Double = lp.sense == .maximize ? -1 : 1
        var reducedDuals: [Double] = []
        if pre.reduced.m > 0 || pre.reduced.n > 0 {
            let reduced = try await Simplex(.dual, presolve: false).solve(pre.reduced)
            reducedDuals = (reduced.dual ?? []).map { flip * $0 }
        }
        let expanded = pre.expandDual(reducedDuals)
        var step: Int? = nil
        var largest = 1e-6
        for k in 0..<pre.stepCount {
            var faulty = pre
            faulty.postsolveFault = .flipDual(step: k)
            let moved = zip(expanded, faulty.expandDual(reducedDuals)).map { Swift.abs($0 - $1) }.max() ?? 0
            if moved > largest { (step, largest) = (k, moved) }
        }
        return step
    }

    /// DEF-01.6. On 30 planted instances the interior point's answer is measured once and
    /// nothing is repaired; with the fault hook on a step with a dual postsolve one
    /// `.postsolveRepaired` event is recorded and the objective is within 1e-7 of the
    /// simplex's. An instance the interior point answers without presolve (presolve's ray
    /// refused) has no postsolve: it is not measured and the hook cannot reach it.
    @Test func theInteriorPointCertifiesItsPostsolve() async throws {
        var measured = 0
        var withoutPresolve = 0
        var hooked = 0
        for member in InteriorPointPresolveRoundTripTests.plantedFamily(count: 30).members {
            let lp = member.planted.lp
            let clean = try await InteriorPoint().solve(lp)
            #expect(clean.status == .optimal, "seed \(member.seed): \(clean.status)")
            #expect(clean.defenses.isEmpty, "seed \(member.seed): \(clean.defenses)")
            #expect(clean.postsolveRepairs == 0 && clean.postsolveViolation == nil, "seed \(member.seed): a second solve ran")
            if InteriorPointPresolveRoundTripTests.isSecondSolve(clean) {
                #expect(clean.postsolveChecks == 0, "seed \(member.seed): measured without a postsolve")
                withoutPresolve += 1
                continue
            }
            #expect(clean.postsolveChecks == 1, "seed \(member.seed): measured \(clean.postsolveChecks) times")
            measured += 1

            let pre = Presolve.run(lp, tolerances: .default, mode: .full)
            guard let step = try await Self.stepWithTheLargestDual(pre, of: lp) else { continue }
            var strategy = InteriorPoint()
            strategy.presolveOptions.postsolveFault = .flipDual(step: step)
            let answer = try await strategy.solve(lp)
            let simplex = try await Simplex(.dual).solve(lp)
            let name = "seed \(member.seed), step \(step) of \(pre.stepCount)"
            #expect(answer.status == .optimal, "\(name): \(answer.status)")
            #expect(answer.defenses.map(\.kind) == [.postsolveRepaired], "\(name): \(answer.defenses)")
            #expect(answer.defenses.first?.detail.contains(pre.statistics.firedRules) == true, "\(name): \(answer.defenses)")
            #expect(answer.postsolveChecks == 1 && answer.postsolveRepairs == 1, "\(name): \(answer.postsolveRepairs) second solves")
            let objective = answer.objectiveValue ?? .nan
            let expected = simplex.objectiveValue ?? .nan
            #expect(Swift.abs(objective - expected) <= 1e-7 * Swift.max(1, Swift.abs(expected)), "\(name): \(objective), \(expected)")
            #expect(
                InteriorPoint.postsolveViolation(of: answer, on: lp, tolerances: .default) == nil,
                "\(name): the answer returned does not hold")
            // The answer is the second solve's vertex (the simplex that was asked for the dual
            // method may finish with the primal one: seed 14 does).
            #expect(
                answer.crossover?.status == .optimal && answer.crossover?.primal == answer.primal
                    && answer.crossover?.postsolveChecks == 0,
                "\(name): the answer is not the second solve's")
            hooked += 1
        }
        #expect(measured + withoutPresolve == 30 && hooked == measured, "\(measured) measured, \(withoutPresolve) without presolve, \(hooked) with the hook")
        print("DEF-01.6: \(measured) measured, \(withoutPresolve) answered without presolve, \(hooked) repaired with the hook")
    }

    /// DEF-01.6, "any other point by the primal and dual parts only". Without crossover the
    /// answer is an interior point: it has no basis, a reduced cost on a column between its
    /// bounds is no violation of it, and on the 30 instances it is measured and holds
    /// (measured before the step: at most 0.035 of the primal limit and 0.002 of the dual
    /// one on 60 planted and 13 netlib instances).
    @Test func anInteriorPointIsMeasuredByItsPrimalAndDualParts() async throws {
        for member in InteriorPointPresolveRoundTripTests.plantedFamily(count: 30).members {
            let answer = try await InteriorPoint(crossover: .none).solve(member.planted.lp)
            #expect(answer.status == .optimal, "seed \(member.seed): \(answer.status)")
            #expect(answer.defenses.isEmpty && answer.postsolveRepairs == 0, "seed \(member.seed): \(answer.defenses)")
            let again = InteriorPointPresolveRoundTripTests.isSecondSolve(answer)
            #expect(answer.postsolveChecks == (again ? 0 : 1), "seed \(member.seed): measured \(answer.postsolveChecks) times")
        }
        // min x (or min -x), one column and no row; the point 5 with the reduced cost 1.
        func record(_ lp: CompiledLP, d: Double) -> InteriorPointAnalysis {
            InteriorPointAnalysis(
                base: SolveRecord(status: .optimal, objectiveValue: 5 * d, bound: 5 * d, primal: [5], dual: [], reducedCosts: [d]),
                iterations: 1, finalMu: 0, primalResidual: 0, dualResidual: 0, crossover: nil)
        }
        let none = SparseCSC(rows: 0, cols: 1, colStart: [0, 0], rowIndex: [], values: [])
        let boxed = CompiledLP(a: none, c: [1], xl: [0], xu: [10], rl: [], ru: [])
        #expect(InteriorPoint.postsolveViolation(of: record(boxed, d: 1), on: boxed, tolerances: .default) == nil)
        let below = CompiledLP(a: none, c: [-1], xl: [0], xu: [.infinity], rl: [], ru: [])
        #expect(
            InteriorPoint.postsolveViolation(of: record(below, d: -1), on: below, tolerances: .default)
                == OptimalityViolation(primal: 0, dual: 1))
        let outside = CompiledLP(a: none, c: [1], xl: [6], xu: [10], rl: [], ru: [])
        #expect(
            InteriorPoint.postsolveViolation(of: record(outside, d: 1), on: outside, tolerances: .default)
                == OptimalityViolation(primal: 1, dual: 0))
    }
}
