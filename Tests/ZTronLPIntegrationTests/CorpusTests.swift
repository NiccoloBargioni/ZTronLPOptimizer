import Foundation
import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Whether the long-running corpus cases run. An optimized build runs everything; a debug
/// build runs them only when ZTRONLP_SLOW_TESTS=1, because unoptimized code is an order of
/// magnitude slower on the largest instances. A test that does not run for this reason carries
/// `.enabled(if: Slow.enabled, Slow.reason)`, so that the run reports it as skipped; it never
/// returns early, which would count as a pass.
enum Slow {
    static let reason: Comment = "slow MIPLIB instances: they run in an optimized build (swift test -c release) or with ZTRONLP_SLOW_TESTS=1"
    static var enabled: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment["ZTRONLP_SLOW_TESTS"] == "1"
        #else
        return true
        #endif
    }
}

/// Oracle 2 and oracle 3 of §14.1 on the netlib corpus: every engine reaches the published
/// optimum to 1e-6 relative, and primal simplex, dual simplex and IPM + crossover agree to
/// 1e-7 relative.
@Suite struct NetlibCorpusTests {
    @Test(arguments: ReferenceValues.netlib)
    func everyEngineReachesThePublishedOptimumAndTheyAgree(_ instance: ReferenceInstance) async throws {
        let lp = try NetlibFixtures.load(instance.name)
        #expect(lp.m == instance.rows && lp.n == instance.columns)

        let primal = try await Simplex(.primal).solve(lp)
        let dual = try await Simplex(.dual).solve(lp)
        let interior = try await InteriorPoint(crossover: .lite).solve(lp)
        let automatic = try await Automatic().solve(lp)
        let results: [(String, SolveStatus, Double?)] = [
            ("primal simplex", primal.status, primal.objectiveValue),
            ("dual simplex", dual.status, dual.objectiveValue),
            ("interior point + crossover-lite", interior.status, interior.objectiveValue),
            ("automatic", automatic.status, automatic.objectiveValue),
        ]
        for (name, status, objective) in results {
            #expect(status == .optimal, "\(instance.name), \(name): \(status)")
            guard let objective else { continue }
            let error = ReferenceValues.relativeError(objective, reference: instance.optimalObjective)
            #expect(error <= ReferenceValues.relativeTolerance, "\(instance.name), \(name): \(objective) vs \(instance.optimalObjective)")
        }
        // Cross-engine agreement.
        guard let a = primal.objectiveValue, let b = dual.objectiveValue, let c = interior.objectiveValue else { return }
        let scale = max(1, abs(a))
        #expect(abs(a - b) <= 1e-7 * scale, "\(instance.name): primal \(a) vs dual \(b)")
        #expect(abs(a - c) <= 1e-7 * scale, "\(instance.name): primal \(a) vs interior point \(c)")

        // The interior point stays within its iteration budget, and crossover-lite within 20%
        // of a cold primal solve (§8.4).
        #expect(interior.iterations <= 40, "\(instance.name): \(interior.iterations) IPM iterations")
        if let crossover = interior.crossover {
            #expect(crossover.iterations <= max(10, primal.iterations / 5), "\(instance.name): crossover \(crossover.iterations) vs cold primal \(primal.iterations)")
        }
        // Both simplex bases are valid warm starts for each other.
        var context = SolveContext()
        context.warmStart = .basis(primal.basis)
        let rewarmed = try await Simplex(.dual).solve(lp, context: context)
        #expect(rewarmed.status == .optimal && rewarmed.iterations <= dual.iterations)
    }

