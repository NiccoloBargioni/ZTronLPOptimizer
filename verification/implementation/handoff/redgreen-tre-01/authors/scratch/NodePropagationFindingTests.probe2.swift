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

    @Test func probeCounts() async throws {
        let on = SearchOptions(nodePropagation: true)
        let c = SolveContext()
        for (label, gap) in [("default gap", Gap()), ("gap zero", Gap(relative: 0, absolute: 0))] {
            var failures = (off: [Int](), on: [Int](), dropped: [Int]())
            var differs: [Int] = []
            for seed in 21...60 {
                let lp = InstanceGenerator.randomMILP(
                    rows: 6, columns: 18, seed: UInt64(seed), integerFraction: 0.6, upper: 3, integralData: false)
                let drop = WithoutContinuousBounds(isInteger: lp.integerMask(), drop: true)
                let a = try await BranchAndBound(gap: gap, deterministic: true).solve(lp, context: c)
                let b = try await BranchAndBound(search: on, gap: gap, deterministic: true).solve(lp, context: c)
                let d = try await BranchAndBound(engine: drop, search: on, gap: gap, deterministic: true).solve(lp, context: c)
                if case .numericalFailure = a.status { failures.off.append(seed) }
                if case .numericalFailure = b.status { failures.on.append(seed) }
                if case .numericalFailure = d.status { failures.dropped.append(seed) }
                if "\(a.status)" != "\(b.status)" { differs.append(seed) }
            }
            print("PROBE counts, 40 mixed models, \(label): numerical failures off \(failures.off), on \(failures.on), on with the continuous bounds dropped \(failures.dropped); status differs on \(differs)")
        }
    }

    /// min −ε·x − 1.5w + z − p·v. Columns x in [0, 1e9] continuous; w, z, v binary.
    /// Rows: 2w − z ≤ 1; v + 1.2w ≤ 1.2; x − 1e9·w ≤ 0; x − 1e9·w − 1e9·z ≥ −1e9.
    static func wide(_ epsilon: Double) -> CompiledLP {
        let p = 0.5 + epsilon * 1e9 / 2
        return NodePropagationTests.problem(
            c: [-epsilon, -1.5, 1, -p], xl: [0, 0, 0, 0], xu: [1e9, 1, 1, 1], integers: [1, 2, 3],
            rows: [
                ([(1, 2), (2, -1)], -inf, 1), ([(3, 1), (1, 1.2)], -inf, 1.2), ([(0, 1), (1, -1e9)], -inf, 0),
                ([(0, 1), (1, -1e9), (2, -1e9)], -1e9, inf),
            ])
    }

    @Test func probeWide() async throws {
        let c = SolveContext()
        for epsilon in [1e-10, 1e-11, 1e-12, 4e-13] {
            let lp = Self.wide(epsilon)
            let best = [1e9, 1.0, 1.0, 0.0]
            print("PROBE wide \(epsilon): best admitted \(IncumbentRule.admits(best, on: lp, feasibility: 1e-7)) value \(lp.internalObjective(at: best)); other value \(lp.internalObjective(at: [0, 0, 0, 1]))")
            let a = try await BranchAndBound(deterministic: true).solve(lp, context: c)
            print(Self.line("wide \(epsilon) default, root \(String(describing: a.root.objectiveValue)) history \(a.incumbentHistory.map { "\($0.objective) node \($0.node) \($0.source)" })", a))
            let b = try await BranchAndBound(branching: .mostFractional, heuristics: .none, deterministic: true).solve(lp, context: c)
            print(Self.line("wide \(epsilon) most fractional, no heuristics, root \(String(describing: b.root.objectiveValue)) history \(b.incumbentHistory.map { "\($0.objective) node \($0.node) \($0.source)" })", b))
            let d = try await BranchAndBound(engine: Simplex(.dual), branching: .mostFractional, heuristics: .none, deterministic: true).solve(lp, context: c)
            print(Self.line("wide \(epsilon) dual, most fractional, no heuristics, root \(String(describing: d.root.objectiveValue)) history \(d.incumbentHistory.map { "\($0.objective) node \($0.node) \($0.source)" })", d))
        }
    }
}
