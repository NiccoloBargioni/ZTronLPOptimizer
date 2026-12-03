import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// Finding B4-03's model: 10000·x₀ + p·xₐ + 2·x_b + 2·x_c with 3·xₐ + 2·x_b + 2·x_c ≤ 4 over
/// binaries, maximized, or minimized with the objective negated. With p = 3.31234567 the
/// objective step is 0 and the cutoff is the gap's slack. The optimum is 10004 at (1, 0, 1, 1).
func slackKnapsack(p: Double = 3.31234567, sense: ObjectiveSense = .maximize) -> CompiledLP {
    let sign: Double = sense == .maximize ? 1 : -1
    return denseMIP(
        c: [10000, p, 2, 2].map { sign * $0 }, rows: [[0, 3, 2, 2]], rl: [-inf], ru: [4], xu: [1, 1, 1, 1],
        integer: [0, 1, 2, 3], sense: sense)
}

/// One answer next to the optimum of its model. `slack` is the largest distance the gap
/// allows between bound and objective; `nil`: not checked.
struct BoundRun {
    let label: String
    let sense: ObjectiveSense
    let optimum: Double
    let objective: Double?
    let bound: Double?
    var slack: Double? = nil
}

/// A valid bound and an incumbent bracket the optimum — objective ≤ optimum ≤ bound for a
/// maximization, reversed for a minimization — and are no farther apart than the slack.
func expectBracket(_ run: BoundRun) {
    guard let bound = run.bound else {
        Issue.record("\(run.label): no bound")
        return
    }
    let sign: Double = run.sense == .maximize ? 1 : -1
    let tolerance = 1e-9 * max(1, abs(run.optimum))
    #expect(sign * (bound - run.optimum) >= -tolerance, "\(run.label): bound \(bound), optimum \(run.optimum)")
    guard let objective = run.objective else { return }
    #expect(sign * (run.optimum - objective) >= -tolerance, "\(run.label): objective \(objective)")
    if let slack = run.slack {
        #expect(sign * (bound - objective) <= slack + tolerance, "\(run.label): \(bound) vs \(objective)")
    }
}

/// Findings A4-04 and B4-03: what a search pruned inside the gap stays in its bound.
@Suite struct SlackPrunedBoundTests {
    @Test func aCompletedSearchReportsTheBoundOfWhatItPruned() async throws {
        var runs: [BoundRun] = []
        for sense in [ObjectiveSense.maximize, .minimize] {
            let lp = slackKnapsack(sense: sense)
            let optimum = try #require(bruteForce(lp))
            let searches: [(String, BranchAndBound<Simplex>)] = [
                ("default", BranchAndBound()), ("dual", BranchAndBound(engine: Simplex(.dual))),
                ("deterministic", BranchAndBound(deterministic: true)),
            ]
            for (name, search) in searches {
                let analysis = try await search.solve(lp)
                #expect(analysis.status == .optimal, "\(sense), \(name): \(analysis.status)")
                let size = max(1, abs(analysis.objectiveValue ?? 0))
                runs.append(BoundRun(
                    label: "\(sense), \(name)", sense: sense, optimum: optimum, objective: analysis.objectiveValue,
                    bound: analysis.bound, slack: max(search.gap.absolute, search.gap.relative * size)))
            }
        }
        withKnownIssue("A4-04, B4-03: a completed search reports bound = incumbent after pruning inside the gap") {
            for run in runs { expectBracket(run) }
        }
    }

    /// Controls. A zero gap prunes nothing below the incumbent: the bound is on the optimum.
    /// A cost on the 0.1 lattice (p = 3.3) is cut off by the objective step: bound = objective.
    @Test func aZeroGapAndAStepCutoffKeepTheirBounds() async throws {
        let zero = Gap(relative: 0, absolute: 0)
        let exact = try await BranchAndBound(gap: zero).solve(slackKnapsack())
        let stepped = try await BranchAndBound(gap: zero).solve(slackKnapsack(p: 3.3))
        #expect(exact.status == .optimal && stepped.status == .optimal)
        #expect(stepped.bound == stepped.objectiveValue)
        for (label, analysis) in [("zero gap", exact), ("step", stepped)] {
            expectBracket(BoundRun(
                label: label, sense: .maximize, optimum: 10004, objective: analysis.objectiveValue,
                bound: analysis.bound, slack: 0))
        }
    }
}
