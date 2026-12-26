import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// What the group review of SPX-01 found that is older than the group and had no test
/// (specification v0.2 §13.17 item 77 (i)), each as a test that failed when it was written.
/// Here the ones that show on the simplex alone; the ones that need a search are in the suite of
/// the same name of `ZTronLPBranchAndBoundTests`. Since the repair of item 77 (b) the one on
/// `.cutoff` passes; the two on runs that differ in one process are open.
@Suite(.serialized) struct SimplexOlderFindingTests {
    /// Item 77 (i) 1: the same LP, solved again in the same process, is not always the same run.
    ///
    /// The LP is a healthy one of the package's own generator, 76 rows and 123 columns, and the
    /// strategy is `Simplex(.dual)` with its defaults: some of the solves take 164 iterations
    /// and the others 168, to another point and to other last bits of the objective. Between two
    /// solves one array of 76 numbers more is kept, as any caller may keep one: which of the two
    /// runs comes out depends on where the allocator puts the engine's arrays. The cause is the
    /// next test.
    @Test func aRunIsTheSameEachTimeInOneProcess() async throws {
        var options = ConstructedOptions()
        options.degenerate = true
        let lp = InstanceGenerator.constructedOptimum(rows: 76, columns: 123, seed: 28, options: options).lp
        var kept: [[Double]] = []
        var runs: [String: Int] = [:]
        for k in 0..<16 {
            let analysis = try await Simplex(.dual).solve(lp, context: SolveContext())
            runs["\(analysis.iterations) iterations to \(analysis.objectiveValue ?? .nan)", default: 0] += 1
            kept.append([Double](repeating: Double(k), count: lp.m))
        }
        #expect(kept.count == 16)
        #expect(runs.count == 1, "16 solves of one LP: \(runs)")
    }

    /// Item 77 (i) 1, the cause: `DenseLU.solve` gives other last bits depending on where its
    /// right-hand side lies in memory. The solve goes through `dgetrs` of Accelerate, and with
    /// one right-hand side of 64 numbers or more that routine rounds differently when the
    /// right-hand side begins or ends on a multiple of 256 bytes. An array of 76 numbers fills
    /// its block of the allocator to the end, so that every second block is such a place.
    ///
    /// Here one matrix, one right-hand side and 512 copies of it, all kept, so that no two lie
    /// at the same place. Measured in C at 2,048 places 16 bytes apart:
    /// `dgetrf`, the transposed `dgetrs` and all four forms of `dtrsv` give one result each; so
    /// the row interchanges followed by two `dtrsv`, which is what `solve` already does when the
    /// right-hand side starts with a zero, would give one here too. With that change in a scratch
    /// copy the 400 runs of the review, made four times each, are the same every time.
    @Test func theDenseSolveGivesTheSameBitsWhereverItsRightHandSideLies() throws {
        let n = 76
        var rng = SeededGenerator(seed: 5)
        var matrix = DenseMatrix(rows: n, cols: n)
        for j in 0..<n {
            for i in 0..<n { matrix[i, j] = rng.uniform(in: -1...1) }
            matrix[j, j] += 4
        }
        let factorization = try DenseLU(matrix)
        let side = (0..<n).map { _ in rng.uniform(in: 0.5...1) }
        var solutions: [[Double]] = []
        for _ in 0..<512 {
            var x = side
            factorization.solve(&x)
            solutions.append(x)
        }
        let places = Set(solutions.map { $0.withUnsafeBufferPointer { Int(bitPattern: $0.baseAddress) % 256 } })
        let results = Set(solutions)
        // The control: the copies do lie at more than one place modulo 256.
        #expect(places.count > 1, "all at \(places)")
        #expect(results.count == 1, "one system, 512 solves, \(results.count) solutions; places modulo 256 bytes: \(places.sorted())")
    }

