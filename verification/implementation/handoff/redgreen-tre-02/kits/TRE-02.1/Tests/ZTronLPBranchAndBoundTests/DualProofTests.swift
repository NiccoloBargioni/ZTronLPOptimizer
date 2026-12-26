import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Group TRE-02 (specification v0.2 §8.9): dual proofs from infeasible nodes, behind
/// `SearchOptions.dualProofs`, which is off by default. The proofs the steps stand on are
/// `verification/lean/DualProofs.lean` (R1 to R9).
@Suite struct DualProofTests {
    static let inf = Double.infinity

    // MARK: - Models

    /// x (column 0) and w (column 1) binary, u, v and t (columns 2 to 4) integer in [0, 1000]:
    ///
    ///     u − v − 2x ≥ −1,   v − t − 2x ≥ −1,   t − u − 2x ≥ −1,
    ///
    /// each row multiplied by its entry of `scale`. The three rows add up to −6x ≥ −3: the LP
    /// has x ≤ 0.5, and the branch x ≥ 1 is infeasible by all three rows together and by no
    /// two of them. Row by row a propagation only moves the bounds of u, v and t by a unit a
    /// pass, over a range of 1000. The costs push x and w up; w is in no row.
    static func cycle(scale: [Double] = [1, 1, 1]) -> CompiledLP {
        let (p, q, r) = (scale[0], scale[1], scale[2])
        return NodePropagationTests.problem(
            c: [-1, -1, 0, 0, 0], xl: [0, 0, 0, 0, 0], xu: [1, 1, 1000, 1000, 1000], integers: [0, 1, 2, 3, 4],
            rows: [
                ([(2, p), (3, -p), (0, -2 * p)], -p, inf), ([(3, q), (4, -q), (0, -2 * q)], -q, inf),
                ([(4, r), (2, -r), (0, -2 * r)], -r, inf),
            ])
    }

