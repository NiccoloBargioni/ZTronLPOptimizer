@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import Foundation

/// The most that a ray whose largest entry is 1 can fall by, by the wrong signs of the duals: Σ |d_j| over the columns that
/// may move for ever where their reduced cost falls, and |y_i|·Σ_j |a_ij| over the rows.
func mostFall(_ answer: SimplexAnalysis, on lp: CompiledLP) -> (most: Double, wrong: Int, largest: Double) {
    guard answer.status == .optimal, let dual = answer.dual else { return (0, 0, 0) }
    let flip: Double = lp.sense == .maximize ? -1 : 1
    let y = dual.map { flip * $0 }
    var most = 0.0, wrong = 0, largest = 0.0
    var size = [Double](repeating: 0, count: lp.m)
    for j in 0..<lp.n {
        var d = lp.c[j]
        for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { let i = Int(lp.a.rowIndex[p]); d -= lp.a.values[p] * y[i]; size[i] += abs(lp.a.values[p]) }
        if d < 0 ? lp.xu[j] == .infinity : (d > 0 && lp.xl[j] == -.infinity) { most += abs(d); wrong += 1; largest = max(largest, abs(d)) }
    }
    for i in 0..<lp.m where y[i] < 0 ? lp.ru[i] == .infinity : (y[i] > 0 && lp.rl[i] == -.infinity) { most += abs(y[i]) * size[i]; wrong += 1; largest = max(largest, abs(y[i]) * size[i]) }
    return (most, wrong, largest)
}
struct RunOn { var status = "-"; var ray: [Double]?; var whole: [Double]?; var iterations = 0; var seconds = 0.0; var exact = false }
func runOn(_ s: Simplex, _ answer: SimplexAnalysis, on given: CompiledLP, dual tight: Double, cap: Int, scaling: ScalingMode = .none) async throws -> RunOn {
    let lp = given.relaxed()
    let from = nano()
    let strategy = Simplex(.primal, pricing: s.pricing, factorization: s.factorization, perturbation: s.perturbation, maxIterations: cap, presolve: false, scaling: scaling,
        tolerances: .refined(from: s.tolerances, primal: s.tolerances.primalFeasibility, dual: tight, pivot: s.tolerances.pivot), conclusion: s.conclusion, rebuildSolveErrorTolerance: s.rebuildSolveErrorTolerance)
    let scaled = Scaler.scale(lp, mode: scaling)
    var gate = WorkGate(deadline: .none)
    var engine = strategy.engine(on: scaled, given: lp, context: SolveContext(), sink: nil)
    let run = try await engine.run(method: .primal, warmStart: .incremental(parent: answer.basis, changes: []), cutoff: nil, iterationLimit: nil, gate: &gate)
    var out = RunOn()
    out.status = short(run.publicStatus); out.iterations = run.iterations
    if run.status == .unbounded, let r = run.primalRay { out.ray = r; out.whole = lp.wholeRay(near: r); if out.whole == nil { out.exact = strategy.hasRayWithNoTolerance(beside: r, from: run.basis, on: lp) } }
    out.seconds = Double(nano() - from) / 1e9
    return out
}
