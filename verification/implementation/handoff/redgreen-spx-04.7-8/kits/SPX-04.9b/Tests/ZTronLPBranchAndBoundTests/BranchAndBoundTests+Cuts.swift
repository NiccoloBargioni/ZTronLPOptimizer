// The cut loop in the search (specification v0.2 §6.8; group CUT-14): `BranchAndBound.search`
// runs `CutLoop.runCutLoop` after the root LP, searches the LP with the cuts that the loop
// kept, starts from its bound, and reports what it did.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

@Suite struct BranchAndBoundCutWiringTests {
    static let engines = [Simplex(.primal), Simplex(.dual)]

    /// Four binaries and one row: max 8a + 11b + 6c + 4d, 5a + 7b + 4c + 3d ≤ 14. The LP optimum
    /// is 22, the integer optimum 21.
    static func knapsack(minimize: Bool = false) -> CompiledLP { CutTests().roundsKnapsack(minimize: minimize) }

    /// The small pure-integer models of row CUT-12.6 (`CutTests.validityModel`): binaries,
    /// integers up to 3, mixed boxes in both senses, and equations without an integer point.
    static func model(_ k: Int) -> CompiledLP { CutTests().validityModel(k) }

    static func applied(_ summary: CutSummary) -> Int { summary.applied.values.reduce(0, +) }

    /// The root presolve without bound tightening by activity (rule M1, among the default
    /// rules since PRE-21.6, 2026-12-20), for the tests whose premise M1 changes: on their
    /// models M1 tightens bounds at the root, so the loop finds nothing to cut, the tree has
    /// one node, or the recorded counts of a search move. Their models and assertions are
    /// unchanged. Since PRE-23.5 (2026-12-22) also without integer rows (rule M3, a default
    /// rule since then), for the same reason: M3 decides the equations with even
    /// coefficients and an odd right-hand side at the root, before the loop and the tree
    /// these tests are about, and moves the recorded counts of models 14 and 21. The set
    /// is the one the tests were written and recorded with.
    static let withoutM1 = Presolve.Options.Rules.all.subtracting([.boundTightening, .integerRows])

    // MARK: CUT-14.1: the loop runs at the root

    /// Row CUT-14.1. With a family switched on the loop runs after the root LP of a model with
    /// integer columns; with `.none` it does not, and the summary is `.empty`.
    @Test func theCutLoopRunsAtTheRoot() async throws {
        for minimize in [false, true] {
            let lp = Self.knapsack(minimize: minimize)
            for engine in Self.engines {
                let on = try await BranchAndBound(engine: engine, cuts: .default).solve(lp)
                #expect(on.status == .optimal && abs(on.objectiveValue! - (minimize ? -21 : 21)) <= 1e-9)
                #expect(on.cuts.rounds > 0, "\(engine.method): \(on.cuts)")
                #expect(Self.applied(on.cuts) > 0 && on.cuts.rootBoundBefore != nil && on.cuts.rootBoundAfter != nil)
                let off = try await BranchAndBound(engine: engine, cuts: .none).solve(lp)
                #expect(off.status == .optimal && off.cuts == .empty)
            }
        }
    }

    /// One family is enough, and each is counted under its own name.
    @Test func oneFamilyAloneRunsTheLoop() async throws {
        let lp = Self.knapsack()
        let gomory = try await BranchAndBound(cuts: Cuts(knapsackCover: false)).solve(lp)
        #expect(gomory.cuts.rounds > 0 && gomory.cuts.applied[.knapsackCover] == nil)
        #expect(gomory.cuts.applied[.gomory, default: 0] > 0)
        let covers = try await BranchAndBound(cuts: Cuts(gomory: false)).solve(lp)
        #expect(covers.cuts.rounds > 0 && covers.cuts.applied[.gomory] == nil)
        #expect(covers.cuts.applied[.knapsackCover, default: 0] > 0)
        for analysis in [gomory, covers] {
            #expect(analysis.status == .optimal && abs(analysis.objectiveValue! - 21) <= 1e-9)
        }
    }

    /// The interior point's state is a `Basis` too (its crossover's): the loop runs.
    @Test func theLoopRunsAfterAnInteriorPointRoot() async throws {
        let analysis = try await BranchAndBound(engine: InteriorPoint(), cuts: .default).solve(Self.knapsack())
        #expect(analysis.status == .optimal && abs(analysis.objectiveValue! - 21) <= 1e-6)
        #expect(analysis.cuts.rounds > 0)
    }

