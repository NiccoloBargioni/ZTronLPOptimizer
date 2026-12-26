import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Probe: x (0) and w (1) continuous, b (2) binary. x − K·w ≥ 0, w + 0.001·b ≥ 0.002 + e, x ≤ 1000K·1e-6…
/// b = 1 is feasible only within the tolerance (w short by e ≤ 1e-7), b = 0 infeasible by far.
@Suite struct ReviewTRE02Step5ProbeTests {
    @Test func probe() async throws {
        let inf = Double.infinity
        var rng = SeededGenerator(seed: 9)
        var (open, lostNode, solved) = (0, 0, 0)
        var shown = 0
        for _ in 0..<600 {
            let k = [10.0, 100, 1000][rng.integer(in: 0...2)]
            let e = Double(rng.integer(in: 1...9)) * 1e-8
            let top = 0.001 * k
            let c = (0..<3).map { _ in Double(rng.integer(in: -5...5)) }
            var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = [
                ([(0, 1), (1, -k)], 0, inf), ([(1, 1), (2, 0.001)], 0.002 + e, inf),
            ]
            if rng.chance(0.5) { rows.append(([(0, 1), (1, 1), (2, 1)], -inf, 10 + top)) }
            if rng.chance(0.5) { rows.append(([(0, -1), (1, -1), (2, 1)], -10 - top, inf)) }
            if rng.chance(0.5) { rows.swapAt(0, rows.count - 1) }
            let lp = NodePropagationTests.problem(c: c, xl: [0, 0, 0], xu: [top, 1, 1], integers: [2], rows: rows)
            for method in [Simplex.Method.dual, .primal] {
                let engine = Simplex(method)
                var worker = engine.makeWorker(lp: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                let root = try await engine.solveRoot(&worker, gate: &gate)
                guard case .optimal = root.outcome else { continue }
                let one = [BoundChange(column: 2, lower: 1, upper: 1)], zero = [BoundChange(column: 2, lower: 0, upper: 0)]
                let good = try await engine.solveNode(&worker, changes: one, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                guard case .optimal(_, let x, _) = good.outcome else { continue }
                var point = Array(x.prefix(3)); point[2] = 1
                guard IncumbentRule.admits(point, on: lp, feasibility: 1e-7) else { continue }
                open += 1
                let bad = try await engine.solveNode(&worker, changes: zero, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                guard case .infeasible = bad.outcome, let ray = engine.infeasibilityRay(worker),
                    lp.applying(zero).farkasCheck(ray).certifies,
                    let row = DualProofRow.fromRay(ray, lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 3)
                else { continue }
                var p = LinearPropagator(lp)
                p.setBounds(column: 2, lower: 1, upper: 1)
                let consistent = p.propagate(workLimit: .max) == .consistent
                let holds = p.tightenExtra(columns: row.columns, coefficients: row.coefficients, atLeast: row.constant)
                if consistent && !holds {
                    lostNode += 1
                    let a = try await BranchAndBound(engine: engine, presolve: .boundsOnly, deterministic: true).solve(lp, context: SolveContext())
                    if "\(a.status)".hasPrefix("optimal") { solved += 1 }
                    if shown < 6 { shown += 1; print("PROBE \(method) K \(k) e \(e) c \(c) x \(x) ray \(ray) row \(row) search \(a.status) \(String(describing: a.objectiveValue)) \(a.nodesProcessed)") }
                }
            }
        }
        print("PROBE nodes open \(open), closed by the sibling's row \(lostNode), search ends optimal \(solved)")
    }
}
