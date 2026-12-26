import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// A conclusion on kept factors (specification v0.2 §5.11): the measure of the factorization
/// the engine holds, and the two ways a method concludes after it has pivoted.
extension HotStartTests {
    // MARK: - The solve error of the kept factors

    /// Twenty relaxations of different sizes; the last two have more than 100 rows, so that
    /// the measure takes its 50 entries.
    private static func keptFactorsModel(_ index: Int) -> CompiledLP {
        let seed = UInt64(100 + index)
        if index >= 18 {
            return InstanceGenerator.randomMILP(rows: 104 + index, columns: 180, seed: seed, upper: 3)
        }
        return InstanceGenerator.randomMILP(rows: 6 + index, columns: 12 + 2 * index, seed: seed, upper: 3)
    }

    /// An engine that has solved `lp` with `method`, and holds the basis its run ended on.
    private static func keptFactorsEngine(_ lp: CompiledLP, method: Simplex.Method) async throws -> SimplexEngine {
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        _ = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        return engine
    }

    /// Right after a factorization the solve error is at rounding level: twenty bases, the
    /// ones twenty solved relaxations end on.
    @Test func theSolveErrorOfAFreshFactorizationIsSmall() async throws {
        var measured = 0
        for index in 0..<20 {
            let lp = Self.keptFactorsModel(index)
            var engine = try await Self.keptFactorsEngine(lp, method: index % 2 == 0 ? .dual : .primal)
            try engine.refactorize()
            let updates = engine.factor.updatesSinceRefactor
            #expect(updates == 0)
            let error = engine.factorSolveError()
            #expect(error >= 0 && error <= 1e-10, "basis \(index), \(lp.m) rows: a solve error of \(error)")
            measured += 1
        }
        #expect(measured == 20)
    }

    /// The measure sees factors that were built from another basis: with `head` naming the
    /// all-logical basis over the factors of the basis a solved relaxation ended on, which has
    /// structural columns, the solve error is above 1e-8; with `head` as it was it is small
    /// again. The same twenty bases. (One wrong column is another matter: the measure is a
    /// sample, and `HotStartFindingTests` holds what it misses.)
    @Test func theSolveErrorSeesFactorsOfAnotherBasis() async throws {
        var measured = 0
        for index in 0..<20 {
            let lp = Self.keptFactorsModel(index)
            var engine = try await Self.keptFactorsEngine(lp, method: index % 2 == 0 ? .dual : .primal)
            try engine.refactorize()
            let was = engine.head
            let structural = was.filter { Int($0) < lp.n }.count
            #expect(structural > 0, "basis \(index) is the all-logical one")
            engine.head = (0..<lp.m).map { Int32(lp.n + $0) }
            let error = engine.factorSolveError()
            #expect(error > 1e-8, "basis \(index), \(structural) structural columns of \(lp.m): a solve error of \(error)")
            engine.head = was
            let restored = engine.factorSolveError()
            #expect(restored <= 1e-10, "basis \(index): \(restored) with `head` as it was")
            measured += 1
        }
        #expect(measured == 20)
    }

    /// Measuring changes nothing of the engine: every array an iteration reads is the same
    /// bit for bit before and after, the measure gives the same number at every call, and a
    /// child solved after a measure is the child solved without it, to the last bit.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func measuringTheSolveErrorLeavesTheEngineAsItWas(_ method: Simplex.Method) async throws {
        let lp = Self.keptFactorsModel(7)
        /// What an iteration reads, as bits.
        func state(_ engine: borrowing SimplexEngine) -> [[UInt64]] {
            [
                engine.x.map(\.bitPattern), engine.y.map(\.bitPattern), engine.d.map(\.bitPattern),
                engine.dse.map(\.bitPattern), engine.devex.map(\.bitPattern), engine.work.map(\.bitPattern),
                engine.alpha.map(\.bitPattern), engine.rho.map(\.bitPattern), engine.tau.map(\.bitPattern),
                engine.rowAlpha.map(\.bitPattern), engine.cost.map(\.bitPattern),
                engine.lower.map(\.bitPattern), engine.upper.map(\.bitPattern),
                engine.head.map { UInt64($0) }, engine.pos.map { UInt64(bitPattern: Int64($0)) },
                [engine.rng, engine.basisHash, UInt64(engine.iterations), UInt64(engine.refactorizations),
                 UInt64(engine.factor.updatesSinceRefactor), engine.hasFactor ? 1 : 0],
            ]
        }
        var engine = try await Self.keptFactorsEngine(lp, method: method)
        var twin = try await Self.keptFactorsEngine(lp, method: method)
        let statuses = engine.status
        let before = state(engine)
        let first = engine.factorSolveError()
        let second = engine.factorSolveError()
        #expect(first.bitPattern == second.bitPattern)
        #expect(first.isFinite)
        #expect(state(engine) == before)
        #expect(engine.status == statuses)