    /// Item 77 (i) 2, on an LP alone: until the repair of item 77 (b) the dual method answered
    /// `.cutoff` for a cutoff above the optimum. Nothing is planted, the scaling is the default
    /// one and the LP has two rows:
    ///
    ///     minimize 4 x0 + x1 + 9 x2,  0 ≤ x ≤ 6
    ///     5 x0 +        8 x1 + 9 x2 = 45
    ///     5 x0 + 8.000001 x1 + 9 x2 = 45.000002
    ///
    /// The difference of the rows is x1 = 2, and 5 x0 + 9 x2 = 29 is met at least cost by
    /// x0 = 5.8: the optimum is 25.2. In the second pivot the entry of x0, 7.8e-8 after scaling,
    /// is below the pivot tolerance (1.0e-7) and is set aside, and x2 enters, although the ratio
    /// of x0 is the smaller one (4.3e7 against 5.6e7). At the basis {x1, x2} the reduced cost of
    /// x0 is 4 − 5 = −1 and the objective 2 + 29 = 31. An objective is a bound only where every
    /// reduced cost has the right sign, and the loop compared it with the cutoff without looking.
    /// The residual of these values is below 1e-14: a residual check does not see this, which is
    /// why the loop asks for the signs as well.
    @Test(arguments: [25.5, 28, 30.9])
    func theDualMethodDoesNotAnswerCutoffAboveTheOptimum(_ cutoff: Double) async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 3, [(0, 0, 5), (0, 1, 8), (0, 2, 9), (1, 0, 5), (1, 1, 8.000001), (1, 2, 9)]),
            c: [4, 1, 9], xl: [0, 0, 0], xu: [6, 6, 6], rl: [45, 45.000002], ru: [45, 45.000002])
        var engine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: cutoff, iterationLimit: 100, gate: &gate)
        #expect(
            run.status == .optimal && abs(run.objective - 25.2) < 1e-6,
            "cutoff \(cutoff), optimum 25.2: \(run.status) after \(run.iterations) iterations with an objective of \(run.objective) and a reduced cost wrong by \(engine.dualInfeasibility())")
    }
}

/// The dense basis factorization with forward solves that a test can spoil, after the
/// `PlantedSolveBasis` of the review of step 6. `spoil` gets the number of the forward solve,
/// counted from 1 over the right-hand sides `counted` lets through, the updates the
/// factorization holds, and the result. The update that follows gets the clean column, so the
/// factorization stays right and only the values of the iterate go wrong.
private struct SpoiledSolveBasis: BasisFactorization {
    final class Record: @unchecked Sendable {
        var solves = 0
        var since: [(spoiled: [Double], clean: [Double])] = []
    }
    var inner = DenseLUBasis()
    var counted: @Sendable ([Double]) -> Bool = { _ in true }
    var spoil: @Sendable (_ solve: Int, _ updates: Int, _ result: inout [Double]) -> Void
    let record = Record()

    init(
        counted: @escaping @Sendable ([Double]) -> Bool = { _ in true },
        spoil: @escaping @Sendable (_ solve: Int, _ updates: Int, _ result: inout [Double]) -> Void
    ) {
        self.counted = counted
        self.spoil = spoil
    }

    /// The columns of `DualLoopTests.aColumnForEachRow(_:entry:)`: one entry, `entry`.
    static func columns(of entry: Double) -> @Sendable ([Double]) -> Bool { { $0.filter { $0 != 0 } == [entry] } }

    mutating func refactor(basic: [Int32], lp: CompiledLP) throws(NumericalError) { try inner.refactor(basic: basic, lp: lp) }
    func ftran(_ rhs: inout [Double]) {
        let counts = counted(rhs)
        inner.ftran(&rhs)
        guard counts else { return }
        record.solves += 1
        let clean = rhs
        spoil(record.solves, inner.updatesSinceRefactor, &rhs)
        record.since.append((rhs, clean))
    }
    func btran(_ rhs: inout [Double]) { inner.btran(&rhs) }
    mutating func update(alpha: [Double], leaving r: Int) throws(NumericalError) {
        let column = record.since.last { $0.spoiled == alpha }?.clean ?? alpha
        record.since = []
        try inner.update(alpha: column, leaving: r)
    }
    var updatesSinceRefactor: Int { inner.updatesSinceRefactor }
    var needsRefactor: Bool { inner.needsRefactor }
    func conditionEstimate() -> Double? { inner.conditionEstimate() }
}

