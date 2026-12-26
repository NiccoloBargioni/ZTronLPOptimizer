import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// Repair of step 7 of group DEF-01: the snapshots of an audited presolve run are a stored value of
// the run (specification v0.2 §13.1, DEF-01.7).

@Suite struct CertifiedPostsolveSnapshotRepairTests {
    typealias R = ReviewDEF01Step7

    /// `lp` with every `step`-th column integer.
    static func integer(_ lp: CompiledLP, every step: Int) -> CompiledLP {
        CompiledLP(
            a: lp.a, c: lp.c, c0: lp.c0, sense: lp.sense, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru,
            integerColumns: stride(from: Int32(0), to: Int32(lp.n), by: step).map { $0 }, names: lp.names)
    }

    /// Healthy: on the planted family, with and without integer columns, the run is the plain one,
    /// the first problem is the original and the last the reduced one, entry for entry. (Most of the
    /// models with integer columns have no point: presolve says so and there is nothing to compare.)
    @Test func theFirstSnapshotIsTheProblemAndTheLastTheReducedOne() {
        var rounded = 0
        var compared = 0
        for (seed, lp) in R.family(60) {
            for model in [lp] + [2, 3, 5].map({ Self.integer(lp, every: $0) }) {
                let plain = Presolve.run(model, tolerances: .default, mode: .full)
                let pre = Presolve.run(model, tolerances: .default, mode: .full, options: R.asked)
                #expect(pre.reduced == plain.reduced && pre.statistics == plain.statistics && plain.snapshots == nil, "seed \(seed)")
                if case .infeasible = pre.outcome {
                    #expect(pre.snapshots == nil, "seed \(seed)")
                    continue
                }
                #expect(pre.snapshots?.count == pre.stepCount + 1, "seed \(seed)")
                #expect(R.same(pre.problem(beforeStep: 0), model), "seed \(seed), before the first step")
                #expect(R.same(pre.problem(beforeStep: pre.stepCount), pre.reduced), "seed \(seed), after the last step")
                compared += 1
                if !model.integerColumns.isEmpty { rounded += 1 }
            }
        }
        #expect(compared - rounded == 60 && rounded >= 10, "\(compared) compared, \(rounded) with integer columns")
        print("DEF-01 repair: snapshots compared on \(compared) models, \(rounded) with integer columns")
    }

    /// The defect, with the audit on in both runs: a presolve inside the stop question of another
    /// keeps its own snapshots and leaves the other's alone.
    @Test func aRunInsideAnotherKeepsItsOwnSnapshots() {
        let family = R.family(4)
        for k in 0..<3 {
            let outer = family[k].lp
            let inner = family[k + 1].lp
            var seen: [[Presolve.Snapshot]?] = []
            let pre = Presolve.run(outer, tolerances: .default, mode: .full, options: R.asked) {
                seen.append(Presolve.run(inner, tolerances: .default, mode: .full, options: R.asked).snapshots)
                return false
            }
            let alone = Presolve.run(outer, tolerances: .default, mode: .full, options: R.asked).snapshots
            let innerAlone = Presolve.run(inner, tolerances: .default, mode: .full, options: R.asked).snapshots
            #expect(alone != nil && pre?.snapshots == alone, "run \(k)")
            #expect(!seen.isEmpty && seen.allSatisfy { $0 == innerAlone }, "run \(k)")
        }
    }
}
