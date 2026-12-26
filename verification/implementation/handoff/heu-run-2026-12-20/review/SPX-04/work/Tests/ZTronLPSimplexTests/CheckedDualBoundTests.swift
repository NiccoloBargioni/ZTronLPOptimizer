import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// Specification v0.2 §4.4, row STB-03.3: the bound a simplex run reports is the checked bound
// (`CompiledLP.dualBound`) of the multipliers the engine holds, on the true costs and bounds,
// whatever perturbation or artificial bounds were in place when the run stopped. It is not
// the objective of the basis the run stopped on.

@Suite struct CheckedDualBoundTests {
    static let methods: [Simplex.Method] = [.dual, .primal]

    /// A dual run on the engine's own scaled copy, stopped after `limit` iterations.
    static func stopped(
        _ lp: CompiledLP, at limit: Int, perturbation: Simplex.Perturbation = .onStall
    ) async throws -> SimplexOutcome {
        var engine = Simplex(.dual, perturbation: perturbation, presolve: false)
            .makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        return try await engine.run(
            method: .dual, warmStart: .none, cutoff: nil, iterationLimit: limit, gate: &gate)
    }

    /// The row's check: 30 generated LPs with a known optimum, stopped at 5, 20 and 50
    /// iterations. A bound that is reported is at most the optimum. The counts keep the check
    /// from passing on runs that never stop or never report a bound.
    @Test(arguments: [Simplex.Perturbation.onStall, .always])
    func aStoppedDualRunReportsACheckedBound(_ perturbation: Simplex.Perturbation) async throws {
        let suite = InstanceGenerator.constructedSuite(count: 30, seed: 3_303)
        var stoppedRuns = 0
        var boundsOfStoppedRuns = 0
        for instance in suite {
            let optimum = instance.lp.sense == .maximize ? -instance.objective : instance.objective
            for limit in [5, 20, 50] {
                let outcome = try await Self.stopped(instance.lp, at: limit, perturbation: perturbation)
                let isStopped = outcome.status == .iterationLimit
                if isStopped { stoppedRuns += 1 }
                guard let bound = outcome.dualBound else { continue }
                if isStopped { boundsOfStoppedRuns += 1 }
                #expect(
                    bound <= optimum + 1e-7 * (1 + abs(optimum)),
                    "seed \(instance.seed), limit \(limit), \(outcome.status): bound \(bound), optimum \(optimum)")
            }
        }
        #expect(stoppedRuns > 0, "no run was stopped by its limit")
        #expect(boundsOfStoppedRuns > 0, "no stopped run reported a bound: \(stoppedRuns) stopped")
        print("STB-03.3 \(perturbation): \(stoppedRuns) of 90 runs stopped, \(boundsOfStoppedRuns) with a bound")
    }

    // What the step confirmed beside its row.

    /// Of the runs of `aStoppedDualRunReportsACheckedBound` that stop at their limit, those the
    /// engine itself reports as dual feasible, and those of them that carry no bound.
    static func dualFeasibleStops(
        _ perturbation: Simplex.Perturbation
    ) async throws -> (dualFeasible: Int, withoutABound: Int) {
        var dualFeasible = 0
        var withoutABound = 0
        for instance in InstanceGenerator.constructedSuite(count: 30, seed: 3_303) {
            for limit in [5, 20, 50] {
                let outcome = try await stopped(instance.lp, at: limit, perturbation: perturbation)
                guard outcome.status == .iterationLimit, outcome.dualFeasible else { continue }
                dualFeasible += 1
                if outcome.dualBound == nil { withoutABound += 1 }
            }
        }
        return (dualFeasible, withoutABound)
    }

    /// A run that stops on a basis the engine calls dual feasible has multipliers that prove a
    /// bound: it carries one.
    static func expectEveryDualFeasibleStopCarriesABound(_ perturbation: Simplex.Perturbation) async throws {
        let counts = try await dualFeasibleStops(perturbation)
        #expect(counts.dualFeasible > 0, "\(perturbation): no stopped run is dual feasible")
        #expect(
            counts.withoutABound == 0,
            "\(perturbation): \(counts.withoutABound) of \(counts.dualFeasible) stopped runs that are dual feasible carry no bound")
    }

    /// Before STB-03.3 an outcome carried a bound only when its basis was dual feasible: one
    /// that is infeasible, unbounded or a failure carried none, and neither did its analysis.
    static func expectNoBound(_ outcome: SimplexOutcome, _ label: String) {
        #expect(outcome.dualBound == nil, "\(label): \(outcome.status) with the bound \(outcome.dualBound ?? .nan)")
    }

    /// Confirmed: with costs perturbed only on a stall, no stop the engine calls dual feasible
    /// is left without a bound.
    @Test func aDualFeasibleStopCarriesABoundWhenCostsAreNotPerturbed() async throws {
        try await Self.expectEveryDualFeasibleStopCarriesABound(.onStall)
    }

    /// With costs perturbed from the first iteration (`.always`), no stop the engine calls
    /// dual feasible is left without a bound either: 29 of the 90 runs stop on a basis called
    /// dual feasible, and each of the 29 carries one. A run concluded with its costs still
    /// perturbed has its multipliers and reduced costs recomputed on the true costs (`conclude`,
    /// review of group STB-06, finding 2), and the bound and "dual feasible" are said of those.
    /// Moved, its body unchanged, from `CheckedDualBoundFindingTests`, where it failed while
    /// the multipliers held were those of the perturbed costs (25 of 29 such stops without a
    /// bound when the review measured it).
    @Test func aDualFeasibleStopCarriesABoundUnderPerturbedCosts() async throws {
        try await CheckedDualBoundTests.expectEveryDualFeasibleStopCarriesABound(.always)
    }

    /// Confirmed: a bound of an unbounded problem would be false whatever its value, and none
    /// of 20 unbounded problems, by either method, ends with one.
    @Test(arguments: methods)
    func anUnboundedOutcomeCarriesNoBound(_ method: Simplex.Method) async throws {
        var unbounded = 0
        for (index, problem) in InstanceGenerator.unboundedSuite(count: 20, seed: 3_304, maxSize: (20, 40)).enumerated() {
            let outcome = try await InfeasibilityCertificateGateTests.run(problem.lp, method)
            if outcome.status == .unbounded { unbounded += 1 }
            Self.expectNoBound(outcome, "unbounded problem \(index), \(method)")
        }
        #expect(unbounded == 20, "\(unbounded) of 20 runs ended unbounded")
    }

    // Review of STB-03.3, finding 4: the row's test asks only that a bound is not above the
    // optimum, which any multipliers give on the right problem. These ask that the bound is
    // the one of the run's own multipliers on the problem the run solved: at an optimum it is
    // the objective. Multipliers read in another space, or bounds of a node left out, give
    // another number.

    /// An optimal run from scratch on a scaled engine, and those of them without a bound.
    static func expectAnOptimalRunsBoundIsItsObjective(_ method: Simplex.Method) async throws {
        var optimal = 0
        var withoutABound = 0
        for instance in InstanceGenerator.constructedSuite(count: 30, seed: 3_305) {
            var engine = Simplex(method, presolve: false).makeEngine(for: instance.lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let outcome = try await engine.run(
                method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            guard outcome.status == .optimal else { continue }
            optimal += 1
            guard let bound = outcome.dualBound else {
                withoutABound += 1
                continue
            }
            #expect(
                abs(bound - outcome.objective) <= 1e-7 * (1 + abs(outcome.objective)),
                "seed \(instance.seed), \(method): bound \(bound), objective \(outcome.objective)")
        }
        #expect(optimal == 30, "\(optimal) of 30 runs ended optimal")
        #expect(withoutABound == 0, "\(method): \(withoutABound) of \(optimal) optimal runs carry no bound")
    }

    /// A node: the optimum is cut off by an upper bound 0.1 below a column's value, and the
    /// dual method goes on from the parent's basis, as branch and bound does.
    static func expectAnOptimalNodesBoundIsItsObjective() async throws {
        var nodes = 0
        var withoutABound = 0
        for instance in InstanceGenerator.constructedSuite(count: 30, seed: 3_306) {
            let lp = instance.lp
            var engine = Simplex(.dual, presolve: false).makeEngine(for: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let root = try await engine.run(
                method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            guard root.status == .optimal,
                  let j = (0..<lp.n).first(where: { root.x[$0] - lp.xl[$0] > 0.2 }) else { continue }
            let change = BoundChange(column: Int32(j), lower: lp.xl[j], upper: root.x[j] - 0.1)
            let node = try await engine.run(
                method: .dual, warmStart: .incremental(parent: root.basis, changes: [change]), cutoff: nil,
                iterationLimit: nil, gate: &gate)
            guard node.status == .optimal else { continue }
            nodes += 1
            guard let bound = node.dualBound else {
                withoutABound += 1
                continue
            }
            #expect(
                abs(bound - node.objective) <= 1e-7 * (1 + abs(node.objective)),
                "seed \(instance.seed), column \(j): bound \(bound), objective \(node.objective), root \(root.objective)")
        }
        #expect(nodes >= 10, "\(nodes) of 30 nodes ended optimal")
        #expect(withoutABound == 0, "\(withoutABound) of \(nodes) optimal nodes carry no bound")
        print("STB-03.3 nodes: \(nodes) optimal, \(withoutABound) without a bound")
    }

    @Test(arguments: methods)
    func anOptimalRunsBoundIsItsObjective(_ method: Simplex.Method) async throws {
        try await Self.expectAnOptimalRunsBoundIsItsObjective(method)
    }

    @Test func anOptimalNodesBoundIsItsObjective() async throws {
        try await Self.expectAnOptimalNodesBoundIsItsObjective()
    }

    /// Review of STB-03.3, finding 1 (a regression of the step, fixed: `SimplexEngine.run` takes
    /// the face off before a stopped or failed run concludes). min −x1 − x2 with x1 + x2 ≤ 1.5
    /// and 0 ≤ x ≤ 1: the minimum is −1.5. A crossover's face holds x1 at 0, where the minimum
    /// is −1. A run stopped during the pass on the face reached `conclude` with the face in
    /// place, and its bound was proven on the face: −1, on the outcome and in the analysis
    /// (`handoff/redgreen-stb03/stb03.3-review-findings-run.txt`, red; green after the fix in
    /// `stb03.3-finding1-after-fix-run.txt`, the assertions unchanged). The control is the
    /// same stop without a face.
    @Test func aRunStoppedOnAFaceCarriesNoBoundOfTheFace() async throws {
        let lp = denseLP(c: [-1, -1], rows: [[1, 1]], rl: [-inf], ru: [1.5], xl: [0, 0], xu: [1, 1])
        for face in [[], [BoundChange(column: 0, lower: 0, upper: 0)]] {
            var engine = Simplex(.primal, presolve: false, scaling: .none)
                .makeEngine(for: lp, context: SolveContext())
            var gate = WorkGate(deadline: .after(seconds: 0), checkEvery: 1)
            let outcome = try await engine.run(
                method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate, face: face)
            guard case .stopped = outcome.status else {
                Issue.record("expected a stop, got \(outcome.status)")
                continue
            }
            let label = face.isEmpty ? "no face" : "x1 held at 0"
            if let bound = outcome.dualBound {
                #expect(bound <= -1.5 + 1e-9, "\(label): the outcome's bound is \(bound), the minimum is -1.5")
            }
            let analysis = Simplex.postsolved(outcome, presolve: .identity(lp), original: lp, seconds: 0, warnings: [])
            if let bound = analysis.bound {
                #expect(bound <= -1.5 + 1e-9, "\(label): the analysis reports the bound \(bound), the minimum is -1.5")
            }
        }
    }
}

// What STB-03.3 found beside its row: a suite of its own, each test failing on the code as it
// stands, with no known-issue wrapper, as the findings of the review of STB-03.2 are kept
// (`DualBoundReviewFindingTests`). Nothing is repaired. The record of the failing run is
// `verification/implementation/handoff/redgreen-stb03/stb03.3-findings-red-run.txt`.

@Suite struct CheckedDualBoundFindingTests {
    /// FINDING (to decide). x + y ≥ 1 with x, y ≤ 0.25 and costs 1, 1: the outcome of this
    /// infeasible problem now carries the bound 1, and the public analysis reports it beside
    /// the status `.infeasible`. The number is no false claim (a problem with no point has no
    /// value below it), but it was `nil` before the step.
    @Test(arguments: CheckedDualBoundTests.methods)
    func anInfeasibleOutcomeCarriesNoBound(_ method: Simplex.Method) async throws {
        let lp = InfeasibilityCertificateGateTests.unrepairableRow()
        let outcome = try await InfeasibilityCertificateGateTests.run(lp, method)
        #expect(outcome.status == .infeasible)
        CheckedDualBoundTests.expectNoBound(outcome, "the engine, \(method)")
        let analysis = try await Simplex(method, presolve: false).solve(lp)
        #expect(analysis.status == .infeasible, "\(analysis.status)")
        #expect(analysis.bound == nil, "the analysis, \(method): \(analysis.status) with the bound \(analysis.bound ?? .nan)")
    }

    /// FINDING (to decide). The same problem with the engine's certificate refused on demand:
    /// the engine reports a numerical failure, which claims nothing, and it now carries the
    /// bound 1. `Simplex.secondRun` clears the bound of a failure it reports itself; the
    /// engine's own does not.
    @Test(arguments: CheckedDualBoundTests.methods)
    func aFailureOfTheEngineCarriesNoBound(_ method: Simplex.Method) async throws {
        let lp = InfeasibilityCertificateGateTests.unrepairableRow()
        let outcome = try await InfeasibilityCertificateGateTests.run(lp, method, rejecting: 1_000)
        guard case .numericalFailure = outcome.status else {
            Issue.record("expected a failure, got \(outcome.status)")
            return
        }
        CheckedDualBoundTests.expectNoBound(outcome, "certificate refused, \(method)")
    }

    /// REVIEW FINDING 2. The outcome's bound of a kept answer is checked since STB-03.3
    /// (`theAnswerKeptCarriesACheckedBound`), but no caller sees it: the analysis of an optimal
    /// answer reports its objective as its bound. On the model of that test the analysis says
    /// that about −10 is a bound of an optimum of −510 (§13.17 item 12 (a), not repaired).
    @Test(arguments: CheckedDualBoundTests.methods)
    func theAnalysisOfAKeptAnswerCarriesABoundAtMostTheOptimum(_ method: Simplex.Method) async throws {
        let (lp, optimum) = KeptAnswerTests.rowLP(c1: 5e-7, row: 1e9, column: 1e10)
        let run = try await SecondRunTests.scaledRun(lp, method)
        let kept = try await ChosenAnswerTests.secondRun(
            run.strategy, first: run.first, on: lp, faults: ChosenAnswerTests.failing()).outcome
        let analysis = Simplex.postsolved(kept, presolve: .identity(lp), original: lp, seconds: 0, warnings: [])
        let bound = try #require(analysis.bound)
        #expect(bound <= optimum + 1e-7 * (1 + abs(optimum)), "\(method): the analysis reports the bound \(bound), the optimum is \(optimum)")
    }

    /// FOUND by the second reader of STB-03.3 (`handoff/review-stb03-3/report-second-reader.md`),
    /// its case as proposed: costs −1000 and 1000 − 1e-5 on x1 − x2 = 0 with x ≥ 0. Along
    /// (1, 1) the objective falls by 1e-5 per unit: the problem is unbounded, and no number is
    /// a bound of it. At y = −1000 the second reduced cost is −1e-5, beyond the engine's dual
    /// tolerance and inside the drop limit of STB-03.2 (1e-7·1000): the checked bound drops it
    /// and gives 0 (§13.17 item 13 (b), now reached through the engine). The run does not end
    /// `.unbounded`: its ray is refused and it ends as a numerical failure, which this test
    /// does not ask about. The outcome and the analysis carry the bound 0.
    @Test(arguments: CheckedDualBoundTests.methods)
    func aProblemUnboundedInsideTheDropLimitCarriesNoBound(_ method: Simplex.Method) async throws {
        let lp = denseLP(c: [-1000, 1000 - 1e-5], rows: [[1, -1]], rl: [0], ru: [0], xl: [0, 0], xu: [inf, inf])
        let outcome = try await InfeasibilityCertificateGateTests.run(lp, method)
        CheckedDualBoundTests.expectNoBound(outcome, "unbounded inside the drop limit, \(method)")
        let analysis = Simplex.postsolved(outcome, presolve: .identity(lp), original: lp, seconds: 0, warnings: [])
        #expect(analysis.bound == nil, "the analysis, \(method): \(analysis.status) with the bound \(analysis.bound ?? .nan)")
    }
}
