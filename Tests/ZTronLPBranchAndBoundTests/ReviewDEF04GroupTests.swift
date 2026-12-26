import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

// Group review of DEF-04 (row DEF-04.10: "the whole group"), the search's side: the final check
// of row DEF-04.9 after its repair, against the acceptance of specification v0.2 §13.4 (bounds
// and rows to 1e-6 * max(1, |bound|), integer columns to 1e-6).
//
// `ReviewDEF04GroupFindingTests`: one failing test per finding, named by what should hold.
// `ReviewDEF04GroupConfirmationTests`: what the review ran and found sound.
// The counts behind them (16,800 searches on eleven seeded families, 2,400 solves of barely
// infeasible LPs) are in the review's report; the models here are three of those, bit for bit.

private let inf = Double.infinity

private enum ReviewDEF04Models {
    /// Model 12 of the review's family `cancel` (9 columns, 4 rows): pairs of coefficients of 1e5 to 1e10 whose terms cancel against a side of ordinary size. The doubles are the generator's, bit for bit.
    static func cancel12() -> CompiledLP {
        let entries: [(Int, Int, Double)] = [(0, 0, 0x1.1ed8ec2p+35), (1, 0, 0x1.489dp+19), (2, 0, 0x1.ad60807p+35), (3, 0, 0x1.c3c2000000001p+18), (0, 1, -0x1.633cfbc15650ep+35), (1, 1, -0x1.96f64a4714f2fp+19), (2, 1, -0x1.09e002e83e679p+36), (3, 1, -0x1.17bbc9049e698p+19), (0, 2, 0x1.fcb09bfffffffp+27), (3, 2, 0x1.51a58p+22), (0, 3, -0x1.ec51ca5d03c44p+34), (3, 3, -0x1.46c7d05627e57p+29), (0, 4, 0x1.216208p+26), (1, 4, 0x1.5e3ca5p+31), (3, 4, 0x1.2020fc8p+32), (0, 5, -0x1.1bac9cf50a9f8p+35), (1, 5, -0x1.5753e8215355p+40), (3, 5, -0x1.1a71e6c974eafp+41), (0, 6, 0x1.1p+3), (3, 6, -0x1.8147ae147ae14p+2), (0, 7, -0x1.1666666666666p+2), (1, 7, 0x1.8a3d70a3d70a4p+2), (3, 7, -0x1.7d70a3d70a3d7p+2), (0, 8, 0x1.670a3d70a3d71p+2), (1, 8, 0x1.6e147ae147ae1p+2), (2, 8, -0x1.0ae147ae147aep+2)]
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 4, cols: 9, entries.map { (row: $0.0, col: $0.1, value: $0.2) }),
            c: [-0x1.7126e978d4fdfp-1, -0x1.e872b020c49bap-2, -0x1.c10624dd2f1aap+0, -0x1.13f7ced916873p+0, -0x1.476c8b439581p+1, -0x1.c126e978d4fdfp+1, 0x1.2872b020c49bap+1, -0x1.3be76c8b43958p-1, 0x1.66e978d4fdf3bp-1],
            xl: [0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0],
            xu: [0x1.642cbfb15b574p+7, 0x1.5d269ad42c3cap+6, 0x1.2fd3f7ced9168p+4, 0x1.39ee45c358afcp-3, 0x1.41d288ce703bp+6, 0x1.26148f033da23p-3, 0x1.7914e3bcd35a8p+2, 0x1.6a1ee675147f1p+0, 0x1.6047f562174c5p+0],
            rl: [-.infinity, 0x1.2d793414d2fe8p+4, -0x1.af40c6da19918p+2, -0x1.26f524eb53397p+5],
            ru: [0x1.5e21c96547623p+5, .infinity, -0x1.af40c6da19918p+2, -0x1.26f524eb53397p+5],
            integerColumns: [])
    }

    /// Model 187 of the review's family `cancelmip` (8 columns of which 2 integer, 6 rows): as `cancel12`, with integer columns.
    static func cancelmip187() -> CompiledLP {
        let entries: [(Int, Int, Double)] = [(0, 0, 0x1.3dc46b5p+35), (1, 0, 0x1.89a10bp+31), (2, 0, 0x1.38d78p+19), (3, 0, 0x1.3c77ap+22), (4, 0, 0x1.9123a68p+34), (0, 1, -0x1.76841411f5a25p+45), (1, 1, -0x1.cfecf256b6118p+41), (2, 1, -0x1.70b5fbf7e7eaap+29), (3, 1, -0x1.74fbda49c52f8p+32), (4, 1, -0x1.d8c6e774d8a23p+44), (0, 2, 0x1.19557cp+26), (1, 2, 0x1.d953ep+22), (2, 2, 0x1.22080cp+26), (4, 2, 0x1.9b7edd7p+35), (5, 2, 0x1.b86ep+18), (0, 3, -0x1.5d6ccc634f017p+32), (1, 3, -0x1.25f1835971efp+29), (2, 3, -0x1.683a4120aa185p+32), (4, 3, -0x1.ff16ee7a29cfap+41), (5, 3, -0x1.1183661f5d1d1p+25), (0, 4, 0x1.18d981b8p+36), (3, 4, 0x1.d3009ccp+33), (5, 4, 0x1.0f4d2p+23), (0, 5, -0x1.0b84c40952b34p+37), (3, 5, -0x1.bcd5d6a108e32p+34), (5, 5, -0x1.026c692673bfap+24), (1, 6, 0x1.1eb851eb851ecp-3), (4, 6, 0x1.1dc28f5c28f5cp+3), (1, 7, 0x1.c3d70a3d70a3dp+1), (2, 7, 0x1.bd70a3d70a3d7p+1), (3, 7, -0x1.35c28f5c28f5cp+2)]
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 6, cols: 8, entries.map { (row: $0.0, col: $0.1, value: $0.2) }),
            c: [0x1.8d4fdf3b645a2p-1, -0x1.d1eb851eb851fp-1, -0x1.5ae147ae147aep+0, 0x1.c353f7ced9168p+1, 0x1.e5604189374bcp-1, 0x1.c189374bc6a7fp-1, -0x1.ddb22d0e56042p+0, 0x1.422d0e5604189p+1],
            xl: [0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0],
            xu: [0x1.92fb15b573eabp+5, 0x1.a5e9d4449052dp-4, 0x1.42aecbfb15b57p+6, 0x1.99d4738a3b57cp-1, 0x1.c0ea7ef9db22dp+6, 0x1.d568a71de69adp+6, 0x1p+1, 0x1.4p+2],
            rl: [-0x1.6589374bc6a8p-4, 0x1.251eae2e147aep+2, -.infinity, -0x1.3cce8f5c28f5cp+2, 0x1.41b3a5e353f7cp+2, 0x1.3b851e8p+2],
            ru: [.infinity, .infinity, 0x1.051eb7ae147aep+0, -0x1.3cce8f5c28f5cp+2, .infinity, 0x1.3b851e8p+2],
            integerColumns: [6, 7])
    }

    /// The largest amount by which a row's activity at `x` is outside a side, the row, and the
    /// limit of §13.4 for that side, 1e-6 * max(1, |side|). The activity is the compensated sum.
    static func worstRow(_ lp: CompiledLP, _ x: [Double]) -> (miss: Double, row: Int, limit: Double) {
        var worst = (miss: 0.0, row: -1, limit: 1e-6)
        guard x.count == lp.n else { return (.infinity, -1, 0) }
        let activity = lp.compensatedRowActivity(at: x)
        for i in 0..<lp.m {
            for (side, miss) in [(lp.rl[i], lp.rl[i] - activity[i]), (lp.ru[i], activity[i] - lp.ru[i])]
            where side.isFinite && miss / (1e-6 * max(1, abs(side))) > worst.miss / worst.limit {
                worst = (miss, i, 1e-6 * max(1, abs(side)))
            }
        }
        return worst
    }

    /// The generator of the family `lpwide` of the step review and of the repair (3 to 10
    /// columns, 2 to 8 rows, sides of 1e-3 to 1e9 through a known point), word for word.
    struct Draws {
        var s: UInt64
        init(_ s: UInt64) { self.s = s &* 0x9E37_79B9_7F4A_7C15 ^ 0x1234_5678 }
        mutating func u() -> Double {
            s &+= 0x9E37_79B9_7F4A_7C15
            var z = s
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((z ^ (z >> 31)) >> 11) * 0x1p-53
        }
        mutating func i(_ a: Int, _ b: Int) -> Int { a + Int(u() * Double(b - a + 1)) }
        mutating func dec(_ a: Double, _ b: Double, _ digits: Int) -> Double {
            let v = a + (b - a) * u(); return Double(String(format: "%.\(digits)f", v))!
        }
        mutating func pow(_ a: Int, _ b: Int) -> Double { Foundation.pow(10, Double(i(a, b))) }
    }

    static func lpwide(_ k: Int) -> CompiledLP {
        var r = Draws(UInt64(k) &+ 7_000_000)
        let n = r.i(3, 10), m = r.i(2, 8)
        var x0 = [Double](), xu = [Double]()
        for _ in 0..<n {
            let s = r.pow(-2, 3); let u = s * r.dec(0.5, 2, 7); xu.append(u); x0.append(u * (r.u() < 0.3 ? 1 : r.dec(0, 1, 3)))
        }
        var rows = [(entries: [(Int, Double)], lower: Double, upper: Double)]()
        for _ in 0..<m {
            var e = [(Int, Double)](); var act = 0.0
            for j in 0..<n where r.u() < 0.5 { let v = r.dec(-9, 9, 4) * r.pow(-3, 4); if v != 0 { e.append((j, v)); act += v * x0[j] } }
            if e.isEmpty { continue }
            let q = r.u(), slack = r.u() < 0.6 ? 0 : abs(act) * r.u()
            if q < 0.3 { rows.append((e, act, act)) } else if q < 0.65 { rows.append((e, act - slack, inf)) } else { rows.append((e, -inf, act + slack)) }
        }
        if rows.isEmpty { rows = [([(0, 1.0)], -inf, xu[0])] }
        let c = (0..<n).map { _ in r.dec(-5, 5, 3) }
        let triplets = rows.enumerated().flatMap { i, row in row.entries.map { (row: i, col: $0.0, value: $0.1) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: n, triplets), c: c, xl: .init(repeating: 0, count: n), xu: xu,
            rl: rows.map(\.lower), ru: rows.map(\.upper))
    }

    /// The repair's barely infeasible LP: model `k` of `lpwide` with the lower side of its first
    /// row moved above the largest activity the other rows and the bounds allow, by `part` of
    /// max(1, |that activity|). `nil` where that largest activity has no optimum.
    static func narrow(_ k: Int, part: Double) async throws -> CompiledLP? {
        let lp = lpwide(k)
        var c = [Double](repeating: 0, count: lp.n)
        for j in 0..<lp.n { for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] where lp.a.rowIndex[p] == 0 { c[j] = -lp.a.values[p] } }
        var (rl, ru) = (lp.rl, lp.ru)
        (rl[0], ru[0]) = (-.infinity, .infinity)
        let most = try await Simplex(.dual).solve(CompiledLP(a: lp.a, c: c, xl: lp.xl, xu: lp.xu, rl: rl, ru: ru))
        guard most.status == .optimal, let v = most.objectiveValue.map({ -$0 }) else { return nil }
        rl[0] = v + part * max(1, abs(v))
        return CompiledLP(a: lp.a, c: lp.c, xl: lp.xl, xu: lp.xu, rl: rl, ru: ru)
    }
}

