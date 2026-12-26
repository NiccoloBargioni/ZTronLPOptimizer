@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import Foundation

/// The most a ray of largest entry 1 can fall by, from the reduced costs alone: what each column can do for ever in the
/// direction its reduced cost falls in, and each row, with what the other columns can move it by. A column whose reduced cost
/// stands against its direction moves at most most/|d_j|.
func mostFall3(_ d: [Double], on lp: CompiledLP, passes: Int = 3) -> (most: Double, first: Double, columns: Double, rows: Int, visited: Int) {
    let (n, m) = (lp.n, lp.m)
    var most = Double.infinity, first = 0.0, columnPart = 0.0, visited = 0
    var wrong: [Int] = []
    for i in 0..<m { let y = d[n + i]; if y < 0 ? lp.ru[i] == .infinity : (y > 0 && lp.rl[i] == -.infinity) { wrong.append(i) } }
    var columns = 0.0
    for j in 0..<n { if d[j] < 0 ? lp.xu[j] == .infinity : (d[j] > 0 && lp.xl[j] == -.infinity) { columns += abs(d[j]) } }
    for pass in 0..<passes {
        var sum = columns
        for i in wrong {
            let y = d[n + i], up: Double = y < 0 ? 1 : -1   // the way the row can move for ever
            var reach = 0.0
            for p in lp.aT.colStart[i]..<lp.aT.colStart[i + 1] {
                let j = Int(lp.aT.rowIndex[p]), a = up * lp.aT.values[p]
                visited += 1
                // The column goes up where a > 0, down where a < 0.
                if a > 0 ? lp.xu[j] != .infinity : lp.xl[j] != -.infinity { continue }
                let against = a > 0 ? d[j] : -d[j]
                reach += abs(a) * (against > 0 ? min(1, most / against) : 1)
            }
            sum += abs(y) * reach
        }
        if pass == 0 { first = sum }
        if sum >= most { break }
        most = sum
    }
    columnPart = columns
    return (most, first, columnPart, wrong.count, visited)
}
/// The problem whose points are the rays of `lp`: every finite bound at 0.
func cone(_ lp: CompiledLP) -> CompiledLP {
    CompiledLP(a: lp.a, c: lp.c, xl: lp.xl.map { $0 == -.infinity ? $0 : 0 }, xu: lp.xu.map { $0 == .infinity ? $0 : 0 }, rl: lp.rl.map { $0 == -.infinity ? $0 : 0 }, ru: lp.ru.map { $0 == .infinity ? $0 : 0 })
}
func runOnCone(_ s: Simplex, _ basis: Basis, on given: CompiledLP, dual tight: Double, cap: Int, scaling: ScalingMode = .none) async throws -> RunOn {
    let lp = given.relaxed()
    let from = nano()
    let strategy = Simplex(.primal, pricing: s.pricing, factorization: s.factorization, perturbation: s.perturbation, maxIterations: cap, presolve: false, scaling: scaling,
        tolerances: .refined(from: s.tolerances, primal: tight, dual: tight, pivot: s.tolerances.pivot), conclusion: s.conclusion, rebuildSolveErrorTolerance: s.rebuildSolveErrorTolerance)
    let rays = cone(lp)
    let scaled = Scaler.scale(rays, mode: scaling)
    var gate = WorkGate(deadline: .none)
    var engine = strategy.engine(on: scaled, given: rays, context: SolveContext(), sink: nil)
    let run = try await engine.run(method: .primal, warmStart: .incremental(parent: basis, changes: []), cutoff: nil, iterationLimit: nil, gate: &gate)
    var out = RunOn()
    out.status = short(run.publicStatus); out.iterations = run.iterations
    if run.status == .unbounded, let r = run.primalRay { out.ray = r; out.whole = lp.wholeRay(near: r); if out.whole == nil { out.exact = strategy.hasRayWithNoTolerance(beside: r, from: run.basis, on: lp) } }
    out.seconds = Double(nano() - from) / 1e9
    return out
}
