// SCRATCH (not part of the plan)
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct ScratchSX2Tests {
    @Test func k15() async throws {
        let (lp, n, kappa) = illInstance(15)
        print("SX2 k15 n=\(n) kappa=\(kappa) x=1 viol=\(lp.maxViolation(at: [Double](repeating: 1, count: n)))")
        for (label, s) in [("P", Simplex(.primal)), ("D", Simplex(.dual)), ("P/nopre/none", Simplex(.primal, presolve: false, scaling: .none))] {
            let an = try await s.solve(lp)
            let fk = an.dualRay.map { farkasFace(lp, $0) }
            print("SX2 k15 \(label): \(an.status) it=\(an.iterations) ph1=\(an.phase1Iterations) refac=\(an.refactorizations) farkas=\(String(describing: fk)) warnings=\(an.warnings)")
        }
    }

    @Test func familySweep() async throws {
        var falseInfeasible: [Int] = []
        var other: [String] = []
        var optimal = 0
        for k in 0..<200 {
            let (lp, _, kappa) = illInstance(k)
            let an = try await Simplex(.primal).solve(lp)
            if an.status == .infeasible {
                falseInfeasible.append(k)
            } else if an.status == .optimal {
                optimal += 1
            } else {
                other.append("k\(k) kappa=\(String(format: "%.1e", kappa)) \(an.status)")
            }
        }
        print("SX2 sweep primal: optimal \(optimal), false infeasible \(falseInfeasible.count): \(falseInfeasible)")
        print("SX2 sweep primal other: \(other)")
        var dualBad: [String] = []
        for k in 0..<200 {
            let (lp, _, kappa) = illInstance(k)
            let an = try await Simplex(.dual).solve(lp)
            if an.status != .optimal { dualBad.append("k\(k) kappa=\(String(format: "%.1e", kappa)) \(an.status)") }
        }
        print("SX2 sweep dual non-optimal: \(dualBad)")
    }

    @Test func kleeMinty14() async throws {
        for k in [8, 10, 12, 13, 14] {
            let (lp, opt) = kleeMintyChvatal(k)
            for (label, s) in [
                ("P/pre=1/none", Simplex(.primal, presolve: true, scaling: .none)),
                ("D/pre=1/none", Simplex(.dual, presolve: true, scaling: .none)),
                ("P/default", Simplex(.primal)), ("D/default", Simplex(.dual)),
            ] {
                var context = SolveContext()
                context.timeLimit = 30
                let an = try await s.solve(lp, context: context)
                let fk = an.dualRay.map { farkasFace(lp, $0) }
                print("SX2 km\(k) \(label): \(an.status) it=\(an.iterations) obj=\(String(describing: an.objectiveValue)) opt=\(opt) farkas=\(String(describing: fk)) ray=\(String(describing: an.dualRay)) warnings=\(an.warnings)")
            }
        }
    }

    @Test func seed1356() async throws {
        let p = makeInstanceB(1356, 60, 80, hard: false)
        print("SX3 seed1356 m=\(p.m) n=\(p.n) opt=\(p.opt)")
        for (label, s) in [
            ("D/LU/pre=0/eq/onStall", Simplex(.dual, factorization: .denseLU, perturbation: .onStall, presolve: false, scaling: .equilibration)),
            ("D/LU/pre=0/eq/off", Simplex(.dual, factorization: .denseLU, perturbation: .off, presolve: false, scaling: .equilibration)),
            ("D/LU/pre=0/eq/always", Simplex(.dual, factorization: .denseLU, perturbation: .always, presolve: false, scaling: .equilibration)),
            ("P/LU/pre=0/eq/onStall", Simplex(.primal, factorization: .denseLU, perturbation: .onStall, presolve: false, scaling: .equilibration)),
            ("D/default", Simplex(.dual)),
        ] {
            var context = SolveContext()
            context.timeLimit = 120
            let started = Deadline.now
            let an = try await s.solve(p.lp, context: context)
            print("SX3 \(label): \(an.status) it=\(an.iterations) refac=\(an.refactorizations) degen=\(an.degeneracy) obj=\(String(describing: an.objectiveValue)) seconds=\(secondsSince(started)) warnings=\(an.warnings)")
        }
    }

    @Test func unboundedObjective() async throws {
        let lp = denseLP(c: [-1, -1], rows: [[1, -1]], rl: [-inf], ru: [1])
        for presolve in [true, false] {
            for method in bothMethods {
                let an = try await Simplex(method, presolve: presolve).solve(lp)
                print("SX4 presolve=\(presolve) \(method): \(an.status) hasSolution=\(an.status.hasSolution) objectiveValue=\(String(describing: an.objectiveValue)) bound=\(String(describing: an.bound)) primal=\(String(describing: an.primal)) ray=\(String(describing: an.primalRay))")
            }
        }
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let an = try await engine.solve(method: .primal, warmStart: .none, gate: &gate)
        print("SX4 engine: \(an.status) objectiveValue=\(String(describing: an.objectiveValue)) bound=\(String(describing: an.bound))")
    }
}
