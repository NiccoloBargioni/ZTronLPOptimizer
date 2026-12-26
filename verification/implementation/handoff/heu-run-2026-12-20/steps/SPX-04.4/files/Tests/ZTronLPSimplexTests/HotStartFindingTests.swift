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
}
