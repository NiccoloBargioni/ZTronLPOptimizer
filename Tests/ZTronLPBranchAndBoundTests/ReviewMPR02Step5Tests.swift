// Review of step MPR-02.5 (specification v0.2 §7.7: the root analysis of a search with
// `presolve: .reduce`). Findings as bare failing tests, then confirmations of what was checked
// and found sound that the group's tests do not pin.
// Target: ZTronLPBranchAndBoundTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// A node engine of a user whose analysis is the package's plain `SolveRecord` (the simplest
/// choice the protocol leaves, the one the package's own test engines make): every LP is
/// solved by the dual simplex without presolve, and the root's record is kept as it came.
struct ReviewStep5RecordEngine: NodeLPStrategy {
    typealias State = Int
    struct Worker {
        let lp: CompiledLP
        var record: SolveRecord? = nil
    }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        try await Simplex(.dual, presolve: false).solve(problem, context: context).base
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker { Worker(lp: lp) }

    func answer(_ lp: CompiledLP) async throws -> (NodeLPResult<Int>, SolveRecord) {
        let analysis = try await Simplex(.dual, presolve: false).solve(lp)
        guard analysis.status == .optimal, let x = analysis.primal, let value = analysis.objectiveValue else {
            return (NodeLPResult(outcome: .infeasible, state: 0, iterations: analysis.iterations), analysis.base)
        }
        let internalObjective = lp.sense == .maximize ? -value : value
        return (
            NodeLPResult(
                outcome: .optimal(objective: internalObjective, x: x, reducedCosts: []), state: 0,
                iterations: analysis.iterations),
            analysis.base
        )
    }

    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> {
        let (result, record) = try await answer(w.lp)
        w.record = record
        return result
    }

    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> {
        try await answer(w.lp).0
    }

    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord {
        worker.record ?? SolveRecord(status: .noSolution(stoppedBy: .cancelled))
    }
}

enum ReviewStep5Models {
    static let inf = Double.infinity

    /// min x0 + 5·x1 + 2·x2, x0 + x1 + x2 ≥ 4, x0 and x2 integer in [0, 3], x1 fixed at 2 (a
    /// column in the middle that `.reduceMILP` removes). The relaxation of what is left has the
    /// integral optimum x0 = 2, x2 = 0: the search ends at its root. Optimum 12 at (2, 2, 0).
    static let middleColumnFixed = denseMIP(
        c: [1, 5, 2], rows: [[1, 1, 1]], rl: [4], ru: [inf], xl: [0, 2, 0], xu: [3, 2, 3], integer: [0, 2])

    /// min −x0 + 5·x1 − x2, x0 + x1 − x2 ≤ 3, −x0 + x2 ≤ 1, x0 and x2 continuous in [0, ∞), x1
    /// fixed at 2 in the middle. No integer column; no column improves by itself (each is held
    /// by a row), and the relaxation is unbounded along (1, 0, 1).
    static let unboundedWithMiddleColumnFixed = denseMIP(
        c: [-1, 5, -1], rows: [[1, 1, -1], [-1, 0, 1]], rl: [-inf, -inf], ru: [3, 1],
        xl: [0, 2, 0], xu: [inf, 2, inf], integer: [])
}

// MARK: - Findings

