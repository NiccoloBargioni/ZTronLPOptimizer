import Testing
import ZTronLPCore
@testable import ZTronLPSimplex

/// Reviewer's check for PRE-10.4: a slack whose bound a singleton row made before P5 took it,
/// and a slack whose row becomes a singleton row after it; a slack row that becomes forcing.
@Suite struct ReviewPRE104SingletonBound {
    @Test func slackBoundsFromASingletonRow() async throws {
        let models: [(String, CompiledLP)] = [
            // r1 makes s ≥ 1; then s is a slack of r0; then r0 is a singleton row in x.
            ("singleton bound", denseLP(c: [1, 0], rows: [[1, -1], [0, 1]], rl: [2, 1], ru: [10, 100], xl: [-20, 0], xu: [20, 10])),
            ("singleton bound, a = 2.5, max", denseLP(c: [-1, 0, 0], rows: [[1, 2.5, 1], [0, 1, 0]], rl: [-30, -inf], ru: [4, 3], xl: [-20, -10, 0], xu: [20, 10, 1])),
            // forcing: x + y + s ≤ 1 with x, y ≥ 0... widened ru − a·xl = 1 − 1 = 0 = min activity of x + y.
            ("forcing", denseLP(c: [-1, -2, 0], rows: [[1, 1, 1], [1, -1, 0]], rl: [-inf, -5], ru: [1, 5], xl: [0, 0, 1], xu: [3, 3, 4])),
        ]
        for (name, lp) in models {
            let whole = try await Simplex(.dual, presolve: false).solve(lp)
            for rules in [Presolve.Options.Rules.v01.union(.slackColumns), Presolve.Options.Rules.all.union(.slackColumns)] {
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                var xr: [Double] = [], yr: [Double] = []
                if case .reduced = pre.outcome {
                    let analysis = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                    xr = analysis.primal ?? []; yr = analysis.dual ?? []
                }
                let x = pre.expandPrimal(xr)
                let y = pre.expandDual(yr)
                let d = lp.reducedCosts(forDuals: y)
                let (v, why) = ReviewPRE104Oracle.violation(lp, x: x, y: y)
                print("SINGLETON \(name): outcome \(pre.outcome) reduced \(pre.reduced.m)x\(pre.reduced.n) x \(x) y \(y) d \(d) violation \(v) \(why) objective \(lp.objective(at: x)) vs \(whole.objectiveValue ?? .nan)")
                #expect(v <= 1e-9, "\(name)")
            }
        }
    }
}