    /// Each warm-start strategy reduces iterations vs a cold start on a modified instance (§14.2).
    @Test(arguments: ["share2b", "scagr7", "israel", "beaconfd", "stocfor1"])
    func warmStartsBeatColdStartsOnModifiedInstances(_ name: String) async throws {
        let lp = try NetlibFixtures.load(name)
        let first = try await Simplex(.dual).solve(lp)
        // Modify: scale every cost by a factor near 1.
        var rng = SeededGenerator(seed: 99)
        let costs = (0..<lp.n).map { lp.c[$0] * (1 + 0.02 * (rng.uniform() - 0.5)) }
        let modified = lp.withObjective(costs, constant: lp.c0)
        let cold = try await Simplex(.primal).solve(modified)
        #expect(cold.status == .optimal)

        var context = SolveContext()
        context.warmStart = .basis(first.basis)
        let fromBasis = try await Simplex(.primal).solve(modified, context: context)
        #expect(fromBasis.status == .optimal && fromBasis.iterations < cold.iterations, "\(name): basis \(fromBasis.iterations) vs cold \(cold.iterations)")

        context.warmStart = .primalPoint(try #require(first.primal))
        let fromPoint = try await Simplex(.primal).solve(modified, context: context)
        #expect(fromPoint.status == .optimal && fromPoint.iterations < cold.iterations, "\(name): point \(fromPoint.iterations) vs cold \(cold.iterations)")

        for analysis in [fromBasis, fromPoint] {
            #expect(abs(analysis.objectiveValue! - cold.objectiveValue!) <= 1e-7 * max(1, abs(cold.objectiveValue!)))
        }
    }
}

/// Oracles 2 and 3 on the MIPLIB 3 corpus: branch and bound with each node strategy, and
/// CP-SAT on the pure-integer instances, agree with the published optimum. The instances are fetched by `Scripts/fetch-miplib.sh`, not bundled; a
/// missing instance is reported as a known issue rather than a failure.
@Suite struct MIPLIBCorpusTests {
    /// The instances §14.2 lists CP-SAT for (its "Engines" column).
    static let cpSat: Set<String> = ["p0033", "stein27", "stein45", "enigma", "lseu", "mod008"]
    /// Instances that take minutes in an unoptimized build.
    static let slow: Set<String> = ["stein45", "lseu", "enigma", "mod008"]
    /// The same for CP-SAT as it runs by default, where every other worker solves a
    /// relaxation at each node.
    static let slowWithTheRelaxation: Set<String> = ["stein45", "lseu", "mod008", "p0201"]
    /// Instances the CP-SAT subset of §10.2 alone finds solutions for but does not close.
    /// mod008 is six covering rows over 319 binaries: proving 307 optimal by clause learning,
    /// with no bound over the rows together, is out of its reach — the risk the table of §15
    /// names ("weak on hard combinatorial instances"). The LP propagator, on by default,
    /// closes it, and so does branch and bound.
    static let unprovenWithoutTheRelaxation: Set<String> = ["mod008"]

    /// Seconds a case may take before it counts as a failure. The cases of this suite run
    /// side by side, so this is several times what any of them needs alone, and under
    /// instrumentation it grows with everything else (`ZTRONLP_LATENCY_SCALE`).
    static var generousLimit: Double { 240 * LivenessHarness.instrumentationScale }

    /// The cases of one parameterized test, split in two: the instances that run in every
    /// build, and the slow ones, which run only when `Slow.enabled` and are otherwise reported
    /// as skipped. Together they are the whole list.
    struct Cases: Sendable {
        let everyBuild: [ReferenceInstance]
        let slowOnly: [ReferenceInstance]
        init(_ all: [ReferenceInstance], slow: Set<String>) {
            everyBuild = all.filter { !slow.contains($0.name) }
            slowOnly = all.filter { slow.contains($0.name) }
        }
    }
    static let branchAndBoundCases = Cases(ReferenceValues.miplib3, slow: MIPLIBCorpusTests.slow)
    static let cpSatCases = Cases(ReferenceValues.miplib3.filter(\.pureInteger), slow: MIPLIBCorpusTests.slowWithTheRelaxation)
    static let cpSatWithoutTheLPPropagatorCases = Cases(ReferenceValues.miplib3.filter { MIPLIBCorpusTests.cpSat.contains($0.name) }, slow: MIPLIBCorpusTests.slow)

    /// The split, as HANDBOOK "Testing" states it: twelve of the 23 cases are slow. Every
    /// instance is a case of exactly one half.
    @Test func theSplitIsTheOneTheHandbookStates() {
        let expected: [(cases: Cases, total: Int, slow: [String])] = [
            (Self.branchAndBoundCases, 10, ["enigma", "lseu", "mod008", "stein45"]),
            (Self.cpSatCases, 7, ["lseu", "mod008", "p0201", "stein45"]),
            (Self.cpSatWithoutTheLPPropagatorCases, 6, ["enigma", "lseu", "mod008", "stein45"]),
        ]
        for (cases, total, slow) in expected {
            #expect(cases.everyBuild.count + cases.slowOnly.count == total)
            #expect(cases.slowOnly.map(\.name).sorted() == slow)
            #expect(Set(cases.everyBuild.map(\.name)).isDisjoint(with: slow))
        }
    }

    static func load(_ instance: ReferenceInstance) throws -> CompiledLP? {
        guard let lp = try Corpora.loadMIPLIB3(instance.name) else {
            withKnownIssue("\(instance.name) has not been fetched; run Scripts/fetch-miplib.sh") {
                Issue.record("missing corpus file")
            }
            return nil
        }
        return lp
    }

    @Test(arguments: MIPLIBCorpusTests.branchAndBoundCases.everyBuild)
    func branchAndBoundWithBothStrategies(_ instance: ReferenceInstance) async throws {
        try await checkBranchAndBoundWithBothStrategies(instance)
    }

    @Test(.enabled(if: Slow.enabled, Slow.reason), arguments: MIPLIBCorpusTests.branchAndBoundCases.slowOnly)
    func branchAndBoundWithBothStrategiesOnTheSlowInstances(_ instance: ReferenceInstance) async throws {
        try await checkBranchAndBoundWithBothStrategies(instance)
    }