    /// Model `seed` of the group's family: 7 integer columns in [0, 3] and 5 rows with whole
    /// coefficients of both signs around a planted point, which keeps the model feasible: two
    /// equations, one ≥ row and two ≤ rows, the last three with a slack of 0 to 2 at the
    /// planted point. Whole costs of both signs, a minimization. 4⁷ = 16,384 points in the box.
    static func model(_ seed: Int) -> CompiledLP {
        let n = 7
        var rng = SeededGenerator(seed: UInt64(7_000 + seed))
        let planted = (0..<n).map { _ in Double(rng.integer(in: 0...3)) }
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        for i in 0..<5 {
            var entries: [(Int, Double)] = []
            var activity = 0.0
            for j in 0..<n where rng.chance(0.6) {
                let drawn = rng.integer(in: -4...5)
                let a = Double(drawn == 0 ? 1 : drawn)
                entries.append((j, a))
                activity += a * planted[j]
            }
            if entries.count < 2 {
                entries = [(i, 1), (i + 1, 1)]
                activity = planted[i] + planted[i + 1]
            }
            switch i {
            case 0, 1: rows.append((entries, activity, activity))
            case 2: rows.append((entries, activity - Double(rng.integer(in: 0...2)), inf))
            default: rows.append((entries, -inf, activity + Double(rng.integer(in: 0...2))))
            }
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: -5...5)) }
        return NodePropagationTests.problem(
            c: c, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 3, count: n),
            integers: (0..<n).map { Int32($0) }, rows: rows)
    }

    // MARK: - With the option off nothing changes

    /// One deterministic search of `lp` with everything but `options` at its default, as one
    /// line: the status (its name), the bits of the objective and of the bound, the nodes,
    /// the node LPs (the nodes less those closed by propagation) and the LP iterations.
    static func fingerprintLine(_ name: String, _ lp: CompiledLP, _ options: SearchOptions) async throws -> String {
        let analysis = try await BranchAndBound(search: options, deterministic: true).solve(lp, context: SolveContext())
        func bits(_ value: Double?) -> String { value.map { String($0.bitPattern, radix: 16) } ?? "nil" }
        let status = "\(analysis.status)".split(separator: "(").first.map(String.init) ?? ""
        return "\(name): \(status) objective \(bits(analysis.objectiveValue)) bound \(bits(analysis.bound)) "
            + "nodes \(analysis.nodesProcessed) node LPs \(analysis.nodesProcessed - analysis.nodesClosedByPropagation) "
            + "LP iterations \(analysis.lpIterations)"
    }

    /// The searches of `DualProofFingerprint.recorded`: 42 models (the first 30 of the family
    /// of row TRE-01.7, 20 pure integer and 10 mixed, and the first 12 of `model`), each
    /// searched without any option and with `nodePropagation` alone. `dualProofs` is off in all.
    static func fingerprint() async throws -> [String] {
        var lines: [String] = []
        for (name, options) in [("none", SearchOptions.none), ("nodePropagation", SearchOptions(nodePropagation: true))] {
            for k in 1...30 {
                lines.append(try await fingerprintLine("\(name), small \(k)", NodePropagationTests.smallMILP(k).lp, options))
            }
            for seed in 1...12 {
                lines.append(try await fingerprintLine("\(name), family \(seed)", model(seed), options))
            }
        }
        return lines
    }

    /// Row TRE-02.6, "with `dualProofs` off … the deterministic results equal those recorded
    /// before this step": 84 deterministic searches report what they reported on the tree
    /// before the group (`DualProofFingerprint`), to the bit of the objective and of the
    /// bound and to the node, the node LP and the LP iteration.
    @Test func withDualProofsOffNothingChangesByOneBit() async throws {
        let lines = try await Self.fingerprint()
        #expect(lines.count == 84)
        #expect(DualProofFingerprint.recorded.count == 84)
        var differing = 0
        for (index, line) in lines.enumerated()
        where index >= DualProofFingerprint.recorded.count || DualProofFingerprint.recorded[index] != line {
            differing += 1
            print("FP|\(line)")
        }
        #expect(differing == 0)
    }

    // MARK: - TRE-02.1: the ray of an infeasible node LP

    /// The branch x ≥ 1 of column 0.
    static let up = [BoundChange(column: 0, lower: 1, upper: 1)]

    /// Row TRE-02.1. After `solveNode` on an infeasible node the engine's ray has one entry
    /// for each row of the worker's problem and passes `farkasCheck` on `lp.applying(changes)`,
    /// the problem before scaling under the node's bounds: with both methods, on rows of one
    /// scale and on rows a factor of a million apart, and on a second infeasible node of the
    /// same worker. The ray is that of the last run: after a node with an optimum there is
    /// none, and a node whose bounds cross is infeasible without a ray.
    @Test func anInfeasibleNodeLPReportsItsRay() async throws {
        for method in [Simplex.Method.dual, .primal] {
            for lp in [Self.cycle(), Self.cycle(scale: [1000, 1, 0.001])] {
                let engine = Simplex(method)
                var worker = engine.makeWorker(lp: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                let root = try await engine.solveRoot(&worker, gate: &gate)
                guard case .optimal = root.outcome else {
                    Issue.record("\(method): the root is \(root.outcome)")
                    continue
                }
                #expect(engine.infeasibilityRay(worker) == nil, "\(method): a ray after an optimal root")

                let both = Self.up + [BoundChange(column: 1, lower: 1, upper: 1)]
                for changes in [Self.up, both] {
                    let node = try await engine.solveNode(
                        &worker, changes: changes, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                    guard case .infeasible = node.outcome else {
                        Issue.record("\(method): the node \(changes) is \(node.outcome)")
                        continue
                    }
                    let ray = engine.infeasibilityRay(worker)
                    #expect(ray?.count == lp.m, "\(method): \(String(describing: ray))")
                    #expect(lp.applying(changes).farkasCheck(ray ?? []).certifies, "\(method): \(String(describing: ray))")
                    // The problem without the node's bound has a point: no ray certifies there.
                    #expect(lp.farkasCheck(ray ?? []).certifies == false)
                }

                let down = [BoundChange(column: 0, lower: 0, upper: 0)]
                let open = try await engine.solveNode(
                    &worker, changes: down, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                guard case .optimal = open.outcome else {
                    Issue.record("\(method): the node x = 0 is \(open.outcome)")
                    continue
                }
                #expect(engine.infeasibilityRay(worker) == nil, "\(method): the ray of an earlier node")

                // Bounds that cross: infeasible before any pivot, and no row combination says so.
                let crossed = [BoundChange(column: 2, lower: 5, upper: 4)]
                let none = try await engine.solveNode(
                    &worker, changes: crossed, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                guard case .infeasible = none.outcome else {
                    Issue.record("\(method): the node with crossed bounds is \(none.outcome)")
                    continue
                }
                #expect(engine.infeasibilityRay(worker) == nil, "\(method): a ray for crossed bounds")
            }
        }
    }

    /// Row TRE-02.1, "a stub engine returns `nil`": an engine that does not say otherwise has
    /// no ray, also after an infeasible node of the simplex underneath it.
    @Test func anEngineWithoutARayReportsNone() async throws {
        let lp = Self.cycle()
        let stub = NodePropagationTests.RecordingEngine()
        var worker = stub.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await stub.solveRoot(&worker, gate: &gate)
        let node = try await stub.solveNode(
            &worker, changes: Self.up, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
        guard case .infeasible = node.outcome else {
            Issue.record("the node is \(node.outcome)")
            return
        }
        #expect(stub.infeasibilityRay(worker) == nil)
    }
}
