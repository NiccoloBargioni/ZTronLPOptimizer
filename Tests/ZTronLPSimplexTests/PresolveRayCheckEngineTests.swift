// Presolve's own "unbounded" goes through the ray check (specification v0.2 §4.1 as revised
// on 2026-12-12; repair B of group PRE-11, on finding G2 of the closing review of PRE-10).
// Before the simplex answers `unbounded` from the column presolve recorded as improving
// forever, the record's ray (`Presolve.unboundedColumnRay()`) is put to `CompiledLP.rayCheck`
// on the problem as given. Where it passes, the answer is `unbounded` with that ray, as
// before. Where it does not, the problem is solved again without presolve, that run's answer
// is the answer, and the warning `Simplex.refusedPresolveRay` says so.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct PresolveRayCheckEngineTests {
    /// A record whose ray passes is answered `unbounded` with that ray, and nothing is solved
    /// again.
    ///
    /// An empty column with a real cost: `min −x + y`, `y = 1`, x, y ≥ 0. The row is a
    /// singleton row and fixes y; x is in no row, falls by 1 for each unit and has no upper
    /// bound: presolve records column 0 with the direction +1 and settles the model. The ray
    /// is (1, 0): no row moves, no bound is crossed, the objective falls by 1 for each unit
    /// of its largest entry.
    ///
    /// A slack that moves with the column: `min −x`, `x − s = 0`, x, s ≥ 0. s is a slack
    /// (no cost, one row); without it the row is x ≥ 0, and x improves forever. On the
    /// problem as given s has to follow x to keep the equation: the ray is (1, 1), and the
    /// objective falls by 1 for each unit of its largest entry.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aRecordWhoseRayPassesIsAnsweredUnboundedWithThatRay(_ method: Simplex.Method) async throws {
        let models: [(name: String, lp: CompiledLP, ray: [Double])] = [
            ("an empty column", denseLP(c: [-1, 1], rows: [[0, 1]], rl: [1], ru: [1]), [1, 0]),
            ("a slack beside the column", denseLP(c: [-1, 0], rows: [[1, -1]], rl: [0], ru: [0]), [1, 1]),
        ]
        for (name, lp, ray) in models {
            let pre = Presolve.run(lp)
            #expect(pre.unboundedColumn == 0, "\(name): presolve records \(String(describing: pre.unboundedColumn))")
            #expect(Simplex.presolveRayHolds(pre, on: lp, tolerance: Tolerances.default.dualFeasibility), "\(name)")
            let answer = try await Simplex(method).solve(lp)
            #expect(answer.status == .unbounded, "\(name): \(answer.status)")
            #expect(answer.primalRay == ray, "\(name): \(String(describing: answer.primalRay))")
            #expect(lp.rayCheck(ray) == nil, "\(name)")
            #expect(!answer.warnings.contains(Simplex.refusedPresolveRay), "\(name): \(answer.warnings)")
        }
    }

    /// A record whose ray the check refuses: the answer is the one of the run without
    /// presolve, with the warning. The thin falls of `UnboundedClaimTests.thinFalls`:
    /// `min −c·x`, `−k·x + y = 0` (once as `≥ 0`), x, y ≥ 0. y is a slack, presolve settles the
    /// model and records x. The ray on the problem as given is (1, k), which is exact, and
    /// the objective falls by c/k for each unit of its largest entry: 1e-8, 1e-8 and 5e-8,
    /// below the dual feasibility tolerance of 1e-7, so the check refuses it. What the run
    /// without presolve answers is not stated here: it is that run's status, whatever it is
    /// (today a withdrawn claim, finding F1 of STB-01).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aRecordWhoseRayIsRefusedGetsTheAnswerOfTheRunWithoutPresolve(_ method: Simplex.Method) async throws {
        #expect(Tolerances.default.dualFeasibility == 1e-7)
        for (name, lp, ray) in UnboundedClaimTests.thinFalls {
            let pre = Presolve.run(lp)
            #expect(pre.unboundedColumn == 0, "\(name): presolve records \(String(describing: pre.unboundedColumn))")
            #expect(pre.unboundedColumnRay() == ray, "\(name): \(String(describing: pre.unboundedColumnRay()))")
            #expect(lp.rayCheck(ray) != nil, "\(name): the check accepts the thin ray")
            #expect(!Simplex.presolveRayHolds(pre, on: lp, tolerance: Tolerances.default.dualFeasibility), "\(name)")
            let plain = try await Simplex(method, presolve: false).solve(lp)
            let answer = try await Simplex(method).solve(lp)
            #expect(answer.status == plain.status, "\(name): \(answer.status), without presolve \(plain.status)")
            #expect(answer.primalRay == plain.primalRay, "\(name)")
            #expect(answer.warnings.contains(Simplex.refusedPresolveRay), "\(name): \(answer.warnings)")
            #expect(!plain.warnings.contains(Simplex.refusedPresolveRay), "\(name)")
            if answer.status == .unbounded, let returned = answer.primalRay {
                #expect(lp.rayCheck(returned) == nil, "\(name): \(returned)")
            }
        }
    }

    /// No record, no second solve: the warning is absent.
    ///
    /// `min x + y`, `x + y ≥ 1`, x, y ≥ 0 has the optimum 1 (the row holds with equality, and
    /// each unit of either column costs 1).
    ///
    /// `min −x − y`, `x − y ≤ 1`, `−x + y ≤ 1`, x, y ≥ 0 is unbounded along (1, 1), which
    /// leaves both rows where they are and falls by 2. Each column is held by one row
    /// against the way its cost sends it, and neither is a slack (both have a cost), so
    /// presolve records nothing: the "unbounded" is the engine's own, with the engine's ray.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func withoutARecordNothingIsSolvedAgain(_ method: Simplex.Method) async throws {
        let bounded = denseLP(c: [1, 1], rows: [[1, 1]], rl: [1], ru: [inf])
        #expect(Presolve.run(bounded).unboundedColumn == nil)
        let optimal = try await Simplex(method).solve(bounded)
        #expect(optimal.status == .optimal && optimal.objectiveValue == 1, "\(optimal.status)")
        #expect(!optimal.warnings.contains(Simplex.refusedPresolveRay))

        let open = denseLP(c: [-1, -1], rows: [[1, -1], [-1, 1]], rl: [-inf, -inf], ru: [1, 1])
        #expect(Presolve.run(open).unboundedColumn == nil)
        let unbounded = try await Simplex(method).solve(open)
        #expect(unbounded.status == .unbounded, "\(unbounded.status)")
        let ray = try #require(unbounded.primalRay)
        #expect(open.rayCheck(ray) == nil, "\(ray)")
        #expect(!unbounded.warnings.contains(Simplex.refusedPresolveRay))
    }
}