@Suite("Review MPR-02.5: findings")
struct ReviewMPR02Step5FindingTests {
    /// Finding A (medium). `ReducedRoot.expanded` rebuilds a `SimplexAnalysis` and an
    /// `InteriorPointAnalysis` and returns any other analysis as it is, and the doc comment of
    /// `BranchAndBoundAnalysis.root` says the analysis of another engine "cannot be rebuilt".
    /// An engine whose analysis is the package's `SolveRecord` can be: `ReducedRoot.expandedRecord`
    /// is the rebuilding. As built, with `.reduce`, such an engine's root keeps the reduced
    /// problem's 2 values in `root.primal` for a model of 3 columns (column 1 removed, so
    /// `primal[1]` is x2's value, not x1's) and the reduced problem's 1 dual, beside the warning
    /// that the analysis describes the presolved relaxation. Row MPR-02.5 asks for the point
    /// expanded and the duals `nil`. Red: 2 values against 3, 1 dual against nil.
    @Test func aRecordEnginesRootIsLeftInTheReducedShape() async throws {
        let lp = ReviewStep5Models.middleColumnFixed
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: .default)
        #expect(pre.reduced.n < lp.n, "the presolve removed no column: \(pre.reduced.n) of \(lp.n)")
        let reduced = try await BranchAndBound(
            engine: ReviewStep5RecordEngine(), heuristics: .none, presolve: .reduce, deterministic: true
        ).solve(lp)
        // The engine gives no checked bound, so the search proves nothing and ends
        // `.feasible(stoppedBy: .searchExhausted)`; its point is the optimum.
        #expect(reduced.status.hasSolution && reduced.primal == [2, 2, 0], "the search ends \(reduced.status) at \(String(describing: reduced.primal))")
        #expect(reduced.warnings.contains(ReducedRoot.warning), "warnings: \(reduced.warnings)")
        #expect(reduced.root.primal?.count == lp.n, "root.primal has \(String(describing: reduced.root.primal?.count)) values: \(String(describing: reduced.root.primal)); the model has \(lp.n) columns")
        #expect(reduced.root.dual == nil, "root.dual has \(String(describing: reduced.root.dual?.count)) values: \(String(describing: reduced.root.dual))")
    }

    /// Finding B (low). The doc comment of `Presolve.hasDualPostsolve`
    /// (`Sources/ZTronLPCore/Model/Presolve.swift`, line 473) says "nothing in the package
    /// reads it yet (the search of MPR-02 will)". After the group the search does not read it:
    /// `ReducedRoot` sets the duals, reduced costs and rays to `nil` unconditionally and names
    /// the flag only in doc comments. Red while the stale sentence is there; a rewording turns
    /// it green without changing the test.
    @Test func theDocOfHasDualPostsolveNoLongerPromisesTheSearchWillReadIt() throws {
        let package = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(
            contentsOf: package.appendingPathComponent("Sources/ZTronLPCore/Model/Presolve.swift"), encoding: .utf8)
        let fragment = "(the search of MPR-02 will)"
        #expect(!source.contains(fragment), "Presolve.swift still says \"\(fragment)\" of `hasDualPostsolve`, which the search does not read")
    }
}

// MARK: - Confirmations

@Suite("Review MPR-02.5: confirmations")
struct ReviewMPR02Step5ConfirmationTests {
    /// The root analysis of the search, rebuilt by hand: the node engine's root on the reduced
    /// problem, as `search` runs it, and its basis through `expandBasis(_:duals:primal:)` with
    /// the duals in minimization form. Row MPR-02.5 words `finalBasis` as "the reduced basis
    /// through `expandBasis`"; the group's test counts its basic columns only. Here the whole
    /// status vector and the expanded point must be those of the rebuilding, on the 50 models
    /// of the group (even seeds maximize) with both simplex methods. Counted: the roots where
    /// the duals change the expansion (a mutant that drops them or flips their sign shows there).
    @Test func finalBasisIsTheReducedRootBasisThroughExpandBasis() async throws {
        let tolerances = Simplex(.primal).searchTolerances
        var compared = 0, dualsMatter = 0, signMatters = 0
        for method in [Simplex.Method.primal, .dual] {
            let engine = Simplex(method)
            for seed in 0..<ReducedSearchTests.familyCount {
                let lp = ReducedSearchModels.small(seed)
                let search = BranchAndBound(engine: engine, presolve: .reduce, gap: ReducedSearchTests.gap, deterministic: true)
                let pre = search.rootPresolve(lp, tolerances: tolerances)
                guard case .reduced = pre.outcome else { continue }
                let analysis = try await search.solve(lp)
                // The root as `search` solves it.
                let nested = SolveContext().nested()
                var worker = engine.makeWorker(lp: pre.reduced, context: nested)
                var gate = WorkGate(deadline: Deadline.after(seconds: nil))
                let result = try await engine.solveRoot(&worker, gate: &gate)
                let root = engine.rootAnalysis(result, worker: worker)
                guard let y = root.dual, let x = root.primal else {
                    Issue.record("seed \(seed), \(method): the reduced root has no duals or point")
                    continue
                }
                let flip: Double = lp.sense == .maximize ? -1 : 1
                let expected = pre.expandBasis(root.basis, duals: y.map { flip * $0 }, primal: x)
                let withoutDuals = pre.expandBasis(root.basis, primal: x)
                let otherSign = pre.expandBasis(root.basis, duals: y.map { -flip * $0 }, primal: x)
                if withoutDuals.status != expected.status { dualsMatter += 1 }
                if otherSign.status != expected.status { signMatters += 1 }
                #expect(analysis.finalBasis?.status == expected.status, "seed \(seed), \(method): finalBasis \(String(describing: analysis.finalBasis?.status)), the reduced root's basis expanded \(expected.status)")
                #expect(analysis.root.primal == pre.expandPrimal(x), "seed \(seed), \(method): root.primal \(String(describing: analysis.root.primal)), the reduced root's point expanded \(pre.expandPrimal(x))")
                #expect(analysis.root.objectiveValue == root.objectiveValue, "seed \(seed), \(method): root objective \(String(describing: analysis.root.objectiveValue)) against \(String(describing: root.objectiveValue))")
                compared += 1
            }
        }
        print("ReviewMPR02Step5 finalBasisIsTheReducedRootBasisThroughExpandBasis: \(compared) roots compared; the duals change the expansion on \(dualsMatter), their sign on \(signMatters)")
        #expect(compared > 0)
    }

