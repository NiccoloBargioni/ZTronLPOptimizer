import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// Cost perturbation from the start and a clean-up without a cap of its own (specification
// v0.2 §4.6, group STB-06). The mathematics is proved in exact arithmetic in
// `verification/lean/StartPerturbation.lean`; a test that rests on a theorem names it.

// MARK: - STB-06.1: the case `.automatic` and the share

@Suite struct StartPerturbationTests {
    /// §4.9: the share of zero reduced costs above which the dual method perturbs before
    /// iterating.
    @Test func theShareIsThirtyPercent() {
        #expect(SimplexEngine.startPerturbationShare == 0.30)
    }

    /// `.automatic` is a case of its own, and wherever the engine asks whether a stall is
    /// answered with a perturbation it is read as `.onStall`. Nothing in the package switches
    /// over the enumeration; three comparisons with `.onStall` ask that question (the stall
    /// rule of the primal loop and the two of the dual loop), and they read `waitsForAStall`.
    @Test func automaticAnswersAStallAsOnStallDoes() {
        let cases: [Simplex.Perturbation] = [.off, .always, .onStall, .automatic]
        #expect(Set(cases).count == 4)
        #expect(cases.map(\.waitsForAStall) == [false, false, true, true])
    }

    /// The default of `Simplex.init` is `.automatic` (STB-06.5; until then it was `.onStall`,
    /// and the step that added the case left it so).
    @Test func theDefaultIsAutomatic() {
        #expect(Simplex().perturbation == .automatic && Simplex(.primal).perturbation == .automatic)
    }

    /// The dual loop. On the planted LP of finding B2-03 (seed 1356, dense LU, equilibration)
    /// dual phase 1 stops at its budget and the start falls back to the ±1e6 boxes, and there,
    /// outside phase 1, the dual method stalls: `.off` is still pivoting at the iteration
    /// limit of 8,000, and `.onStall` answers the stall and reaches the planted optimum after
    /// 1,749 iterations. `.automatic` is that run, iteration for iteration. No cost of this LP
    /// is 0, so no perturbation at the start comes in between, in this step or a later one.
    @Test func aDualStallIsAnsweredUnderAutomatic() async throws {
        let planted = probeInstance(1356, 60, 80, hard: false)
        let onStall = try await DualStallTests.configurations(.onStall)[0].1.solve(planted.lp)
        let automatic = try await DualStallTests.configurations(.automatic)[0].1.solve(planted.lp)
        let off = try await DualStallTests.configurations(.off)[0].1.solve(planted.lp)
        DualStallTests.expectPlantedOptimum(onStall, planted, "onStall")
        DualStallTests.expectPlantedOptimum(automatic, planted, "automatic")
        #expect(automatic.iterations == onStall.iterations, "\(automatic.iterations) iterations under .automatic, \(onStall.iterations) under .onStall")
        #expect(automatic.basis == onStall.basis)
        #expect(off.status.stopReason == .iterationLimit, "no stall is left to answer: .off ends \(off.status) after \(off.iterations) iterations")
    }

    /// The primal loop: to the primal method `.automatic` is `.onStall`, the same run. On
    /// degen2, the one fixture whose primal run passes the 1,000 iterations a stall takes
    /// (1,011), both take the same iterations to the same basis. This guards the equality and
    /// is no witness of the primal stall rule: that rule does not fire on degen2 (`.off`
    /// takes 1,011 iterations too), nor on any other fixture (each under 200 iterations).
    @Test func thePrimalMethodRunsAsUnderOnStall() async throws {
        let lp = try NetlibFixtures.load("degen2")
        let onStall = try await Simplex(.primal, perturbation: .onStall).solve(lp)
        let automatic = try await Simplex(.primal, perturbation: .automatic).solve(lp)
        #expect(onStall.status == .optimal && automatic.status == .optimal, "\(onStall.status), \(automatic.status)")
        #expect(automatic.iterations == onStall.iterations && onStall.iterations > 1_000, "\(automatic.iterations), \(onStall.iterations)")
        #expect(automatic.basis == onStall.basis)
    }
}

// MARK: - STB-06.2: the share of zero reduced costs and the perturbation at the start

