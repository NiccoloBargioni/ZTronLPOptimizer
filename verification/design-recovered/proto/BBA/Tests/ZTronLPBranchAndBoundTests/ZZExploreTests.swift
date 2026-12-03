import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

func zzDescribe<A: SolutionAnalysis>(_ tag: String, _ lp: CompiledLP, _ a: BranchAndBoundAnalysis<A>) {
    var extra = ""
    if let x = a.primal {
        let v = lp.maxViolation(at: x)
        extra = " x=\(x.prefix(12)) c.x=\(lp.objective(at: x)) viol=(\(v.bounds), \(v.rows))"
    }
    print("ZZ [\(tag)] status=\(a.status) obj=\(String(describing: a.objectiveValue)) bound=\(String(describing: a.bound)) gap=\(String(describing: a.gap)) nodes=\(a.nodesProcessed) open=\(a.nodesOpen) it=\(a.lpIterations) hist=\(a.incumbentHistory.map { "\($0.objective)@\($0.node)/\($0.source)" })\(extra) warnings=\(a.warnings)")
}

@Suite struct ZZExploreTests {
    @Test func bigM() async throws {
        for bigM in [1e5, 1e6, 1e7, 1e9] {
            // columns: y (binary), x in [0, 10]
            let lp = denseMIP(c: [100, 1], rows: [[0, 1], [-bigM, 1]], rl: [0.5, -inf], ru: [inf, 0], xu: [1, 10], integer: [0])
            for (name, s) in [("P", BranchAndBound()), ("D-det", BranchAndBound(engine: Simplex(.dual), deterministic: true)), ("noheur", BranchAndBound(heuristics: .none))] {
                zzDescribe("A4-01 M=\(bigM) \(name)", lp, try await s.solve(lp))
            }
        }
        let lp2 = denseMIP(c: [1, 1], rows: [[1e7, 1e7]], rl: [5], ru: [inf], xu: [10, 10], integer: [0, 1])
        zzDescribe("A4-01 shape2", lp2, try await BranchAndBound().solve(lp2))
        // B4-01
        for bigM in [1e5, 1e6, 1e7] {
            let lp = denseMIP(c: [-1000, 1], rows: [[-bigM, 1]], rl: [-inf], ru: [0], xu: [1, 0.4], integer: [0], sense: .maximize)
            zzDescribe("B4-01 bigm \(bigM)", lp, try await BranchAndBound().solve(lp))
            let rhs = -0.5e-6 * bigM
            let r = denseMIP(c: [1, 1], rows: [[bigM, -bigM]], rl: [-inf], ru: [rhs], xu: [1, 1], integer: [0, 1], sense: .maximize)
            zzDescribe("B4-01 round \(bigM)", r, try await BranchAndBound().solve(r))
        }
    }

    @Test func stepInflated() async throws {
        let lp = denseMIP(
            c: [2, 21, 1, 24, 3, 22, 7, 11, 9],
            rows: [
                [2, 7, 5, 4, 9, 2, 4, 8, 0],
                [0, 1e6, -1e6, 0, 0, 0, 0, 0, 0],
                [0, 1e6, 0, 0, 0, 0, -1e6, 0, 0],
                [0, 0, 0, 0, -1e6, 0, 0, 0, 1e6],
            ],
            rl: [-inf, -inf, -inf, -inf],
            ru: [21, 0.7381787698023262, 0.8789166025652512, 0.6272604256811957],
            xu: [Double](repeating: 1, count: 9), integer: Array(0..<9), sense: .maximize)
        print("ZZ B4-02 brute force \(String(describing: bruteForce(lp)))")
        for (name, s) in [("P", BranchAndBound()), ("P-det", BranchAndBound(deterministic: true)), ("gap0", BranchAndBound(gap: Gap(relative: 0, absolute: 0))), ("D", BranchAndBound(engine: Simplex(.dual)))] {
            zzDescribe("B4-02 \(name)", lp, try await s.solve(lp))
        }
    }

