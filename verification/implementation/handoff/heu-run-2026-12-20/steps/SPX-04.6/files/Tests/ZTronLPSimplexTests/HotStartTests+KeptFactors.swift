import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// A conclusion on kept factors (specification v0.2 §5.11): the measure of the factorization
/// the engine holds, and the two ways a method concludes after it has pivoted.
extension HotStartTests {
    // MARK: - The solve error of the kept factors

    /// Twenty relaxations of different sizes; the last two have more than 100 rows, so that
    /// the measure takes its 50 entries.
    private static func keptFactorsModel(_ index: Int) -> CompiledLP {
        let seed = UInt64(100 + index)
        if index >= 18 {
            return InstanceGenerator.randomMILP(rows: 104 + index, columns: 180, seed: seed, upper: 3)
        }
        return InstanceGenerator.randomMILP(rows: 6 + index, columns: 12 + 2 * index, seed: seed, upper: 3)
    }

    /// An engine that has solved `lp` with `method`, and holds the basis its run ended on.
    private static func keptFactorsEngine(_ lp: CompiledLP, method: Simplex.Method) async throws -> SimplexEngine {
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        _ = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        return engine
    }

    /// Right after a factorization the solve error is at rounding level: twenty bases, the
    /// ones twenty solved relaxations end on.
    @Test func theSolveErrorOfAFreshFactorizationIsSmall() async throws {
        var measured = 0
        for index in 0..<20 {
            let lp = Self.keptFactorsModel(index)
            var engine = try await Self.keptFactorsEngine(lp, method: index % 2 == 0 ? .dual : .primal)
            try engine.refactorize()
            let updates = engine.factor.updatesSinceRefactor
            #expect(updates == 0)
            let error = engine.factorSolveError()
            #expect(error >= 0 && error <= 1e-10, "basis \(index), \(lp.m) rows: a solve error of \(error)")
            measured += 1
        }
        #expect(measured == 20)
    }

    /// The measure sees factors that were built from another basis: with `head` naming the
    /// all-logical basis over the factors of the basis a solved relaxation ended on, which has
    /// structural columns, the solve error is above 1e-8; with `head` as it was it is small
    /// again. The same twenty bases. (One wrong column is another matter: the measure is a
    /// sample, and `HotStartFindingTests` holds what it misses.)
    @Test func theSolveErrorSeesFactorsOfAnotherBasis() async throws {
        var measured = 0
        for index in 0..<20 {
            let lp = Self.keptFactorsModel(index)
            var engine = try await Self.keptFactorsEngine(lp, method: index % 2 == 0 ? .dual : .primal)
            try engine.refactorize()
            let was = engine.head
            let structural = was.filter { Int($0) < lp.n }.count
            #expect(structural > 0, "basis \(index) is the all-logical one")
            engine.head = (0..<lp.m).map { Int32(lp.n + $0) }
            let error = engine.factorSolveError()
            #expect(error > 1e-8, "basis \(index), \(structural) structural columns of \(lp.m): a solve error of \(error)")
            engine.head = was
            let restored = engine.factorSolveError()
            #expect(restored <= 1e-10, "basis \(index): \(restored) with `head` as it was")
            measured += 1
        }
        #expect(measured == 20)
    }

    /// Measuring changes nothing of the engine: every array an iteration reads is the same
    /// bit for bit before and after, the measure gives the same number at every call, and a
    /// child solved after a measure is the child solved without it, to the last bit.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func measuringTheSolveErrorLeavesTheEngineAsItWas(_ method: Simplex.Method) async throws {
        let lp = Self.keptFactorsModel(7)
        /// What an iteration reads, as bits.
        func state(_ engine: borrowing SimplexEngine) -> [[UInt64]] {
            [
                engine.x.map(\.bitPattern), engine.y.map(\.bitPattern), engine.d.map(\.bitPattern),
                engine.dse.map(\.bitPattern), engine.devex.map(\.bitPattern), engine.work.map(\.bitPattern),
                engine.alpha.map(\.bitPattern), engine.rho.map(\.bitPattern), engine.tau.map(\.bitPattern),
                engine.rowAlpha.map(\.bitPattern), engine.cost.map(\.bitPattern),
                engine.lower.map(\.bitPattern), engine.upper.map(\.bitPattern),
                engine.head.map { UInt64($0) }, engine.pos.map { UInt64(bitPattern: Int64($0)) },
                [engine.rng, engine.basisHash, UInt64(engine.iterations), UInt64(engine.refactorizations),
                 UInt64(engine.factor.updatesSinceRefactor), engine.hasFactor ? 1 : 0],
            ]
        }
        var engine = try await Self.keptFactorsEngine(lp, method: method)
        var twin = try await Self.keptFactorsEngine(lp, method: method)
        let statuses = engine.status
        let before = state(engine)
        let first = engine.factorSolveError()
        let second = engine.factorSolveError()
        #expect(first.bitPattern == second.bitPattern)
        #expect(first.isFinite)
        #expect(state(engine) == before)
        #expect(engine.status == statuses)

        // The same child on both engines; only one of them was measured.
        var gate = WorkGate(deadline: .none)
        let parent = Basis(status: engine.status, basic: engine.head)
        let column = (0..<lp.n).first { engine.pos[$0] >= 0 } ?? 0
        let change = BoundChange(column: Int32(column), lower: lp.xl[column], upper: engine.x[column].rounded(.down))
        let measuredRun = try await engine.run(
            method: method, warmStart: .incremental(parent: parent, changes: [change]), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        let plainRun = try await twin.run(
            method: method, warmStart: .incremental(parent: parent, changes: [change]), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        #expect(measuredRun.status == plainRun.status)
        #expect(measuredRun.iterations == plainRun.iterations)
        #expect(measuredRun.objective.bitPattern == plainRun.objective.bitPattern)
        #expect(measuredRun.x.map(\.bitPattern) == plainRun.x.map(\.bitPattern))
        #expect(measuredRun.basis == plainRun.basis)
        #expect(state(engine) == state(twin))
    }
}