extension StartPerturbationTests {
    /// The assignment LP of order `size`: x_ij ≥ 0 with the cost `cost(i, j)`, every row sum
    /// and every column sum equal to 1. Column i·size + j is x_ij.
    static func assignment(_ size: Int, cost: (Int, Int) -> Double) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        var c: [Double] = []
        for i in 0..<size {
            for j in 0..<size {
                entries.append((i, i * size + j, 1))
                entries.append((size + j, i * size + j, 1))
                c.append(cost(i, j))
            }
        }
        let columns = size * size
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2 * size, cols: columns, entries), c: c, sense: .minimize,
            xl: [Double](repeating: 0, count: columns), xu: [Double](repeating: .infinity, count: columns),
            rl: [Double](repeating: 1, count: 2 * size), ru: [Double](repeating: 1, count: 2 * size))
    }

    /// The assignment LP of order 8 with costs drawn from [1, 10].
    static func randomAssignment() -> CompiledLP {
        var generator = SeededGenerator(seed: 7)
        let costs = (0..<64).map { _ in generator.uniform(in: 1...10) }
        return assignment(8) { i, j in costs[i * 8 + j] }
    }

    /// The dual method without presolve and without scaling: the engine's problem is the
    /// model as it is written, and at the all-logical basis the reduced costs are the costs.
    static func strategy(
        _ perturbation: Simplex.Perturbation = .automatic, _ method: Simplex.Method = .dual,
        tolerances: Tolerances = .default
    ) -> Simplex {
        Simplex(method, perturbation: perturbation, presolve: false, scaling: .none, tolerances: tolerances)
    }

    /// One run of an engine on `lp`: its outcome and the engine's count of perturbations at
    /// the start, which no public record carries.
    static func run(
        _ lp: CompiledLP, _ strategy: Simplex = strategy(), warmStart: WarmStart = .none, iterationLimit: Int? = nil,
        faults: SimplexFaultInjection = SimplexFaultInjection(), face: [BoundChange] = [], cutoff: Double? = nil
    ) async throws -> (outcome: SimplexOutcome, starts: Int, installs: Int) {
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        engine.faults = faults
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(
            method: strategy.method, warmStart: warmStart, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate,
            face: face)
        return (outcome, engine.startPerturbations, engine.artificialBoundInstalls)
    }

    /// An engine on the all-logical basis of `lp`, factored, with the values and the reduced
    /// costs of that basis: what the dual method's start holds before its flips.
    static func startEngine(_ lp: CompiledLP, _ strategy: Simplex = strategy()) throws -> SimplexEngine {
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        try engine.refactorize()
        engine.computePrimals()
        engine.computeDuals()
        return engine
    }

    /// One row, Σ x_j ≥ 1 over columns x_j ≥ 0 with the costs `c`: the all-logical basis is
    /// primal infeasible, dual feasible when no cost is negative, and d = c.
    static func oneRow(c: [Double], xu: [Double]? = nil) -> CompiledLP {
        denseLP(c: c, rows: [[Double](repeating: 1, count: c.count)], rl: [1], ru: [inf], xu: xu)
    }

    /// The row's test. At the all-logical basis the reduced costs are the costs, so equal
    /// costs make a degenerate start exactly when they are 0: the assignment LP with every
    /// cost 0 is perturbed once, before its first pivot (a run of no iterations has the count
    /// 1), and its whole run has the count 1 and ends optimal. With costs drawn from [1, 10]
    /// no reduced cost of the start is zero: the count is 0 and the run is that of `.onStall`.
    @Test func aDegenerateStartIsPerturbedAtOnce() async throws {
        let equal = Self.assignment(8) { _, _ in 0 }
        let beforeAPivot = try await Self.run(equal, iterationLimit: 0)
        #expect(beforeAPivot.starts == 1 && beforeAPivot.outcome.iterations == 0, "\(beforeAPivot.starts), \(beforeAPivot.outcome.iterations)")
        #expect(beforeAPivot.outcome.status == .iterationLimit, "\(beforeAPivot.outcome.status)")
        let whole = try await Self.run(equal)
        #expect(whole.starts == 1 && whole.outcome.status == .optimal, "\(whole.starts), \(whole.outcome.status)")
        #expect(whole.outcome.objective == 0 && equal.maxViolation(at: whole.outcome.x).rows <= 1e-9, "\(whole.outcome.objective)")

        let random = Self.randomAssignment()
        let unperturbed = try await Self.run(random, iterationLimit: 0)
        #expect(unperturbed.starts == 0 && unperturbed.outcome.iterations == 0, "\(unperturbed.starts)")
        let automatic = try await Self.run(random)
        let onStall = try await Self.run(random, Self.strategy(.onStall))
        #expect(automatic.starts == 0 && automatic.outcome.status == .optimal, "\(automatic.starts), \(automatic.outcome.status)")
        #expect(automatic.outcome.iterations == onStall.outcome.iterations && automatic.outcome.basis == onStall.outcome.basis)
    }

    /// `zeroReducedCostShare`: the nonbasic columns with |d| ≤ the dual tolerance, the
    /// tolerance included, over all the nonbasic ones. On the all-logical basis of ten columns
    /// with the costs 0, 1e-7, −1e-7 and seven others (1.5e-7 among them) that is 3 of 10,
    /// which is 0.3 and not above the share; the basic logical, whose d is 0, is not counted
    /// (4 of 11 would be). With a fourth zero it is 4 of 10 (`share_boundary_examples`).
    @Test func theShareCountsNonbasicReducedCostsWithinTheTolerance() throws {
        let three = try Self.startEngine(Self.oneRow(c: [0, 1e-7, -1e-7, 1.5e-7, 1, -1, 2, 3, 4, 5]))
        let (threeOfTen, tolerance) = (three.zeroReducedCostShare(), three.tol.dualFeasibility)
        #expect(tolerance == 1e-7 && threeOfTen == 0.3 && !(threeOfTen > SimplexEngine.startPerturbationShare), "\(threeOfTen)")
        let four = try Self.startEngine(Self.oneRow(c: [0, 1e-7, -1e-7, 0, 1, -1, 2, 3, 4, 5]))
        let fourOfTen = four.zeroReducedCostShare()
        #expect(fourOfTen == 0.4 && fourOfTen > SimplexEngine.startPerturbationShare, "\(fourOfTen)")
    }

    /// Every nonbasic column counts, whatever its status, and so does a nonbasic logical. One
    /// row x0 + x1 + x2 + x3 with x0 basic and the costs (2, 2, 2, 5): the row dual is 2, so
    /// the fixed x1 and the free x2 have d = 0, x3 has d = 3 and the logical d = 2: 2 of 4.
    @Test func theShareCountsFixedAndFreeColumnsAndLogicals() throws {
        let lp = denseLP(
            c: [2, 2, 2, 5], rows: [[1, 1, 1, 1]], rl: [1], ru: [inf], xl: [0, 2, -inf, 0], xu: [inf, 2, inf, inf])
        var engine = Self.strategy().makeEngine(for: lp, context: SolveContext())
        engine.loadBasis(Basis(status: [.basic, .fixed, .free, .atLower, .atLower], basic: [0]))
        try engine.refactorize()
        engine.computePrimals()
        engine.computeDuals()
        let (share, d, status) = (engine.zeroReducedCostShare(), engine.d, engine.status)
        #expect(status == [.basic, .fixed, .free, .atLower, .atLower] && d == [0, 0, 0, 3, 2], "\(status), \(d)")
        #expect(share == 0.5, "\(share)")
    }

    /// With nothing nonbasic there is no share: a problem without columns has every logical
    /// basic, 0 of 0. The function returns 0, not the NaN of 0/0, and 0 is above no threshold
    /// (the note on N = 0 in the Lean file); the run is not perturbed and ends optimal.
    @Test func aProblemWithoutNonbasicColumnsHasTheShareZero() async throws {
        #expect(SimplexEngine.share(of: 0, among: 0) == 0)
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 0, []), c: [], sense: .minimize, xl: [], xu: [], rl: [-1, -inf],
            ru: [1, 3])
        let engine = try Self.startEngine(lp)
        let (share, nonbasic) = (engine.zeroReducedCostShare(), engine.pos.filter { $0 < 0 }.count)
        #expect(nonbasic == 0 && share == 0, "\(nonbasic), \(share)")
        let run = try await Self.run(lp)
        #expect(run.starts == 0 && run.outcome.status == .optimal, "\(run.starts), \(run.outcome.status)")
    }

    /// "Above the share" in floating point is the integer rule 10·z > 3·N of
    /// `share_threshold_as_integers`, for every z of N up to 400 columns, and the share is a
    /// fraction (`share_is_a_fraction`).
    @Test func aboveTheShareIsTheIntegerRule() {
        var disagreements = 0
        for count in 1...400 {
            for zero in 0...count {
                let share = SimplexEngine.share(of: zero, among: count)
                if (share > SimplexEngine.startPerturbationShare) != (10 * zero > 3 * count) { disagreements += 1 }
                if !(share >= 0 && share <= 1) { disagreements += 1 }
            }
        }
        #expect(disagreements == 0)
    }

    /// The boundary through a run (`share_boundary_examples`): 3 zero costs of 10 are not
    /// "more than 30%" and the start is not perturbed; 4 of 10 are, and it is. Both runs end
    /// on the optimum 0.
    @Test func threeOfTenDoNotPerturbAndFourOfTenDo() async throws {
        for (zeros, starts) in [(3, 0), (4, 1)] {
            let lp = Self.oneRow(c: (0..<10).map { $0 < zeros ? 0 : 1 })
            let run = try await Self.run(lp)
            #expect(run.starts == starts, "\(zeros) of 10: \(run.starts)")
            #expect(run.outcome.status == .optimal && run.outcome.objective == 0, "\(zeros) of 10: \(run.outcome.status)")
        }
    }

    /// What the perturbation does to the start (`perturbation_leaves_multipliers_alone`,
    /// `perturbation_keeps_dual_feasibility`). Columns at lower with d = 0, 0, 0 and 3, one at
    /// upper with d = −2 (boxed, moved there by the flips), a free one and a fixed one with
    /// d = 0. After the perturbation the multipliers are the same; a column at lower has
    /// gained an amount in [ε·(1 + |c|)/2, ε·(1 + |c|)], ε = 1e-6, and is strictly positive;
    /// the one at upper has lost such an amount and is strictly negative; the free, the fixed
    /// and the basic ones have the reduced cost and the cost they had.
    @Test func theStartPerturbationKeepsTheStartDualFeasible() async throws {
        let lp = denseLP(
            c: [0, 0, 0, 3, -2, 0, 0], rows: [[1, 1, 1, 1, 1, 1, 1]], rl: [1], ru: [inf],
            xl: [0, 0, 0, 0, 0, -inf, 4], xu: [inf, inf, inf, inf, 6, inf, 4])
        var engine = try Self.startEngine(lp)
        _ = engine.restoreDualFeasibilityByFlipping()
        let before = (d: engine.d, y: engine.y, status: engine.status, cost: engine.cost)
        #expect(before.status == [.atLower, .atLower, .atLower, .atLower, .atUpper, .free, .fixed, .basic], "\(before.status)")
        engine.dualStartPending = true
        var gate = WorkGate(deadline: .none)
        let ended = try await engine.runDual(iterationLimit: 0, cutoff: nil, gate: &gate)
        let after = (d: engine.d, y: engine.y, status: engine.status, cost: engine.cost)
        let (starts, perturbed) = (engine.startPerturbations, engine.costsPerturbed)
        #expect(ended == .iterationLimit && starts == 1 && perturbed, "\(ended), \(starts), \(perturbed)")
        #expect(after.y == before.y && after.status == before.status)
        for j in 0..<8 {
            let (gain, costGain) = (after.d[j] - before.d[j], after.cost[j] - before.cost[j])
            let size = 1e-6 * (1 + abs(before.cost[j]))
            switch before.status[j] {
            case .atLower:
                #expect(gain >= size / 2 && gain <= size && after.d[j] > 0 && costGain == gain, "column \(j): \(gain)")
            case .atUpper:
                #expect(-gain >= size / 2 && -gain <= size && after.d[j] < 0 && costGain == gain, "column \(j): \(gain)")
            default:
                #expect(gain == 0 && costGain == 0, "column \(j): \(gain), \(costGain)")
            }
        }
    }

    /// A start that is dual feasible only within the tolerance. The claim "it is exactly dual
    /// feasible after the perturbation" is false in general
    /// (`perturbation_within_tolerance_start`) and true when the dual tolerance is at most
    /// half the perturbation's 1e-6 (`perturbation_within_tolerance_start_true_form`), which
    /// the default tolerance 1e-7 is (`code_constants_meet_the_hypothesis`): a column at lower
    /// with d = −1e-7, inside the tolerance and with no upper bound to flip to, has d > 0
    /// after the perturbation, and so has every column at lower.
    @Test func aStartFeasibleWithinTheDefaultToleranceBecomesExactlyFeasible() async throws {
        #expect(Tolerances.default.dualFeasibility <= 1e-6 / 2)
        var engine = try Self.startEngine(Self.oneRow(c: [-1e-7, 0, 0]))
        let flips = engine.restoreDualFeasibilityByFlipping()
        let start = engine.d
        #expect(flips.remaining == 0 && !flips.flipped && start[0] == -1e-7, "\(flips), \(start)")
        engine.dualStartPending = true
        var gate = WorkGate(deadline: .none)
        _ = try await engine.runDual(iterationLimit: 0, cutoff: nil, gate: &gate)
        let (d, starts) = (engine.d, engine.startPerturbations)
        #expect(starts == 1 && d[0] > 0 && d[1] > 0 && d[2] > 0, "\(starts), \(d)")
    }

    /// The other way, as it stands: with a caller's dual tolerance of 1e-6, above half the
    /// perturbation, the hypothesis of the true form fails, and a column at lower with
    /// d = −1e-6 keeps a negative reduced cost after the perturbation (its amount is below
    /// 1e-6·(1 + 1e-6)). What the dual loop does with it next: the flips leave it (it is
    /// inside the tolerance, as it was before the perturbation), no cost is shifted for it,
    /// and the run ends optimal within that tolerance: on a point whose objective is within
    /// 5e-6 of the optimum −5e-6 (x0 = 5), which a dual tolerance of 1e-6 allows. Nothing is
    /// repaired here; the perturbation neither causes nor removes that slack.
    @Test func demonstration_aDualToleranceOfOneMillionthLeavesANegativeReducedCost() async throws {
        var loose = Tolerances()
        loose.dualFeasibility = 1e-6
        let lp = Self.oneRow(c: [-1e-6, 0, 0], xu: [5, inf, inf])
        var engine = try Self.startEngine(lp, Self.strategy(tolerances: loose))
        engine.dualStartPending = true
        var gate = WorkGate(deadline: .none)
        _ = try await engine.runDual(iterationLimit: 0, cutoff: nil, gate: &gate)
        let (d, starts, tolerance) = (engine.d[0], engine.startPerturbations, engine.tol.dualFeasibility)
        #expect(tolerance == 1e-6 && starts == 1 && d < 0 && d >= -1e-6, "\(tolerance), \(starts), \(d)")
        let flips = engine.restoreDualFeasibilityByFlipping()
        let shifted = engine.shiftCostsToDualFeasibility()
        let status = engine.status[0]
        #expect(flips.remaining == 0 && !flips.flipped && shifted == 0 && status == .atLower, "\(flips), \(shifted), \(status)")
        let run = try await Self.run(lp, Self.strategy(tolerances: loose))
        #expect(run.starts == 1 && run.outcome.status == .optimal, "\(run.starts), \(run.outcome.status)")
        #expect(run.outcome.objective <= 0 && run.outcome.objective >= -5e-6 - 1e-12, "\(run.outcome.objective)")
    }

    /// minimize −x0 with x0 + x1 ≥ 1, x0 ≤ 3 and three more columns of cost 0: the
    /// all-logical basis is neither primal feasible nor dual feasible after flips, so the run
    /// goes through dual phase 1, and 4 of its 5 nonbasic reduced costs are zero.
    static func throughPhaseOne() -> CompiledLP {
        denseLP(c: [-1, 0, 0, 0, 0], rows: [[1, 1, 0, 0, 0], [1, 0, 0, 0, 0]], rl: [1, -inf], ru: [inf, 3])
    }

    /// Which entry of `runDual` is the start. Under the boxes of dual phase 1 the subproblem
    /// is solved on the costs as they are: phase 1 returns with the count 0 and the costs
    /// unperturbed, though 4 of 5 reduced costs were zero when it began. The entry that
    /// follows, phase 2, is the start: the count is 1 there. The whole run has the count 1,
    /// phase-1 iterations, and the optimum −3.
    @Test func phaseOneIsNotPerturbedAndPhaseTwoIs() async throws {
        var engine = try Self.startEngine(Self.throughPhaseOne())
        let flips = engine.restoreDualFeasibilityByFlipping()
        let (share, infeasibility) = (engine.zeroReducedCostShare(), engine.primalInfeasibility().max)
        #expect(flips.remaining == 1 && infeasibility > 0 && share == 0.8, "\(flips), \(infeasibility), \(share)")
        engine.dualStartPending = true
        var gate = WorkGate(deadline: .none)
        let phaseOne = try await engine.runDualPhaseOne(iterationLimit: 100, gate: &gate)
        let afterPhaseOne = (starts: engine.startPerturbations, perturbed: engine.costsPerturbed, cost: engine.cost)
        #expect(phaseOne == .dualFeasible && afterPhaseOne.starts == 0 && !afterPhaseOne.perturbed, "\(phaseOne), \(afterPhaseOne.starts)")
        #expect(afterPhaseOne.cost == [-1, 0, 0, 0, 0, 0, 0])
        let phaseTwo = try await engine.runDual(iterationLimit: 100, cutoff: nil, gate: &gate)
        let starts = engine.startPerturbations
        #expect(phaseTwo == .optimal && starts == 1, "\(phaseTwo), \(starts)")

        let run = try await Self.run(Self.throughPhaseOne())
        #expect(run.starts == 1 && run.outcome.phase1Iterations > 0, "\(run.starts), \(run.outcome.phase1Iterations)")
        #expect(run.outcome.status == .optimal && abs(run.outcome.objective + 3) <= 1e-9, "\(run.outcome.status), \(run.outcome.objective)")
    }

    /// The fallback of dual phase 1 is the start. When the subproblem stops at its budget,
    /// the basis the start was entered with is put back and the dual method runs inside the
    /// ±1e6 boxes: that entry is its first in the run that is not under the boxes of the
    /// subproblem, and it is perturbed there, once, when more than 30% of the reduced costs
    /// of the entered basis are zero. With the hook `phaseOneIterationLimit` at 0 the run of
    /// `throughPhaseOne` still ends on the optimum −3. A run that falls back by itself is
    /// netlib's israel without presolve and scaling, whose subproblem stalls and stops at its
    /// budget of 316 iterations: it is perturbed once, at the fallback, installs the boxes
    /// once and reaches the published optimum (after 539 iterations; 544 under `.onStall`,
    /// which is not perturbed).
    @Test func theFallbackInsideTheBigBoxesIsTheStart() async throws {
        var faults = SimplexFaultInjection()
        faults.phaseOneIterationLimit = 0
        let run = try await Self.run(Self.throughPhaseOne(), faults: faults)
        #expect(run.starts == 1 && run.installs == 1, "\(run.starts), \(run.installs)")
        #expect(run.outcome.status == .optimal && abs(run.outcome.objective + 3) <= 1e-9, "\(run.outcome.status), \(run.outcome.objective)")

        let israel = try NetlibFixtures.load("israel")
        let published = try #require(ReferenceValues.netlib.first { $0.name == "israel" }).optimalObjective
        for (perturbation, starts) in [(Simplex.Perturbation.automatic, 1), (.onStall, 0)] {
            let whole = try await Self.run(israel, Self.strategy(perturbation))
            let error = ReferenceValues.relativeError(israel.reportedObjective(whole.outcome.objective), reference: published)
            #expect(whole.starts == starts && whole.installs == 1, "\(perturbation): \(whole.starts), \(whole.installs)")
            #expect(whole.outcome.status == .optimal && error <= ReferenceValues.relativeTolerance, "\(perturbation): \(whole.outcome.status), \(error)")
        }
    }

    /// A clean-up is not the start. The primal method ends on perturbed bounds (set by hand:
    /// the logical's lower bound relaxed from 1 to −1, which makes the all-logical basis
    /// optimal); the true bound comes back, the basis is primal infeasible, and the dual
    /// method cleans up. That is the run's first entry of the dual loop, and 2 of its 3
    /// reduced costs are zero: it is not perturbed, and it ends on the optimum 0.
    @Test func theCleanUpAfterABoundPerturbationIsNotAStart() async throws {
        var engine = try Self.startEngine(Self.oneRow(c: [1, 0, 0]), Self.strategy(.automatic, .primal))
        engine.lower[3] = -1
        engine.boundsPerturbed = true
        engine.dualStartPending = true
        var gate = WorkGate(deadline: .none)
        let status = try await engine.drive(method: .primal, cutoff: nil, cap: 100, gate: &gate)
        let (starts, iterations, method, objective) = (engine.startPerturbations, engine.iterations, engine.lastMethod, engine.objectiveValue())
        #expect(status == .optimal && method == .dual && iterations > 0 && objective == 0, "\(status), \(method), \(iterations), \(objective)")
        #expect(starts == 0, "\(starts)")
    }

    /// Once in a run. A run with a face (the crossover's) drives the dual method twice, on
    /// the face and then on the problem's bounds; the first entry is the start, and the second
    /// is not perturbed again, though every reduced cost is zero at both.
    @Test func aRunPerturbsItsStartOnce() async throws {
        let equal = Self.assignment(8) { _, _ in 0 }
        let run = try await Self.run(equal, face: [BoundChange(column: 0, lower: 0, upper: 0)])
        #expect(run.starts == 1 && run.outcome.status == .optimal && run.outcome.objective == 0, "\(run.starts), \(run.outcome.status)")
    }

    /// The other method's second opinion. x0 + x1 + x2 ≥ 1 with every x_j ≤ 0.25 is
    /// infeasible, and its costs are 0. With the first certificate refused, a run of the
    /// primal method hands over to the dual method on the all-logical basis: that is the dual
    /// method's start in the run, and it is perturbed. A run of the dual method is perturbed
    /// at its own start, and the primal method that follows changes nothing. Each ends
    /// infeasible with a certificate.
    @Test func aSecondOpinionOfTheDualMethodIsItsStart() async throws {
        let lp = Self.oneRow(c: [0, 0, 0], xu: [0.25, 0.25, 0.25])
        var faults = SimplexFaultInjection()
        faults.rejectedCertificates = 1
        for method in [Simplex.Method.primal, .dual] {
            let run = try await Self.run(lp, Self.strategy(.automatic, method), faults: faults)
            #expect(run.starts == 1 && run.outcome.status == .infeasible, "\(method): \(run.starts), \(run.outcome.status)")
            #expect(run.outcome.dualRay != nil, "\(method)")
        }
        let primalAlone = try await Self.run(lp, Self.strategy(.automatic, .primal))
        #expect(primalAlone.starts == 0 && primalAlone.outcome.status == .infeasible, "\(primalAlone.starts)")
    }

    /// A run with a cutoff is not perturbed at its start: under perturbed costs the dual loop
    /// does not test the cutoff (its objective is then no bound), and the run would go on to
    /// the optimum it was told to stop short of. On the family of STB-05.3, where runs without
    /// a cutoff are perturbed at the start of phase 2 (LPs 5, 15 and 19 of the 20), every run
    /// with a cutoff of one under the optimum ends `.cutoff`, unperturbed. The rule is the
    /// run's: the fallback of phase 1 hands the dual method no cutoff inside the ±1e6 boxes,
    /// and a run with a cutoff is not perturbed there either (`throughPhaseOne` with the hook
    /// at 0, perturbed without a cutoff in `theFallbackInsideTheBigBoxesIsTheStart`).
    @Test func aRunWithACutoffIsNotPerturbedAtItsStart() async throws {
        var perturbedWithoutACutoff: [Int] = []
        for (number, member) in DualPhaseOneTests.family.enumerated() {
            let strategy = Simplex(
                .dual, perturbation: .automatic, presolve: false, scaling: member.scaled ? .geometricEquilibration : .none)
            for cutoff in [nil, member.instance.objective - 1] as [Double?] {
                var engine = try DualPhaseOneTests.engine(on: member.instance.lp, strategy)
                var gate = WorkGate(deadline: .none)
                let outcome = try await engine.run(
                    method: .dual, warmStart: .none, cutoff: cutoff, iterationLimit: nil, gate: &gate)
                let starts = engine.startPerturbations
                if cutoff == nil {
                    if starts == 1 { perturbedWithoutACutoff.append(number) }
                    #expect(outcome.status == .optimal, "LP \(number): \(outcome.status)")
                } else {
                    #expect(outcome.status == .cutoff && starts == 0, "LP \(number): \(outcome.status), \(starts)")
                }
            }
        }
        #expect(!perturbedWithoutACutoff.isEmpty, "no run of the family is perturbed at its start")

        var faults = SimplexFaultInjection()
        faults.phaseOneIterationLimit = 0
        let fallback = try await Self.run(Self.throughPhaseOne(), faults: faults, cutoff: -4)
        #expect(fallback.starts == 0 && fallback.installs == 1, "\(fallback.starts), \(fallback.installs)")
        #expect(fallback.outcome.status == .optimal && abs(fallback.outcome.objective + 3) <= 1e-9, "\(fallback.outcome.status)")
    }

    /// Only `.automatic` counts, and only in the dual method: on the assignment LP with every
    /// cost 0, `.always` perturbs at the start by its own rule and `.onStall` and `.off` do
    /// not perturb there; the primal method under `.automatic` perturbs no cost.
    @Test func onlyAutomaticCountsAStartPerturbation() async throws {
        let equal = Self.assignment(8) { _, _ in 0 }
        for perturbation in [Simplex.Perturbation.always, .onStall, .off] {
            let run = try await Self.run(equal, Self.strategy(perturbation))
            #expect(run.starts == 0 && run.outcome.status == .optimal, "\(perturbation): \(run.starts), \(run.outcome.status)")
        }
        let primal = try await Self.run(equal, Self.strategy(.automatic, .primal))
        #expect(primal.starts == 0 && primal.outcome.status == .optimal, "\(primal.starts), \(primal.outcome.status)")
    }
}