    func checkBranchAndBoundWithBothStrategies(_ instance: ReferenceInstance) async throws {
        guard let lp = try Self.load(instance) else { return }
        #expect(lp.m == instance.rows && lp.n == instance.columns)
        var context = SolveContext()
        context.timeLimit = Self.generousLimit
        for (name, strategy) in [("Simplex(.primal)", BranchAndBound()), ("Simplex(.dual)", BranchAndBound(engine: Simplex(.dual)))] {
            let analysis = try await strategy.solve(lp, context: context)
            #expect(analysis.status == .optimal, "\(instance.name), \(name): \(analysis.status)")
            guard let objective = analysis.objectiveValue, let x = analysis.primal else { continue }
            // The gap tolerance is 1e-4 relative, so that is how close the answer has to be.
            let error = ReferenceValues.relativeError(objective, reference: instance.optimalObjective)
            #expect(error <= 1e-4, "\(instance.name), \(name): \(objective) vs \(instance.optimalObjective)")
            for column in lp.integerColumns { #expect(abs(x[Int(column)] - x[Int(column)].rounded()) <= 1e-6) }
            let violation = lp.maxViolation(at: x)
            #expect(violation.bounds <= 1e-6 && violation.rows <= 1e-5, "\(instance.name), \(name): \(violation)")
            #expect(analysis.root.status == .optimal && analysis.root.objectiveValue! <= objective + 1e-6 * max(1, abs(objective)))
        }
    }

    // MARK: With the default cuts (specification v0.2 §6.8; rows CUT-17.1 and CUT-17.2)

    /// The search with `cuts: .default` reaches the published optimum with the given node engine.
    /// The root analysis stays that of the relaxation without cuts, so the same bound checks
    /// as above hold.
    func checkWithCuts<Engine: NodeLPStrategy>(
        _ instance: ReferenceInstance, engine: Engine, name: String
    ) async throws where Engine.Analysis: SolutionAnalysis {
        guard let lp = try Self.load(instance) else { return }
        var context = SolveContext()
        context.timeLimit = Self.generousLimit
        let analysis = try await BranchAndBound(engine: engine, cuts: .default).solve(lp, context: context)
        // The message carries the answer's numbers and warnings since 2026-12-24: one run of 20 on
        // stein27 with dual nodes ended `.feasible(stoppedBy: .searchExhausted)` on a crowded
        // machine and left nothing to say why (specification v0.2 §13.17 item 88 (c)).
        #expect(
            analysis.status == .optimal,
            "\(instance.name), \(name): \(analysis.status), objective \(String(describing: analysis.objectiveValue)), bound \(String(describing: analysis.bound)), \(analysis.nodesProcessed) nodes, warnings \(analysis.warnings)")
        guard let objective = analysis.objectiveValue, let x = analysis.primal else { return }
        let error = ReferenceValues.relativeError(objective, reference: instance.optimalObjective)
        #expect(error <= 1e-4, "\(instance.name), \(name): \(objective) vs \(instance.optimalObjective)")
        for column in lp.integerColumns { #expect(abs(x[Int(column)] - x[Int(column)].rounded()) <= 1e-6) }
        let violation = lp.maxViolation(at: x)
        #expect(violation.bounds <= 1e-6 && violation.rows <= 1e-5, "\(instance.name), \(name): \(violation)")
        #expect(analysis.root.status == .optimal && analysis.root.objectiveValue! <= objective + 1e-6 * max(1, abs(objective)))
    }

    /// Row CUT-17.1: the primal node engine, the instances of the debug subset in every build.
    @Test(arguments: MIPLIBCorpusTests.branchAndBoundCases.everyBuild)
    func miplib3WithCutsPrimalNodes(_ instance: ReferenceInstance) async throws {
        try await checkWithCuts(instance, engine: Simplex(.primal), name: "Simplex(.primal), cuts")
    }

    @Test(.enabled(if: Slow.enabled, Slow.reason), arguments: MIPLIBCorpusTests.branchAndBoundCases.slowOnly)
    func miplib3WithCutsPrimalNodesOnTheSlowInstances(_ instance: ReferenceInstance) async throws {
        try await checkWithCuts(instance, engine: Simplex(.primal), name: "Simplex(.primal), cuts")
    }

    /// Row CUT-17.2: the dual node engine. `egout` is not among its cases, in either build: with
    /// the default cuts and more than one worker the dual engine ends it in a numerical failure
    /// (six of six runs on 2026-12-18, debug and release; a deterministic search reaches
    /// 568.1007 every time). `MIPLIBCutFindingTests` holds it as an open finding, a failing test
    /// of its own, so that this test says what the others do. (Until the review of group CUT-17
    /// it was left out in debug only, on one release run that happened to pass.)
    static let dualWithCutsCases = MIPLIBCorpusTests.branchAndBoundCases.everyBuild.filter { $0.name != "egout" }

    @Test(arguments: MIPLIBCorpusTests.dualWithCutsCases)
    func miplib3WithCutsDualNodes(_ instance: ReferenceInstance) async throws {
        try await checkWithCuts(instance, engine: Simplex(.dual), name: "Simplex(.dual), cuts")
    }

    @Test(.enabled(if: Slow.enabled, Slow.reason), arguments: MIPLIBCorpusTests.branchAndBoundCases.slowOnly)
    func miplib3WithCutsDualNodesOnTheSlowInstances(_ instance: ReferenceInstance) async throws {
        try await checkWithCuts(instance, engine: Simplex(.dual), name: "Simplex(.dual), cuts")
    }

    // MARK: On the reduced problem (specification v0.2 §7.7; row MPR-02.8)

    /// The search with `presolve: .reduce` reaches the published optimum with the given node
    /// engine: the answer's point has the model's columns, is integral, holds the model's
    /// rows and bounds, and the root of the presolved relaxation is no worse than it. One
    /// line says what the presolve removed and what the search took.
    func checkOnTheReducedProblem<Engine: NodeLPStrategy>(
        _ instance: ReferenceInstance, engine: Engine, name: String
    ) async throws where Engine.Analysis: SolutionAnalysis {
        guard let lp = try Self.load(instance) else { return }
        var context = SolveContext()
        context.timeLimit = Self.generousLimit
        let strategy = BranchAndBound(engine: engine, presolve: .reduce)
        let pre = strategy.rootPresolve(lp, tolerances: engine.searchTolerances)
        let analysis = try await strategy.solve(lp, context: context)
        let seconds = (analysis.seconds * 1000).rounded() / 1000
        print(
            "MPR-02.8 \(instance.name), \(name), .reduce: presolve removed \(pre.removedRows) of \(lp.m) rows and",
            "\(pre.removedColumns) of \(lp.n) columns; \(analysis.status), objective",
            "\(analysis.objectiveValue.map { "\($0)" } ?? "none") (published \(instance.optimalObjective)),",
            "\(analysis.nodesProcessed) nodes, \(seconds) s, warnings \(analysis.warnings)")
        #expect(analysis.status == .optimal, "\(instance.name), \(name): \(analysis.status)")
        guard let objective = analysis.objectiveValue, let x = analysis.primal else { return }
        let error = ReferenceValues.relativeError(objective, reference: instance.optimalObjective)
        #expect(error <= 1e-4, "\(instance.name), \(name): \(objective) vs \(instance.optimalObjective)")
        #expect(x.count == lp.n, "\(instance.name), \(name): the point has \(x.count) values, the model \(lp.n) columns")
        guard x.count == lp.n else { return }
        for column in lp.integerColumns { #expect(abs(x[Int(column)] - x[Int(column)].rounded()) <= 1e-6) }
        let violation = lp.maxViolation(at: x)
        #expect(violation.bounds <= 1e-6 && violation.rows <= 1e-5, "\(instance.name), \(name): \(violation)")
        #expect(abs(objective - lp.objective(at: x)) <= 1e-9 * max(1, abs(objective)), "\(instance.name), \(name): reported \(objective), the model's objective at the point is \(lp.objective(at: x))")
        #expect(analysis.root.status == .optimal && analysis.root.objectiveValue! <= objective + 1e-6 * max(1, abs(objective)))
    }

    /// Row MPR-02.8: the ten instances reach their published optima on the reduced problem,
    /// with both node engines; the instances of the debug subset in every build.
    @Test(arguments: MIPLIBCorpusTests.branchAndBoundCases.everyBuild)
    func miplib3OptimaHoldOnTheReducedProblem(_ instance: ReferenceInstance) async throws {
        try await checkOnTheReducedProblem(instance, engine: Simplex(.primal), name: "Simplex(.primal)")
        try await checkOnTheReducedProblem(instance, engine: Simplex(.dual), name: "Simplex(.dual)")
    }

    @Test(.enabled(if: Slow.enabled, Slow.reason), arguments: MIPLIBCorpusTests.branchAndBoundCases.slowOnly)
    func miplib3OptimaHoldOnTheReducedProblemOnTheSlowInstances(_ instance: ReferenceInstance) async throws {
        try await checkOnTheReducedProblem(instance, engine: Simplex(.primal), name: "Simplex(.primal)")
        try await checkOnTheReducedProblem(instance, engine: Simplex(.dual), name: "Simplex(.dual)")
    }

    // MARK: The cuts at the root (rows CUT-17.3 and CUT-17.4)

    /// Row CUT-17.3: `rootCuts` is what a full solve keeps.
    @Test func rootCutsAreExposedToTests() async throws {
        guard let lp = try Self.load(ReferenceValues.miplib3(named: "p0033")!) else { return }
        let solved = try await BranchAndBound(cuts: .default, deterministic: true).solve(lp)
        let cuts = try await BranchAndBound<Simplex>.rootCuts(lp, context: SolveContext())
        #expect(!cuts.isEmpty)
        #expect(cuts.count == solved.cuts.kept, "\(cuts.count) cuts against \(solved.cuts.kept) kept")
    }

    /// The optimal point of `instance` found without cuts, nil where the instance is not
    /// fetched or its search does not finish.
    static func optimum(of lp: CompiledLP) async throws -> [Double]? {
        var context = SolveContext()
        context.timeLimit = generousLimit
        let plain = try await BranchAndBound(cuts: .none, deterministic: true).solve(lp, context: context)
        return plain.status == .optimal ? plain.primal : nil
    }

    func checkKeptCutsHold(_ instance: ReferenceInstance) async throws {
        guard let lp = try Self.load(instance) else { return }
        let optimal = try #require(try await Self.optimum(of: lp), "\(instance.name): no optimum without cuts")
        let cuts = try await BranchAndBound<Simplex>.rootCuts(lp, context: SolveContext())
        for (index, cut) in cuts.enumerated() {
            // Σ a_j·x_j ≥ lower: the violation at an integer-feasible point is ≤ 1e-6.
            #expect(cut.violation(at: optimal) <= 1e-6, "\(instance.name): cut \(index) is violated by \(cut.violation(at: optimal))")
        }
    }

    /// Row CUT-17.4: every kept cut holds at the optimal point found without cuts.
    @Test(arguments: MIPLIBCorpusTests.branchAndBoundCases.everyBuild)
    func keptCutsHoldAtTheKnownOptimum(_ instance: ReferenceInstance) async throws {
        try await checkKeptCutsHold(instance)
    }

    @Test(.enabled(if: Slow.enabled, Slow.reason), arguments: MIPLIBCorpusTests.branchAndBoundCases.slowOnly)
    func keptCutsHoldAtTheKnownOptimumOnTheSlowInstances(_ instance: ReferenceInstance) async throws {
        try await checkKeptCutsHold(instance)
    }

    /// CP-SAT as it runs by default — the LP propagator of §10.4 on — proves every
    /// pure-integer instance of the set optimal: the six §14.2 lists for it and `p0201`, which
    /// it lists for branch and bound only. The limit is the generous one of the tests around
    /// it, because the cases of this suite share the machine; the 60 s of §14.3 are measured
    /// by the benchmark executable, which runs one instance at a time.
    @Test(arguments: MIPLIBCorpusTests.cpSatCases.everyBuild)
    func cpSatClosesEveryPureIntegerInstance(_ instance: ReferenceInstance) async throws {
        try await checkCPSatClosesAPureIntegerInstance(instance)
    }

    @Test(.enabled(if: Slow.enabled, Slow.reason), arguments: MIPLIBCorpusTests.cpSatCases.slowOnly)
    func cpSatClosesEveryPureIntegerInstanceOnTheSlowInstances(_ instance: ReferenceInstance) async throws {
        try await checkCPSatClosesAPureIntegerInstance(instance)
    }

    func checkCPSatClosesAPureIntegerInstance(_ instance: ReferenceInstance) async throws {
        guard let lp = try Self.load(instance) else { return }
        var context = SolveContext()
        context.timeLimit = Self.generousLimit
        let analysis = try await CPSAT().solve(lp, context: context)
        #expect(analysis.status == .optimal, "\(instance.name): \(analysis.status)")
        guard let objective = analysis.objectiveValue, let x = analysis.primal else { return }
        let scale = max(1, abs(instance.optimalObjective))
        #expect(abs(objective - instance.optimalObjective) <= 1e-6 * scale, "\(instance.name): \(objective)")
        #expect(analysis.bound == objective)
        #expect(analysis.lpSolves > 0)
        for column in lp.integerColumns { #expect(abs(x[Int(column)] - x[Int(column)].rounded()) <= 1e-9) }
        let violation = lp.maxViolation(at: x)
        #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-6)
    }

    /// The subset of §10.2 on its own, `CPSAT(lpPropagator: false)`, on the instances §14.2
    /// lists for CP-SAT: five are proven optimal; `mod008` is not, and that is recorded.
    @Test(arguments: MIPLIBCorpusTests.cpSatWithoutTheLPPropagatorCases.everyBuild)
    func cpSatWithoutTheLPPropagator(_ instance: ReferenceInstance) async throws {
        try await checkCPSatWithoutTheLPPropagator(instance)
    }

    @Test(.enabled(if: Slow.enabled, Slow.reason), arguments: MIPLIBCorpusTests.cpSatWithoutTheLPPropagatorCases.slowOnly)
    func cpSatWithoutTheLPPropagatorOnTheSlowInstances(_ instance: ReferenceInstance) async throws {
        try await checkCPSatWithoutTheLPPropagator(instance)
    }

    func checkCPSatWithoutTheLPPropagator(_ instance: ReferenceInstance) async throws {
        guard let lp = try Self.load(instance) else { return }
        let unproven = Self.unprovenWithoutTheRelaxation.contains(instance.name)
        var context = SolveContext()
        context.timeLimit = unproven ? 60 : Self.generousLimit
        let analysis = try await CPSAT(lpPropagator: false).solve(lp, context: context)
        #expect(analysis.lpSolves == 0)
        let scale = max(1, abs(instance.optimalObjective))
        if unproven {
            // What must hold regardless: a time limit is a result, and the incumbent it
            // comes with is a real solution, no better than the optimum.
            #expect(analysis.status.hasSolution, "\(instance.name): \(analysis.status)")
            withKnownIssue("CP-SAT without the LP propagator does not prove \(instance.name) optimal within \(Int(context.timeLimit ?? 0)) s", isIntermittent: true) {
                #expect(analysis.status == .optimal, "\(instance.name): \(analysis.status), incumbent \(analysis.objectiveValue ?? .nan) vs \(instance.optimalObjective)")
            }
        } else {
            #expect(analysis.status == .optimal, "\(instance.name): \(analysis.status)")
        }
        guard let objective = analysis.objectiveValue, let x = analysis.primal else { return }
        if analysis.status == .optimal {
            #expect(abs(objective - instance.optimalObjective) <= 1e-6 * scale, "\(instance.name): \(objective)")
        } else {
            #expect(objective >= instance.optimalObjective - 1e-6 * scale, "\(instance.name): \(objective) is below the optimum")
        }
        for column in lp.integerColumns { #expect(abs(x[Int(column)] - x[Int(column)].rounded()) <= 1e-9) }
        let violation = lp.maxViolation(at: x)
        #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-6)
    }

    @Test func interiorPointRootOnAMixedInstance() async throws {
        guard let lp = try Self.load(ReferenceValues.miplib3(named: "flugpl")!) else { return }
        let analysis = try await BranchAndBound(engine: InteriorPoint()).solve(lp)
        #expect(analysis.status == .optimal)
        #expect(ReferenceValues.relativeError(analysis.objectiveValue!, reference: 1_201_500) <= 1e-4)
        #expect(analysis.root.iterations > 0)
    }
}

/// Oracle 1 of §14.1: constructed optima, per engine. An optimized build runs the full 1,000
/// instances up to 500 × 2,000; a debug build runs a smaller suite of small instances.
@Suite struct ConstructedOptimaCorpusTests {
    static func suite(seed: UInt64) -> [ConstructedInstance] {
        #if DEBUG
        return InstanceGenerator.constructedSuite(count: 100, seed: seed, maxSize: (50, 100))
        #else
        // Mostly small, some medium, a few at the top of the size range.
        return InstanceGenerator.constructedSuite(count: 940, seed: seed, maxSize: (60, 120))
            + InstanceGenerator.constructedSuite(count: 50, seed: seed &+ 1, minSize: (60, 120), maxSize: (150, 400))
            + InstanceGenerator.constructedSuite(count: 10, seed: seed &+ 2, minSize: (300, 1_000), maxSize: (500, 2_000))
        #endif
    }

    func check(_ instance: ConstructedInstance, _ status: SolveStatus, _ objective: Double?, _ x: [Double]?, _ engine: String, tolerance: Double) {
        #expect(status == .optimal, "\(engine), seed \(instance.seed): \(status)")
        guard let objective, let x else { return }
        #expect(abs(objective - instance.objective) <= tolerance * max(1, abs(instance.objective)), "\(engine), seed \(instance.seed): \(objective) vs \(instance.objective)")
        let violation = instance.lp.maxViolation(at: x)
        #expect(violation.bounds <= 1e-5 && violation.rows <= 1e-5, "\(engine), seed \(instance.seed): \(violation)")
    }

    @Test func primalSimplex() async throws {
        for instance in Self.suite(seed: 11) {
            let analysis = try await Simplex(.primal).solve(instance.lp)
            check(instance, analysis.status, analysis.objectiveValue, analysis.primal, "primal", tolerance: 1e-7)
        }
    }

    @Test func dualSimplex() async throws {
        for instance in Self.suite(seed: 22) {
            let analysis = try await Simplex(.dual).solve(instance.lp)
            check(instance, analysis.status, analysis.objectiveValue, analysis.primal, "dual", tolerance: 1e-7)
        }
    }

    @Test func interiorPoint() async throws {
        for instance in Self.suite(seed: 33) {
            let analysis = try await InteriorPoint().solve(instance.lp)
            check(instance, analysis.status, analysis.objectiveValue, analysis.primal, "interior point", tolerance: 1e-6)
        }
    }
}

/// Oracle 4 of §14.1: every `.infeasible` result carries a dual ray r with rᵀA within the
/// bound signs and a strictly separating value; every `.unbounded` result carries a primal ray.
@Suite struct CertificateTests {
    static func farkasGap(_ lp: CompiledLP, _ r: [Double]) -> Double {
        var value = 0.0
        for i in 0..<lp.m where abs(r[i]) > 1e-9 {
            let bound = r[i] > 0 ? lp.rl[i] : lp.ru[i]
            if bound.isInfinite { return -.infinity }
            value += r[i] * bound
        }
        let z = lp.a.multiplyTranspose(r)
        let scale = z.map { abs($0) }.max() ?? 0
        for j in 0..<lp.n where abs(z[j]) > 1e-9 * max(1, scale) {
            let bound = z[j] > 0 ? lp.xu[j] : lp.xl[j]
            if bound.isInfinite { return -.infinity }
            value -= z[j] * bound
        }
        return value
    }

    static func isImprovingRay(_ lp: CompiledLP, _ ray: [Double]) -> Bool {
        let tolerance = 1e-7 * (1 + (ray.map { abs($0) }.max() ?? 0))
        for j in 0..<lp.n {
            if ray[j] > tolerance && lp.xu[j] < .infinity { return false }
            if ray[j] < -tolerance && lp.xl[j] > -.infinity { return false }
        }
        let activity = lp.a.multiply(ray)
        let rowTolerance = tolerance * (1 + (activity.map { abs($0) }.max() ?? 0))
        for i in 0..<lp.m {
            if activity[i] > rowTolerance && lp.ru[i] < .infinity { return false }
            if activity[i] < -rowTolerance && lp.rl[i] > -.infinity { return false }
        }
        var slope = 0.0
        for j in 0..<lp.n { slope += lp.c[j] * ray[j] }
        return slope < 0
    }

    /// A feasible instance made infeasible: one more row demands an objective below the optimum.
    static func infeasible(from instance: ConstructedInstance) -> CompiledLP {
        let lp = instance.lp
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { entries.append((Int(lp.a.rowIndex[p]), j, lp.a.values[p])) }
            if lp.c[j] != 0 { entries.append((lp.m, j, lp.c[j])) }
        }
        let optimum = lp.internalObjective(at: instance.primal)
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: lp.m + 1, cols: lp.n, entries), c: lp.c, xl: lp.xl, xu: lp.xu,
            rl: lp.rl + [-.infinity], ru: lp.ru + [optimum - 1 - 0.01 * abs(optimum)])
    }

    /// A feasible instance made unbounded: one more column, with a negative cost, that only
    /// helps the rows it appears in.
    static func unbounded(from instance: ConstructedInstance) -> CompiledLP {
        let lp = instance.lp
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { entries.append((Int(lp.a.rowIndex[p]), j, lp.a.values[p])) }
        }
        // The new column enters only rows that are bounded on one side, pushing away from that side.
        for i in 0..<lp.m {
            if lp.ru[i] == .infinity && lp.rl[i] > -.infinity { entries.append((i, lp.n, 1)) }
            if lp.rl[i] == -.infinity && lp.ru[i] < .infinity { entries.append((i, lp.n, -1)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: lp.m, cols: lp.n + 1, entries), c: lp.c + [-1],
            xl: lp.xl + [0], xu: lp.xu + [.infinity], rl: lp.rl, ru: lp.ru)
    }

    @Test func infeasibleResultsCarryADualRay() async throws {
        var checked = 0
        for instance in InstanceGenerator.constructedSuite(count: 40, seed: 404, maxSize: (30, 60)) where instance.lp.sense == .minimize {
            let lp = Self.infeasible(from: instance)
            for strategy in [Simplex(.primal), Simplex(.dual), Simplex(.primal, presolve: false), Simplex(.dual, presolve: false)] {
                let analysis = try await strategy.solve(lp)
                #expect(analysis.status == .infeasible, "seed \(instance.seed): \(analysis.status)")
                guard let ray = analysis.dualRay else {
                    Issue.record("seed \(instance.seed): no dual ray")
                    continue
                }
                #expect(Self.farkasGap(lp, ray) > 0, "seed \(instance.seed): the ray does not certify infeasibility")
                checked += 1
            }
        }
        #expect(checked >= 100)
    }

    @Test func unboundedResultsCarryAPrimalRay() async throws {
        var checked = 0
        for instance in InstanceGenerator.constructedSuite(count: 40, seed: 505, maxSize: (30, 60)) where instance.lp.sense == .minimize {
            let lp = Self.unbounded(from: instance)
            for strategy in [Simplex(.primal), Simplex(.dual), Simplex(.primal, presolve: false), Simplex(.dual, presolve: false)] {
                let analysis = try await strategy.solve(lp)
                #expect(analysis.status == .unbounded, "seed \(instance.seed): \(analysis.status)")
                guard let ray = analysis.primalRay else {
                    Issue.record("seed \(instance.seed): no primal ray")
                    continue
                }
                #expect(Self.isImprovingRay(lp, ray), "seed \(instance.seed): the ray is not an improving direction")
                checked += 1
            }
        }
        #expect(checked >= 100)
    }
}


/// Open findings of the cuts on the MIPLIB 3 set (rows CUT-17.1 and CUT-17.2). Each fails on
/// purpose until it is repaired; the sweep at the end of the specification decides which are.
@Suite struct MIPLIBCutFindingTests {
    /// `egout` with `cuts: .default` and the dual node engine ends `.numericalFailure("a node LP
    /// solution is integral within the integrality tolerance, but its integral point violates
    /// the problem as given …")`: a node LP of the problem with cuts says it has a point whose
    /// integer columns are integral, and that point misses a row of the problem as given by more
    /// than the tolerance (the failure of §13.17 item 48). Measured on 2026-12-18: six of six
    /// runs with several workers fail, in debug and in release, after 297 to 401 nodes; with
    /// `deterministic: true` (one worker) six of six reach 568.1007 in 743 nodes
    /// (`egoutWithCutsDeterministicIsOptimal`, green). The primal node engine and either engine
    /// without cuts end optimal in every run seen.
    @Test func egoutWithTheDefaultCutsAndDualNodes() async throws {
        guard let lp = try MIPLIBCorpusTests.load(ReferenceValues.miplib3(named: "egout")!) else { return }
        var context = SolveContext()
        context.timeLimit = MIPLIBCorpusTests.generousLimit
        let analysis = try await BranchAndBound(engine: Simplex(.dual), cuts: .default).solve(lp, context: context)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        if let objective = analysis.objectiveValue {
            #expect(ReferenceValues.relativeError(objective, reference: 568.1007) <= 1e-4, "\(objective)")
        }
    }
}

extension MIPLIBCorpusTests {
    /// The guard beside `MIPLIBCutFindingTests.egoutWithTheDefaultCutsAndDualNodes` (review of
    /// group CUT-17, finding 1): with one worker the same search reaches the optimum, so the
    /// finding is one of the parallel search.
    @Test func egoutWithCutsDeterministicIsOptimal() async throws {
        guard let lp = try Self.load(ReferenceValues.miplib3(named: "egout")!) else { return }
        var context = SolveContext()
        context.timeLimit = Self.generousLimit
        let analysis = try await BranchAndBound(engine: Simplex(.dual), cuts: .default, deterministic: true)
            .solve(lp, context: context)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        if let objective = analysis.objectiveValue {
            #expect(ReferenceValues.relativeError(objective, reference: 568.1007) <= 1e-4, "\(objective)")
        }
    }