    /// Where there is nothing to cut the summary stays empty: a model without integer columns
    /// (the loop is not called), and a root that is integral (it makes no round; only its
    /// seconds are counted).
    @Test func noLoopWithoutIntegerColumnsAndNoRoundAtAnIntegralRoot() async throws {
        let pure = denseMIP(
            c: [3, 5], rows: [[1, 0], [0, 2], [3, 2]], rl: [-inf, -inf, -inf], ru: [4, 12, 18], integer: [],
            sense: .maximize)
        let lpOnly = try await BranchAndBound(cuts: .default).solve(pure)
        #expect(lpOnly.status == .optimal && lpOnly.cuts == .empty)
        let corner = denseMIP(
            c: [-1, -1], rows: [[1, 0], [1, 2]], rl: [-inf, -inf], ru: [2, 8], xu: [9, 9], integer: [0, 1])
        let integral = try await BranchAndBound(cuts: .default).solve(corner)
        #expect(integral.status == .optimal && integral.cuts.withoutTime == .empty)
        // A root LP that is not optimal ends the search before the loop.
        let empty = denseMIP(c: [1, 1], rows: [[1, 1], [1, 1]], rl: [-inf, 3], ru: [1, inf], integer: [0, 1])
        let infeasible = try await BranchAndBound(cuts: .default).solve(empty)
        #expect(infeasible.status == .infeasible && infeasible.cuts == .empty)
    }

    // MARK: CUT-14.2: the tree searches the loop's LP from the loop's root

    /// Row CUT-14.2. 10 models in a debug build, 30 in a release build, each with both simplex
    /// engines: the search with cuts and the search without end with the same status, and where
    /// there is an integer point with the optimum by enumeration to 1e-6, at a point that is
    /// integral and feasible for the model as given.
    @Test func cutsDoNotChangeTheOptimum() async throws {
        #if DEBUG
            let models = 10
        #else
            let models = 30
        #endif
        var (withRounds, withKeptCuts, optimal) = (0, 0, 0)
        for k in 0..<models {
            let lp = Self.model(k)
            let expected = bruteForce(lp)
            for engine in Self.engines {
                let off = try await BranchAndBound(engine: engine, cuts: .none).solve(lp)
                let on = try await BranchAndBound(engine: engine, cuts: .default).solve(lp)
                let label = "model \(k), \(engine.method)"
                #expect(on.status == off.status, "\(label): \(on.status) with cuts, \(off.status) without")
                if on.cuts.rounds > 0 { withRounds += 1 }
                if on.cuts.kept > 0 { withKeptCuts += 1 }
                guard let expected else {
                    #expect(on.status == .infeasible && on.primal == nil, "\(label): \(on.status)")
                    continue
                }
                for (name, analysis) in [("with cuts", on), ("without", off)] {
                    #expect(analysis.status == .optimal, "\(label) \(name): \(analysis.status)")
                    guard let objective = analysis.objectiveValue, let x = analysis.primal else {
                        Issue.record("\(label) \(name): no incumbent")
                        continue
                    }
                    #expect(abs(objective - expected) <= 1e-6, "\(label) \(name): \(objective), enumeration \(expected)")
                    #expect(isIntegralAndFeasible(lp, x), "\(label) \(name)")
                }
                optimal += 1
            }
        }
        // The test is of searches on an LP with cuts: most models keep some.
        #expect(withRounds >= models && withKeptCuts >= models, "\(withRounds) searches with a round, \(withKeptCuts) with a kept cut")
        #expect(optimal >= models)
    }