@Suite struct ReviewDEF04GroupFindingTests {
    /// Finding 1 (critical by the group brief's grade: an answer leaves the search as `.optimal`
    /// whose point the independent checker rejects). The final check passes a point that
    /// `IncumbentRule.admits` passes, and that rule allows a row 2.2e-12 times the sum of the
    /// sizes of its terms; §13.4 allows 1e-6 * max(1, |side|). Where a row's terms are more than
    /// 4.5e5 times its side the first is the wider one. Here: row 2 of a 9-column LP, missed by
    /// 5.74 against a limit of 6.7e-6 (`Simplex(.primal)`: 2.9e-5). In the review's run 770 of
    /// 3,107 answers on the two families with such rows were rejected by `check_solution.py`.
    @Test func anOptimumOfAnLPWhoseTermsCancelIsWithinTheCheckersLimitOnEveryRow() async throws {
        let lp = ReviewDEF04Models.cancel12()
        let answer = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
        let worst = ReviewDEF04Models.worstRow(lp, answer.primal ?? [])
        #expect(
            answer.status != .optimal || worst.miss <= worst.limit,
            "\(answer.status): row \(worst.row) is missed by \(worst.miss), the checker's limit is \(worst.limit)")
    }

    /// Finding 1, the tree's side: the incumbent of a mixed model (8 columns, 2 of them integer)
    /// leaves the search as `.optimal` with row 0 missed by 1.015 against a limit of 1e-6.
    /// `Automatic()` returns the same point.
    @Test func anOptimumOfAMixedModelWhoseTermsCancelIsWithinTheCheckersLimitOnEveryRow() async throws {
        let lp = ReviewDEF04Models.cancelmip187()
        let answer = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
        let worst = ReviewDEF04Models.worstRow(lp, answer.primal ?? [])
        #expect(
            answer.status != .optimal || worst.miss <= worst.limit,
            "\(answer.status): row \(worst.row) is missed by \(worst.miss), the checker's limit is \(worst.limit)")
    }

    /// Finding 1, what a repair could use (medium on its own): on the LP of the first test the
    /// engine alone, `Simplex(.dual)`, returns a point that misses the row by 2.9e-5, and the
    /// search with the same engine one that misses it by 5.74. The pure-LP path solves the
    /// problem whole only when the final check refuses the root's point, and the check does not
    /// refuse this one.
    @Test func theSearchOfAPureLPReturnsAPointAboutAsCloseAsItsEngineAlone() async throws {
        let lp = ReviewDEF04Models.cancel12()
        let search = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
        let alone = try await Simplex(.dual).solve(lp)
        let ofSearch = ReviewDEF04Models.worstRow(lp, search.primal ?? []).miss
        let ofEngine = ReviewDEF04Models.worstRow(lp, alone.primal ?? []).miss
        #expect(ofSearch <= 1000 * ofEngine, "the search misses a row by \(ofSearch), its engine alone by \(ofEngine)")
    }
}