    /// Review of group CUT-17, finding 2: the test of row CUT-17.4 checks every cut `rootCuts`
    /// returns, and passes on an instance that returns none. Over the instances of every build
    /// the root has to give cuts at all, and most of them some.
    @Test func theRootGivesCutsOnTheCorpus() async throws {
        var withCuts: [String] = []
        var fetched = 0
        for instance in Self.branchAndBoundCases.everyBuild {
            guard let lp = try Self.load(instance) else { continue }
            fetched += 1
            let cuts = try await BranchAndBound<Simplex>.rootCuts(lp, context: SolveContext())
            if !cuts.isEmpty { withCuts.append(instance.name) }
        }
        try #require(fetched > 0)
        #expect(2 * withCuts.count >= fetched, "cuts on \(withCuts) of \(fetched) instances")
    }

    /// Review of group CUT-17, finding 3: the cuts of the dual engine's root, the root of the
    /// search with `Simplex(.dual)`, hold at the optimum found without cuts, as row CUT-17.4 asks
    /// of the primal engine's.
    func checkDualRootCutsHold(_ instance: ReferenceInstance) async throws {
        guard let lp = try Self.load(instance) else { return }
        let optimal = try #require(try await Self.optimum(of: lp), "\(instance.name): no optimum without cuts")
        let cuts = try await BranchAndBound<Simplex>.rootCuts(lp, context: SolveContext(), engine: Simplex(.dual))
        for (index, cut) in cuts.enumerated() {
            #expect(cut.violation(at: optimal) <= 1e-6, "\(instance.name): cut \(index) is violated by \(cut.violation(at: optimal))")
        }
    }

    @Test(arguments: MIPLIBCorpusTests.branchAndBoundCases.everyBuild)
    func keptDualRootCutsHoldAtTheKnownOptimum(_ instance: ReferenceInstance) async throws {
        try await checkDualRootCutsHold(instance)
    }

    @Test(.enabled(if: Slow.enabled, Slow.reason), arguments: MIPLIBCorpusTests.branchAndBoundCases.slowOnly)
    func keptDualRootCutsHoldAtTheKnownOptimumOnTheSlowInstances(_ instance: ReferenceInstance) async throws {
        try await checkDualRootCutsHold(instance)
    }
}

/// Row CUT-18.6: the verdict of the benchmark section `mip-cuts` is `.none`, and `Automatic` runs
/// its branch and bound the same way.
@Suite struct CutsDefaultTests {
    @Test func automaticFollowsTheDefaultOfBranchAndBound() {
        #expect(Automatic().cuts == .none)
        #expect(BranchAndBound().cuts == .none)
        #expect(Automatic(cuts: .default).cuts == .default)
    }
}