// MARK: - STB-06.3: a node's start is not perturbed

extension StartPerturbationTests {
    /// The assignment LP of order 8 with every cost `cost`, the optimal basis its run under
    /// `.automatic` ends on, and the bounds of a node below it: the first column the optimum
    /// holds at 1, fixed at 0. At that basis more than 30% of the nonbasic reduced costs are
    /// zero: all of them when the cost is 0, and those of the 49 nonbasic columns, of 64
    /// nonbasic in all, when it is 1.
    static func node(cost: Double) async throws -> (lp: CompiledLP, parent: Basis, x: [Double], change: BoundChange) {
        let lp = assignment(8) { _, _ in cost }
        let root = try await run(lp)
        #expect(root.outcome.status == .optimal, "\(root.outcome.status)")
        let column = root.outcome.x.firstIndex { $0 > 0.5 } ?? 0
        return (lp, root.outcome.basis, root.outcome.x, BoundChange(column: Int32(column), lower: 0, upper: 0))
    }

    /// The row's test. The assignment LP, with every cost 0 and with every cost 1, re-solved
    /// from its own optimal basis with one bound change, as a node of branch and bound is:
    /// the start is not perturbed, on a fresh engine and on the engine that solved the root
    /// (the hot start, which keeps the factorization), and the node is solved to the optimum
    /// of the root, which another assignment attains.
    @Test func nodeStartsAreNotPerturbed() async throws {
        for cost in [0.0, 1.0] {
            let node = try await Self.node(cost: cost)
            let warmStart = WarmStart.incremental(parent: node.parent, changes: [node.change])
            let fresh = try await Self.run(node.lp, warmStart: warmStart)
            #expect(fresh.starts == 0, "cost \(cost): \(fresh.starts)")
            #expect(fresh.outcome.status == .optimal && fresh.outcome.objective == 8 * cost, "cost \(cost): \(fresh.outcome.status)")
            #expect(fresh.outcome.x[Int(node.change.column)] == 0 && fresh.outcome.iterations > 0)

            var engine = Self.strategy().makeEngine(for: node.lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let root = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            let rootStarts = engine.startPerturbations
            let hot = try await engine.run(
                method: .dual, warmStart: .incremental(parent: root.basis, changes: [node.change]), cutoff: nil,
                iterationLimit: nil, gate: &gate)
            let hotStarts = engine.startPerturbations
            #expect(rootStarts == (cost == 0 ? 1 : 0) && hotStarts == 0, "cost \(cost): \(rootStarts), \(hotStarts)")
            #expect(hot.status == .optimal && hot.objective == 8 * cost, "cost \(cost): \(hot.status), \(hot.objective)")
        }
    }

    /// "It follows `.onStall`": the node's run under `.automatic` is the run under
    /// `.onStall`, iteration for iteration, on both LPs (with every cost 0 it takes 2
    /// iterations; perturbed at the start it would take 1). On the planted LP of
    /// `aDualStallIsAnsweredUnderAutomatic`, started as a node from the all-logical basis with
    /// no bound change: with dense LU and equilibration the stall is answered inside the
    /// node's run, which takes the 1,749 iterations of `.onStall` where `.off` ends at the
    /// iteration limit; with sparse QR and no scaling, where a cold start is perturbed once at
    /// the start of phase 2 and takes 89 iterations, the node's is not, and takes the 187 of
    /// `.onStall`.
    @Test func aNodeStartFollowsOnStall() async throws {
        for cost in [0.0, 1.0] {
            let node = try await Self.node(cost: cost)
            let warmStart = WarmStart.incremental(parent: node.parent, changes: [node.change])
            let automatic = try await Self.run(node.lp, warmStart: warmStart)
            let onStall = try await Self.run(node.lp, Self.strategy(.onStall), warmStart: warmStart)
            #expect(automatic.outcome.iterations == onStall.outcome.iterations, "cost \(cost): \(automatic.outcome.iterations), \(onStall.outcome.iterations)")
            #expect(automatic.outcome.basis == onStall.outcome.basis && automatic.outcome.x == onStall.outcome.x)
        }
        let planted = probeInstance(1356, 60, 80, hard: false)
        let asANode = WarmStart.incremental(parent: Basis.allLogical(for: planted.lp), changes: [])
        func node(_ perturbation: Simplex.Perturbation, configuration: Int) async throws -> (outcome: SimplexOutcome, starts: Int, installs: Int) {
            try await Self.run(planted.lp, DualStallTests.configurations(perturbation)[configuration].1, warmStart: asANode)
        }
        let stalling = (onStall: try await node(.onStall, configuration: 0), automatic: try await node(.automatic, configuration: 0), off: try await node(.off, configuration: 0))
        #expect(stalling.onStall.outcome.status == .optimal && stalling.automatic.outcome.status == .optimal)
        #expect(stalling.automatic.outcome.iterations == stalling.onStall.outcome.iterations && stalling.automatic.starts == 0, "\(stalling.automatic.outcome.iterations), \(stalling.onStall.outcome.iterations)")
        #expect(stalling.off.outcome.status == .iterationLimit, "no stall is left to answer: \(stalling.off.outcome.status)")

        let unperturbed = (onStall: try await node(.onStall, configuration: 1), automatic: try await node(.automatic, configuration: 1))
        let cold = try await Self.run(planted.lp, DualStallTests.configurations(.automatic)[1].1)
        #expect(unperturbed.automatic.starts == 0 && cold.starts == 1, "\(unperturbed.automatic.starts), \(cold.starts)")
        #expect(unperturbed.automatic.outcome.status == .optimal && cold.outcome.status == .optimal)
        #expect(unperturbed.automatic.outcome.iterations == unperturbed.onStall.outcome.iterations, "\(unperturbed.automatic.outcome.iterations), \(unperturbed.onStall.outcome.iterations)")
        #expect(cold.outcome.iterations != unperturbed.automatic.outcome.iterations, "\(cold.outcome.iterations)")
    }

    /// What the other starts do: each is the dual method's start like a cold one, and is
    /// perturbed when more than 30% of its reduced costs are zero. On the assignment LP with
    /// every cost 0 that is every start: the all-logical basis (`.none`, `.crash(.slack)`),
    /// the triangular crash, a basis handed over as `.basis` (the node's parent, with the
    /// node's bound applied to the engine first), and the crash from a point.
    @Test func everyOtherStartIsPerturbedLikeAColdStart() async throws {
        let node = try await Self.node(cost: 0)
        let starts: [(String, WarmStart)] = [
            ("none", .none), ("slack", .crash(.slack)), ("triangular", .crash(.triangular)),
            ("basis", .basis(node.parent)), ("point", .primalPoint(node.x)),
        ]
        for (name, warmStart) in starts {
            var engine = Self.strategy().makeEngine(for: node.lp, context: SolveContext())
            if name == "basis" { engine.applyBoundChanges([node.change]) }
            var gate = WorkGate(deadline: .none)
            let outcome = try await engine.run(method: .dual, warmStart: warmStart, cutoff: nil, iterationLimit: nil, gate: &gate)
            let count = engine.startPerturbations
            #expect(count == 1 && outcome.status == .optimal && outcome.objective == 0, "\(name): \(count), \(outcome.status)")
        }
    }

    /// A node's start handed to `Simplex.solve` is a node's start to the engine: the solve
    /// puts the bound changes into the problem and keeps the kind of the start. Under
    /// `.automatic` the solve is the one under `.onStall`, iteration for iteration, with and
    /// without presolve and scaling. (As a `.basis` start the node with every cost 0 takes 1
    /// iteration, perturbed; as a node's it takes the 2 of `.onStall`.)
    @Test func aNodeStartThroughSolveFollowsOnStall() async throws {
        for cost in [0.0, 1.0] {
            let node = try await Self.node(cost: cost)
            var context = SolveContext()
            context.warmStart = .incremental(parent: node.parent, changes: [node.change])
            let configurations: [(Simplex.Perturbation) -> Simplex] = [
                { Self.strategy($0) }, { Simplex(.dual, perturbation: $0, presolve: false) }, { Simplex(.dual, perturbation: $0) },
            ]
            for (number, configuration) in configurations.enumerated() {
                let automatic = try await configuration(.automatic).solve(node.lp, context: context)
                let onStall = try await configuration(.onStall).solve(node.lp, context: context)
                let name = "cost \(cost), configuration \(number)"
                #expect(automatic.status == .optimal && automatic.objectiveValue == 8 * cost, "\(name): \(automatic.status)")
                #expect(automatic.iterations == onStall.iterations, "\(name): \(automatic.iterations), \(onStall.iterations)")
                #expect(automatic.basis == onStall.basis && automatic.primal == onStall.primal, "\(name)")
                #expect(automatic.primal?[Int(node.change.column)] == 0, "\(name)")
            }
        }
    }

    /// A node's parent basis that does not fit the problem is ignored with the warning a
    /// `.basis` start of the wrong size gets, and the solve starts from the all-logical basis.
    @Test func aNodeStartWhoseBasisDoesNotFitIsIgnoredWithAWarning() async throws {
        let node = try await Self.node(cost: 0)
        var context = SolveContext()
        context.warmStart = .incremental(parent: Basis(status: [.basic], basic: [0]), changes: [node.change])
        let analysis = try await Self.strategy().solve(node.lp, context: context)
        #expect(analysis.status == .optimal && analysis.objectiveValue == 0, "\(analysis.status)")
        #expect(analysis.warnings.contains("the warm-start basis does not fit the problem and was ignored"), "\(analysis.warnings)")
        #expect(analysis.primal?[Int(node.change.column)] == 0)
    }
}

// MARK: - STB-06.4: the clean-up has no cap of its own

extension StartPerturbationTests {
    /// The assignment LP of order `size` with the costs 1000 + 1e-5·u, u drawn from [0, 1]:
    /// near ties. A perturbation of the costs (relative 1e-6: about 1e-3 on each) decides the
    /// perturbed optimum, and the clean-up has to find the true one from there.
    static func nearTies(_ size: Int) -> CompiledLP {
        var generator = SeededGenerator(seed: UInt64(size))
        let costs = (0..<(size * size)).map { _ in 1000 + 1e-5 * generator.uniform(in: 0...1) }
        return assignment(size) { i, j in costs[i * size + j] }
    }