    /// The tree starts from the loop's LP and bound, not from the relaxation as given: a search
    /// that may process the root alone has proved the loop's bound at least. On these
    /// maximizations the bound comes down by the cuts, by 1 or more.
    @Test func theTreeStartsFromTheBoundOfTheLoop() async throws {
        for (name, lp) in [("knapsack", Self.knapsack()), ("model 21", Self.model(21)), ("model 27", Self.model(27))] {
            for engine in Self.engines {
                let analysis = try await BranchAndBound(
                    engine: engine, heuristics: .none, cuts: .default, nodeLimit: 1, deterministic: true
                ).solve(lp)
                let label = "\(name), \(engine.method)"
                let (before, after) = (try #require(analysis.cuts.rootBoundBefore), try #require(analysis.cuts.rootBoundAfter))
                #expect(after <= before - 1, "\(label): the bound went from \(before) to \(after)")
                let bound = try #require(analysis.bound, "\(label): \(analysis.status)")
                #expect(bound <= after + 1e-9 * max(1, abs(after)), "\(label): the search proved \(bound), the loop \(after)")
            }
        }
    }

    /// With one worker and with several the tree's engines are built on the LP with the cuts:
    /// the same optimum, and the root alone proves it on the knapsack, where the cuts close
    /// the gap.
    @Test func everyWorkerSearchesTheLPWithTheCuts() async throws {
        for threads in [1, 4] {
            var context = SolveContext()
            context.threads = threads
            let knapsack = try await BranchAndBound(engine: Simplex(.dual), cuts: .default).solve(Self.knapsack(), context: context)
            #expect(knapsack.status == .optimal && abs(knapsack.objectiveValue! - 21) <= 1e-9)
            #expect(knapsack.nodesProcessed == 1 && knapsack.cuts.kept > 0, "\(threads) threads: \(knapsack.nodesProcessed) nodes")
            // A model whose search goes on after the root with cuts as rows.
            let lp = InstanceGenerator.randomMILP(rows: 12, columns: 60, seed: 4242, upper: 1)
            let off = try await BranchAndBound(engine: Simplex(.dual), cuts: .none).solve(lp, context: context)
            let on = try await BranchAndBound(engine: Simplex(.dual), cuts: .default).solve(lp, context: context)
            #expect(on.status == .optimal && off.status == .optimal)
            #expect(on.cuts.kept > 0 && on.nodesProcessed > 1, "\(threads) threads: \(on.cuts), \(on.nodesProcessed) nodes")
            // Both are within the default gap of the optimum.
            let allowance = 2 * 1e-4 * max(1, abs(off.objectiveValue!))
            #expect(abs(on.objectiveValue! - off.objectiveValue!) <= allowance, "\(threads) threads: \(on.objectiveValue!), \(off.objectiveValue!)")
            #expect(isIntegralAndFeasible(lp, on.primal!))
        }
    }

    // MARK: CUT-14.3: an infeasible loop ends the search

    /// Row CUT-14.3: 2x + 2y = 3 over integers in [0, 3] has no integer point.
    ///
    /// The loop does not prove it on this model (its one tableau row has integer coefficients
    /// only, and the separator refuses it): the search answers by branching, with cuts and
    /// without. `anInfeasibleLoopEndsTheSearchBeforeTheTree` is the test of the path.
    @Test func anInfeasibleCutLPEndsTheSearch() async throws {
        let lp = denseMIP(c: [1, 1], rows: [[2, 2]], rl: [3], ru: [3], xu: [3, 3], integer: [0, 1])
        #expect(bruteForce(lp) == nil)
        for engine in Self.engines {
            let analysis = try await BranchAndBound(engine: engine, cuts: .default).solve(lp)
            #expect(analysis.status == .infeasible && analysis.primal == nil && analysis.objectiveValue == nil)
        }
    }

    /// Models whose LP with the cuts of some round has no point (equations with even
    /// coefficients and an odd right-hand side): the answer is `.infeasible` with the root
    /// analysis, the summary of the loop, and no node. Without cuts the tree is what proves
    /// it, in several nodes.
    @Test func anInfeasibleLoopEndsTheSearchBeforeTheTree() async throws {
        for k in [4, 19, 29] {
            let lp = Self.model(k)
            #expect(bruteForce(lp) == nil)
            for engine in Self.engines {
                let label = "model \(k), \(engine.method)"
                let on = try await BranchAndBound(engine: engine, cuts: .default, presolveRules: Self.withoutM1).solve(lp)
                #expect(on.status == .infeasible && on.primal == nil && on.bound == nil, "\(label): \(on.status)")
                #expect(on.nodesProcessed == 0 && on.nodesOpen == 0 && on.lpIterations == 0, "\(label): \(on.nodesProcessed) nodes")
                #expect(on.cuts.rounds > 0 && on.cuts.kept == Self.applied(on.cuts), "\(label): \(on.cuts)")
                // The root analysis is of the relaxation as given, which has a point.
                #expect(on.root.status == .optimal && on.root.basis.basic.count == lp.m, "\(label)")
                let off = try await BranchAndBound(engine: engine, cuts: .none, presolveRules: Self.withoutM1).solve(lp)
                #expect(off.status == .infeasible && off.nodesProcessed > 1, "\(label): \(off.nodesProcessed) nodes without cuts")
            }
        }
    }

    // MARK: CUT-14.4: the rounds report their bounds

    /// The loop as the search runs it on `lp`: after the bounds-only presolve and the engine's
    /// root LP, from the root's checked bound. The loop is deterministic, so this is the run
    /// of the search.
    static func loopOfTheSearch(_ lp: CompiledLP, engine: Simplex) async throws -> (start: Double, result: CutLoopResult) {
        let reduced = Presolve.run(lp, tolerances: engine.searchTolerances, mode: .boundsOnly).reduced
        let context = SolveContext().nested()
        var worker = engine.makeWorker(lp: reduced, context: context)
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let objective, let x, _) = root.outcome else { throw WiringTestError.rootNotOptimal }
        let start = root.nodeBound(objective: objective, parent: -.infinity)
        let result = try await CutLoop.runCutLoop(
            lp: reduced, x: x, basis: root.state, objective: start, options: .default,
            tolerances: engine.searchTolerances, context: context, gate: &gate)
        return (start, result)
    }