        // The same child on both engines; only one of them was measured.
        var gate = WorkGate(deadline: .none)
        let parent = Basis(status: engine.status, basic: engine.head)
        let column = (0..<lp.n).first { engine.pos[$0] >= 0 } ?? 0
        let change = BoundChange(column: Int32(column), lower: lp.xl[column], upper: engine.x[column].rounded(.down))
        let measuredRun = try await engine.run(
            method: method, warmStart: .incremental(parent: parent, changes: [change]), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        let plainRun = try await twin.run(
            method: method, warmStart: .incremental(parent: parent, changes: [change]), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        #expect(measuredRun.status == plainRun.status)
        #expect(measuredRun.iterations == plainRun.iterations)
        #expect(measuredRun.objective.bitPattern == plainRun.objective.bitPattern)
        #expect(measuredRun.x.map(\.bitPattern) == plainRun.x.map(\.bitPattern))
        #expect(measuredRun.basis == plainRun.basis)
        #expect(state(engine) == state(twin))
    }

    // MARK: - The two conclusions

    /// The model of the plunge: twenty rows, forty columns, fractional through ten branchings.
    private static func keptPlungeModel() -> CompiledLP {
        InstanceGenerator.randomMILP(rows: 20, columns: 40, seed: 3, upper: 3)
    }

    /// The runs of a plunge: the root, ten children, and a node that backtracks.
    private struct KeptPlunge {
        /// The outcomes in the order of the runs: `runs[0]` the root, `runs[k]` depth k,
        /// `runs[11]` the other child of depth 5, started from the basis of depth 5.
        var runs: [SimplexOutcome] = []
        /// Whether the engine held the parent's basic set when the run began.
        var held: [Bool] = []
        /// The updates the factorization carried when the run began, and when it had ended.
        var updatesBefore: [Int] = []
        var updatesAfter: [Int] = []

        /// The factorizations of all the runs.
        var factorizations: Int { runs.reduce(0) { $0 + $1.refactorizations } }
    }

    /// The bits of what a run returns, folded into one number (FNV-1a).
    private static func keptDigest(_ outcome: SimplexOutcome) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        func fold(_ value: UInt64) {
            hash = (hash ^ value) &* 0x0000_0100_0000_01b3
        }
        for value in outcome.x { fold(value.bitPattern) }
        for value in outcome.y { fold(value.bitPattern) }
        for value in outcome.d { fold(value.bitPattern) }
        for column in outcome.basis.basic { fold(UInt64(UInt32(bitPattern: column))) }
        for status in outcome.basis.status { fold(UInt64(status.rawValue)) }
        return hash
    }

    /// One line per run: the status, the iterations, the factorizations, the objective's bits
    /// and the digest of the point, the multipliers and the basis.
    private static func keptRecords(_ plunge: KeptPlunge) -> [String] {
        plunge.runs.map {
            "\($0.status) \($0.iterations) \($0.refactorizations) "
                + "\(String($0.objective.bitPattern, radix: 16)) \(String(keptDigest($0), radix: 16))"
        }
    }

    /// The plunge of row SPX-04.5 on an engine of `strategy`: each child from the outcome
    /// before it with the first fractional column branched down as well, then the other child
    /// of depth 5 from the basis of depth 5. With `interval`, the dense factorization asks to
    /// be built afresh after that many updates.
    private static func keptPlunge(_ strategy: Simplex, interval: Int? = nil) async throws -> KeptPlunge {
        let lp = keptPlungeModel()
        let method = strategy.method
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        if let interval, var dense = engine.factor as? DenseLUBasis {
            dense.refactorInterval = interval
            engine.factor = dense
        }
        var gate = WorkGate(deadline: .none)
        var plunge = KeptPlunge()
        plunge.held.append(false)
        plunge.updatesBefore.append(0)
        var outcome = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        plunge.runs.append(outcome)
        plunge.updatesAfter.append(engine.factor.updatesSinceRefactor)
        var changes: [BoundChange] = []
        var backtrack: (parent: Basis, changes: [BoundChange])?
        for depth in 1...10 {
            let x = outcome.x
            guard let column = (0..<lp.n).first(where: { Swift.abs(x[$0] - x[$0].rounded()) > 1e-6 }) else { break }
            if depth == 6 {
                let up = BoundChange(column: Int32(column), lower: x[column].rounded(.up), upper: lp.xu[column])
                backtrack = (outcome.basis, changes + [up])
            }
            changes.append(BoundChange(column: Int32(column), lower: lp.xl[column], upper: x[column].rounded(.down)))
            plunge.held.append(engine.holdsBasicSet(of: outcome.basis))
            plunge.updatesBefore.append(engine.hasFactor ? engine.factor.updatesSinceRefactor : 0)
            outcome = try await engine.run(
                method: method, warmStart: .incremental(parent: outcome.basis, changes: changes), cutoff: nil,
                iterationLimit: 10_000, gate: &gate)
            plunge.runs.append(outcome)
            plunge.updatesAfter.append(engine.factor.updatesSinceRefactor)
        }
        if let backtrack {
            plunge.held.append(engine.holdsBasicSet(of: backtrack.parent))
            plunge.updatesBefore.append(engine.hasFactor ? engine.factor.updatesSinceRefactor : 0)
            outcome = try await engine.run(
                method: method, warmStart: .incremental(parent: backtrack.parent, changes: backtrack.changes),
                cutoff: nil, iterationLimit: 10_000, gate: &gate)
            plunge.runs.append(outcome)
            plunge.updatesAfter.append(engine.factor.updatesSinceRefactor)
        }
        return plunge
    }