    /// `blocks` copies of: maximize x with x + y ≤ 1001, x ≤ 1.0001, x ≥ 0 and y fixed at
    /// 1000. The optimum of a block is x = 1. A perturbation of the bounds relaxes the first
    /// row by 5e-4 to 1e-3, the perturbed optimum is x = 1.0001, and the clean-up takes one
    /// dual pivot for each block. (One block is the bound case of the liveness test L6.)
    static func boundTies(_ blocks: Int) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for b in 0..<blocks { entries += [(2 * b, 2 * b, 1), (2 * b, 2 * b + 1, 1), (2 * b + 1, 2 * b, 1)] }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2 * blocks, cols: 2 * blocks, entries),
            c: (0..<(2 * blocks)).map { $0 % 2 == 0 ? -1 : 0 }, sense: .minimize,
            xl: (0..<(2 * blocks)).map { $0 % 2 == 0 ? 0 : 1000 }, xu: (0..<(2 * blocks)).map { $0 % 2 == 0 ? inf : 1000 },
            rl: [Double](repeating: -inf, count: 2 * blocks), ru: (0..<(2 * blocks)).map { $0 % 2 == 0 ? 1001 : 1.0001 })
    }

    /// By the engine's pieces, with the perturbation of `.always` at the start: the
    /// iterations `method` takes to the perturbed optimum, and those of the clean-up that
    /// follows the removal of the perturbation.
    static func cleanUpLengths(_ lp: CompiledLP, _ method: Simplex.Method) async throws -> (method: Int, cleanUp: Int) {
        var engine = strategy(.always, method).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let ended: SimplexOutcome.Status
        let cleaned: SimplexOutcome.Status
        let first: Int
        switch method {
        case .dual:
            ended = try await engine.runDualFromAnyStart(cutoff: nil, cap: .max, gate: &gate)
            first = engine.iterations
            await engine.removeCostPerturbation()
            cleaned = try await engine.runPrimalCleanup(iterationLimit: .max, gate: &gate)
        case .primal:
            ended = try await engine.runPrimal(iterationLimit: .max, gate: &gate)
            first = engine.iterations
            engine.removeBoundPerturbation()
            cleaned = try await engine.runDual(iterationLimit: .max, cutoff: nil, gate: &gate)
        }
        #expect(ended == .optimal && cleaned == .optimal, "\(method): \(ended), \(cleaned)")
        return (first, engine.iterations - first)
    }

    /// The warnings of a run that say a clean-up was long.
    static func longCleanUpWarnings(_ outcome: SimplexOutcome, after kind: String) -> [String] {
        outcome.warnings.filter { $0.hasPrefix("the clean-up after \(kind) perturbation took ") }
    }

    /// A run under `.always` with the hook `cleanupIterationLimit` set to `budget`.
    static func cleanUpRun(
        _ lp: CompiledLP, _ method: Simplex.Method, budget: Int?, iterationLimit: Int? = nil
    ) async throws -> SimplexOutcome {
        var faults = SimplexFaultInjection()
        faults.cleanupIterationLimit = budget
        return try await run(lp, strategy(.always, method), iterationLimit: iterationLimit, faults: faults).outcome
    }

    /// The row's test. The assignment LP of order 80 with near ties has a clean-up of more
    /// than 500 iterations (590, after 169 of the dual method), the cap that made seven runs
    /// of the sweep fail. With no budget of its own (`nil`, the default) the run ends optimal,
    /// on the optimum the unperturbed run finds, and says once that the clean-up was long.
    /// With a budget of 20 it fails with the message it had.
    @Test func aLongCleanUpIsNotAFailure() async throws {
        let lp = Self.nearTies(80)
        let defaultBudget = SimplexFaultInjection().cleanupIterationLimit
        #expect(defaultBudget == nil)
        let whole = try await Self.cleanUpRun(lp, .dual, budget: nil)
        let reference = try await Self.run(lp, Self.strategy(.off)).outcome
        #expect(whole.status == .optimal && reference.status == .optimal, "\(whole.status), \(reference.status)")
        #expect(abs(whole.objective - reference.objective) <= 1e-9 * reference.objective, "\(whole.objective), \(reference.objective)")
        let warnings = Self.longCleanUpWarnings(whole, after: "cost")
        #expect(warnings.count == 1 && warnings.first?.hasSuffix(" iterations, more than the 500 past which it is reported") == true, "\(whole.warnings)")
        // The count is the clean-up's own, not the run's (review of group STB-06, finding 1).
        let lengths = try await Self.cleanUpLengths(lp, .dual)
        #expect(lengths.cleanUp > 500, "\(lengths)")
        #expect(warnings == ["the clean-up after cost perturbation took \(lengths.cleanUp) iterations, more than the 500 past which it is reported"], "\(lengths), \(warnings)")
        let starved = try await Self.cleanUpRun(lp, .dual, budget: 20)
        #expect(starved.status == .numericalFailure("the clean-up after cost perturbation exceeded 20 iterations"), "\(starved.status)")
    }

    /// The same on a clean-up that stays under the threshold of the warning: order 20, where
    /// it takes more than 20 iterations (72, after 33 of the dual method). No budget: optimal,
    /// on the true optimum, and no warning. A budget of 20: the old failure. A budget that
    /// suffices: optimal, as before the step.
    @Test func aCleanUpOfMoreThanTwentyIterationsEndsOptimal() async throws {
        let lp = Self.nearTies(20)
        let lengths = try await Self.cleanUpLengths(lp, .dual)
        #expect(lengths.cleanUp > 20 && lengths.cleanUp < 500, "\(lengths)")
        let reference = try await Self.run(lp, Self.strategy(.off)).outcome
        for budget in [nil, lengths.cleanUp + 1] as [Int?] {
            let whole = try await Self.cleanUpRun(lp, .dual, budget: budget)
            #expect(whole.status == .optimal, "\(String(describing: budget)): \(whole.status)")
            #expect(abs(whole.objective - reference.objective) <= 1e-9 * reference.objective, "\(whole.objective), \(reference.objective)")
            #expect(Self.longCleanUpWarnings(whole, after: "cost").isEmpty, "\(whole.warnings)")
        }
        let starved = try await Self.cleanUpRun(lp, .dual, budget: 20)
        #expect(starved.status == .numericalFailure("the clean-up after cost perturbation exceeded 20 iterations"), "\(starved.status)")
    }

    /// The clean-up runs to the run's own iteration limit, and ending there is the run's
    /// "iteration limit", not a failure and not more iterations than the caller allowed. The
    /// limit is set in the middle of the clean-up, for the clean-up of the costs (the dual
    /// method on the near ties of order 20) and for the clean-up of the bounds (the primal
    /// method on 30 blocks, a clean-up of 30 pivots).
    @Test func aCleanUpEndsAtTheRunsIterationLimit() async throws {
        for (lp, method) in [(Self.nearTies(20), Simplex.Method.dual), (Self.boundTies(30), .primal)] {
            let lengths = try await Self.cleanUpLengths(lp, method)
            #expect(lengths.cleanUp >= 20, "\(method): \(lengths)")
            let limit = lengths.method + lengths.cleanUp / 2
            let stopped = try await Self.cleanUpRun(lp, method, budget: nil, iterationLimit: limit)
            #expect(stopped.status == .iterationLimit && stopped.iterations == limit, "\(method): \(stopped.status) after \(stopped.iterations) of \(limit)")
        }
    }

    /// The clean-up after a bound perturbation, the other block of `drive`: 30 blocks, a
    /// clean-up of 30 dual pivots. No budget: optimal at −30, each x at 1, and no warning. A
    /// budget of 20: the failure and the message it had.
    @Test func theCleanUpOfTheBoundsHasNoCapOfItsOwnEither() async throws {
        let lp = Self.boundTies(30)
        let lengths = try await Self.cleanUpLengths(lp, .primal)
        #expect(lengths.cleanUp > 20, "\(lengths)")
        let whole = try await Self.cleanUpRun(lp, .primal, budget: nil)
        #expect(whole.status == .optimal && abs(whole.objective + 30) <= 1e-9, "\(whole.status), \(whole.objective)")
        #expect(Self.longCleanUpWarnings(whole, after: "bound").isEmpty, "\(whole.warnings)")
        let starved = try await Self.cleanUpRun(lp, .primal, budget: 20)
        #expect(starved.status == .numericalFailure("the clean-up after bound perturbation exceeded 20 iterations"), "\(starved.status)")
    }

    /// When a clean-up is reported as long: past 500 iterations, the cap it had, or past a
    /// tenth of the rows where that is more (§4.6: max(500, m / 10)).
    @Test func aCleanUpIsLongPastFiveHundredIterationsOrATenthOfTheRows() {
        #expect(SimplexEngine.longCleanUpIterations == 500)
        let thresholds = [0, 36, 5_009, 5_010, 80_000].map { SimplexEngine.longCleanUp(rows: $0) }
        #expect(thresholds == [500, 500, 500, 501, 8_000], "\(thresholds)")
    }

    /// Why a clean-up follows, on the LP of `perturbed_optimum_need_not_be_true_optimum`:
    /// minimize x1 + (1 + ε/2)·x2 with x1 + x2 ≥ 1, ε = 1e-6, perturbed by the amounts of the
    /// theorem (7ε/4 and ε·(2 + ε/2)/2, both in the range of `perturbCosts`), set by hand as
    /// `perturbCosts` sets them. The dual method ends on (0, 1), the perturbed optimum, whose
    /// true objective is ε/2 above the optimum (`perturbed_objective_differs_by_delta_dot_x`:
    /// the two objectives differ by δ·x). With the perturbation removed the costs are the
    /// true ones (`removal_restores_true_costs`) and the reduced cost of x1 is −ε/2, outside
    /// the dual tolerance. The clean-up takes one pivot to (1, 0), the true optimum; a budget
    /// of 0 for it is the old failure.
    @Test func theCleanUpFindsTheTrueOptimum() async throws {
        let epsilon = 1e-6
        let lp = denseLP(c: [1, 1 + epsilon / 2], rows: [[1, 1]], rl: [1], ru: [inf])
        let amounts = [7 * epsilon / 4, epsilon * (1 + (1 + epsilon / 2)) / 2]
        func perturbedEngine() throws -> SimplexEngine {
            var engine = try Self.startEngine(lp, Self.strategy(.off))
            for j in 0..<2 {
                engine.cost[j] += amounts[j]
                engine.d[j] += amounts[j]
            }
            engine.costsPerturbed = true
            return engine
        }
        var gate = WorkGate(deadline: .none)

        var pieces = try perturbedEngine()
        let perturbed = try await pieces.runDual(iterationLimit: 100, cutoff: nil, gate: &gate)
        let vertex = (x: Array(pieces.x[0..<2]), objective: pieces.objectiveValue(), iterations: pieces.iterations)
        #expect(perturbed == .optimal && vertex.x == [0, 1] && vertex.iterations == 1, "\(perturbed), \(vertex)")
        #expect(abs(vertex.objective - 1 - epsilon / 2) <= 1e-15, "\(vertex.objective)")
        await pieces.removeCostPerturbation()
        let (cost, trueCost, infeasibility) = (pieces.cost, pieces.trueCost, pieces.dualInfeasibility())
        #expect(cost == trueCost && abs(infeasibility - epsilon / 2) <= 1e-15, "\(infeasibility)")
        #expect(infeasibility > pieces.tol.dualFeasibility)
        let cleaned = try await pieces.runPrimalCleanup(iterationLimit: 100, gate: &gate)
        let optimum = (x: Array(pieces.x[0..<2]), objective: pieces.objectiveValue(), iterations: pieces.iterations)
        #expect(cleaned == .optimal && optimum.x == [1, 0] && optimum.objective == 1 && optimum.iterations == 2, "\(cleaned), \(optimum)")

        var whole = try perturbedEngine()
        let status = try await whole.drive(method: .dual, cutoff: nil, cap: 100, gate: &gate)
        let driven = (x: Array(whole.x[0..<2]), objective: whole.objectiveValue(), perturbed: whole.costsPerturbed)
        #expect(status == .optimal && driven.x == [1, 0] && driven.objective == 1 && !driven.perturbed, "\(status), \(driven)")

        var starved = try perturbedEngine()
        starved.faults.cleanupIterationLimit = 0
        var message = ""
        do {
            _ = try await starved.drive(method: .dual, cutoff: nil, cap: 100, gate: &gate)
        } catch EngineFailure.numerical(let text) {
            message = text
        }
        #expect(message == "the clean-up after cost perturbation exceeded 0 iterations", "\(message)")
    }
}