    enum WiringTestError: Error { case rootNotOptimal }

    /// The models of `cutRoundsReportBoundImprovements`.
    static func roundModels() -> [(String, CompiledLP)] {
        [("knapsack", Self.knapsack()), ("knapsack as a minimization", Self.knapsack(minimize: true))]
            + [0, 3, 7, 8, 11, 12, 27].map { ("model \($0)", Self.model($0)) }
    }

    /// By how much of max(1, |bound|) a bound must be above the last one reported for the
    /// search to report it. The search has no named constant for it: it is the literal `1e-9`
    /// in `SearchTree.boundEvent` (`Sources/ZTronLPBranchAndBound/SearchTree.swift`), which a
    /// test cannot read.
    static let reportedImprovement = 1e-9

    /// The rounds of `bounds` that the search reports, by its own rule (`BranchAndBound.search`
    /// hands `SearchTree.boundEvent` each round that is above the root's bound and the rounds
    /// before it, and `boundEvent` reports one that is above the last one reported by more
    /// than `reportedImprovement` of it, with a floor of 1; before the rounds none is
    /// reported), and the others, each with the round before it (`start` before the first).
    static func roundsTheSearchReports(
        _ bounds: [Double], from start: Double
    ) -> (reported: [Double], quiet: [(before: Double, bound: Double)]) {
        var (reported, quiet) = ([Double](), [(before: Double, bound: Double)]())
        var (highest, lastReported, before) = (start, -Double.infinity, start)
        for bound in bounds {
            if bound > highest, bound > lastReported + reportedImprovement * max(1, abs(bound)) {
                reported.append(bound)
                lastReported = bound
            } else {
                quiet.append((before, bound))
            }
            highest = max(highest, bound)
            before = bound
        }
        return (reported, quiet)
    }