    /// The plunge as the engine ran it before it could conclude on kept factors, one line
    /// per run as `keptRecords` writes it: recorded on that engine.
    private static func keptRecordsBeforeTheSwitch(_ method: Simplex.Method) -> [String] {
        switch method {
        case .dual:
            return [
                "optimal 21 2 c090ce5bd1acd40f c8b0900b6a87de63",
                "optimal 5 1 c090c27a819407a7 73c1fa5e618f6e18",
                "optimal 1 1 c090c11c5c21d783 82fef7deb79ca108",
                "optimal 3 1 c090bd85a6f9b0e9 bf0c007d495fa8de",
                "optimal 2 1 c090bd056fef8906 d191278e070f6c0",
                "optimal 3 1 c090b9532e1fec18 2f39974b6a541e02",
                "optimal 6 1 c090a9e907cc0c98 e62cb7fbc7f0f60c",
                "optimal 6 1 c090a18d7d1f7e77 db7005bef5330789",
                "optimal 2 1 c0909fc1a7793fc0 4184140027fb6a9a",
                "optimal 10 1 c0908a568e66a402 df358effdadba05",
                "optimal 5 1 c090889b6a5679ed 2aeb75b3a8744845",
                "optimal 1 2 c090b93049a52abd 5db5aca6a4239e7b",
            ]
        case .primal:
            return [
                "optimal 36 2 c090ce5bd1acd40f b8d2df8feee01321",
                "optimal 8 1 c090c27a819407a8 bf0167fd5d343235",
                "optimal 1 1 c090c11c5c21d785 673c973707985162",
                "optimal 11 1 c090bd85a6f9b0ea bd4c61354dc37b5",
                "optimal 5 1 c090bd056fef8905 45d4e746c16aa7f3",
                "optimal 4 1 c090b9532e1fec18 c4e453a3ed7f6d4a",
                "optimal 9 1 c090a9e907cc0c98 918d3feb0fbb916d",
                "optimal 8 1 c090a18d7d1f7e77 3a1edf630be62bdb",
                "optimal 8 1 c0909fc1a7793fc1 217225a2ee034525",
                "optimal 8 1 c0908a568e66a402 3b3ff6106ca84473",
                "optimal 13 1 c090889b6a5679ee 602ec6a22539b3d3",
                "optimal 3 2 c090b93049a52abd a9b52b5cf422f7fa",
            ]
        }
    }

