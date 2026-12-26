import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// What was found beside the node hot start (specification v0.2 §5.11): each test asserts what
/// should hold and fails on the code as it stands.
@Suite struct HotStartFindingTests {
    /// Seen in `loadBasis` (`Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, line 117): an
    /// engine that holds a factorization takes a basis for its own when `basis.basic == head`
    /// and does not read which columns `basis.status` marks basic. Input: the relaxation of
    /// `randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)`, solved once with the dual
    /// method; then a basis with the statuses of the all-logical basis and `basic` left as the
    /// list the run returned. The engine without a factorization loads the all-logical basis
    /// from it (the statuses decide there, lines 127 to 150); the engine that has just run keeps
    /// its own basic columns, and `holdsBasicSet(of:)` says of the same value that the engine
    /// does not hold it.
    @Test func aLoadedBasisHasTheBasicColumnsItsStatusesMark() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)
        var engine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let asked = Basis(status: Basis.allLogical(for: lp).status, basic: root.basis.basic)
        let marked = asked.status.map { $0 == .basic }

        var fresh = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
        fresh.prepare(.basis(asked))
        let loadedWithoutFactors = fresh.basis.status.map { $0 == .basic }
        #expect(loadedWithoutFactors == marked)

        engine.prepare(.basis(asked))
        let loadedWithFactors = engine.basis.status.map { $0 == .basic }
        #expect(loadedWithFactors == marked)
    }

    /// Seen in the loops of both methods (`Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`,
    /// lines 469 to 474; `SimplexEngine+Primal.swift`, lines 793 to 796 and 844 to 847): a run
    /// whose factorization carries updates builds it afresh before it concludes, so a node
    /// that starts on the factorization its parent left and pivots still builds one, at its
    /// end. Input: the relaxation of `randomMILP(rows: 20, columns: 40, seed: 3, upper: 3)`,
    /// the root and ten successive children, each from the outcome before it with the first
    /// fractional column branched down. All ten children start hot and each builds exactly
    /// one factorization: 12 over the root and its children in 64 iterations with the dual
    /// method, 12 in 111 with the primal, where the interval is 100 and row SPX-04.5 allows
    /// 1 + iterations / interval, that is 1 and 2 (§5.11 is headed "Node LPs without a
    /// refactorization"; the measure of §11.1 for X-01 is fewer than 0.2 refactorizations per
    /// node).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aPlungeBuildsOneFactorizationAndOnePerIntervalOfItsIterations(_ method: Simplex.Method) async throws {
        let lp = InstanceGenerator.randomMILP(rows: 20, columns: 40, seed: 3, upper: 3)
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var outcome = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        var iterations = outcome.iterations
        var refactorizations = outcome.refactorizations
        var changes: [BoundChange] = []
        for _ in 0..<10 {
            let x = outcome.x
            guard let column = (0..<lp.n).first(where: { Swift.abs(x[$0] - x[$0].rounded()) > 1e-6 }) else { break }
            changes.append(BoundChange(column: Int32(column), lower: lp.xl[column], upper: x[column].rounded(.down)))
            outcome = try await engine.run(
                method: method, warmStart: .incremental(parent: outcome.basis, changes: changes), cutoff: nil,
                iterationLimit: 10_000, gate: &gate)
            iterations += outcome.iterations
            refactorizations += outcome.refactorizations
        }
        #expect(engine.hotStarts == 10)
        #expect(engine.coldStarts == 0)
        let interval =
            (engine.factor as? DenseLUBasis)?.refactorInterval ?? (engine.factor as? SparseQRBasis)?.refactorInterval ?? 1
        #expect(
            refactorizations <= 1 + iterations / interval,
            "\(refactorizations) factorizations over the root and its children in \(iterations) iterations, interval \(interval)")
    }
}
