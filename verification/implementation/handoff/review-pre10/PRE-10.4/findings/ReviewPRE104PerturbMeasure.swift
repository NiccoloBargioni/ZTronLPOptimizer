import Testing
@testable import ZTronLPCore

/// Reviewer's measurement for PRE-10.4 (not a finding): an equation x + a·s = 5 with s in
/// [1, 4], min c·x, the reduced point moved δ inside the widened bound the optimum sits on
/// (what an engine with a primal tolerance may return), the known dual y = c.
@Suite struct ReviewPRE104PerturbMeasure {
    @Test func perturbedReducedPoints() {
        for a in [1.0, -1.0, 0.001, -1000.0] {
            for c in [1.0, 1e6] {
                for delta in [1e-12, 1e-9, 1e-7] {
                    let lp = denseLP(rows: [[1, a]], rl: [5], ru: [5], c: [c, 0], xl: [-1e5, 1], xu: [1e5, 4])
                    let pre = Presolve.run(lp, options: Presolve.Options(rules: [.slackColumns]))
                    let wl = pre.reduced.rl[0]
                    let x = pre.expandPrimal([wl + delta])
                    let y = pre.expandDual([c])
                    let d = lp.reducedCosts(forDuals: y)
                    let bound = d[1] > 0 ? lp.xl[1] : lp.xu[1]
                    let distance = Swift.abs(x[1] - bound)
                    let reducedError = Swift.abs(c) * delta
                    print("PERTURB a \(a) y \(c) delta \(delta): s \(x[1]) distance \(distance) |d|*distance \(Swift.abs(d[1]) * distance) reduced-row |y|*delta \(reducedError) min(dist,|d|) \(Swift.min(distance, Swift.abs(d[1]))) optimalityViolation \(optimalityViolation(lp, x: x, y: y))")
                }
            }
        }
    }
}
