import Testing
@testable import ZTronLPCore
@testable import ZTronLPSimplex

/// Repair of group DEF-01, finding I, second part: presolve's record of a column that improves
/// forever, on a problem on which no engine says anything (specification v0.2 §4.1). The primal
/// simplex ends so on `supportcase35`: `.optimal` with -76800, within every tolerance, after a record
/// whose ray was refused.
@Suite struct UnboundedPresolveRecordTests {
    /// The loop closed to two columns: min -19.5·x1 + q·x2 + x3 with x1 = x2 and 1e8·x2 + x3 >= 0,
    /// x >= 0 and q = 19.5 - 3·2^-22, falls for ever along (1, 1, 0) by 7.2e-7 for each unit. The
    /// reduced cost of x2 is that fall beside terms of 39, which the measure allows 3.9e-6, and in
    /// the scaled problem less than 1e-7. HiGHS 1.16.1 answers "unbounded" by each of its methods.
    static let pair = CompiledLP(
        a: SparseCSC.fromTriplets(
            rows: 2, cols: 3, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: -1), (row: 1, col: 1, value: 1e8), (row: 1, col: 2, value: 1)]),
        c: [-19.5, 19.5 - 3 * 0x1p-22, 1], xl: [0, 0, 0], xu: [.infinity, .infinity, .infinity], rl: [0, 0], ru: [0, .infinity])

    /// The loop of `UnboundedAfterRefusedRayTests` with the costs of the instance: min -19.5·x1 +
    /// q·(x2 + x3 + x4) + x6 with x1 = x2 = x3 = x4 = 1 + x5, x >= 0 and q = 6.5 - 2^-22. It falls for
    /// ever along (1, 1, 1, 1, 1, 0), by 3·2^-22 = 7.2e-7 for each unit. The row 1e6·x5 + x6 >= 0 holds
    /// everywhere; scaled, it makes x5 a column whose reduced cost is about 2e-8.
    ///
    /// `besideARest`: with two more columns in three rows that presolve keeps (min u + 2v with
    /// u + v >= 1, u - v >= -1 and u + 2v <= 4, optimum 1), so that an engine runs before the record is
    /// read.
    static func scaledLoop(besideARest: Bool) -> CompiledLP {
        let inf = Double.infinity
        let q = 6.5 - 0x1p-22
        var entries: [(row: Int, col: Int, value: Double)] = [
            (0, 0, 1), (0, 3, -1), (1, 1, 1), (1, 4, -1), (2, 1, -1), (2, 2, 1), (3, 2, -1), (3, 3, 1),
            (4, 4, 1e6), (4, 5, 1),
        ]
        var c = [-19.5, q, q, q, 0, 1]
        var rl = [0.0, 1, 0, 0, 0]
        var ru = [0, 1, 0, 0, inf]
        if besideARest {
            entries += [(5, 6, 1), (5, 7, 1), (6, 6, 1), (6, 7, -1), (7, 6, 1), (7, 7, 2)]
            c += [1, 2]
            rl += [1, -1, -inf]
            ru += [inf, inf, 4]
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rl.count, cols: c.count, entries), c: c,
            xl: [Double](repeating: 0, count: c.count), xu: [Double](repeating: inf, count: c.count), rl: rl, ru: ru)
    }

    /// The defect. No engine sees the fall of `pair`: with the record refused both methods answered
    /// `.optimal` with 0, clean by every measure, as they do without presolve
    /// (`CertifiedPostsolveRepairFindingTests.withoutPresolveAFallNoEngineSeesIsNoOptimum`).
    @Test(arguments: [Simplex.Method.primal, .dual]) func aFallNoEngineSeesIsAnsweredUnbounded(_ method: Simplex.Method) async throws {
        let lp = Self.pair
        #expect(lp.rayCheck([1, 1, 0], tolerance: 0) == nil)
        #expect(Presolve.run(lp).unboundedColumn != nil, "presolve records no column")
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .unbounded, "\(answer.status), \(String(describing: answer.objectiveValue))")
        #expect(answer.primalRay == [1, 1, 0], "\(String(describing: answer.primalRay))")
        #expect(!answer.warnings.contains(Simplex.refusedPresolveRay), "\(answer.warnings)")
    }

    /// The record is the proof, alone and beside a rest that an engine has to solve first. (Refused,
    /// it cost a second solve without presolve, whose own claim was then proved.)
    @Test(arguments: [Simplex.Method.primal, .dual], [false, true])
    func aRecordedFallIsProvedInWholeNumbers(_ method: Simplex.Method, besideARest: Bool) async throws {
        let lp = Self.scaledLoop(besideARest: besideARest)
        let ray = [1.0, 1, 1, 1, 1, 0] + (besideARest ? [0, 0] : [])
        #expect(lp.rayCheck(ray, tolerance: 0) == nil)
        let pre = Presolve.run(lp)
        #expect(pre.unboundedColumn != nil, "presolve records no column")
        #expect((pre.reduced.n > 0) == besideARest, "\(pre.reduced.m)x\(pre.reduced.n) left")
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .unbounded, "\(answer.status), \(String(describing: answer.objectiveValue))")
        #expect(answer.primalRay == ray, "\(String(describing: answer.primalRay))")
        #expect(answer.objectiveValue == nil && answer.dual == nil)
        #expect(!answer.warnings.contains(Simplex.refusedPresolveRay), "\(answer.warnings)")
        let point = try #require(answer.primal)
        let missed = lp.maxViolation(at: point)
        #expect(missed.bounds <= 1e-6 && missed.rows <= 1e-6, "\(point)")
    }
}