// MARK: - Review of group STB-06: a stop on perturbed costs, and the second run of a node

extension StartPerturbationTests {
    /// The reduced costs of `outcome`'s basis on the true costs of `lp`, recomputed on a fresh
    /// factorization by an engine of `strategy`, unscaled as an outcome's are, and their dual
    /// infeasibility and tolerance in the engine's space.
    static func trueReducedCosts(
        of outcome: SimplexOutcome, on lp: CompiledLP, _ strategy: Simplex
    ) throws -> (d: [Double], infeasibility: Double, tolerance: Double) {
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        engine.loadBasis(outcome.basis)
        try engine.refactorize()
        #expect(engine.head == outcome.basis.basic, "the fresh factorization replaced columns of the basis")
        engine.computePrimals()
        engine.computeDuals()
        let fresh = engine.makeOutcome(.iterationLimit, dualFeasible: false, primalFeasible: false)
        return (fresh.d, engine.dualInfeasibility(), engine.tol.dualFeasibility)
    }

    /// REVIEW FINDING 2 (review of group STB-06). A run stopped while its costs are perturbed
    /// is concluded on the true costs: `restoreTrueData` puts them back, and the reduced costs
    /// the outcome carries, and its flag `dualFeasible`, are those of the true costs. A basis
    /// dual feasible for the perturbed costs need not be so for the true ones
    /// (`perturbed_optimum_need_not_be_true_optimum`). beaconfd, without presolve, stopped
    /// after 20 iterations under `.automatic` (perturbed at its start): the outcome's reduced
    /// costs are those a fresh factorization of its basis gives on the true costs, and the flag
    /// says whether their dual infeasibility is within the tolerance. The assignment LP of
    /// order 8 with every cost 0, stopped before its first pivot after the perturbation at its
    /// start: every reduced cost of the true costs is 0, and the outcome's are.
    @Test func aStopOfAPerturbedRunIsConcludedOnTheTrueCosts() async throws {
        let lp = try NetlibFixtures.load("beaconfd")
        let strategy = Simplex(.dual, perturbation: .automatic, presolve: false)
        let run = try await Self.run(lp, strategy, iterationLimit: 20)
        #expect(run.starts == 1 && run.outcome.status == .iterationLimit, "\(run.starts), \(run.outcome.status)")
        let truth = try Self.trueReducedCosts(of: run.outcome, on: lp, strategy)
        var largest = 0.0
        for (held, recomputed) in zip(run.outcome.d, truth.d) {
            largest = max(largest, abs(held - recomputed) / (1 + abs(recomputed)))
        }
        #expect(largest <= 1e-9, "the outcome's reduced costs differ from those of the true costs by \(largest) (relative)")
        let feasible = truth.infeasibility <= truth.tolerance
        #expect(run.outcome.dualFeasible == feasible, "dualFeasible is \(run.outcome.dualFeasible); the true costs leave a dual infeasibility of \(truth.infeasibility)")

        let equal = Self.assignment(8) { _, _ in 0 }
        let beforeAPivot = try await Self.run(equal, iterationLimit: 0)
        #expect(beforeAPivot.starts == 1 && beforeAPivot.outcome.status == .iterationLimit, "\(beforeAPivot.starts)")
        #expect(beforeAPivot.outcome.d.allSatisfy { $0 == 0 } && beforeAPivot.outcome.dualFeasible, "\(beforeAPivot.outcome.d.prefix(8))")
    }

