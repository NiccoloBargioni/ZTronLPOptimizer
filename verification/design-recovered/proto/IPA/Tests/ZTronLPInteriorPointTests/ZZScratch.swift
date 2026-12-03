// SCRATCH (not part of the plan): exploration of today's behaviour.
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct ZZScratch {
    @Test func netlibBaseline() async throws {
        for instance in ReferenceValues.netlib {
            let lp = try NetlibFixtures.load(instance.name)
            let lite = try await InteriorPoint().solve(lp)
            let none = try await InteriorPoint(crossover: .none).solve(lp)
            let vn = none.primal.map { lp.maxViolation(at: $0) }
            // The worker's own absolute residual at the end, in the scaled standard form.
            let pre = Presolve.run(lp.relaxed())
            let scaled = Scaler.scale(pre.reduced, mode: .geometricEquilibration)
            var worker = try IPMWorker(lp: scaled, config: InteriorPoint())
            var gate = WorkGate(deadline: .none)
            let outcome = try await worker.run(gate: &gate)
            let bNorm = 1 + Vec.maxAbs(worker.form.b)
            let cNorm = 1 + Vec.maxAbs(worker.form.c)
            let reducedViolation = pre.reduced.maxViolation(at: outcome.x)
            print("NETLIB \(instance.name): lite \(sName(lite.status)) it=\(lite.iterations) xo=\(lite.crossover.map { "\(sName($0.status))/\($0.iterations)" } ?? "-") | none \(sName(none.status)) it=\(none.iterations) pr=\(sE(none.primalResidual)) viol=\(vn.map { "(b \(sE($0.bounds)), r \(sE($0.rows)))" } ?? "-") | worker \(outcome.status) it=\(outcome.iterations) absP=\(sE(outcome.primalResidual * bNorm)) absD=\(sE(outcome.dualResidual * cNorm)) bNorm=\(sE(bNorm)) cNorm=\(sE(cNorm)) reducedViol=(b \(sE(reducedViolation.bounds)), r \(sE(reducedViolation.rows))) W=\(lite.warnings.count)")
        }
    }

    @Test func a301() async throws {
        for (big, delta) in [(1e8, 1.0), (1e6, 1e-2), (1e3, 1e-4), (1e3, 1.0), (1e8, 10.0)] {
            let eq = sDenseLP(c: [1, 1], rows: [[1, 1], [1, 1]], rl: [big, big + delta], ru: [big, big + delta])
            let ineq = sDenseLP(c: [1, 1], rows: [[1, 2], [1, 2], [1, -1]], rl: [-sInf, big + delta, -sInf], ru: [big, sInf, big])
            for (shape, lp) in [("eq", eq), ("ineq", ineq)] {
                let simplex = try await Simplex(.dual).solve(lp)
                print("A301 B=\(big) d=\(delta) \(shape) simplex=\(sName(simplex.status)) farkas=\(simplex.dualRay.map { sE(farkasValueProbe(lp, $0)) } ?? "-")")
                for (name, s) in [("lite", InteriorPoint()), ("lite/nopre", InteriorPoint(presolve: false)), ("none", InteriorPoint(crossover: .none)), ("none/nopre", InteriorPoint(crossover: .none, presolve: false))] {
                    print("   " + describe(name, lp, try await s.solve(lp)))
                }
            }
        }
    }

    @Test func b301() async throws {
        for big in [1e3, 1e6, 1e9] {
            for delta in [1e-3, 1e-5] {
                let lp = sDenseLP(
                    c: [1, 1, 1, 1], rows: [[1, 1, 0, 0], [0, 0, 1, 1], [0, 0, 1, 2]],
                    rl: [big, 1, -sInf], ru: [sInf, sInf, 1 - delta])
                let simplex = try await Simplex(.dual).solve(lp)
                print("B301 big=\(big) delta=\(delta) simplex=\(sName(simplex.status)) farkas=\(simplex.dualRay.map { sE(farkasValueProbe(lp, $0)) } ?? "-")")
                for (name, s) in [("lite", InteriorPoint()), ("none", InteriorPoint(crossover: .none))] {
                    print("   " + describe(name, lp, try await s.solve(lp)))
                }
            }
        }
        for big in [1e6, 1e9] {
            let lp = sDenseLP(
                c: [1, 1, 1, 2], rows: [[1, 1, 0, 0], [0, 0, 1, 1], [0, 0, 3, 1]],
                rl: [big, 1, -sInf], ru: [sInf, sInf, 3])
            for (name, s) in [("lite", InteriorPoint()), ("none", InteriorPoint(crossover: .none))] {
                print("B301 feasible twin big=\(big) " + describe(name, lp, try await s.solve(lp)))
            }
        }
    }

    @Test func a302() async throws {
        let lp = illModelA(m: 6, kappa: 1e8, factor: 1, seed: 0, free: false)
        print("A302 witness \(lp.maxViolation(at: [Double](repeating: 1, count: 6)))")
        for (name, s) in [("lite", InteriorPoint()), ("none", InteriorPoint(crossover: .none))] {
            let a = try await s.solve(lp)
            let dist = a.primal.map { $0.map { abs($0 - 1) }.max() ?? 0 } ?? .nan
            print("A302 " + describe(name, lp, a) + " dist=\(sE(dist))")
        }
        for (name, s) in [("dual", Simplex(.dual)), ("primal", Simplex(.primal)), ("primal/nopre/noscale", Simplex(.primal, presolve: false, scaling: .none))] {
            let a = try await s.solve(lp)
            let dist = a.primal.map { $0.map { abs($0 - 1) }.max() ?? 0 } ?? .nan
            print("A302 \(name): \(sName(a.status)) it=\(a.iterations) dist=\(sE(dist)) farkas=\(a.dualRay.map { sE(farkasValueProbe(lp, $0)) } ?? "-")")
        }
        for (m, kappa) in [(6, 1e9), (8, 1e8), (8, 1e9), (8, 1e10), (12, 1e9)] {
            var tally: [String: Int] = [:]
            for seed in 0..<30 {
                let model = illModelA(m: m, kappa: kappa, factor: 1, seed: seed, free: false)
                let a = try await InteriorPoint().solve(model)
                tally[String(sName(a.status).prefix(12)), default: 0] += 1
            }
            print("A302 tally boxed m=\(m) kappa=\(kappa): \(tally.sorted { $0.key < $1.key })")
        }
    }

    @Test func a303() async throws {
        for (order, scale) in [(6, 1e8), (6, 1e6), (7, 1e6), (8, 1.0)] {
            let inst = InstanceGenerator.hilbert(order: order, form: .equalityFree)
            let base = inst.lp
            let lp = CompiledLP(a: base.a, c: base.c.map { $0 * scale }, c0: base.c0, sense: base.sense, xl: base.xl, xu: base.xu, rl: base.rl, ru: base.ru)
            for (name, s) in [("lite", InteriorPoint()), ("none", InteriorPoint(crossover: .none)), ("lite/nopre", InteriorPoint(presolve: false))] {
                let a = try await s.solve(lp)
                let dist = a.primal.map { $0.map { abs($0 - 1) }.max() ?? 0 } ?? .nan
                print("A303 hilbert \(order) equalityFree obj x\(scale) " + describe(name, lp, a) + " dist=\(sE(dist))")
            }
            let d = try await Simplex(.dual).solve(lp)
            print("A303   dual simplex \(sName(d.status)) dist=\(sE(d.primal.map { $0.map { abs($0 - 1) }.max() ?? 0 } ?? .nan))")
        }
        for (m, kappa, factor) in [(8, 1e7, 1e6), (8, 1e9, 1.0), (8, 1e8, 1.0), (8, 1e6, 1.0)] {
            var tally: [String: Int] = [:]
            for seed in 0..<30 {
                let model = illModelA(m: m, kappa: kappa, factor: factor, seed: seed, free: true)
                let a = try await InteriorPoint().solve(model)
                tally[String(sName(a.status).prefix(12)), default: 0] += 1
            }
            print("A303 tally free m=\(m) kappa=\(kappa) factor=\(factor): \(tally.sorted { $0.key < $1.key })")
        }
    }

    @Test func b303() async throws {
        for B in [1e6, 1e10, 3e12, 1e13, 1e14] {
            let lp = sDenseLP(c: [-1, -1], rows: [[1, 2], [2, 1]], rl: [-sInf, -sInf], ru: [B, B])
            for (name, s) in [("lite", InteriorPoint()), ("none", InteriorPoint(crossover: .none))] {
                print("B303 large-x B=\(B) expect \(-2 * B / 3) " + describe(name, lp, try await s.solve(lp)))
            }
        }
        for C in [1e6, 1e10, 3e12, 1e13, 1e14] {
            let lp = sDenseLP(c: [C, C], rows: [[1, 2], [2, 1]], rl: [1, 1], ru: [sInf, sInf])
            for (name, s) in [("lite", InteriorPoint()), ("none", InteriorPoint(crossover: .none))] {
                print("B303 large-c C=\(C) expect \(2 * C / 3) " + describe(name, lp, try await s.solve(lp)))
            }
        }
        for B in [1e8, 1e11, 1e12, 1e13] {
            let lp = sDenseLP(c: [1, 1], rows: [[1, 2], [2, 1]], rl: [1, 1], ru: [sInf, sInf], xl: [-B, -B], xu: [B, B])
            for (name, s) in [("lite", InteriorPoint()), ("none", InteriorPoint(crossover: .none))] {
                print("B303 bigbox B=\(B) expect 0.6667 " + describe(name, lp, try await s.solve(lp)))
            }
        }
    }

    @Test func b304() async throws {
        for seed in [3050, 3023, 3043, 3069, 3000, 3001] as [UInt64] {
            let k = knownOptimumB(seed: seed, m: 30, n: 50, spread: 3)
            for (name, s) in [("lite", InteriorPoint()), ("lite/nopre", InteriorPoint(presolve: false)), ("none", InteriorPoint(crossover: .none))] {
                print("B304 seed=\(seed) known=\(k.objective) " + describe(name, k.lp, try await s.solve(k.lp)))
            }
        }
    }
}