/// The repair of §13.17 item 77 (b), `.optimal` and `.cutoff` of the dual loop, beyond the tests
/// that found it (`anOptimalAnswerOfTheDualLoopSatisfiesTheRowsAfterItsVerificationsAreSpent`,
/// `anAnswerOfCutoffRestsOnValuesAResidualCheckHasSeen`). Errors are planted here.
@Suite(.serialized) struct SimplexPlantedAnswerTests {
    /// The corrected twin of `ReviewSPX01Step6ConfirmationTests`
    /// `.theCheckedBoundOfAWrongCutoffStaysBelowTheOptimum`, which plants a bad value, expects
    /// the false `.cutoff` it brought (after 2 pivots, for a cutoff of 60 and an optimum of
    /// 47.5) and reads the bound that came with it. The same plant brings no `.cutoff` any more:
    /// the check before the answer finds the values wrong, and the run goes on to the optimum.
    @Test func aPlantedBadValueBringsNoCutoffAboveTheOptimum() async throws {
        let lp = DualLoopTests.aColumnForEachRow(95, entry: 2)
        var engine = DualLoopTests.strategy(.dual, scaling: .none).makeEngine(for: lp, context: SolveContext())
        engine.factor = SpoiledSolveBasis(counted: SpoiledSolveBasis.columns(of: 2)) { solve, _, x in
            if solve == 2, x[0] == 0 { x[0] = -200 }
        }
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: 60, iterationLimit: 10_000, gate: &gate)
        #expect(
            run.status == .optimal && abs(run.objective - 47.5) < 1e-9 && run.iterations == 95,
            "\(run.status) with \(run.objective) after \(run.iterations) iterations")
    }

    /// A cutoff above the optimum when every forward solve on updated factors is off by a
    /// relative error of up to 3e-7: twelve ill-conditioned LPs of the group review, 61 to 90
    /// rows, the cutoff 1e-3 of the optimum above it. The loop without the two conditions
    /// answers `.cutoff` on all twelve: on eleven the values miss the rows; on parallel 15 they
    /// satisfy them, and a reduced cost has the wrong sign (by 1.3).
    ///
    /// Twelve of many: over 170 LPs, three errors (3e-8, 1e-7, 3e-7), two ways to plant them and
    /// three cutoffs, 417 of 3,060 runs ended so before the repair and 113 after it. At each of
    /// the 113 the signs are right and the residual is within its tolerance (1e-6 relative): on
    /// near-parallel rows a miss of that size is worth more than the cutoff is away
    /// (`verification/lean/CutoffSigns.lean`, `bound_within_tolerances`). A search takes the
    /// checked bound of such a node and not its objective, so what it proves stays right; it does
    /// not go on in the node, whose optimum can be lost (`StopReason.searchExhausted`).
    @Test func aPlantedErrorInEverySolveBringsNoCutoffAboveTheOptimum() async throws {
        final class Count: @unchecked Sendable { var solves: UInt64 = 0 }
        let models = [2, 6, 7, 8, 13, 14].map { ("both8Parallel", $0) } + [1, 2, 7, 14, 15, 20].map { ("parallel", $0) }
        var wrong: [String] = []
        for (kind, seed) in models {
            let lp = ReviewSPX01GroupFamily.ill(kind, seed)
            let optimum = try await DualLoopTests.traced(lp, .primal).outcome
            #expect(optimum.status == .optimal, "\(kind) \(seed)")
            let cutoff = optimum.objective + 1e-3 * max(1, abs(optimum.objective))
            var engine = DualLoopTests.strategy(.dual).makeEngine(for: lp, context: SolveContext())
            let count = Count()
            engine.factor = SpoiledSolveBasis { _, updates, x in
                guard updates > 0 else { return }
                count.solves += 1
                var g = SeededGenerator(seed: count.solves)
                for k in x.indices where x[k] != 0 { x[k] *= 1 + 3e-7 * Double.random(in: -1...1, using: &g) }
            }
            var gate = WorkGate(deadline: .none)
            let run = try await engine.run(method: .dual, warmStart: .none, cutoff: cutoff, iterationLimit: 1_500, gate: &gate)
            if run.status == .cutoff {
                wrong.append("\(kind) \(seed): \(run.objective) after \(run.iterations), optimum \(optimum.objective)")
            }
        }
        let record: Comment = "\(wrong.count) of \(models.count) end at a cutoff above the optimum: \(wrong)"
        print("ANSWER CHECK planted cutoffs: \(record)")
        #expect(wrong.isEmpty, record)
    }

    /// The second repair of item 77 (b), where no check is due: a solve that goes wrong at a pivot
    /// of ordinary size. minimize Σ x_k, x ≥ 0, 2 x_k ≥ 1, three rows; the first solve moves the
    /// other two rows by 1, and the iteration limit is that pivot. The values are within their
    /// bounds and two rows are violated by 1.
    @Test func aStoppedRunCallsNoPointFeasibleThatBreaksARow() async throws {
        let lp = DualLoopTests.aColumnForEachRow(3, entry: 2)
        var engine = DualLoopTests.strategy(.dual, scaling: .none).makeEngine(for: lp, context: SolveContext())
        engine.factor = SpoiledSolveBasis(counted: SpoiledSolveBasis.columns(of: 2)) { solve, _, x in
            if solve == 1 { x[1] = -2; x[2] = -2 }
        }
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 1, gate: &gate)
        #expect(
            run.status == .iterationLimit && run.iterations == 1 && !run.primalFeasible && !engine.residualCheckDue,
            "\(run.publicStatus): primalFeasible \(run.primalFeasible) at \(run.x), check due \(engine.residualCheckDue)")
    }

    /// The same repair does not refuse a point whose values are wrong when the basis gives a
    /// feasible one: the values are computed again and the claim stands. Two rows, the second
    /// solve puts x_0 off by 5, the limit is that pivot; the point of the basis is (0.5, 0.5).
    @Test func aStoppedRunWithAWrongValueEndsOnThePointOfItsBasis() async throws {
        let lp = DualLoopTests.aColumnForEachRow(2, entry: 2)
        var engine = DualLoopTests.strategy(.dual, scaling: .none).makeEngine(for: lp, context: SolveContext())
        engine.factor = SpoiledSolveBasis(counted: SpoiledSolveBasis.columns(of: 2)) { solve, _, x in
            if solve == 2 { x[0] = -10 }
        }
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 2, gate: &gate)
        #expect(
            run.status == .iterationLimit && run.primalFeasible && run.x == [0.5, 0.5] && run.objective == 1,
            "\(run.publicStatus): primalFeasible \(run.primalFeasible) at \(run.x), objective \(run.objective)")
    }

    /// What the check before `.optimal` costs a run whose values are right: one residual check,
    /// no pivot and no factorization. The first 8 solves are spoiled so that the 8 verifications
    /// of the call are spent at iteration 8, the other 87 are not.
    @Test func aRightAnswerAfterTheVerificationsAreSpentCostsOneCheck() async throws {
        let lp = DualLoopTests.aColumnForEachRow(95, entry: 2)
        var engine = DualLoopTests.strategy(.dual, scaling: .none).makeEngine(for: lp, context: SolveContext())
        engine.factor = SpoiledSolveBasis(counted: SpoiledSolveBasis.columns(of: 2)) { solve, _, x in
            if solve <= 8 { for k in solve..<95 where x[k] == 0 { x[k] = -2 } }
        }
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 10_000, gate: &gate)
        let checks = engine.residualChecks
        let record: Comment = "\(run.status) with \(run.objective) after \(run.iterations) iterations, \(run.refactorizations) factorizations, \(checks) residual checks"
        print("ANSWER CHECK spent verifications: \(record)")
        #expect(run.status == .optimal && abs(run.objective - 47.5) < 1e-9 && run.iterations == 95, record)
        #expect(run.refactorizations == 1 && checks == 9, record)
    }
}