@Suite struct ReviewDEF04GroupConfirmationTests {
    /// The rule of §13.4 as `FinalCheck.isAcceptedByTheChecker` has it, at the places the Lean
    /// file's hypotheses name: a side of 0 (the limit is 1e-6, absolute), a side of 1e9 (1e3),
    /// both sides, a bound, an integer column, and what is not a point at all.
    @Test func theCheckersRuleInThePackageIsTheCheckersAtItsEdges() {
        func lp(_ lower: Double, _ upper: Double, integer: Bool = false) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)]),
                c: [1, 1], xl: [-2e9, 0], xu: [2e9, 5], rl: [lower], ru: [upper], integerColumns: integer ? [1] : [])
        }
        func accepted(_ x: [Double], _ lp: CompiledLP) -> Bool { FinalCheck.isAcceptedByTheChecker(x, on: lp) }
        // A side of 0: max(1, 0) = 1.
        #expect(accepted([9e-7, 0], lp(-inf, 0)))
        #expect(!accepted([1.1e-6, 0], lp(-inf, 0)))
        #expect(accepted([-9e-7, 0], lp(0, inf)))
        #expect(!accepted([-1.1e-6, 0], lp(0, inf)))
        // A side of 1e9: the limit is 1e3.
        #expect(accepted([1e9 + 999, 0], lp(-inf, 1e9)))
        #expect(!accepted([1e9 + 1001, 0], lp(-inf, 1e9)))
        #expect(accepted([-1e9 - 999, 0], lp(-1e9, inf)))
        #expect(!accepted([-1e9 - 1001, 0], lp(-1e9, inf)))
        // A bound: of column 1, 5 (the limit is 5e-6) and 0 (1e-6).
        #expect(accepted([0, 5 + 4.9e-6], lp(-inf, inf)))
        #expect(!accepted([0, 5 + 5.1e-6], lp(-inf, inf)))
        #expect(accepted([0, -9e-7], lp(-inf, inf)))
        #expect(!accepted([0, -1.1e-6], lp(-inf, inf)))
        // An integer column: 1e-6 from a whole number.
        #expect(accepted([0, 3 - 9e-7], lp(-inf, inf, integer: true)))
        #expect(!accepted([0, 3 - 1.1e-6], lp(-inf, inf, integer: true)))
        // No point: another length, a value that is not finite.
        #expect(!accepted([0], lp(-inf, inf)))
        #expect(!accepted([.nan, 0], lp(-inf, inf)))
        #expect(!accepted([.infinity, 0], lp(-inf, inf)))
        #expect(!accepted([-.infinity, 0], lp(-inf, 0)))
    }

    /// Item 2 (d) of the brief: "infeasible" from the solve of the whole problem. Of the repair's
    /// 2,400 solves of barely infeasible LPs, these 14 end as "infeasible" after the root's
    /// point was refused and the problem solved whole. On each the engine alone says the same,
    /// and the refused point of the root is no point of the problem by the checker's rule (HiGHS
    /// 1.16.1 says Infeasible on all four models; the review's report has the run). No right
    /// answer is replaced there.
    @Test(arguments: 0..<14)
    func infeasibleFromTheWholeSolveReplacesNoPointOfTheProblem(index: Int) async throws {
        let cases: [(k: Int, part: Double, primal: Bool)] = [
            (54, 0.5e-6, true), (54, 0.5e-6, false), (54, 1.5e-6, true), (54, 1.5e-6, false), (94, 0.5e-6, false),
            (94, 1.5e-6, false), (277, 0.5e-6, true), (277, 0.5e-6, false), (277, 1.5e-6, true), (277, 1.5e-6, false),
            (277, 1e-5, true), (277, 1e-5, false), (287, 0.5e-6, false), (287, 1.5e-6, false),
        ]
        let (k, part, primal) = cases[index]
        let engine = primal ? Simplex(.primal) : Simplex(.dual)
        let made = try await ReviewDEF04Models.narrow(k, part: part)
        let lp = try #require(made)
        let search = try await BranchAndBound(engine: engine, deterministic: true).solve(lp)
        #expect(search.status == .infeasible, "\(search.status)")
        #expect(try await engine.solve(lp).status == .infeasible)
        // The first answer: the root's point on the copy the bounds-only presolve makes.
        let copy = Presolve.run(lp, tolerances: engine.searchTolerances, mode: .boundsOnly).reduced
        var worker = engine.makeWorker(lp: copy, context: SolveContext()), gate = WorkGate(deadline: .after(seconds: nil))
        let root = try await engine.solveRoot(&worker, gate: &gate)
        // Re-read on 2026-12-24 (specification v0.2 §13.17, item 92). Before: all 14 took the way
        // of the whole solve, with its warning, after a root point that was refused. Since rule M1
        // gives the engine an end moved out by what it is not known to, the root of model 94 with
        // the dual engine (cases 4 and 5) has no point on that copy: the same answer, "infeasible",
        // without the whole solve.
        let rootHasNoPoint = [4, 5].contains(index)
        #expect(search.warnings.contains(BranchAndBound<Simplex>.solvedWholeWarning) == !rootHasNoPoint, "\(search.warnings)")
        if rootHasNoPoint {
            guard case .infeasible = root.outcome else {
                Issue.record("the root ended otherwise than without a point: \(root.outcome)")
                return
            }
            return
        }
        guard case .optimal(_, let first, _) = root.outcome else {
            Issue.record("the root did not end with a point: \(root.outcome)")
            return
        }
        #expect(first.count == lp.n)
        #expect(!FinalCheck.isAcceptedByTheChecker(first, on: lp), "the refused point is one the checker accepts")
    }

    /// The whole solve is rare and counted: on a pure LP whose root point passes, the search
    /// runs one final check, solves nothing twice and says nothing of a second solve.
    @Test func aPureLPWhoseRootPointPassesIsSolvedOnce() async throws {
        let lp = ReviewDEF04Models.lpwide(0)
        let answer = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(answer.finalChecks == 1)
        #expect(!answer.warnings.contains(BranchAndBound<Simplex>.solvedWholeWarning))
        let worst = ReviewDEF04Models.worstRow(lp, answer.primal ?? [])
        #expect(worst.miss <= worst.limit, "row \(worst.row) is missed by \(worst.miss)")
    }
}