    /// A forcing row whose dual the expansion needs (rule P3; rule M1 switched off so that it
    /// is P3 and not a bound that fixes the two columns). min −2·x0 − 2.5·x1 + x2 + 2·x3,
    /// row F: x0 + x1 ≤ 0, row K: −x0 + x1 + x2 + x3 ≥ 2.5, every column in [0, 5], x2
    /// integer. F forces x0 = x1 = 0 and is removed; the reduced root has x2 = 2.5 and the dual
    /// 1 on K, so the reduced costs of x0 and x1 are −1 and −3.5: F's dual is −3.5, attained by
    /// x1, which is basic in the optimal basis of the model's relaxation, with F's logical
    /// nonbasic. Without the duals F's logical stays basic; with the duals of the other sign x0
    /// would attain (−3 against −1.5). Under minimization and under maximization (the costs
    /// negated), where the record's duals have the model's sense and `ReducedRoot` flips them:
    /// a mutant that drops the duals, or the flip, is shown here (on the group's 50 models the
    /// duals change no expansion).
    @Test func aForcingRowsDualDecidesTheExpandedBasis() async throws {
        let rules = Presolve.Options.Rules.all.subtracting(.boundTightening)
        let tolerances = Simplex(.primal).searchTolerances
        for sense in [ObjectiveSense.minimize, .maximize] {
            let sign: Double = sense == .maximize ? -1 : 1
            let lp = denseMIP(
                c: [-2, -2.5, 1, 2].map { sign * $0 }, rows: [[1, 1, 0, 0], [-1, 1, 1, 1]],
                rl: [-.infinity, 2.5], ru: [0, .infinity], xu: [5, 5, 5, 5], integer: [2], sense: sense)
            for engine in [Simplex(.primal), Simplex(.dual)] {
                let search = BranchAndBound(engine: engine, presolve: .reduce, deterministic: true, presolveRules: rules)
                let pre = search.rootPresolve(lp, tolerances: tolerances)
                #expect(pre.reduced.n == 2 && pre.reduced.m == 1, "\(sense): the presolve leaves \(pre.reduced.n) columns and \(pre.reduced.m) rows")
                let analysis = try await search.solve(lp)
                #expect(analysis.status == .optimal && abs((analysis.objectiveValue ?? .nan) - sign * 3) <= 1e-9, "\(sense), \(engine.method): \(analysis.status), \(String(describing: analysis.objectiveValue))")
                guard let basis = analysis.finalBasis, basis.status.count == lp.n + lp.m else {
                    Issue.record("\(sense), \(engine.method): finalBasis \(String(describing: analysis.finalBasis))")
                    continue
                }
                #expect(basis.status[1] == .basic && basis.status[0] == .atLower && basis.status[lp.n] != .basic, "\(sense), \(engine.method): finalBasis \(basis.status)")
                #expect(basis.basic.count == lp.m, "\(sense), \(engine.method): \(basis.basic)")
                // The rebuilding with the duals and without them, so that the test is seen to
                // tell the two apart.
                let nested = SolveContext().nested()
                var worker = engine.makeWorker(lp: pre.reduced, context: nested)
                var gate = WorkGate(deadline: Deadline.after(seconds: nil))
                let result = try await engine.solveRoot(&worker, gate: &gate)
                let root = engine.rootAnalysis(result, worker: worker)
                let x = root.primal ?? []
                #expect(pre.expandBasis(root.basis, primal: x).status != basis.status, "\(sense), \(engine.method): the duals change nothing")
                let otherSign = (root.dual ?? []).map { -sign * $0 }
                #expect(pre.expandBasis(root.basis, duals: otherSign, primal: x).status != basis.status, "\(sense), \(engine.method): the sign of the duals changes nothing")
            }
        }
    }

