import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// PROBE (not the final file): prints what the findings of group TRE-01 rest on.
@Suite struct NodePropagationFindingTests {
    static let inf = Double.infinity

    /// The primal simplex of the default search, with the bounds of continuous columns taken
    /// out of every node LP's change list.
    struct WithoutContinuousBounds: NodeLPStrategy {
        typealias State = Basis
        typealias Worker = SimplexEngine

        let inner = Simplex(.primal)
        let isInteger: [Bool]
        let drop: Bool

        func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
            try await inner.solve(problem, context: context)
        }

        func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
            inner.makeWorker(lp: lp, context: context)
        }

        func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
            try await inner.solveRoot(&w, gate: &gate)
        }

        func solveNode(
            _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
            gate: inout WorkGate
        ) async throws -> NodeLPResult<Basis> {
            let kept = drop ? changes.filter { isInteger[Int($0.column)] } : changes
            return try await inner.solveNode(
                &w, changes: kept, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
        }

        func probe(
            _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
        ) async throws -> Double? {
            try await inner.probe(&w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
        }

        func countedProbe(
            _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
        ) async throws -> ProbeResult {
            try await inner.countedProbe(
                &w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
        }

        func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
            inner.rootAnalysis(result, worker: worker)
        }
    }

    static func line<Root>(_ name: String, _ a: BranchAndBoundAnalysis<Root>) -> String {
        "PROBE \(name): \(a.status) objective \(String(describing: a.objectiveValue)) bound \(String(describing: a.bound)) nodes \(a.nodesProcessed) closed \(a.nodesClosedByPropagation) iterations \(a.lpIterations)"
    }

    @Test func probeGapZero() async throws {
        let on = SearchOptions(nodePropagation: true)
        let exact = Gap(relative: 0, absolute: 0)
        for seed in 21...24 {
            let lp = InstanceGenerator.randomMILP(
                rows: 6, columns: 18, seed: UInt64(seed), integerFraction: 0.6, upper: 3, integralData: false)
            let mask = lp.integerMask()
            let c = SolveContext()
            print(Self.line("mixed \(seed) off", try await BranchAndBound(gap: exact, deterministic: true).solve(lp, context: c)))
            print(Self.line("mixed \(seed) on", try await BranchAndBound(search: on, gap: exact, deterministic: true).solve(lp, context: c)))
            let pass = WithoutContinuousBounds(isInteger: mask, drop: false)
            let drop = WithoutContinuousBounds(isInteger: mask, drop: true)
            print(Self.line("mixed \(seed) wrapper off", try await BranchAndBound(engine: pass, gap: exact, deterministic: true).solve(lp, context: c)))
            print(Self.line("mixed \(seed) wrapper on", try await BranchAndBound(engine: pass, search: on, gap: exact, deterministic: true).solve(lp, context: c)))
            print(Self.line("mixed \(seed) wrapper on, continuous dropped", try await BranchAndBound(engine: drop, search: on, gap: exact, deterministic: true).solve(lp, context: c)))
        }
    }

    /// min −1e-10·x − 1.5w + z − 0.55v. Columns x in [0, 1e9] continuous; w, z, v binary.
    /// Rows: 2w − z ≤ 1; v + 1.2w ≤ 1.2; x − 1e9·w ≤ 0; x − 1e9·w − 1e9·z ≥ −1e9.
    static func wide() -> CompiledLP {
        NodePropagationTests.problem(
            c: [-1e-10, -1.5, 1, -0.55], xl: [0, 0, 0, 0], xu: [1e9, 1, 1, 1], integers: [1, 2, 3],
            rows: [
                ([(1, 2), (2, -1)], -inf, 1), ([(3, 1), (1, 1.2)], -inf, 1.2), ([(0, 1), (1, -1e9)], -inf, 0),
                ([(0, 1), (1, -1e9), (2, -1e9)], -1e9, inf),
            ])
    }

    @Test func probeWide() async throws {
        let lp = Self.wide()
        let best = [1e9, 1.0, 1.0, 0.0]
        print("PROBE wide: best admitted \(IncumbentRule.admits(best, on: lp, feasibility: 1e-7)) value \(lp.internalObjective(at: best))")
        let other = [0.0, 0.0, 0.0, 1.0]
        print("PROBE wide: other admitted \(IncumbentRule.admits(other, on: lp, feasibility: 1e-7)) value \(lp.internalObjective(at: other))")
        let c = SolveContext()
        let on = SearchOptions(nodePropagation: true)
        print(Self.line("wide default", try await BranchAndBound(deterministic: true).solve(lp, context: c)))
        print(Self.line("wide default dual", try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp, context: c)))
        print(Self.line("wide no heuristics", try await BranchAndBound(heuristics: .none, deterministic: true).solve(lp, context: c)))
        print(Self.line("wide no heuristics dual", try await BranchAndBound(engine: Simplex(.dual), heuristics: .none, deterministic: true).solve(lp, context: c)))
        print(Self.line("wide most fractional, no heuristics", try await BranchAndBound(branching: .mostFractional, heuristics: .none, deterministic: true).solve(lp, context: c)))
        print(Self.line("wide most fractional, no heuristics, dual", try await BranchAndBound(engine: Simplex(.dual), branching: .mostFractional, heuristics: .none, deterministic: true).solve(lp, context: c)))
        print(Self.line("wide most fractional, no heuristics, no presolve rules", try await BranchAndBound(branching: .mostFractional, heuristics: .none, deterministic: true, presolveRules: []).solve(lp, context: c)))
        print(Self.line("wide default, option on", try await BranchAndBound(search: on, deterministic: true).solve(lp, context: c)))
        print(Self.line("wide most fractional, no heuristics, option on", try await BranchAndBound(branching: .mostFractional, heuristics: .none, search: on, deterministic: true).solve(lp, context: c)))
    }

    @Test func probeOtherSettings() async throws {
        let on = SearchOptions(nodePropagation: true)
        let c = SolveContext()
        for seed in [1, 2, 21, 22] {
            let lp = seed < 20
                ? InstanceGenerator.randomMILP(rows: 6, columns: 18, seed: UInt64(seed), upper: 2)
                : InstanceGenerator.randomMILP(
                    rows: 6, columns: 18, seed: UInt64(seed), integerFraction: 0.6, upper: 3, integralData: false)
            print(Self.line("model \(seed) reduce off", try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp, context: c)))
            print(Self.line("model \(seed) reduce on", try await BranchAndBound(presolve: .reduce, search: on, deterministic: true).solve(lp, context: c)))
            print(Self.line("model \(seed) cuts off", try await BranchAndBound(cuts: .default, deterministic: true).solve(lp, context: c)))
            print(Self.line("model \(seed) cuts on", try await BranchAndBound(cuts: .default, search: on, deterministic: true).solve(lp, context: c)))
            var four = SolveContext()
            four.threads = 4
            print(Self.line("model \(seed) four workers on", try await BranchAndBound(search: on).solve(lp, context: four)))
            print(Self.line("model \(seed) dual off", try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp, context: c)))
            print(Self.line("model \(seed) dual on", try await BranchAndBound(engine: Simplex(.dual), search: on, deterministic: true).solve(lp, context: c)))
        }
    }
}
