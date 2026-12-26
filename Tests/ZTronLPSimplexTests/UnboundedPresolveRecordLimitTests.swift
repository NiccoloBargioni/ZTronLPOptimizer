import Testing
@testable import ZTronLPCore
@testable import ZTronLPSimplex

/// What `Simplex.provenPresolveRay` takes for a proof, and what it does not.
@Suite struct UnboundedPresolveRecordLimitTests {
    static let inf = Double.infinity
    static let tolerance = Tolerances.default.dualFeasibility

    /// Healthy. A record that falls by less than the dual tolerance for each unit of its ray is no
    /// proof, though its ray is exact, and the answer is the one of before: an empty column of the
    /// cost -1e-9 has the optimum 0 within the tolerances, alone and beside a rest.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aRecordWithinTheDualToleranceProvesNothing(_ method: Simplex.Method) async throws {
        for (name, lp, ray) in UnboundedClaimTests.thinFalls {
            let pre = Presolve.run(lp)
            #expect(pre.unboundedColumnRay() == ray && lp.wholeRay(near: ray) != nil, "\(name)")
            #expect(Simplex.provenPresolveRay(pre, on: lp, tolerance: Self.tolerance) == nil, "\(name)")
        }
        let beside = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 3, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)]),
            c: [1, 0, -1e-9], xl: [0, 0, 0], xu: [Self.inf, Self.inf, Self.inf], rl: [1], ru: [Self.inf])
        let pre = Presolve.run(beside)
        #expect(pre.unboundedColumn == 2 && beside.wholeRay(near: [0, 0, 1]) == [0, 0, 1])
        #expect(Simplex.provenPresolveRay(pre, on: beside, tolerance: Self.tolerance) == nil)
        let answer = try await Simplex(method).solve(beside)
        #expect(answer.status == .optimal && answer.objectiveValue == 0 && answer.warnings.contains(Simplex.refusedPresolveRay))
    }

    /// The floor is the dual tolerance for each unit of the largest entry: min 19.5·(x − y) − f·x
    /// with x = y, both >= 0, falls by f for each unit, beside terms of 39.
    @Test func theFloorOfAProofIsTheDualTolerance() {
        for (fall, proved) in [(0x1p-22, true), (0x1p-23, true), (0x1p-24, false), (0x1p-26, false)] {
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: -1.0)]),
                c: [19.5 - fall, -19.5], xl: [0, 0], xu: [Self.inf, Self.inf], rl: [0], ru: [0])
            let pre = Presolve.run(lp)
            #expect(pre.unboundedColumnRay() == [1, 1], "\(fall): \(String(describing: pre.unboundedColumnRay()))")
            #expect(!Simplex.presolveRayHolds(pre, on: lp, tolerance: Self.tolerance), "\(fall)")
            let ray = Simplex.provenPresolveRay(pre, on: lp, tolerance: Self.tolerance)
            #expect(ray == (proved ? [1, 1] : nil), "\(fall): \(String(describing: ray))")
        }
    }

    /// A record whose ray a bound stops proves nothing whatever it falls by, and one that the
    /// tolerance check passes comes back as it is.
    @Test func aRecordOfAWrongRayProvesNothing() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: -1.0)]),
            c: [-1, 0], xl: [0, 0], xu: [Self.inf, Self.inf], rl: [0], ru: [0])
        let pre = Presolve.run(lp)
        #expect(Simplex.provenPresolveRay(pre, on: lp, tolerance: Self.tolerance) == [1, 1])
        // The same record on a problem in which y ends at 5.
        let stopped = CompiledLP(a: lp.a, c: lp.c, xl: [0, 0], xu: [Self.inf, 5], rl: [0], ru: [0])
        #expect(Simplex.provenPresolveRay(pre, on: stopped, tolerance: Self.tolerance) == nil)
        #expect(Simplex.provenPresolveRay(Presolve.run(stopped), on: stopped, tolerance: Self.tolerance) == nil)
    }
}