    /// Row CUT-14.4. The listener gets one `.boundImproved` for each round of the loop that
    /// raised the bound, with that round's bound to the last bit, in the order of the rounds,
    /// before any event of a node (a node count or an incumbent). The tree's own bound events
    /// go on from the last of them: no bound is reported twice, and none goes back.
    ///
    /// "Raised the bound" is read by the search's own rule (`roundsTheSearchReports`), since
    /// step SPX-04.8. Until then the test took every round whose bound was above the round
    /// before in any bit and asserted that it was so by more than 1e-9, which held while a
    /// round that did not improve returned the bits of the round before. With the conclusion
    /// on kept factors, the default, two solves of one vertex differ in their last bits:
    /// on model 7 a round returns −127.00000011075007 after −127.00000011075024 (primal) and
    /// −127.00000011075008 after −127.00000011075053 (dual), which the old reading counted as
    /// a fifth improvement and the search, rightly, does not report
    /// (`aRoundTheSearchDoesNotReportMovesTheBoundInItsLastBitsOnly`).
    @Test func cutRoundsReportBoundImprovements() async throws {
        var (severalImprovements, events) = (0, 0)
        for (name, lp) in Self.roundModels() {
            for engine in Self.engines {
                let label = "\(name), \(engine.method)"
                let (start, loop) = try await Self.loopOfTheSearch(lp, engine: engine)
                let flip: Double = lp.sense == .maximize ? -1 : 1
                // The rounds that raised the bound by the search's rule.
                let expected = Self.roundsTheSearchReports(loop.roundBounds, from: start).reported.map { flip * $0 }
                #expect(!expected.isEmpty, "\(label): no round raised the bound")
                if expected.count >= 2 { severalImprovements += 1 }

                let tap = EventTap()
                var context = SolveContext()
                context.progress = tap.callback
                let analysis = try await BranchAndBound(engine: engine, cuts: .default, deterministic: true)
                    .solve(lp, context: context)
                let recorded = await tap.finish()
                #expect(analysis.cuts.withoutTime == loop.summary.withoutTime, "\(label): the search ran another loop")

                var bounds: [Double] = []
                var firstNodeEvent: Int? = nil
                var lastRoundEvent: Int? = nil
                for (index, event) in recorded.enumerated() {
                    switch event {
                    case .boundImproved(let bound, _):
                        bounds.append(bound)
                        if bounds.count == expected.count { lastRoundEvent = index }
                    case .nodes, .newIncumbent:
                        if firstNodeEvent == nil { firstNodeEvent = index }
                    default: break
                    }
                }
                #expect(Array(bounds.prefix(expected.count)) == expected, "\(label): \(bounds) reported, the rounds gave \(expected)")
                if let lastRoundEvent, let firstNodeEvent {
                    #expect(lastRoundEvent < firstNodeEvent, "\(label): a node event came before the bound of a round")
                }
                // In the minimization form every bound reported is above the one before it.
                let raised = bounds.map { flip * $0 }
                #expect(zip(raised, raised.dropFirst()).allSatisfy { $0 < $1 }, "\(label): \(bounds)")
                events += expected.count
            }
        }
        #expect(severalImprovements >= 8 && events >= 40, "\(severalImprovements) loops with two improving rounds, \(events) events")
    }

    /// What `cutRoundsReportBoundImprovements` rests on since the conclusion on kept factors
    /// is the default: on its models, under both methods, a round that the search does not
    /// report differs from the round before by rounding only. Measured 2026-12-22 (debug), as
    /// a part of max(1, |bound|): two such rounds move at all, both on model 7, by 3.6e-15
    /// (dual: −127.00000011075008 after −127.00000011075053) and by 1.3e-15 (primal:
    /// −127.00000011075007 after −127.00000011075024); every other one returns the bits of
    /// the round before. The bound asserted, 4e-14, is ten times the largest difference
    /// measured and far below 1e-12. The test prints what it measures.
    @Test func aRoundTheSearchDoesNotReportMovesTheBoundInItsLastBitsOnly() async throws {
        var (quiet, moved, largest) = (0, 0, 0.0)
        for (name, lp) in Self.roundModels() {
            for engine in Self.engines {
                let (start, loop) = try await Self.loopOfTheSearch(lp, engine: engine)
                for (before, bound) in Self.roundsTheSearchReports(loop.roundBounds, from: start).quiet {
                    let step = abs(bound - before) / max(1, abs(bound))
                    #expect(step <= 4e-14, "\(name), \(engine.method): \(before) and then \(bound)")
                    quiet += 1
                    if step > 0 { moved += 1 }
                    largest = max(largest, step)
                }
            }
        }
        print("SPX-04.9 | rounds the search does not report: \(quiet), moved: \(moved), largest step: \(largest)")
        #expect(moved >= 2, "\(quiet) rounds that the search does not report, \(moved) of them moved, by \(largest) at most")
    }

    /// Without cuts nothing is reported before the root is expanded, and with cuts whose loop
    /// makes no round the events are those of the search without cuts.
    @Test func noRoundReportsNoBound() async throws {
        let corner = denseMIP(
            c: [-1, -1], rows: [[1, 0], [1, 2]], rl: [-inf, -inf], ru: [2, 8], xu: [9, 9], integer: [0, 1])
        var sequences: [[SolverEvent]] = []
        for cuts in [Cuts.none, .default] {
            let tap = EventTap()
            var context = SolveContext()
            context.progress = tap.callback
            let analysis = try await BranchAndBound(cuts: cuts, deterministic: true).solve(corner, context: context)
            #expect(analysis.status == .optimal && analysis.cuts.rounds == 0)
            sequences.append(BranchAndBoundDeterminismTests.strip(await tap.finish()))
        }
        #expect(sequences[0] == sequences[1])
        #expect(sequences[0].contains { if case .boundImproved = $0 { true } else { false } })
    }

    // MARK: CUT-14.5: the analysis