    /// The same by the engine's pieces, on one row x0 + x1 + x2 ≥ 1 at the all-logical basis,
    /// as a dual run stopped right after its costs were perturbed leaves it. With the costs
    /// (−5e-7, 0, 1) the true reduced cost of x0 is −5e-7, beyond the tolerance 1e-7, and the
    /// perturbation (at least 5e-7·(1 + 5e-7) on x0) makes it positive: the stop is not dual
    /// feasible for the true costs, and is not called so, whether the engine holds the factors
    /// of its basis (the reduced costs are recomputed: −5e-7 again) or not (nothing can be
    /// recomputed, and the reduced costs of the perturbed costs vouch for nothing). With the
    /// costs (0, 0, 1) the stop is dual feasible for the true costs, and is called so, with
    /// the true reduced costs (0, 0, 1).
    @Test func aStopOnPerturbedCostsIsJudgedOnTheTrueCosts() throws {
        func stopped(_ c: [Double], factored: Bool) throws -> SimplexOutcome {
            var engine = try Self.startEngine(Self.oneRow(c: c))
            engine.perturbCosts()
            engine.lastMethod = .dual
            let perturbed = engine.dualInfeasibility()
            #expect(perturbed == 0, "the perturbed costs leave \(perturbed)")
            if !factored { engine.hasFactor = false }
            return engine.conclude(.iterationLimit)
        }
        for factored in [true, false] {
            let infeasible = try stopped([-5e-7, 0, 1], factored: factored)
            #expect(!infeasible.dualFeasible, "factored: \(factored), d = \(infeasible.d)")
        }
        let infeasible = try stopped([-5e-7, 0, 1], factored: true)
        #expect(infeasible.d == [-5e-7, 0, 1, 0], "\(infeasible.d)")
        let healthy = try stopped([0, 0, 1], factored: true)
        #expect(healthy.dualFeasible && healthy.d == [0, 0, 1, 0], "\(healthy.dualFeasible), \(healthy.d)")
    }

    /// REVIEW FINDING 4 (review of group STB-06). The second run of a solve (specification
    /// v0.2 §4.2), on the problem without scaling, starts from the basis the first run
    /// reached. When the solve was started as a node (`WarmStart.incremental`, which the
    /// solve's context carries), that run is a node's start too and is not perturbed at its
    /// start. The node is the assignment LP of order 8 with every cost 0 below its root, and
    /// `first` the root's answer, which the node's bound makes violated: from that basis an
    /// engine started as a node takes the 2 iterations of `.onStall` (0 perturbations at the
    /// start), and one started from `.basis` is perturbed and takes 1. `Simplex.secondRun`,
    /// handed the node's context, gives the first answer, and under `.automatic` it is the
    /// second run under `.onStall`, iteration for iteration.
    @Test func theSecondRunOfANodesSolveIsNotPerturbedAtItsStart() async throws {
        let node = try await Self.node(cost: 0)
        let lp = node.lp.applying([node.change])
        let first = try await Self.run(node.lp).outcome
        #expect(first.basis == node.parent)
        let asANode = try await Self.run(lp, warmStart: .incremental(parent: first.basis, changes: []))
        let asABasis = try await Self.run(lp, warmStart: .basis(first.basis))
        #expect(asANode.starts == 0 && asABasis.starts == 1, "\(asANode.starts), \(asABasis.starts)")
        #expect(asANode.outcome.iterations != asABasis.outcome.iterations, "\(asANode.outcome.iterations)")

        var context = SolveContext()
        context.warmStart = .incremental(parent: node.parent, changes: [node.change])
        func secondRun(_ perturbation: Simplex.Perturbation) async throws -> SimplexOutcome {
            var gate = WorkGate(deadline: .none)
            return try await Self.strategy(perturbation).secondRun(
                first: first, on: lp, context: context, sink: nil, gate: &gate, faults: SimplexFaultInjection())
        }
        let automatic = try await secondRun(.automatic)
        let onStall = try await secondRun(.onStall)
        #expect(automatic.status == .optimal && automatic.objective == 0, "\(automatic.status)")
        #expect(automatic.iterations == first.iterations + asANode.outcome.iterations, "\(automatic.iterations), \(first.iterations) + \(asANode.outcome.iterations)")
        #expect(automatic.iterations == onStall.iterations, "\(automatic.iterations), \(onStall.iterations)")
        #expect(automatic.basis == onStall.basis && automatic.x == onStall.x)
    }
}

// MARK: - Review of group STB-06: the finding repaired by finding 2

extension StartPerturbationTests {
    /// Moved from `StartPerturbationFindingTests`, where it failed on purpose (the second
    /// finding of group STB-06), its body unchanged: repaired by the review's finding 2. A dual
    /// run that is stopped on a basis the engine calls dual feasible has multipliers that prove
    /// a bound, and carries one under `.onStall`: beaconfd stopped after 5, 20 and 50
    /// iterations reports 0, 12,613.76 and 23,566.87. Under `.automatic` its start is
    /// perturbed; each of the three stops is dual feasible for the true costs too (their dual
    /// infeasibility, recomputed on a fresh factorization, is 0), and now that the run is
    /// concluded on the multipliers of the true costs each carries a bound: 0, 12,739.30 and
    /// 23,566.87. Before, the multipliers held were those of the perturbed costs, and the
    /// checked bound of specification v0.2 §4.4 refused them.
    @Test func aStopOfARunPerturbedAtItsStartCarriesABound() async throws {
        let lp = try NetlibFixtures.load("beaconfd")
        for limit in [5, 20, 50] {
            let onStall = try await StartPerturbationTests.run(
                lp, Simplex(.dual, perturbation: .onStall, presolve: false), iterationLimit: limit)
            #expect(onStall.outcome.dualFeasible && onStall.outcome.dualBound != nil, "limit \(limit), .onStall")
            let strategy = Simplex(.dual, perturbation: .automatic, presolve: false)
            let run = try await StartPerturbationTests.run(lp, strategy, iterationLimit: limit)
            #expect(run.starts == 1 && run.outcome.status == .iterationLimit && run.outcome.dualFeasible, "limit \(limit): \(run.starts)")
            #expect(run.outcome.dualBound != nil, "limit \(limit): a stop the engine calls dual feasible carries no bound")
        }
    }

