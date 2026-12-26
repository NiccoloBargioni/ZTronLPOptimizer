// Open findings of the closing review of group SPX-04 (the node hot start, specification v0.2
// §5.11), each as a test that fails until the finding is settled. The wrapper engine and the
// log are those of `NodeHotStartReviewTests.swift`.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound
@testable import ZTronLPSimplex

@Suite struct NodeHotStartReviewFindingTests {
    /// Finding 1 (low, a sentence). `TreeSearch.swift` says of rule L5, three times: "first
    /// attempt, then the budget × 4, then cold from the root state" (line 182), "and cold from
    /// the root state" (`SearchFailure.iterationLimit`, lines 10–11), and `L5LimitRetryTests`
    /// repeats it ("then cold-started from the root state").
    ///
    /// What happens instead: the third attempt hands the engine the root's basis, and since
    /// SPX-04.3 the engine starts hot whenever it holds that basic set (`prepare`,
    /// `SimplexEngine+Driver.swift`): it loads nothing and factors nothing at the start. Here
    /// the first node LP of the search, a child of the root, on the worker that solved the
    /// root, ends at its limit before its first pivot on its first two attempts (limit 0, as
    /// a run that fails before it moves): the third attempt is counted as a hot start and not
    /// as a cold one, with both methods, on each of four models (6 rows, 16 integer columns
    /// in [0, 3], seeds 1 to 4).
    ///
    /// The search still answers as the undisturbed one does
    /// (`NodeHotStartReviewTests.theThirdAttemptOfRuleL5OnAnEngineThatHoldsTheRootsBasicSetStartsHotAndSolvesTheNode`):
    /// what is false is the word "cold", which is true of the basis the attempt starts from
    /// (the root's, not the parent's) and not of the engine's start.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theThirdAttemptOfRuleL5StartsCold(_ method: Simplex.Method) async throws {
        for seed in UInt64(1)...4 {
            let lp = InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: seed, upper: 3)
            let log = AttemptLog()
            var context = SolveContext()
            context.threads = 1
            _ = try await BranchAndBound(
                engine: StoppedFirstNodeSimplex(inner: Simplex(method), stoppedAttempts: 2, log: log),
                branching: .mostFractional, nodeSelection: .depthFirst, heuristics: .none, cuts: .none, deterministic: true
            ).solve(lp, context: context)
            let attempts = await log.attempts
            try #require(attempts.count == 3, "seed \(seed), \(method): \(attempts.count) attempts")
            #expect(
                attempts[2].cold == 1 && attempts[2].hot == 0,
                "seed \(seed), \(method): the third attempt made \(attempts[2].cold) cold starts and \(attempts[2].hot) hot ones")
        }
    }

    /// Finding 2 (low, a sentence). Specification v0.2 §5.11: "A worker that plunges from a
    /// node into its child always takes the hot path."
    ///
    /// What happens instead: with the default branching rule, `.pseudocost(reliability: 4)`,
    /// a node with one to three candidates to probe has them probed on the worker's own
    /// engine (`TreeSearch.runProbes`: private engines only from four candidates on, in the
    /// deterministic mode; in the free mode only when the budget lends a slot), and a probe
    /// that pivots leaves the engine on another basis: the child that follows loads its
    /// parent's basis and factors it. Over the 21 small models of
    /// `NodeHotStartReviewTests.models(seeds: 1...3)`, one worker, no cuts, no heuristics, a
    /// part of the steps from a node into its child start cold, with both methods. (The
    /// probes that keep the factorization are group SPX-05's part of §5.11.)
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aWorkerThatGoesFromANodeIntoItsChildAlwaysStartsHot(_ method: Simplex.Method) async throws {
        let steps = try await NodeHotStartReviewTests.steps(method, .pseudocost(reliability: 4))
        #expect(steps.all > 100, "\(steps)")
        #expect(steps.hot == steps.all, "\(method): \(steps.hot) of \(steps.all) steps from a node into its child started hot")
    }
}