    @Test func relativeFeasibility() async throws {
        let knap = denseMIP(c: [1, 1], rows: [[3, 3]], rl: [-inf], ru: [29_999_999], xu: [1e7, 1e7], integer: [0, 1], sense: .maximize)
        let mixed = denseMIP(c: [1, 0], rows: [[2, -1]], rl: [20_000_001], ru: [inf], xu: [inf, 0.5], integer: [0])
        let big = denseMIP(c: [1, 0], rows: [[3, 1]], rl: [1e9 + 1], ru: [inf], xu: [1e9, 0], integer: [0])
        let bigMax = denseMIP(c: [1, 0], rows: [[3, 1]], rl: [-inf], ru: [1e9 + 1], xu: [1e9, 0], integer: [0], sense: .maximize)
        let tiny = denseMIP(c: [1, 1], rows: [[1e-7, 1e-7]], rl: [-inf], ru: [1.5e-7], xu: [1, 1], integer: [0, 1], sense: .maximize)
        let cents = denseMIP(c: [10, 10, 10, 0], rows: [[333_333_334, 333_333_333, 333_333_335, 1]], rl: [-inf], ru: [1e9 + 50], xu: [1, 1, 1, 0], integer: [0, 1, 2], sense: .maximize)
        for (name, lp) in [("knap", knap), ("mixed", mixed), ("big", big), ("bigMax", bigMax), ("tiny", tiny), ("cents", cents)] {
            zzDescribe("A4-02 \(name) P", lp, try await BranchAndBound().solve(lp))
            zzDescribe("A4-02 \(name) D-det", lp, try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp))
            let f = Scaler.factors(for: lp.relaxed(), mode: .geometricEquilibration)
            let g = Scaler.factors(for: lp, mode: .geometricEquilibration)
            print("ZZ factors \(name): relaxed rows \(f.rows) cols \(f.columns) | milp rows \(g.rows) cols \(g.columns)")
        }
    }

    @Test func tinyCost() async throws {
        let lp = denseMIP(c: [1, 1e-9], rows: [[1, 1e-9 / 1.5]], rl: [0.5], ru: [inf], xu: [1, 1e9], integer: [0, 1])
        print("ZZ step \(BranchAndBound<Simplex>.objectiveStep(of: lp))")
        for (name, s) in [("P", BranchAndBound()), ("D-det", BranchAndBound(engine: Simplex(.dual), deterministic: true)), ("gap0", BranchAndBound(gap: Gap(relative: 0, absolute: 0)))] {
            zzDescribe("A4-03 \(name)", lp, try await s.solve(lp))
        }
        // sibling: cost within 1e-9 of an integer, hidden behind a linked pair.
        let sib = denseMIP(c: [1, 1 + 1e-9, -1], rows: [[1, 1e-9 / 1.5, 0], [0, 1, -1]], rl: [0.5, 0], ru: [inf, 0], xu: [1, 1e9, 1e9], integer: [0, 1, 2])
        print("ZZ step sibling \(BranchAndBound<Simplex>.objectiveStep(of: sib))")
        zzDescribe("A4-03 sibling", sib, try await BranchAndBound().solve(sib))
    }

    @Test func gapBound() async throws {
        // V101 hand-made: weights 10, 10, 11, capacity 21.
        let pr = [10.5, 10.4, 11.0].enumerated().map { $1 + 1e-7 * Double($0 + 1).squareRoot() }
        let a = denseMIP(c: pr, rows: [[10, 10, 11]], rl: [-inf], ru: [21], xu: [1, 1, 1], integer: [0, 1, 2], sense: .maximize)
        print("ZZ A4-04 brute \(String(describing: bruteForce(a))) step \(BranchAndBound<Simplex>.objectiveStep(of: a))")
        for (name, s) in [("gap5", BranchAndBound(gap: Gap(relative: 0.05))), ("gap5-det", BranchAndBound(gap: Gap(relative: 0.05), deterministic: true)), ("gap5-n1", BranchAndBound(gap: Gap(relative: 0.05), nodeLimit: 1)), ("default", BranchAndBound())] {
            zzDescribe("A4-04 hand \(name)", a, try await s.solve(a))
        }
        let b = denseMIP(c: [10000, 3.31234567, 2, 2], rows: [[0, 3, 2, 2]], rl: [-inf], ru: [4], xu: [1, 1, 1, 1], integer: [0, 1, 2, 3], sense: .maximize)
        for (name, s) in [("default", BranchAndBound()), ("det", BranchAndBound(deterministic: true)), ("gap0", BranchAndBound(gap: Gap(relative: 0, absolute: 0)))] {
            zzDescribe("B4-03 \(name)", b, try await s.solve(b))
        }
        let c = InstanceGenerator.randomMILP(rows: 12, columns: 60, seed: 4242, upper: 1, integralData: false)
        zzDescribe("B4-05 loose", c, try await BranchAndBound(engine: Simplex(.dual), gap: Gap(relative: 0.2, absolute: 1e-6)).solve(c))
        zzDescribe("B4-05 exact", c, try await BranchAndBound(engine: Simplex(.dual), gap: Gap(relative: 0, absolute: 0)).solve(c))
        let d = InstanceGenerator.randomMILP(rows: 6, columns: 30, seed: 13, integerFraction: 0.8, upper: 2, integralData: false)
        zzDescribe("B4-03 seed13", d, try await BranchAndBound().solve(d))
        zzDescribe("B4-03 seed13 gap0", d, try await BranchAndBound(gap: Gap(relative: 0, absolute: 0)).solve(d))
    }
}