    /// What the stops of that finding now carry, at most the optimum (specification v0.2
    /// §4.4): beaconfd after 5, 20 and 50 iterations, afiro after 20, kb2 after 5 and share2b
    /// after 50, each perturbed at its start under `.automatic`, called dual feasible and
    /// dual feasible for the true costs, carry the checked bound of the true costs'
    /// multipliers (0, 12,739.30, 23,566.87, −468.07, −3,300 and −589.07 against the
    /// published optima 33,592.49, −464.75, −1,749.90 and −415.73).
    @Test func aStopOfARunPerturbedAtItsStartCarriesABoundAtMostTheOptimum() async throws {
        let strategy = Simplex(.dual, perturbation: .automatic, presolve: false)
        for (name, limit) in [("beaconfd", 5), ("beaconfd", 20), ("beaconfd", 50), ("afiro", 20), ("kb2", 5), ("share2b", 50)] {
            let lp = try NetlibFixtures.load(name)
            let optimum = try #require(ReferenceValues.netlib.first { $0.name == name }).optimalObjective
            let run = try await Self.run(lp, strategy, iterationLimit: limit)
            let truth = try Self.trueReducedCosts(of: run.outcome, on: lp, strategy)
            #expect(run.starts == 1 && run.outcome.status == .iterationLimit, "\(name) at \(limit): \(run.starts), \(run.outcome.status)")
            #expect(run.outcome.dualFeasible && truth.infeasibility <= truth.tolerance, "\(name) at \(limit): \(truth.infeasibility)")
            let bound = try #require(run.outcome.dualBound, "\(name) at \(limit)")
            #expect(lp.sense == .minimize && bound <= optimum + 1e-7 * (1 + abs(optimum)), "\(name) at \(limit): \(bound), optimum \(optimum)")
        }
    }
}

// MARK: - Review of group STB-06: the warning of a long clean-up, the stall rules, the share