/// The healthy side of the repairs of §13.17 item 77 (b): what the conditions before `.cutoff`,
/// before `.optimal` of the dual loop and before the "feasible" of a stopped run must not
/// refuse. Written and green before the repair; every number here is one of the sources before it.
@Suite struct SimplexAnswerCheckTests {
    /// A cutoff below the optimum is answered, and after the same number of iterations as before
    /// the conditions: 40 healthy LPs of 30 rows and 45 columns, the cutoff a tenth of the
    /// optimum below it, 40 answers of `.cutoff`. The bound that goes with each reaches the
    /// cutoff and is not above the optimum.
    @Test func aCutoffBelowTheOptimumIsAnsweredAfterTheSameIterations() async throws {
        var iterations = 0, answered = 0, factorizations = 0
        var short: [String] = []
        for seed in 1...40 {
            let instance = InstanceGenerator.constructedOptimum(rows: 30, columns: 45, seed: UInt64(seed))
            let cutoff = instance.objective - 0.1 * (1 + abs(instance.objective))
            var engine = Simplex(.dual).makeEngine(for: instance.lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let run = try await engine.run(method: .dual, warmStart: .none, cutoff: cutoff, iterationLimit: 1_000, gate: &gate)
            iterations += run.iterations
            factorizations += run.refactorizations
            if run.status == .cutoff { answered += 1 }
            let bound = run.dualBound ?? -.infinity
            let room = 1e-6 * (1 + abs(instance.objective))
            if run.status != .cutoff || bound < cutoff - room || bound > instance.objective + room {
                short.append("seed \(seed): \(run.status), bound \(bound), cutoff \(cutoff), optimum \(instance.objective)")
            }
        }
        let record: Comment = "\(answered) of 40 answered at the cutoff, \(iterations) iterations, \(factorizations) factorizations; \(short)"
        print("ANSWER CHECK healthy cutoffs: \(record)")
        #expect(answered == 40 && short.isEmpty, record)
        #expect(iterations == 1_332 && factorizations == 45, record)
    }

    /// A reduced cost that is wrong within the dual tolerance (−5e-8 against 1e-7) holds no
    /// cutoff back: minimize x0 − 5e-8 x1, x0 ≥ 10, 0 ≤ x1 ≤ 1.
    @Test func aReducedCostWrongWithinTheToleranceHoldsNoCutoffBack() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1)]), c: [1, -5e-8], xl: [0, 0], xu: [.infinity, 1], rl: [10], ru: [.infinity])
        var engine = Simplex(.dual, scaling: .none).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: 5, iterationLimit: 100, gate: &gate)
        #expect(
            run.status == .cutoff && run.iterations == 1 && engine.dualInfeasibility() == 5e-8,
            "\(run.status) after \(run.iterations) iterations, a reduced cost wrong by \(engine.dualInfeasibility())")
    }

    /// A run of the primal method that is stopped in its second phase is called feasible as
    /// before the measure of its values: 40 healthy LPs of 30 rows and 45 columns, stopped at
    /// 1/4, 1/2 and 3/4 of the iterations a whole run takes, 76 of the 120 on a feasible point.
    /// The digest of those points is printed and not pinned, as its last bits are one machine's:
    /// before the repair and after it, it was the same.
    @Test func aStoppedPrimalRunIsCalledFeasibleAsBefore() async throws {
        var feasible = 0, stopped = 0
        var bits: UInt64 = 0xcbf2_9ce4_8422_2325
        for seed in 1...40 {
            let lp = InstanceGenerator.constructedOptimum(rows: 30, columns: 45, seed: UInt64(seed)).lp
            let whole = try await DualLoopTests.traced(lp, .primal).outcome
            for quarter in 1...3 {
                let run = try await DualLoopTests.traced(lp, .primal, iterationLimit: whole.iterations * quarter / 4).outcome
                if run.status == .iterationLimit { stopped += 1 }
                guard run.status == .iterationLimit, run.primalFeasible else { continue }
                feasible += 1
                for value in run.x { bits = (bits ^ value.bitPattern) &* 0x100_0000_01b3 }
            }
        }
        let record: Comment = "\(feasible) of \(stopped) stopped runs called feasible, points 0x\(String(bits, radix: 16))"
        print("ANSWER CHECK stopped primal runs: \(record)")
        #expect(stopped == 120 && feasible == 76, record)
    }

    /// A point reached by a small pivot is called feasible as before when its values satisfy the
    /// rows, at an iteration limit that comes before the check the pivot asked for: 1e-8·x ≥ 1,
    /// one pivot, x = 1e8. The check stays due for the next run.
    @Test func aHealthyPointAfterASmallPivotIsStillCalledFeasible() async throws {
        let lp = DualLoopTests.aColumnForEachRow(1, entry: 1e-8)
        var engine = Simplex(.dual, scaling: .none).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 1, gate: &gate)
        #expect(
            run.status == .iterationLimit && run.primalFeasible && run.x == [1e8] && engine.residualCheckDue,
            "\(run.publicStatus): primalFeasible \(run.primalFeasible) at \(run.x), check due \(engine.residualCheckDue)")
    }
}