    /// Row CUT-14.5. `root` is the engine's analysis of the relaxation as given: the same with
    /// cuts as without, with a basis of the model's own rows. `cuts` is the loop's summary: its
    /// bound before is the root's objective to 1e-9, its bound after is the tighter one, and it
    /// keeps no more cuts than it applied.
    @Test func theRootAnalysisIgnoresCuts() async throws {
        let models: [(String, CompiledLP)] =
            [("knapsack", Self.knapsack()), ("knapsack as a minimization", Self.knapsack(minimize: true))]
            + (0..<9).map { ("model \($0)", Self.model($0)) }
        for (name, lp) in models {
            for engine in Self.engines {
                let label = "\(name), \(engine.method)"
                let off = try await BranchAndBound(
                    engine: engine, cuts: .none, deterministic: true, presolveRules: Self.withoutM1
                ).solve(lp)
                let on = try await BranchAndBound(
                    engine: engine, cuts: .default, deterministic: true, presolveRules: Self.withoutM1
                ).solve(lp)
                #expect(on.root.status == off.root.status && on.root.objectiveValue == off.root.objectiveValue, "\(label)")
                #expect(on.root.primal == off.root.primal && on.root.basis == off.root.basis, "\(label)")
                #expect(on.root.iterations == off.root.iterations && on.finalBasis == off.finalBasis, "\(label)")
                #expect(on.root.basis.status.count == lp.n + lp.m && on.root.basis.basic.count == lp.m, "\(label)")
                let summary = on.cuts
                #expect(summary.rounds > 0 && summary.rounds <= Cuts.default.maxRounds, "\(label): \(summary.rounds) rounds")
                let (root, before, after) = (
                    try #require(on.root.objectiveValue), try #require(summary.rootBoundBefore),
                    try #require(summary.rootBoundAfter))
                #expect(abs(root - before) <= 1e-9, "\(label): the root has \(root), the summary \(before)")
                // In the sense of the model: a maximization's bound comes down.
                #expect(lp.sense == .maximize ? after <= before : after >= before, "\(label): \(before) to \(after)")
                #expect(summary.kept <= Self.applied(summary), "\(label): \(summary.kept) kept of \(Self.applied(summary))")
                #expect(summary.lpIterations > 0 && summary.seconds >= 0, "\(label)")
                // The analysis of an optimal search holds the model's point, not the cut LP's.
                if on.status == .optimal { #expect(on.primal?.count == lp.n && isIntegralAndFeasible(lp, on.primal!), "\(label)") }
            }
        }
    }

    /// The LP iterations of the search do not count the loop's re-solves (finding 3 of the
    /// group's review: no test held it). On the knapsack the cuts close the gap, and without
    /// heuristics and probes the search solves one LP, the root's: `lpIterations` is the
    /// root's count, and the loop's own count is in the summary.
    @Test func theLoopsIterationsAreInTheSummaryAlone() async throws {
        for engine in Self.engines {
            let analysis = try await BranchAndBound(
                engine: engine, branching: .mostFractional, heuristics: .none, cuts: .default, deterministic: true
            ).solve(Self.knapsack())
            #expect(analysis.status == .optimal && analysis.nodesProcessed == 1, "\(engine.method): \(analysis.nodesProcessed) nodes")
            #expect(analysis.cuts.lpIterations > 0, "\(engine.method): the loop took no iteration")
            #expect(
                analysis.lpIterations == analysis.root.iterations,
                "\(engine.method): \(analysis.lpIterations) LP iterations, the root took \(analysis.root.iterations)")
        }
    }

    /// The root that the tree is handed has the objective and the reduced costs of the loop's
    /// last re-solve (finding 2 of the group's review: no test held either). Neither is in the
    /// answer; what they decide is in it. Four deterministic searches with the default cuts,
    /// with the nodes and the LP iterations recorded on 2026-12-18: with the reduced costs of
    /// the root LP in their place the first two take 3 nodes and the others 58 and 54
    /// iterations; with its objective, 3 nodes and 60 and 56 iterations.
    ///
    /// The primal row of seed 7003 was recorded anew on 2026-12-20 (56 → 54 LP iterations): since
    /// SPX-04.3 a node's LP that starts on the basic set the engine holds begins its primal
    /// pricing weights afresh, as a cold start does (§13.17 item 55 (h); with the weights kept
    /// the number is 56 again). Status, objective and nodes did not move. The numbers of the two
    /// wrong variants named above are the same after that change (both were built again by
    /// the closing review of group SPX-04, and each fails this test).
    ///
    /// These are records, not laws: a change to the loop, to a separator or to the tree moves
    /// them. Check the optimum (`cutsDoNotChangeTheOptimum` and the first two columns here)
    /// before recording them again.
    @Test func theTreeStartsFromTheNumbersOfTheLoopsLastReSolve() async throws {
        let recorded: [(seed: UInt64, method: Simplex.Method, optimum: Double, nodes: Int, lpIterations: Int)] = [
            (7003, .primal, 690.3613576892424, 2, 54), (7003, .dual, 690.3613576892424, 2, 43),
            (7001, .primal, 603.4202940304388, 4, 61), (7001, .dual, 603.4202940304388, 4, 57),
        ]
        for row in recorded {
            let lp = InstanceGenerator.randomMILP(
                rows: 8, columns: 20, seed: row.seed, integerFraction: 0.5, upper: 3, integralData: false)
            let analysis = try await BranchAndBound(engine: Simplex(row.method), cuts: .default, deterministic: true).solve(lp)
            let label = "seed \(row.seed), \(row.method)"
            #expect(analysis.status == .optimal && analysis.cuts.rounds > 0, "\(label): \(analysis.status)")
            #expect(abs((analysis.objectiveValue ?? .nan) - row.optimum) <= 1e-9 * row.optimum, "\(label)")
            #expect(analysis.nodesProcessed == row.nodes, "\(label): \(analysis.nodesProcessed) nodes")
            #expect(analysis.lpIterations == row.lpIterations, "\(label): \(analysis.lpIterations) LP iterations")
        }
    }

    // MARK: CUT-14.6: fewer nodes with cuts, and nothing changed without

    /// Row CUT-14.6. On the knapsack model, in both senses and with both engines, the search
    /// with the default cuts processes fewer nodes than the search without, and both prove the
    /// optimum 21 (−21 as a minimization). The search without cuts has to need more than one
    /// node, or the comparison would say nothing.
    @Test func aKnapsackModelNeedsFewerNodesWithCuts() async throws {
        for minimize in [false, true] {
            let lp = Self.knapsack(minimize: minimize)
            let optimum = minimize ? -21.0 : 21.0
            for engine in Self.engines {
                let label = "knapsack\(minimize ? " as a minimization" : ""), \(engine.method)"
                let off = try await BranchAndBound(engine: engine, cuts: .none, deterministic: true).solve(lp)
                let on = try await BranchAndBound(engine: engine, cuts: .default, deterministic: true).solve(lp)
                #expect(off.status == .optimal && abs(off.objectiveValue! - optimum) <= 1e-9, "\(label): without cuts \(off.status)")
                #expect(on.status == .optimal && abs(on.objectiveValue! - optimum) <= 1e-9, "\(label): with cuts \(on.status)")
                #expect(off.nodesProcessed > 1, "\(label): \(off.nodesProcessed) nodes without cuts")
                #expect(
                    on.nodesProcessed < off.nodesProcessed,
                    "\(label): \(on.nodesProcessed) nodes with cuts, \(off.nodesProcessed) without")
            }
        }
    }