    /// The children of the plunge under both conclusions. With the default every child
    /// starts on the factorization its parent left, pivots, and builds no factorization; with
    /// `.afterRefactoring` it builds one. The node that backtracks starts cold and builds the
    /// one of its start, and two with `.afterRefactoring`. Both give the same answers.
    private static func keptChildrenConcludeOnKeptFactors(_ method: Simplex.Method) async throws {
        let kept = try await keptPlunge(Simplex(method))
        let afresh = try await keptPlunge(Simplex(method, conclusion: .afterRefactoring))
        #expect(kept.runs.count == 12)
        #expect(afresh.runs.count == 12)
        let rows = keptPlungeModel().m
        var rebuilds = 0
        var iterations = 0
        for k in 1..<Swift.min(kept.runs.count, afresh.runs.count) {
            let (one, other) = (kept.runs[k], afresh.runs[k])
            #expect(one.status == .optimal && other.status == .optimal, "run \(k): \(one.status), \(other.status)")
            #expect(
                Swift.abs(one.objective - other.objective) <= 1e-9 * Swift.max(1, Swift.abs(other.objective)),
                "run \(k): \(one.objective) on kept factors, \(other.objective) after refactoring")
            #expect(one.iterations > 0, "run \(k) did not pivot")
            if k <= 10, method == .primal {
                #expect(kept.held[k] && afresh.held[k], "run \(k) did not start hot")
                // An iteration of the primal loop is a pivot or a flip, and a flip is no update:
                // the updates do not count the iterations as they do in the dual loop. A run
                // that built no factorization ends with the updates it began with and at most
                // its iterations more. One that built one, which only the factorization's own
                // rules ask for, had more updates than the basis has rows: the fill of the
                // updates cannot ask before.
                iterations += one.iterations
                #expect(one.refactorizations <= 1, "run \(k): \(one.refactorizations) factorizations on kept factors")
                if one.refactorizations == 0 {
                    #expect(
                        kept.updatesAfter[k] > 0 && kept.updatesAfter[k] >= kept.updatesBefore[k]
                            && kept.updatesAfter[k] <= kept.updatesBefore[k] + one.iterations,
                        "run \(k): updates \(kept.updatesBefore[k]) to \(kept.updatesAfter[k]) in \(one.iterations) iterations")
                } else {
                    rebuilds += 1
                    #expect(
                        kept.updatesBefore[k] + one.iterations > rows,
                        "run \(k) built a factorization with \(kept.updatesBefore[k]) updates and \(one.iterations) iterations")
                }
                #expect(other.refactorizations == 1, "run \(k): \(other.refactorizations) factorizations after refactoring")
                #expect(afresh.updatesAfter[k] == 0)
            } else if k <= 10 {
                #expect(kept.held[k] && afresh.held[k], "run \(k) did not start hot")
                // The factorization asks to be built afresh by rules of its own (its interval,
                // the fill of its updates), which a loop obeys at once: a run in which that
                // happened ends with fewer updates than it began with and pivoted.
                let rebuilt = kept.updatesAfter[k] < kept.updatesBefore[k] + one.iterations
                if rebuilt { rebuilds += 1 }
                #expect(
                    one.refactorizations == (rebuilt ? 1 : 0),
                    "run \(k): \(one.refactorizations) factorizations on kept factors, updates \(kept.updatesBefore[k]) to \(kept.updatesAfter[k])")
                #expect(other.refactorizations == 1, "run \(k): \(other.refactorizations) factorizations after refactoring")
                #expect(kept.updatesAfter[k] > 0, "run \(k) did not conclude on a factorization with updates")
                #expect(afresh.updatesAfter[k] == 0)
            } else {
                #expect(!kept.held[k] && !afresh.held[k], "the node that backtracks started hot")
                #expect(one.refactorizations == 1)
                #expect(other.refactorizations == 2)
            }
        }
        // On this model of 20 rows the fill of the updates asks once in the ten dual children;
        // in the primal ones no more than once per 21 updates, and so per 21 iterations.
        let most = method == .dual ? 1 : (kept.updatesBefore[1] + iterations) / (rows + 1)
        #expect(rebuilds <= most, "\(rebuilds) children rebuilt their factorization, at most \(most)")
    }

    /// A hot child that pivots concludes on the factorization it holds: no factorization with
    /// the default, one with `.afterRefactoring`.
    @Test func aDualChildThatPivotsConcludesOnKeptFactors() async throws {
        try await Self.keptChildrenConcludeOnKeptFactors(.dual)
    }

    /// The same with the primal method: a hot child that pivots builds no factorization with
    /// the default unless the factorization itself asks for one, and one with
    /// `.afterRefactoring`.
    @Test func aPrimalChildThatPivotsConcludesOnKeptFactors() async throws {
        try await Self.keptChildrenConcludeOnKeptFactors(.primal)
    }

    /// The other ends of the primal loop conclude on kept factors as well: "unbounded", and
    /// "infeasible" at the end of phase 1. Two cold runs that pivot before they conclude: the
    /// default builds the factorization of its start and no other, `.afterRefactoring` one
    /// more, and both say the same.
    /// min −2·x1 − x2 subject to x1 − x2 ≤ 1, x ≥ 0: x1 enters and the row leaves, then nothing
    /// limits x2. And x1 + x2 ≥ 4 beside the rows x1 ≤ 1 and x2 ≤ 1, x ≥ 0: both columns
    /// enter, and the first row stays 2 short.
    @Test func thePrimalLoopConcludesUnboundedAndInfeasibleOnKeptFactors() async throws {
        let unbounded = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, -1)]), c: [-2, -1], xl: [0, 0],
            xu: [.infinity, .infinity], rl: [-.infinity], ru: [1])
        let infeasible = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 2, [(0, 0, 1), (0, 1, 1), (1, 0, 1), (2, 1, 1)]), c: [0, 0],
            xl: [0, 0], xu: [.infinity, .infinity], rl: [4, -.infinity, -.infinity], ru: [.infinity, 1, 1])
        for (lp, status) in [(unbounded, SimplexOutcome.Status.unbounded), (infeasible, .infeasible)] {
            var counts: [Int] = []
            for conclusion in [Simplex.Conclusion.onKeptFactors, .afterRefactoring] {
                var engine = Simplex(.primal, conclusion: conclusion).makeEngine(for: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                let run = try await engine.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
                #expect(run.status == status, "\(conclusion): \(run.status)")
                #expect(run.iterations > 0, "\(conclusion): the run did not pivot")
                counts.append(run.refactorizations)
            }
            #expect(counts == [1, 2], "\(status): \(counts) factorizations on kept factors and after refactoring")
        }
    }

    /// With `.afterRefactoring` the plunge is, run by run and to the last bit, what the engine
    /// returned before it could conclude on kept factors: statuses, iterations,
    /// factorizations, objectives, points, multipliers and bases.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func afterRefactoringIsTheEngineBeforeTheStep(_ method: Simplex.Method) async throws {
        let plunge = try await Self.keptPlunge(Simplex(method, conclusion: .afterRefactoring))
        #expect(Self.keptRecords(plunge) == Self.keptRecordsBeforeTheSwitch(method))
        #expect(plunge.updatesAfter.allSatisfy { $0 == 0 })
    }

    /// A solve error above the tolerance refactors: with a tolerance of −1, below every
    /// error, the default conclusion gives the plunge of `.afterRefactoring` to the last bit.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aSolveErrorAboveTheToleranceRefactors(_ method: Simplex.Method) async throws {
        let plunge = try await Self.keptPlunge(Simplex(method, rebuildSolveErrorTolerance: -1))
        #expect(Self.keptRecords(plunge) == Self.keptRecordsBeforeTheSwitch(method))
    }

    /// The default is the conclusion on kept factors, with HiGHS's tolerance.
    @Test func theDefaultConclusionIsOnKeptFactors() {
        #expect(Simplex().conclusion == .onKeptFactors)
        #expect(Simplex().rebuildSolveErrorTolerance == 1e-8)
        #expect(Simplex.defaultRebuildSolveErrorTolerance == 1e-8)
        #expect(Simplex(.primal, rebuildSolveErrorTolerance: 0.5).rebuildSolveErrorTolerance == 0.5)
    }

    /// The residual check of a conclusion is made on kept factors too: a check that fails
    /// there builds the factorization afresh. The first child after a refined root, which
    /// makes fewer iterations than a residual check waits for, with one failing check planted:
    /// exactly one factorization, the planted failure used up, the same answer.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aFailingResidualCheckRefactorsBeforeAConclusionOnKeptFactors(_ method: Simplex.Method) async throws {
        let lp = Self.keptPlungeModel()
        var answers: [SimplexOutcome] = []
        for planted in [0, 1] {
            var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let root = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            guard let column = (0..<lp.n).first(where: { Swift.abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 }) else {
                Issue.record("the root has no fractional column")
                return
            }
            let down = BoundChange(column: Int32(column), lower: lp.xl[column], upper: root.x[column].rounded(.down))
            // Until step SPX-01.7 (2026-12-22): `let waited = engine.iterationsSinceResidualCheck`,
            // read here to show below that the check that came every 50 iterations was not the
            // one that took the planted failure. That check and its count are gone.
            engine.faults.failingResidualChecks = planted
            let child = try await engine.run(
                method: method, warmStart: .incremental(parent: root.basis, changes: [down]), cutoff: nil,
                iterationLimit: 10_000, gate: &gate)
            #expect(engine.hotStarts == 1)
            // It was `child.iterations > 0 && waited + child.iterations < 50`.
            #expect(child.iterations > 0)
            #expect(child.refactorizations == planted, "\(planted) planted: \(child.refactorizations) factorizations")
            #expect(engine.faults.failingResidualChecks == 0)
            answers.append(child)
        }
        #expect(answers.count == 2)
        if answers.count == 2 {
            #expect(answers[0].status == .optimal && answers[1].status == .optimal)
            #expect(Swift.abs(answers[0].objective - answers[1].objective) <= 1e-9 * Swift.max(1, Swift.abs(answers[0].objective)))
        }
    }

    /// A conclusion on kept factors is taken on values computed through them, not on the
    /// values the pivots left: the basic values the child ends on are, bit for bit, the ones
    /// a computation from the nonbasic values gives again. No perturbation, so that the run
    /// ends on the values of its conclusion.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aConclusionOnKeptFactorsIsTakenOnRecomputedValues(_ method: Simplex.Method) async throws {
        let lp = Self.keptPlungeModel()
        var engine = Simplex(method, perturbation: .off).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        guard let column = (0..<lp.n).first(where: { Swift.abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 }) else {
            Issue.record("the root has no fractional column")
            return
        }
        let down = BoundChange(column: Int32(column), lower: lp.xl[column], upper: root.x[column].rounded(.down))
        let child = try await engine.run(
            method: method, warmStart: .incremental(parent: root.basis, changes: [down]), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        #expect(child.status == .optimal)
        #expect(child.iterations > 1)
        #expect(child.refactorizations == 0)
        let updates = engine.factor.updatesSinceRefactor
        #expect(updates > 0)
        let ended = engine.x.map(\.bitPattern)
        engine.computePrimals()
        #expect(engine.x.map(\.bitPattern) == ended)
    }

    /// What bounds the updates a factorization carries over a plunge: the factorization's own
    /// interval, which every pass of a loop reads, in whichever run the count reaches it. With
    /// an interval of 8 updates: children start on factorizations that carry updates, no run
    /// ends with more than 8, and the children together build factorizations, at most one per
    /// 8 of their iterations. The answers are those of the plunge with the usual interval.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theUpdatesCarriedOverAPlungeStopAtTheInterval(_ method: Simplex.Method) async throws {
        let interval = 8
        let short = try await Self.keptPlunge(Simplex(method), interval: interval)
        let usual = try await Self.keptPlunge(Simplex(method))
        #expect(short.runs.count == 12 && usual.runs.count == 12)
        let children = 1..<Swift.min(11, short.runs.count)
        #expect(children.contains { short.held[$0] && short.updatesBefore[$0] > 0 })
        #expect(short.updatesAfter.allSatisfy { $0 <= interval }, "\(short.updatesAfter)")
        let built = children.reduce(0) { $0 + short.runs[$1].refactorizations }
        let iterations = children.reduce(0) { $0 + short.runs[$1].iterations }
        #expect(built >= 1, "no factorization in \(iterations) iterations of the children")
        #expect(built <= iterations / interval, "\(built) factorizations in \(iterations) iterations of the children")
        for k in 0..<Swift.min(short.runs.count, usual.runs.count) {
            #expect(short.runs[k].status == usual.runs[k].status)
            #expect(
                Swift.abs(short.runs[k].objective - usual.runs[k].objective)
                    <= 1e-9 * Swift.max(1, Swift.abs(usual.runs[k].objective)))
        }
        // With the usual interval of 100 the children build fewer: only what the fill of the
        // updates asks for.
        #expect(children.reduce(0) { $0 + usual.runs[$1].refactorizations } < built)
    }

    // MARK: - The two conclusions against each other (row SPX-04.9)

    /// What one run answered: its status as text, its objective at an optimum, and its counts.
    private struct KeptAnswer {
        let status: String
        let objective: Double?
        let factorizations: Int
        let iterations: Int

        /// A run of the engine.
        init(_ outcome: SimplexOutcome) {
            status = "\(outcome.status)"
            objective = outcome.status == .optimal ? outcome.objective : nil
            factorizations = outcome.refactorizations
            iterations = outcome.iterations
        }

        /// A whole solve.
        init(_ analysis: SimplexAnalysis) {
            status = "\(analysis.status)"
            objective = analysis.objectiveValue
            factorizations = analysis.refactorizations
            iterations = analysis.iterations
        }
    }

    /// The cases of one family under both conclusions: each is compared when it is noted (the
    /// same status, the objective to 1e-9 of max(1, |objective|), as `sameAnswer` of this suite
    /// compares), and the counts are added up.
    private struct KeptComparison {
        let family: String
        var cases = 0
        var statusDifferences = 0
        var objectiveDifferences = 0
        var largestDifference = 0.0
        var endings: [String: Int] = [:]
        var factorizationsAfresh = 0
        var factorizationsKept = 0
        var iterationsAfresh = 0
        var iterationsKept = 0

        init(_ family: String) {
            self.family = family
        }

        /// One case: `kept` with `.onKeptFactors`, `afresh` with `.afterRefactoring`. With
        /// `listed`, its line of the table is printed.
        mutating func note(
            _ name: String, _ method: Simplex.Method, kept: KeptAnswer, afresh: KeptAnswer, listed: Bool = false
        ) {
            cases += 1
            endings[afresh.status, default: 0] += 1
            factorizationsAfresh += afresh.factorizations
            factorizationsKept += kept.factorizations
            iterationsAfresh += afresh.iterations
            iterationsKept += kept.iterations
            #expect(
                kept.status == afresh.status,
                "\(family) \(name), \(method): \(kept.status) on kept factors, \(afresh.status) after refactoring")
            if kept.status != afresh.status { statusDifferences += 1 }
            #expect(
                (kept.objective == nil) == (afresh.objective == nil),
                "\(family) \(name), \(method): an objective under one conclusion only")
            if let one = kept.objective, let other = afresh.objective {
                let difference = Swift.abs(one - other) / Swift.max(1, Swift.abs(other))
                #expect(
                    difference <= 1e-9,
                    "\(family) \(name), \(method): \(one) on kept factors, \(other) after refactoring")
                if !(difference <= 1e-9) { objectiveDifferences += 1 }
                if difference > largestDifference { largestDifference = difference }
            }
            if listed {
                let objective = afresh.objective.map { "\($0)" } ?? "none"
                print(
                    "SPX-04.9 | \(name) | \(method) | \(afresh.status) | \(objective) | factorizations "
                        + "\(afresh.factorizations) / \(kept.factorizations) | iterations \(afresh.iterations) / \(kept.iterations)")
            }
        }

        /// The family's line of the table.
        var totals: String {
            "SPX-04.9 total | \(family) | \(cases) cases | status differences \(statusDifferences) | objective "
                + "differences \(objectiveDifferences) | largest \(largestDifference) | factorizations "
                + "\(factorizationsAfresh) / \(factorizationsKept) | iterations \(iterationsAfresh) / \(iterationsKept)"
        }
    }

    /// Forty LPs of the suite's family, the relaxations of random bounded MILPs, of 6 to 14
    /// rows and 10 to 22 columns, half of them with data that is not whole. Thirty are as
    /// generated, feasible and bounded. Five have no point: every column is held at half its
    /// upper bound or above, and the rows allow four tenths of their largest activity. Five
    /// are unbounded: the first column, whose coefficients are not negative in rows bounded
    /// above, is free below and its cost is positive.
    private static func keptComparisonModel(_ index: Int) -> CompiledLP {
        let base = InstanceGenerator.randomMILP(
            rows: 6 + index % 9, columns: 10 + index % 13, seed: UInt64(400 + index), upper: 3,
            integralData: index % 2 == 0)
        switch index % 8 {
        case 6:
            return CompiledLP(
                a: base.a, c: base.c, sense: base.sense, xl: base.xu.map { $0 / 2 }, xu: base.xu, rl: base.rl,
                ru: base.ru)
        case 7:
            var (c, xl) = (base.c, base.xl)
            c[0] = Swift.abs(c[0])
            xl[0] = -.infinity
            return CompiledLP(a: base.a, c: c, sense: base.sense, xl: xl, xu: base.xu, rl: base.rl, ru: base.ru)
        default:
            return base
        }
    }

    /// The netlib instances the comparison runs: all thirteen in a release build, the three
    /// smallest files in a debug build.
    private static var keptNetlibNames: [String] {
        #if DEBUG
            return ["afiro", "sc50b", "sc50a"]
        #else
            return ReferenceValues.netlib.map(\.name)
        #endif
    }

    /// The two conclusions give the same answer: the same status, and at an optimum the same
    /// objective to 1e-9 of max(1, |objective|), with both methods. On forty random LPs solved
    /// whole without presolve; on the thirty nodes of `aChildSolvedHotEqualsTheChildSolvedCold`,
    /// their roots and their children started hot; on the twelve runs of the plunge; and on
    /// the netlib instances solved whole, with the default options and without presolve and
    /// scaling. The factorizations and iterations of both conclusions are printed, per netlib
    /// solve and added up per family, `.afterRefactoring` first.
    @Test func theTwoConclusionsGiveTheSameAnswer() async throws {
        let conclusions = (kept: Simplex.Conclusion.onKeptFactors, afresh: Simplex.Conclusion.afterRefactoring)
        var lps = KeptComparison("random LPs")
        var roots = KeptComparison("roots of the nodes")
        var nodes = KeptComparison("nodes")
        var plunges = KeptComparison("plunge")
        var netlib = KeptComparison("netlib")
        print("SPX-04.9 | case | method | status | objective | factorizations after refactoring / on kept factors | iterations")
        for method in [Simplex.Method.dual, .primal] {
            for index in 0..<40 {
                let lp = Self.keptComparisonModel(index)
                let kept = try await Simplex(method, presolve: false, conclusion: conclusions.kept).solve(lp)
                let afresh = try await Simplex(method, presolve: false, conclusion: conclusions.afresh).solve(lp)
                lps.note("\(index)", method, kept: KeptAnswer(kept), afresh: KeptAnswer(afresh))
            }

            var found = 0
            var seed: UInt64 = 0
            while found < 30 && seed < 200 {
                defer { seed += 1 }
                let lp = InstanceGenerator.randomMILP(
                    rows: 6 + Int(seed % 5), columns: 10 + Int(seed % 7), seed: seed, upper: 3)
                var gate = WorkGate(deadline: .none)
                var kept = Simplex(method, conclusion: conclusions.kept).makeEngine(for: lp, context: SolveContext())
                let keptRoot = try await kept.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
                let x = keptRoot.x
                guard keptRoot.status == .optimal,
                    let column = (0..<lp.n).first(where: { Swift.abs(x[$0] - x[$0].rounded()) > 1e-6 })
                else { continue }
                let change =
                    found % 2 == 0
                    ? BoundChange(column: Int32(column), lower: lp.xl[column], upper: x[column].rounded(.down))
                    : BoundChange(column: Int32(column), lower: x[column].rounded(.up), upper: lp.xu[column])
                found += 1
                var afresh = Simplex(method, conclusion: conclusions.afresh).makeEngine(for: lp, context: SolveContext())
                let afreshRoot = try await afresh.run(
                    method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
                roots.note("seed \(seed)", method, kept: KeptAnswer(keptRoot), afresh: KeptAnswer(afreshRoot))
                let keptChild = try await kept.run(
                    method: method, warmStart: .incremental(parent: keptRoot.basis, changes: [change]), cutoff: nil,
                    iterationLimit: 10_000, gate: &gate)
                let afreshChild = try await afresh.run(
                    method: method, warmStart: .incremental(parent: afreshRoot.basis, changes: [change]), cutoff: nil,
                    iterationLimit: 10_000, gate: &gate)
                #expect(kept.hotStarts == 1 && afresh.hotStarts == 1, "seed \(seed), \(method): a child did not start hot")
                nodes.note("seed \(seed)", method, kept: KeptAnswer(keptChild), afresh: KeptAnswer(afreshChild))
            }
            #expect(found == 30, "\(method): \(found) nodes")

            let keptPlunge = try await Self.keptPlunge(Simplex(method, conclusion: conclusions.kept))
            let afreshPlunge = try await Self.keptPlunge(Simplex(method, conclusion: conclusions.afresh))
            #expect(keptPlunge.runs.count == 12 && afreshPlunge.runs.count == 12)
            for k in 0..<Swift.min(keptPlunge.runs.count, afreshPlunge.runs.count) {
                plunges.note(
                    "run \(k)", method, kept: KeptAnswer(keptPlunge.runs[k]), afresh: KeptAnswer(afreshPlunge.runs[k]))
            }

            for name in Self.keptNetlibNames {
                let lp = try NetlibFixtures.load(name)
                for plain in [false, true] {
                    let kept =
                        plain
                        ? Simplex(method, presolve: false, scaling: .none, conclusion: conclusions.kept)
                        : Simplex(method, conclusion: conclusions.kept)
                    let afresh =
                        plain
                        ? Simplex(method, presolve: false, scaling: .none, conclusion: conclusions.afresh)
                        : Simplex(method, conclusion: conclusions.afresh)
                    let keptAnswer = try await KeptAnswer(kept.solve(lp))
                    let afreshAnswer = try await KeptAnswer(afresh.solve(lp))
                    netlib.note(
                        plain ? "\(name), no presolve, no scaling" : name, method, kept: keptAnswer,
                        afresh: afreshAnswer, listed: true)
                }
            }
        }
        for family in [lps, roots, nodes, plunges, netlib] { print(family.totals) }
        #expect(lps.cases == 80)
        // The forty LPs end in all three ways, and the nodes in both of theirs.
        #expect(
            lps.endings["optimal"] == 60 && lps.endings["infeasible"] == 10 && lps.endings["unbounded"] == 10,
            "\(lps.endings)")
        #expect(nodes.cases == 60)
        #expect(nodes.endings["optimal", default: 0] > 0 && nodes.endings["infeasible", default: 0] > 0, "\(nodes.endings)")
        #expect(plunges.cases == 24)
        #expect(netlib.cases == 4 * Self.keptNetlibNames.count)
        #expect(netlib.endings["optimal"] == netlib.cases, "\(netlib.endings)")
    }
}