extension StartPerturbationTests {
    /// REVIEW FINDING 1 (review of group STB-06). The threshold of the warning is read from
    /// the engine's own rows, max(500, m / 10), and "more than" is strict. An engine on 6,000
    /// rows and 10 columns (a threshold read from m + n would be 601, one read from the
    /// constant 500) is told of clean-ups of 600 and 601 iterations: the first is not long,
    /// the second is, once, and the warning names the count and the threshold 600.
    @Test func theLongCleanUpThresholdReadsTheEnginesRows() async throws {
        let (rows, columns) = (6_000, 10)
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows, cols: columns, (0..<columns).map { (row: $0, col: $0, value: 1.0) }),
            c: [Double](repeating: 1, count: columns), sense: .minimize,
            xl: [Double](repeating: 0, count: columns), xu: [Double](repeating: inf, count: columns),
            rl: [Double](repeating: -inf, count: rows), ru: [Double](repeating: 1, count: rows))
        var engine = Simplex(.dual, factorization: .sparseQR, presolve: false, scaling: .none)
            .makeEngine(for: lp, context: SolveContext())
        let (m, threshold) = (engine.m, SimplexEngine.longCleanUp(rows: rows))
        #expect(m == rows && threshold == 600, "\(m), \(threshold)")
        await engine.warnIfLong(cleanUpAfter: "cost", iterations: 600)
        let atTheThreshold = engine.warnings
        #expect(atTheThreshold.isEmpty, "\(atTheThreshold)")
        await engine.warnIfLong(cleanUpAfter: "cost", iterations: 601)
        let pastIt = engine.warnings
        #expect(pastIt == ["the clean-up after cost perturbation took 601 iterations, more than the 600 past which it is reported"], "\(pastIt)")
    }

    /// REVIEW FINDING 1. The clean-up after a bound perturbation warns as the one after a cost
    /// perturbation does. 600 blocks of `boundTies` (1,200 rows, a threshold of 500) under
    /// `.always`, by the primal method: the clean-up takes one dual pivot per block, 600, and
    /// the run ends optimal at −600 and says once, with the clean-up's own count, that the
    /// clean-up after the bound perturbation was long.
    @Test func aLongBoundCleanUpWarns() async throws {
        let lp = Self.boundTies(600)
        let lengths = try await Self.cleanUpLengths(lp, .primal)
        #expect(lengths.cleanUp > SimplexEngine.longCleanUp(rows: lp.m), "\(lengths)")
        let whole = try await Self.cleanUpRun(lp, .primal, budget: nil)
        #expect(whole.status == .optimal && abs(whole.objective + 600) <= 1e-9, "\(whole.status), \(whole.objective)")
        let warnings = Self.longCleanUpWarnings(whole, after: "bound")
        #expect(warnings == ["the clean-up after bound perturbation took \(lengths.cleanUp) iterations, more than the 500 past which it is reported"], "\(lengths), \(whole.warnings)")
        #expect(Self.longCleanUpWarnings(whole, after: "cost").isEmpty, "\(whole.warnings)")
    }

    /// REVIEW FINDING 5 (review of group STB-06). The refinement pass is no start: a run of
    /// the primal method under `.automatic` leaves the wait for the dual method's start up,
    /// and when its refinement pass takes the dual method, that entry is under
    /// `suppressPerturbation`, ends the wait and is not perturbed, though 4 of its 5 nonbasic
    /// reduced costs are zero. The run is `oneRow` with the costs (1, 0, 0, 0, 0), which ends
    /// with a column of cost 0 basic at 1; its upper bound is then lowered to 1 − 5e-10, a
    /// violation between the refined tolerance and the run's, and the pass, called as the run
    /// calls it, repairs it with the dual method.
    @Test func theRefinementPassOfAPrimalRunIsNotTheDualMethodsStart() async throws {
        let lp = Self.oneRow(c: [1, 0, 0, 0, 0])
        var engine = Self.strategy(.automatic, .primal).makeEngine(for: lp, context: SolveContext())
        engine.faults.skipRefinement = true
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let basic = Int(engine.head[0])
        let (pending, share, value) = (engine.dualStartPending, engine.zeroReducedCostShare(), engine.x[basic])
        #expect(outcome.status == .optimal && outcome.objective == 0 && basic >= 1 && basic < 5 && value == 1, "\(outcome.status), \(basic), \(value)")
        #expect(pending && share == 0.8, "\(pending), \(share)")
        let lowered = 1 - 5e-10
        engine.upper[basic] = lowered
        engine.trueUpper[basic] = lowered
        let before = engine.iterations
        try await engine.refine(gate: &gate)
        let (starts, perturbed, after, stillPending, moved) = (engine.startPerturbations, engine.costsPerturbed, engine.iterations, engine.dualStartPending, engine.x[basic])
        #expect(after > before && !stillPending && moved <= lowered, "\(before), \(after), \(stillPending), \(moved)")
        #expect(starts == 0 && !perturbed, "\(starts)")
    }

    /// A true stall of the dual loop: `rows` rows x_i ≥ 1 and `boundRows` rows z_k ≥ 0, each
    /// holding its own column alone, columns x_i ≥ 0 of cost 0 and z_k ≥ 0 of cost 1. Every
    /// point the dual method passes has the objective 0 (x_i costs nothing, z_k stays at 0), so
    /// no check of a stall rule after the first shows growth. From the all-logical basis, dual
    /// feasible, the dual method makes one pivot a row x_i ≥ 1, x_i in at 1 and the logical out,
    /// each with a dual step of 0. The logicals of the rows z_k stay basic at 0, on their bound;
    /// no other basic variable is on one (x_i is at 1, the logical of a row not yet pivoted at
    /// 0 under its bound 1), so the share of basic variables on a bound is
    /// boundRows / (rows + boundRows) at every vertex. Under `.off` the run ends optimal at 0
    /// after `rows` pivots (measured for 1,200 rows with 0 and with 800 bound rows).
    static func zeroCostCovering(rows: Int, boundRows: Int) -> CompiledLP {
        let n = rows + boundRows
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: n, cols: n, (0..<n).map { (row: $0, col: $0, value: 1.0) }),
            c: (0..<n).map { $0 < rows ? 0 : 1 }, sense: .minimize, xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: .infinity, count: n), rl: (0..<n).map { $0 < rows ? 1 : 0 },
            ru: [Double](repeating: .infinity, count: n))
    }

    /// A true stall of the primal loop: minimize −x_0 subject to x_(j−1) − x_j ≤ 0 for
    /// j = 1 … `length`, x ≥ 0 and x_length ≤ 1. From the all-logical basis, primal feasible at
    /// 0, the only column with a negative reduced cost is x_0, then x_1 once x_0 is in, and so
    /// on: x_(j−1) enters and the row x_(j−1) − x_j ≤ 0, its logical at its bound 0, blocks it
    /// at a step of 0. That is `length` degenerate pivots with the objective at 0 and every
    /// basic variable on a bound (x_j at 0, the logicals at 0), then x_length goes to its
    /// bound 1 with every x_j, and the objective to −1. Under `.off`, 1,201 iterations for a
    /// length of 1,200 (measured).
    static func degenerateChain(_ length: Int) -> CompiledLP {
        let entries = (1...length).flatMap { j in [(row: j - 1, col: j - 1, value: 1.0), (row: j - 1, col: j, value: -1.0)] }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: length, cols: length + 1, entries), c: (0...length).map { $0 == 0 ? -1 : 0 },
            sense: .minimize, xl: [Double](repeating: 0, count: length + 1),
            xu: (0...length).map { $0 == length ? 1 : .infinity }, rl: [Double](repeating: -.infinity, count: length),
            ru: [Double](repeating: 0, count: length))
    }

    /// What an engine holds after `pivots` iterations of its loop, through the check of the
    /// stall rules after the last of them, and what a stall rule read at that check: the
    /// objective on the true costs, and the share of the basic variables within the primal
    /// tolerance of a true bound. A perturbation made at the check changes neither: one of the
    /// costs moves no value and no bound, one of the bounds moves no value and leaves the true
    /// bounds in `trueLower` and `trueUpper`.
    struct LoopEnd: Equatable, Sendable {
        var iterations: Int
        var costsPerturbed: Bool
        var boundsPerturbed: Bool
        var cost: [Double]
        var lower: [Double]
        var upper: [Double]
        var head: [Int32]
        var x: [Double]
        var rng: UInt64
        var objective: Double
        var share: Double
    }

    /// The loop of `method` (`runDual` or `runPrimal`, called once) on `lp` under
    /// `perturbation`, without presolve or scaling, from the all-logical basis, for `pivots`
    /// iterations. An engine built this way has no start of the dual method pending, so
    /// `.automatic` adds no perturbation at the start to what `.onStall` does.
    static func loop(
        _ lp: CompiledLP, _ method: Simplex.Method, _ perturbation: Simplex.Perturbation, pivots: Int
    ) async throws -> LoopEnd {
        var engine = try DualPhaseOneTests.engine(on: lp, Simplex(method, perturbation: perturbation, presolve: false, scaling: .none))
        var gate = WorkGate(deadline: .none)
        switch method {
        case .dual: _ = try await engine.runDual(iterationLimit: pivots, cutoff: nil, gate: &gate)
        case .primal: _ = try await engine.runPrimal(iterationLimit: pivots, gate: &gate)
        }
        var objective = 0.0
        for j in 0..<engine.x.count { objective += engine.trueCost[j] * engine.x[j] }
        var onABound = 0
        for k in 0..<engine.m {
            let j = Int(engine.head[k])
            if Swift.abs(engine.x[j] - engine.trueLower[j]) <= engine.tol.primalFeasibility
                || Swift.abs(engine.trueUpper[j] - engine.x[j]) <= engine.tol.primalFeasibility {
                onABound += 1
            }
        }
        return LoopEnd(
            iterations: engine.iterations, costsPerturbed: engine.costsPerturbed, boundsPerturbed: engine.boundsPerturbed,
            cost: engine.cost, lower: engine.lower, upper: engine.upper, head: engine.head, x: engine.x, rng: engine.rng,
            objective: objective, share: Double(onABound) / Double(engine.m))
    }

    /// REVIEW FINDING 5 (review of group STB-06): the second stall rule of the dual loop
    /// (`runDual`: `stallWindow`, 1,000 pivots without growth of the objective, whatever the
    /// share of basic variables on a bound) answers a true stall under `.automatic` as under
    /// `.onStall`. On `zeroCostCovering(rows: 1_200, boundRows: 0)` no basic variable is on a
    /// bound, so the first rule, which needs more than 0.3, cannot answer; the check after
    /// pivot 1,100 is 1,000 pivots after the first one, which counts as growth, and there the
    /// second rule perturbs the costs under `.onStall`, and under `.automatic` the same, with
    /// the same draws, on the same basis. With that rule's `waitsForAStall` read as
    /// `== .onStall`, `.automatic` is not perturbed (`records/mutants.tsv` of the kit).
    /// The planted LPs of seeds 1356 (dense LU, equilibration), 354 and 478 (sparse QR,
    /// unscaled, hard), which `.off` does not finish in 8,000 iterations, are answered by this
    /// rule as well: under that mutant `.automatic` runs into the limit on each, where
    /// `.onStall` and `.automatic` end after 1,749, 1,259 and 1,260 iterations
    /// (`aDualStallIsAnsweredUnderAutomatic` holds seed 1356). This construction is the
    /// cheaper witness: its stall needs no run of `.off` to be seen.
    @Test func theDualStallWindowRuleAnswersUnderAutomatic() async throws {
        let lp = Self.zeroCostCovering(rows: 1_200, boundRows: 0)
        async let onStallRun = Self.loop(lp, .dual, .onStall, pivots: 1_100)
        async let automaticRun = Self.loop(lp, .dual, .automatic, pivots: 1_100)
        let (onStall, automatic) = try await (onStallRun, automaticRun)
        #expect(onStall.iterations == 1_100 && onStall.objective == 0 && onStall.share == 0, "\(onStall.iterations), \(onStall.objective), \(onStall.share)")
        #expect(onStall.costsPerturbed, "the rule did not fire")
        #expect(automatic == onStall, "under .automatic the run is not that of .onStall")
    }

    /// REVIEW FINDING 5: the first stall rule of the dual loop (1,000 pivots without growth
    /// of the objective with more than 0.3 of the basic variables on a bound) is **without a
    /// witness**; this test asserts what holds. On `zeroCostCovering(rows: 1_200,
    /// boundRows: 800)` the share is 0.4 at every vertex, and after pivot 1,100 the first rule
    /// perturbs the costs under `.onStall` and under `.automatic` alike: the two runs are the
    /// same. With that rule's `waitsForAStall` read as `== .onStall` they are still the same,
    /// and the mutant survives every test (`records/mutants.tsv` of the kit): the second rule
    /// follows growth exactly as the first does (the same reference, the same 1e-9 and the
    /// same 1,000 pivots from the same start), so where the first fires the second fires at the
    /// same check, with the same draws, and nothing after it differs (the first stays silent
    /// while the costs are perturbed, the second once a stall was answered). The two part only
    /// under `suppressPerturbation`, which the second honours and the first does not. A solve
    /// sets it around the dual loop only for the dual pass of `refine`, whose budget of at most
    /// 500 iterations ends before the first check at which either rule can fire, 1,100 pivots
    /// into the loop. None of the planted LPs of the scan (seeds 354, 478, 1356) reaches the
    /// first rule: the second answers each (`theDualStallWindowRuleAnswersUnderAutomatic`).
    @Test func theFirstDualStallRuleTakesTheRunOfOnStallWithoutAWitness() async throws {
        let lp = Self.zeroCostCovering(rows: 1_200, boundRows: 800)
        async let onStallRun = Self.loop(lp, .dual, .onStall, pivots: 1_100)
        async let automaticRun = Self.loop(lp, .dual, .automatic, pivots: 1_100)
        let (onStall, automatic) = try await (onStallRun, automaticRun)
        #expect(onStall.iterations == 1_100 && onStall.objective == 0 && onStall.share == 0.4, "\(onStall.iterations), \(onStall.objective), \(onStall.share)")
        #expect(onStall.costsPerturbed, "no rule fired")
        #expect(automatic == onStall, "under .automatic the run is not that of .onStall")
    }

    /// REVIEW FINDING 5: the stall rule of the primal loop (`runPrimal`: 1,000 pivots
    /// without a fall of the objective with more than 0.3 of the basic variables on a bound)
    /// answers a true stall under `.automatic` as under `.onStall`. On
    /// `degenerateChain(1_200)` the objective stays at 0 for the first 1,200 pivots (a primal
    /// step never raises it, and it is 0 before the first and after pivot 1,100) with every
    /// basic variable on a bound; after pivot 1,100, 1,000 pivots after the first check, which
    /// counts as progress, the rule perturbs the bounds under `.onStall`, and under
    /// `.automatic` the same, with the same draws, on the same basis. With the rule's
    /// `waitsForAStall` read as `== .onStall`, `.automatic` is not perturbed
    /// (`records/mutants.tsv` of the kit).
    @Test func thePrimalStallRuleAnswersUnderAutomatic() async throws {
        let lp = Self.degenerateChain(1_200)
        async let onStallRun = Self.loop(lp, .primal, .onStall, pivots: 1_100)
        async let automaticRun = Self.loop(lp, .primal, .automatic, pivots: 1_100)
        let (onStall, automatic) = try await (onStallRun, automaticRun)
        #expect(onStall.iterations == 1_100 && onStall.objective == 0 && onStall.share == 1, "\(onStall.iterations), \(onStall.objective), \(onStall.share)")
        #expect(onStall.boundsPerturbed, "the rule did not fire")
        #expect(automatic == onStall, "under .automatic the run is not that of .onStall")
    }

    /// For the owner (review of group STB-06, "the share's population"): the share of
    /// §4.6 counts every nonbasic column, fixed ones included, though `perturbCosts` moves only
    /// those at a bound and a fixed column never enters. Four fixed columns of cost 0 among ten
    /// (x0 to x3, fixed at 0, in the row x0 + … + x9 ≥ 1), with six movable columns of the
    /// distinct costs 1 to 6: the share is 0.4 (`share_boundary_examples`), the start is
    /// perturbed, and no movable column has a zero reduced cost (0 of 6). The perturbation
    /// decides nothing: the run is that of `.onStall`, iteration for iteration, to the optimum 1.
    @Test func demonstration_fixedColumnsOfCostZeroMakeTheStartPerturbedForNothing() async throws {
        let lp = denseLP(
            c: [0, 0, 0, 0, 1, 2, 3, 4, 5, 6], rows: [[Double](repeating: 1, count: 10)], rl: [1], ru: [inf],
            xl: [Double](repeating: 0, count: 10), xu: [0, 0, 0, 0, inf, inf, inf, inf, inf, inf])
        let engine = try Self.startEngine(lp)
        let measured = Self.shares(engine)
        #expect(measured.share == 0.4 && measured.movable == 0 && measured.counted == 10 && measured.movableCount == 6, "\(measured)")
        let automatic = try await Self.run(lp)
        let onStall = try await Self.run(lp, Self.strategy(.onStall))
        #expect(automatic.starts == 1 && automatic.outcome.status == .optimal && automatic.outcome.objective == 1, "\(automatic.starts), \(automatic.outcome.status)")
        #expect(automatic.outcome.iterations == onStall.outcome.iterations && automatic.outcome.basis == onStall.outcome.basis, "\(automatic.outcome.iterations), \(onStall.outcome.iterations)")
    }

    /// For the owner, the other way: seven fixed columns with the nonzero costs 1 to 7 (x0 to
    /// x6, fixed at 0) and three movable columns of cost 0, in the row x0 + … + x9 ≥ 1. The
    /// share is 3 of 10, 0.3, not above 0.30 (`share_boundary_examples`): the start is not
    /// perturbed, though every column that can enter has a zero reduced cost (3 of 3). The run
    /// ends on the optimum 0.
    @Test func demonstration_movableColumnsOfCostZeroAmongFixedOnesLeaveTheStartUnperturbed() async throws {
        let lp = denseLP(
            c: [1, 2, 3, 4, 5, 6, 7, 0, 0, 0], rows: [[Double](repeating: 1, count: 10)], rl: [1], ru: [inf],
            xl: [Double](repeating: 0, count: 10), xu: [0, 0, 0, 0, 0, 0, 0, inf, inf, inf])
        let engine = try Self.startEngine(lp)
        let measured = Self.shares(engine)
        #expect(measured.share == 0.3 && measured.movable == 1 && measured.counted == 10 && measured.movableCount == 3, "\(measured)")
        let run = try await Self.run(lp)
        #expect(run.starts == 0 && run.outcome.status == .optimal && run.outcome.objective == 0, "\(run.starts), \(run.outcome.status)")
    }

    /// The share of §4.6 as the engine measures it, and the share among the nonbasic columns
    /// and logicals at a bound (those `perturbCosts` moves), with the counts of both.
    static func shares(_ engine: borrowing SimplexEngine) -> (share: Double, counted: Int, movable: Double, movableCount: Int) {
        var (movable, zero) = (0, 0)
        let tolerance = engine.tol.dualFeasibility
        for j in 0..<engine.total where engine.pos[j] < 0 && (engine.status[j] == .atLower || engine.status[j] == .atUpper) {
            movable += 1
            if abs(engine.d[j]) <= tolerance { zero += 1 }
        }
        let counted = engine.pos.filter { $0 < 0 }.count
        return (engine.zeroReducedCostShare(), counted, SimplexEngine.share(of: zero, among: movable), movable)
    }
}