    /// Without cuts, which is the default, the search is what it was before the cut loop was
    /// wired in: the status, the objective, the nodes, the LP iterations, the incumbents, the
    /// events of the progress listener, and an empty cut summary. The numbers of the table were
    /// recorded on 2026-12-18 on the code before group CUT-14, with `deterministic: true`,
    /// `seed: 7` and one thread; a deliberate change to the search without cuts has to record
    /// them again. Each search runs twice, with the `cuts` parameter left out and with
    /// `cuts: .none` written out. (Since PRE-21.6, 2026-12-20, the default root presolve
    /// tightens bounds by rule M1, a deliberate change to the search without cuts: the table
    /// is compared with the search whose root presolve leaves M1 out, which is the search the
    /// numbers were recorded on. Since SPX-04.7, 2026-12-22, the simplex concludes on kept
    /// factors by default, a deliberate change too: the table is compared with the search
    /// whose node engine concludes after a factorization built afresh, `.afterRefactoring`.)
    @Test func aSearchWithoutCutsIsWhatItWasBeforeTheLoop() async throws {
        struct Recorded {
            let name: String
            let lp: CompiledLP
            let method: String
            let status: SolveStatus
            let objective: Double?
            let nodes: Int
            let lpIterations: Int
            let incumbents: Int
            let boundEvents: Int
            let events: Int
        }
        let random = InstanceGenerator.randomMILP(rows: 10, columns: 40, seed: 9, upper: 1)
        let mixed = InstanceGenerator.randomMILP(
            rows: 6, columns: 24, seed: 503, integerFraction: 0.5, upper: 2, integralData: false)
        let table: [Recorded] = [
            // lpIterations of this row recorded anew on 2026-12-20 (3190 → 3241), for the same reason as in
            // `theTreeStartsFromTheNumbersOfTheLoopsLastReSolve`: SPX-04.3, not the cut loop (§13.17 item 55 (h)).
            Recorded(name: "random 10x40", lp: random, method: "primal", status: .optimal, objective: 413, nodes: 426, lpIterations: 3241, incumbents: 10, boundEvents: 6, events: 22),
            Recorded(name: "random 10x40", lp: random, method: "dual", status: .optimal, objective: 413, nodes: 489, lpIterations: 2609, incumbents: 10, boundEvents: 7, events: 23),
            Recorded(name: "knapsack", lp: Self.knapsack(), method: "primal", status: .optimal, objective: 21, nodes: 7, lpIterations: 28, incumbents: 2, boundEvents: 3, events: 7),
            Recorded(name: "knapsack", lp: Self.knapsack(), method: "dual", status: .optimal, objective: 21, nodes: 7, lpIterations: 19, incumbents: 2, boundEvents: 3, events: 7),
            Recorded(name: "model 21", lp: Self.model(21), method: "primal", status: .optimal, objective: 159, nodes: 17, lpIterations: 74, incumbents: 2, boundEvents: 7, events: 11),
            Recorded(name: "model 21", lp: Self.model(21), method: "dual", status: .optimal, objective: 159, nodes: 18, lpIterations: 63, incumbents: 2, boundEvents: 7, events: 11),
            Recorded(name: "model 14", lp: Self.model(14), method: "primal", status: .infeasible, objective: nil, nodes: 48, lpIterations: 102, incumbents: 0, boundEvents: 6, events: 8),
            Recorded(name: "model 14", lp: Self.model(14), method: "dual", status: .infeasible, objective: nil, nodes: 48, lpIterations: 86, incumbents: 0, boundEvents: 6, events: 8),
            Recorded(name: "mixed 6x24", lp: mixed, method: "primal", status: .optimal, objective: 425.20215067985106, nodes: 2, lpIterations: 25, incumbents: 3, boundEvents: 1, events: 6),
            Recorded(name: "mixed 6x24", lp: mixed, method: "dual", status: .optimal, objective: 425.20215067985106, nodes: 2, lpIterations: 17, incumbents: 3, boundEvents: 1, events: 6),
        ]
        for row in table {
            let engine = Simplex(row.method == "primal" ? .primal : .dual, conclusion: .afterRefactoring)
            for written in [false, true] {
                let label = "\(row.name), \(row.method), cuts \(written ? "written out" : "left out")"
                let tap = EventTap()
                var context = SolveContext()
                context.threads = 1
                context.progress = tap.callback
                let search =
                    written
                    ? BranchAndBound(engine: engine, cuts: .none, deterministic: true, seed: 7, presolveRules: Self.withoutM1)
                    : BranchAndBound(engine: engine, deterministic: true, seed: 7, presolveRules: Self.withoutM1)
                let analysis = try await search.solve(row.lp, context: context)
                let events = await tap.finish()
                #expect(analysis.status == row.status, "\(label): \(analysis.status)")
                #expect(analysis.objectiveValue == row.objective, "\(label): \(String(describing: analysis.objectiveValue))")
                #expect(analysis.nodesProcessed == row.nodes, "\(label): \(analysis.nodesProcessed) nodes")
                #expect(analysis.lpIterations == row.lpIterations, "\(label): \(analysis.lpIterations) LP iterations")
                #expect(analysis.incumbents == row.incumbents, "\(label): \(analysis.incumbents) incumbents")
                let bounds = events.filter { if case .boundImproved = $0 { true } else { false } }.count
                #expect(bounds == row.boundEvents, "\(label): \(bounds) bound events")
                #expect(events.count == row.events, "\(label): \(events.count) events")
                #expect(analysis.cuts == .empty, "\(label): \(analysis.cuts)")
            }
        }
    }
}
