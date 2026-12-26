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
            // b (2) binary, z0, z1, z3 in a cycle: z_i − z_(i+1) + 0.001·b ≥ 0.001 + e, three times.
            let k = Double(rng.integer(in: 1...3)) * 1e-3
            let e = Double(rng.integer(in: 1...9)) * 1e-9 * (rng.chance(0.5) ? 1 : 3)
            let c = (0..<4).map { _ in Double(rng.integer(in: -5...5)) }
            let whole = rng.chance(0.5)
            let lp = NodePropagationTests.problem(
                c: c, xl: [0, 0, 0, 0], xu: [1000, 1000, 1, 1000], integers: whole ? [0, 1, 2, 3] : [2],
                rows: [([(0, 1), (1, -1), (2, k)], k + e, inf), ([(1, 1), (3, -1), (2, k)], k + e, inf),
                       ([(3, 1), (0, -1), (2, k)], k + e, inf)])
            for method in [Simplex.Method.dual, .primal] {
                let engine = Simplex(method)
                var worker = engine.makeWorker(lp: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                let root = try await engine.solveRoot(&worker, gate: &gate)
                guard case .optimal = root.outcome else { continue }
                let one = [BoundChange(column: 2, lower: 1, upper: 1)], zero = [BoundChange(column: 2, lower: 0, upper: 0)]
                let good = try await engine.solveNode(&worker, changes: one, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                guard case .optimal(_, let x, _) = good.outcome else { continue }
                var point = Array(x.prefix(4)); point[2] = 1
                guard IncumbentRule.admits(point, on: lp, feasibility: 1e-7) else { continue }
                open += 1
                let bad = try await engine.solveNode(&worker, changes: zero, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                guard case .infeasible = bad.outcome, let ray = engine.infeasibilityRay(worker),
                    lp.applying(zero).farkasCheck(ray).certifies,
                    let row = DualProofRow.fromRay(ray, lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 4)
                else { continue }
                var p = LinearPropagator(lp)
                p.setBounds(column: 2, lower: 1, upper: 1)
                let consistent = p.propagate(workLimit: .max) == .consistent
                let holds = p.tightenExtra(columns: row.columns, coefficients: row.coefficients, atLeast: row.constant)
                if consistent && !holds {
                    lostNode += 1
                    let a = try await BranchAndBound(engine: engine, presolve: .boundsOnly, deterministic: true).solve(lp, context: SolveContext())
                    if "\(a.status)".hasPrefix("optimal") { solved += 1 }
                    if shown < 6 { shown += 1; print("PROBE whole \(whole) \(method) K \(k) e \(e) c \(c) x \(x) ray \(ray) row \(row) search \(a.status) \(String(describing: a.objectiveValue)) \(a.nodesProcessed)") }
                }
            }
        }
        print("PROBE nodes open \(open), closed by the sibling's row \(lostNode), search ends optimal \(solved)")
    }
}