    /// A root that ends unbounded on a reduced problem: the rays of its simplex analysis are
    /// vectors of the reduced problem (2 columns here, of 3) and are `nil` in the answer, beside
    /// the duals; `.boundsOnly` keeps its ray of 3 values. Pins the `primalRay: nil, dualRay: nil`
    /// of `ReducedRoot.expandedSimplex`, which no test of the group reaches.
    @Test func anUnboundedRootKeepsNoRayOfTheReducedProblem() async throws {
        let lp = ReviewStep5Models.unboundedWithMiddleColumnFixed
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        #expect(pre.reduced.n == 2 && pre.unboundedColumn == nil, "presolve: \(pre.reduced.n) columns, unbounded column \(String(describing: pre.unboundedColumn))")
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        let reduced = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)
        #expect(plain.status == .unbounded && reduced.status == .unbounded, ".boundsOnly \(plain.status), .reduce \(reduced.status)")
        #expect(plain.root.primalRay?.count == lp.n, ".boundsOnly root ray \(String(describing: plain.root.primalRay))")
        #expect(reduced.root.primalRay == nil && reduced.root.dualRay == nil, ".reduce root rays \(String(describing: reduced.root.primalRay)), \(String(describing: reduced.root.dualRay))")
        #expect(reduced.root.dual == nil && reduced.root.reducedCosts == nil)
        if let point = reduced.root.primal { #expect(point.count == lp.n && point[1] == 2, "root.primal \(point)") }
        #expect(reduced.warnings.filter { $0 == ReducedRoot.warning }.count == 1, "warnings: \(reduced.warnings)")
    }

    /// A column removed in the middle: the root's point has the fixed value at index 1 and the
    /// reduced values at 0 and 2, under minimization and under maximization (the same model
    /// with the costs negated); its objective is the model's at that point, the constant 10 of
    /// the removed column included, and the basis has the model's shape.
    @Test func aColumnRemovedInTheMiddleKeepsItsPlace() async throws {
        let inf = Double.infinity
        for sense in [ObjectiveSense.minimize, .maximize] {
            let sign: Double = sense == .maximize ? -1 : 1
            let lp = denseMIP(
                c: [1, 5, 2].map { sign * $0 }, rows: [[1, 1, 1]], rl: [4], ru: [inf], xl: [0, 2, 0],
                xu: [3, 2, 3], integer: [0, 2], sense: sense)
            let analysis = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)
            #expect(analysis.status == .optimal && abs((analysis.objectiveValue ?? .nan) - sign * 12) <= 1e-9, "\(sense): \(analysis.status), \(String(describing: analysis.objectiveValue))")
            guard let point = analysis.root.primal else {
                Issue.record("\(sense): no root point")
                continue
            }
            #expect(point.count == 3 && point[1] == 2, "\(sense): root.primal \(point)")
            #expect(abs(lp.objective(at: point) - (analysis.root.objectiveValue ?? .nan)) <= 1e-9, "\(sense): \(lp.objective(at: point)) against \(String(describing: analysis.root.objectiveValue))")
            let basis = analysis.finalBasis
            #expect(basis?.status.count == lp.n + lp.m && basis?.basic.count == lp.m, "\(sense): finalBasis \(String(describing: basis))")
            #expect(basis?.status[1] == .fixed, "\(sense): the removed fixed column is \(String(describing: basis?.status[1]))")
        }
    }
}

