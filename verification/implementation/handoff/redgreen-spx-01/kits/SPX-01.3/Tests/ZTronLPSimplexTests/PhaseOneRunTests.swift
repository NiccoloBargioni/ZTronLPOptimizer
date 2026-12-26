import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

// The run of dual phase 1 (`runDualPhaseOne`, specification v0.2 §4.5, row STB-05.3): the
// tests of the review's fix cycle (2026-12-09). The suite is in a file of its own so that the
// row's filter (`DualPhaseOneTests`) does not reach it; its helpers are private copies of those
// of `DualPhaseOneTests`, whose family and stepped run it calls as they are.

@Suite struct PhaseOneRunTests {
    /// One column and one row of each kind (free, lower only, upper only, boxed, fixed), as
    /// `DualPhaseOneTests.fiveKinds`.
    private static func fiveKinds(c: [Double]) -> CompiledLP {
        denseLP(
            c: c,
            rows: [[1, 1, 0, 0, 0], [0, 1, 2, 0, 0], [0, 0, 1, -1, 0], [0, 0, 0, 1, 1], [0, 0, 0, 0, 1]],
            rl: [-inf, 3, -inf, -2, 4], ru: [inf, inf, 7, 9, 4],
            xl: [-inf, 2, -inf, -4, 5], xu: [inf, inf, 3, 6, 5])
    }

    /// minimize −x + 2y with x − y ≤ 1 and x, y ≥ 0, as `DualPhaseOneTests.finiteExample`: the
    /// optimum is −1 at (1, 0), and the all-logical basis has d = (−1, 2, 0).
    private static func finiteExample() -> CompiledLP {
        denseLP(c: [-1, 2], rows: [[1, -1]], rl: [-inf], ru: [1])
    }

    /// An engine on `lp` without presolve, scaled as `strategy` asks (by default not at all), on
    /// the all-logical basis, factored, with the values and the reduced costs of that basis, as
    /// `DualPhaseOneTests.engine(on:_:)`.
    private static func engine(
        on lp: CompiledLP, _ strategy: Simplex = Simplex(.dual, presolve: false, scaling: .none)
    ) throws -> SimplexEngine {
        let working = Scaler.scale(lp, mode: strategy.scaling)
        var engine = SimplexEngine(lp: working, strategy: strategy, factorization: strategy.makeFactorization(rows: working.m))
        try engine.refactorize()
        engine.computePrimals()
        engine.computeDuals()
        return engine
    }

    // MARK: The costs the subproblem is solved on (finding 1)

    /// A perturbation of the costs that the caller left is taken off before the subproblem:
    /// the subproblem is solved on the costs its verdict is taken on. The finite example with
    /// the working costs (1, 2) and `costsPerturbed`, as `theVerdictIsTakenOnTheTrueCosts`
    /// planted it before: on the true costs (−1, 2) x enters and the row's logical leaves at
    /// its upper end, one pivot, after which d = (0, 1, −1) is dual feasible for the true
    /// bounds (`phase_one_objective_zero_iff_dual_feasible`). Solved on the perturbed costs, the
    /// run would make no pivot and the verdict would be `.dualInfeasible`.
    @Test func aCallersPerturbationIsTakenOffBeforeTheSubproblem() async throws {
        var engine = try Self.engine(on: Self.finiteExample())
        engine.cost[0] = 1
        engine.costsPerturbed = true
        var gate = WorkGate(deadline: .none)
        let result = try await engine.runDualPhaseOne(iterationLimit: 100, gate: &gate)
        let (iterations, perturbed, d) = (engine.iterations, engine.costsPerturbed, engine.d)
        #expect(result == .dualFeasible && iterations == 1, "\(result) after \(iterations) iterations")
        #expect(!perturbed && engine.cost == engine.trueCost, "costs \(engine.cost)")
        #expect(d == [0, 1, -1], "\(d)")
    }

    // MARK: An end of the subproblem that is not optimal (finding 2)

    /// An `.infeasible` end of the subproblem is read like an optimal one: by the flips on the
    /// true data. minimize 0 with 1e8·b + 2e-3·f ≤ 1, 0 ≤ b ≤ 1, f free, from the all-logical
    /// basis: under the boxes f sits at −1000 (d = 0), the row's logical at −2, below its box
    /// [−1, 0]; the one entry that could repair it, 2e-3, is too small beside 1e8 (from b, which
    /// its box fixes at 0) for a pivot, so `runDual` says "infeasible" (the control). Every
    /// reduced cost is 0, so the basis is dual feasible for the true bounds: `.dualFeasible`,
    /// no ray, the boxes off. (Review of STB-05.3, `models/infeasible_end.py`.)
    @Test func anInfeasibleEndOnADualFeasibleBasisIsDualFeasible() async throws {
        let lp = denseLP(c: [0, 0], rows: [[1e8, 2e-3]], rl: [-inf], ru: [1], xl: [0, -inf], xu: [1, inf])
        var gate = WorkGate(deadline: .none)
        var control = try Self.engine(on: lp)
        control.installPhaseOneBounds()
        let ended = try await control.runDual(iterationLimit: 100, cutoff: nil, gate: &gate)
        #expect(ended == .infeasible, "\(ended)")

        var engine = try Self.engine(on: lp)
        let result = try await engine.runDualPhaseOne(iterationLimit: 100, gate: &gate)
        let (ray, flag) = (engine.lastDualRay, engine.phaseOneBounds)
        #expect(result == .dualFeasible && ray == nil && !flag, "\(result)")
        #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper)
    }

    // MARK: The count and the limit (finding 3, review C)

    /// The function counts only its own iterations, and its limit is the engine's running
    /// count, not a budget: with 7 iterations made before (2 of them in an earlier phase 1) and
    /// the limit 8, the subproblem of `fiveKinds` gets one pivot, the result is
    /// `.iterationLimit`, and the counts are 8 and 3.
    @Test func phaseOneCountsOnlyItsOwnIterations() async throws {
        var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]))
        engine.iterations = 7
        engine.phase1Iterations = 2
        var gate = WorkGate(deadline: .none)
        let result = try await engine.runDualPhaseOne(iterationLimit: 8, gate: &gate)
        let (iterations, counted) = (engine.iterations, engine.phase1Iterations)
        #expect(result == .iterationLimit && iterations == 8 && counted == 3, "\(result), \(iterations), \(counted)")
    }

    /// A caller that has already used `iterationLimit` iterations or more gets `.iterationLimit`
    /// after no pivot (review of STB-05.3, C), on the basis it called with, with the boxes off,
    /// the basis factored and the reduced costs fresh: those a new factorization of the basis
    /// gives on the true costs, not the 7s planted before the call.
    @Test func aCallerAtTheLimitGetsTheLimitAfterNoPivot() async throws {
        for preset in [5, 9] {
            var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]))
            engine.iterations = preset
            let basis = engine.head
            for j in 0..<engine.total { engine.d[j] = 7 }
            var gate = WorkGate(deadline: .none)
            let result = try await engine.runDualPhaseOne(iterationLimit: 5, gate: &gate)
            let (iterations, counted, flag, factored, head, d) = (
                engine.iterations, engine.phase1Iterations, engine.phaseOneBounds, engine.hasFactor, engine.head, engine.d)
            let name = "\(preset) iterations before"
            #expect(result == .iterationLimit && iterations == preset && counted == 0 && head == basis, "\(name): \(result), \(iterations), \(counted)")
            #expect(!flag && factored && engine.lower == engine.trueLower && engine.upper == engine.trueUpper, "\(name)")
            try engine.refactorize()
            engine.computeDuals()
            let moved = zip(d, engine.d).map { abs($0 - $1) }.max() ?? .infinity
            #expect(moved <= 1e-12, "\(name): \(d) against \(engine.d)")
        }
    }

    // MARK: The values during the run (the step's own finding, row STB-05.3 and §4.5 amended)

    /// What the values do during the run. The row said "no value above 1,000 in magnitude
    /// during the run"; that is not a theorem (`verification/lean/DualPhaseOne.lean`,
    /// `values_are_bounded_by_the_free_box_false`: a basic value is not bounded by the free box
    /// while the subproblem is primal infeasible), and the row and §4.5 now say what holds
    /// (`DualPhaseOneTests.aFiniteLPGetsADualFeasibleBasis`). On the family, read at every
    /// vertex of the run one pivot at a time (`DualPhaseOneTests.steppedSubproblem`), 18 of the
    /// 20 runs pass 1,000, and the largest value is 9,219 (seed 501, scaled; measured
    /// 2026-12-09): a free column at ±1,000 times coefficients of 0.5 to 4 puts basic logicals
    /// in the thousands. None passes 1e5, a loose ceiling that holds only because the family's
    /// spread-out LPs (those marked `scaled`) run on an engine that scales: without scaling the
    /// largest value is 323,384 (`demonstration_withoutScalingBasicValuesPass1e5`).
    @Test func demonstration_basicValuesPassTheFreeBoxDuringTheRun() async throws {
        var above = 0
        var largest = 0.0
        for member in DualPhaseOneTests.family {
            let stepped = try await DualPhaseOneTests.steppedSubproblem(
                of: member.instance.lp, DualPhaseOneTests.strategy(scaled: member.scaled))
            largest = max(largest, stepped.largest)
            if stepped.largest > 1000 { above += 1 }
        }
        #expect(above >= 1 && largest < 1e5, "\(above) of the 20 runs pass 1,000; the largest value is \(largest)")
    }

    /// The same reading with every LP of the family on an engine that does not scale
    /// (`DualPhaseOneTests.strategy(scaled: false)`, the spread-out LPs included): 19 of the 20
    /// runs pass 1,000, and the largest value is 323,384 (measured 2026-12-09). That is above
    /// the ceiling of 1e5 that holds when the spread-out LPs are scaled, and below the 1e6 of
    /// the artificial bounds.
    @Test func demonstration_withoutScalingBasicValuesPass1e5() async throws {
        var above = 0
        var largest = 0.0
        for member in DualPhaseOneTests.family {
            let stepped = try await DualPhaseOneTests.steppedSubproblem(
                of: member.instance.lp, DualPhaseOneTests.strategy(scaled: false))
            largest = max(largest, stepped.largest)
            if stepped.largest > 1000 { above += 1 }
        }
        #expect(above == 19 && largest > 1e5 && largest < 1e6, "\(above) of the 20 runs pass 1,000; the largest value is \(largest)")
    }

    // MARK: For the owner (demonstrations of today's behaviour, review of STB-05.3)

    /// What the code does when the run reaches a dual-feasible basis on its last allowed pivot:
    /// the limit is tested before optimality, so the result is `.iterationLimit` although the
    /// flips would leave nothing (the basis would go to the ±1e6 fallback). On the finite
    /// example the subproblem needs one pivot: with the limit 1 the result is the limit and the
    /// basis it leaves is dual feasible; with the limit 2 it is `.dualFeasible`. Whether the
    /// limit case should return `.dualFeasible` when the flips leave nothing is the owner's.
    @Test func demonstration_aDualFeasibleBasisOnTheLastAllowedPivotIsReportedAsTheLimit() async throws {
        var gate = WorkGate(deadline: .none)
        var control = try Self.engine(on: Self.finiteExample())
        let second = try await control.runDualPhaseOne(iterationLimit: 2, gate: &gate)
        let made = control.iterations
        #expect(second == .dualFeasible && made == 1, "\(second) after \(made)")

        var engine = try Self.engine(on: Self.finiteExample())
        let result = try await engine.runDualPhaseOne(iterationLimit: 1, gate: &gate)
        let iterations = engine.iterations
        let flips = engine.restoreDualFeasibilityByFlipping()
        #expect(result == .iterationLimit && iterations == 1, "\(result) after \(iterations)")
        #expect(flips.remaining == 0 && !flips.flipped, "\(flips)")
    }

    /// What the code does with the events of the subproblem's run: they are reported to a
    /// listener as phase 2 (`report(phase: 2, …)` in `runDual`), while `phase1Iterations` counts
    /// them as phase 1. The engine reports every 100th iteration; with 100 made before the call,
    /// the run under the boxes reports one event, at iteration 100, with `phase: 2`. Whether the
    /// label should be `phaseOneBounds ? 1 : 2` is the owner's.
    @Test func demonstration_theSubproblemsIterationsAreReportedAsPhaseTwo() async throws {
        let (stream, continuation) = AsyncStream.makeStream(of: SolverEvent.self)
        var engine = try Self.engine(on: Self.finiteExample())
        engine.eventSink = EventSink { continuation.yield($0) }
        engine.iterations = 100
        var gate = WorkGate(deadline: .none)
        let result = try await engine.runDualPhaseOne(iterationLimit: 1000, gate: &gate)
        continuation.finish()
        var phases: [(iteration: Int, phase: Int)] = []
        for await event in stream {
            if case .simplexIteration(let iteration, _, _, let phase) = event { phases.append((iteration, phase)) }
        }
        let counted = engine.phase1Iterations
        #expect(result == .dualFeasible && counted == 1, "\(result), \(counted)")
        #expect(phases.count == 1 && phases.first?.iteration == 100 && phases.first?.phase == 2, "\(phases)")
    }
}

// MARK: - The `.dualInfeasible` result (STB-05.4): the review's fix cycle

extension PhaseOneRunTests {
    /// The verdict's threshold, from above and from below (review of STB-05.4, finding 1):
    /// minimize c·x with x − y ≤ 1 and x, y ≥ 0. With c = −1e-5 the subproblem's optimum is
    /// −1e-5 at (1, 1, 0), one pivot (y enters, the row's logical leaves), and the basis it hands
    /// on leaves x lower-only with d = −1e-5, 100 times the tolerance 1e-7: `.dualInfeasible`.
    /// With c = −1e-8 the dual infeasibility left is inside the tolerance: `.dualFeasible`.
    @Test func aSmallDualInfeasibilityIsAVerdict() async throws {
        for (cost, expected, left) in [(-1e-5, SimplexEngine.PhaseOneResult.dualInfeasible, 1e-5), (-1e-8, .dualFeasible, 0)] {
            var engine = try Self.engine(on: denseLP(c: [cost, 0], rows: [[1, -1]], rl: [-inf], ru: [1]))
            var gate = WorkGate(deadline: .none)
            let result = try await engine.runDualPhaseOne(iterationLimit: 100, gate: &gate)
            let iterations = engine.iterations
            let remaining = engine.restoreDualFeasibilityByFlipping().remaining
            #expect(result == expected && iterations == 1, "c = \(cost): \(result) after \(iterations)")
            #expect(abs(remaining - left) <= 1e-15, "c = \(cost): remaining \(remaining)")
        }
    }

    /// The case of `DualPhaseOneTests.unboundedCases` meant for an engine that scales (review of
    /// STB-05.4, finding 2): x − 16·y ≤ 1 with the default scaling (row 1/4, columns 4 and
    /// 1/4) is worked on as the matrix (1, −1), the row's upper bound 0.25 and the costs
    /// (−4, 0). Under the boxes the subproblem ends at (1, 1, 0) in the scaled space with the
    /// objective −4; phase 1 then says `.dualInfeasible`, and the primal method's ray, unscaled,
    /// is (4, 0.25), along which x − 16·y stays 0 and the objective falls by 4.
    @Test func theSixteenthsAreWorkedOnScaled() async throws {
        let lp = DualPhaseOneTests.unboundedExample(yUnit: 16)
        let strategy = DualPhaseOneTests.strategy(scaled: true)
        var gate = WorkGate(deadline: .none)
        var subproblem = try Self.engine(on: lp, strategy)
        let (entries, ru, costs) = (subproblem.lp.a.values, subproblem.lp.ru, subproblem.lp.c)
        #expect(entries == [1, -1] && ru == [0.25] && costs == [-4, 0], "\(entries), \(ru), \(costs)")
        subproblem.installPhaseOneBounds()
        let ended = try await subproblem.runDual(iterationLimit: 100, cutoff: nil, gate: &gate)
        let (x, objective) = (subproblem.x, subproblem.objectiveValue())
        #expect(ended == .optimal && x == [1, 1, 0] && objective == -4, "\(ended), \(x), \(objective)")

        var engine = try Self.engine(on: lp, strategy)
        let result = try await engine.runDualPhaseOne(iterationLimit: 100, gate: &gate)
        let decided = try await engine.runPrimal(iterationLimit: 100, gate: &gate)
        let ray = engine.makeOutcome(.unbounded, dualFeasible: false, primalFeasible: true).primalRay ?? []
        #expect(result == .dualInfeasible && decided == .unbounded && ray == [4, 0.25], "\(result), \(decided), \(ray)")
    }

    /// What `runDualPhaseOne` hands on is where the subproblem's run ended (review of STB-05.4,
    /// C), on the row's model and in sixteenths on an engine that scales. A second engine runs
    /// the dual method under the boxes from the same start to its optimum and is then taken
    /// through what the function does after its run: the basis factored if it has no factors,
    /// the duals of the true costs, `removePhaseOneBounds`. Its pivot count, basis, statuses,
    /// values and reduced costs are those the function leaves, and the function's result is
    /// `.dualInfeasible`. (Installing the boxes again after the function and expecting
    /// `.optimal` at once fails on correct code: the logical, with d = 0, is placed at −1, not
    /// at 0 where the run left it, and y = 2 is then outside [0, 1].)
    @Test func theFunctionHandsOnWhereTheSubproblemsRunEnded() async throws {
        for (lp, scaled) in DualPhaseOneTests.unboundedCases {
            let strategy = DualPhaseOneTests.strategy(scaled: scaled)
            var gate = WorkGate(deadline: .none)
            var engine = try Self.engine(on: lp, strategy)
            let result = try await engine.runDualPhaseOne(iterationLimit: 100, gate: &gate)

            var subproblem = try Self.engine(on: lp, strategy)
            subproblem.installPhaseOneBounds()
            let ended = try await subproblem.runDual(iterationLimit: 100, cutoff: nil, gate: &gate)
            if !subproblem.hasFactor { try subproblem.refactorize() }
            await subproblem.computeDualsAsync()
            subproblem.removePhaseOneBounds()
            let name = "scaled \(scaled)"
            #expect(result == .dualInfeasible && ended == .optimal, "\(name): \(result), \(ended)")
            #expect(engine.iterations == subproblem.iterations && engine.iterations > 0, "\(name): \(engine.iterations), \(subproblem.iterations)")
            #expect(engine.head == subproblem.head && engine.status == subproblem.status, "\(name): \(engine.head) \(engine.status)")
            #expect(engine.x == subproblem.x && engine.d == subproblem.d, "\(name): x \(engine.x), \(subproblem.x); d \(engine.d), \(subproblem.d)")
        }
    }
}

// MARK: - Phase 1 in the dual method's start (STB-05.5): the review's fix cycle

extension PhaseOneRunTests {
    /// minimize x + y with x + 2y = 1, x free and y ≥ 0, the review's model. It is unbounded
    /// (x = 1 − 2y gives the objective 1 − y). The all-logical basis is neither primal feasible
    /// (the row's logical is 0, its bounds 1) nor, with d_x = 1 on a free column, dual
    /// feasible, so the dual method's start reaches phase 1.
    private static func staleLimitExample() -> CompiledLP {
        denseLP(c: [1, 1], rows: [[1, 2]], rl: [1], ru: [1], xl: [-inf, 0])
    }

    /// How far an engine's values and reduced costs are from those of its basis: the largest
    /// row residual |a_i·x − x_(n+i)| (B·x_B + N·x_N = 0 in the engine's logical form), and
    /// the largest move of a value and of a reduced cost when the basis is factored afresh and
    /// both are recomputed on the engine's costs. The engine is left refactored.
    private static func distanceFromItsBasis(_ engine: inout SimplexEngine) throws -> (rows: Double, values: Double, duals: Double) {
        let activity = engine.lp.rowActivity(Array(engine.x[0..<engine.n]))
        let rows = (0..<engine.m).map { abs(activity[$0] - engine.x[engine.n + $0]) }.max() ?? 0
        let (x, d) = (engine.x, engine.d)
        try engine.refactorize()
        engine.computePrimals()
        engine.computeDuals()
        let values = zip(x, engine.x).map { abs($0 - $1) }.max() ?? .infinity
        let duals = zip(d, engine.d).map { abs($0 - $1) }.max() ?? .infinity
        return (rows, values, duals)
    }

    /// What the tree returns on the review's model with one iteration allowed and no hook:
    /// phase 1 makes its pivot and spends the cap, and the start ends at the limit in the state
    /// phase 1 left (STB-05.6), on the true data: the point (1, 0), which satisfies the row,
    /// with objective 1. Before STB-05.6 a spent cap went on to the ±1e6 boxes, and their
    /// removal left x at its value inside them, 1 − 2·10⁶: the row violated by 2·10⁶ (measured
    /// with STB-05.6's `return` at a spent cap taken out, 2026-12-09).
    @Test func aCapSpentInsidePhaseOneReturnsThePointPhaseOneLeft() async throws {
        let analysis = try await Simplex(.dual, maxIterations: 1, presolve: false, scaling: .none).solve(Self.staleLimitExample())
        let violation = analysis.violation.map { max($0.rows, $0.bounds) } ?? .infinity
        let (x, objective) = (analysis.primal ?? [], analysis.objectiveValue ?? .nan)
        #expect(analysis.status == .feasible(stoppedBy: .iterationLimit), "\(analysis.status)")
        #expect(violation <= 1e-9 && x == [1, 0] && objective == 1, "violation \(violation), x \(x), objective \(objective)")
    }

    /// The review's finding 1, through a whole run: with the hook at 0 phase 1 gives up before
    /// its first pivot, the ±1e6 boxes go on with the one iteration of the cap left, and the
    /// dual method stops inside them after one pivot: y enters at (1 + 10⁶)/2 with x at −10⁶.
    /// The removal puts x at 0, and the values are those of the basis again: y = 0.5, the row
    /// holds. (Without a recomputation y stays at 500,000.5 and the row is off by 10⁶.)
    @Test func aLimitInsideTheBigBoxesReturnsAConsistentPoint() async throws {
        let strategy = Simplex(.dual, maxIterations: 1, presolve: false, scaling: .none)
        let run = try await DualPhaseOneTests.dualRun(Self.staleLimitExample(), strategy, phaseOneIterationLimit: 0)
        let violation = run.analysis.violation.map { max($0.rows, $0.bounds) } ?? .infinity
        let x = run.analysis.primal ?? []
        #expect(run.analysis.status == .feasible(stoppedBy: .iterationLimit) && run.installs == 1 && !run.leftABox, "\(run.analysis.status), \(run.installs), \(run.leftABox)")
        #expect(violation <= 1e-9, "violation \(violation), x \(x), objective \(String(describing: run.analysis.objectiveValue))")
    }

    /// The same at the engine: where the start stops at the limit, B·x_B + N·x_N = 0 to 1e-9,
    /// and the values and the reduced costs are those a fresh factorization of the basis gives.
    /// Two stops with a cap of 1: inside phase 1 (no hook; the start returns at once), and
    /// inside the ±1e6 boxes (the hook at 0).
    @Test func aStartStoppedAtTheLimitLeavesTheValuesOfItsBasis() async throws {
        for hook in [nil, 0] as [Int?] {
            var engine = try Self.engine(on: Self.staleLimitExample())
            engine.faults.phaseOneIterationLimit = hook
            var gate = WorkGate(deadline: .none)
            let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: 1, gate: &gate)
            let (installs, iterations, boxed) = (engine.artificialBoundInstalls, engine.iterations, engine.artificialBounds || engine.phaseOneBounds)
            let name = "hook \(String(describing: hook))"
            #expect(status == .iterationLimit && iterations == 1 && installs == (hook == nil ? 0 : 1) && !boxed, "\(name): \(status), \(iterations), \(installs), \(boxed)")
            #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper && engine.cost == engine.trueCost, "\(name)")
            let distance = try Self.distanceFromItsBasis(&engine)
            #expect(distance.rows <= 1e-9 && distance.values <= 1e-9 && distance.duals <= 1e-9, "\(name): \(distance)")
        }
    }

    /// The second half of finding 1: under `perturbation: .always` the dual method perturbs the
    /// costs when it starts inside the ±1e6 boxes (the control, made by hand, shows it), and the
    /// start puts the true costs back after the removal. The reduced costs it leaves are then
    /// those of the true costs, as a fresh factorization recomputes them, to 1e-9, and not those
    /// of the perturbed costs the run inside the boxes left.
    @Test func aStartStoppedInsideTheBigBoxesLeavesTheReducedCostsOfTheTrueCosts() async throws {
        let strategy = Simplex(.dual, perturbation: .always, presolve: false, scaling: .none)
        var gate = WorkGate(deadline: .none)
        var control = try Self.engine(on: Self.staleLimitExample(), strategy)
        control.installArtificialBounds()
        let inside = try await control.runDual(iterationLimit: 1, cutoff: nil, gate: &gate)
        #expect(inside == .iterationLimit && control.costsPerturbed, "\(inside), \(control.costsPerturbed)")

        var engine = try Self.engine(on: Self.staleLimitExample(), strategy)
        engine.faults.phaseOneIterationLimit = 0
        let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: 1, gate: &gate)
        let (installs, iterations, perturbed) = (engine.artificialBoundInstalls, engine.iterations, engine.costsPerturbed)
        #expect(status == .iterationLimit && iterations == 1 && installs == 1, "\(status), \(iterations), \(installs)")
        #expect(!perturbed && engine.cost == engine.trueCost)
        let distance = try Self.distanceFromItsBasis(&engine)
        #expect(distance.rows <= 1e-9 && distance.values <= 1e-9 && distance.duals <= 1e-9, "\(distance)")
    }

    /// The review's finding 2. A basis phase 1 leaves dual infeasible goes to the primal method.
    /// On the second unbounded model of `DualPhaseOneTests.unboundedThroughPhaseOne` (a column z
    /// and the row z ≥ 1) that basis is primal infeasible, and the primal method makes phase-1
    /// pivots of its own: the run's count of phase-1 iterations is the subproblem's and more.
    /// On the first model the basis handed on is primal feasible, and the count is the
    /// subproblem's.
    @Test func theHandOverToThePrimalMethodAddsItsOwnPhaseOne() async throws {
        for (lp, handsOnAFeasibleBasis) in DualPhaseOneTests.unboundedThroughPhaseOne {
            let strategy = Simplex(.dual, presolve: false)
            var start = try Self.engine(on: lp, strategy)
            if start.restoreDualFeasibilityByFlipping().flipped { start.computePrimals() }
            var gate = WorkGate(deadline: .none)
            let result = try await start.runDualPhaseOne(iterationLimit: 100, gate: &gate)
            let (subproblem, handedOn) = (start.phase1Iterations, start.primalInfeasibility().max)
            let run = try await DualPhaseOneTests.dualRun(lp, strategy)
            let counted = run.analysis.phase1Iterations
            let name = "hands on a feasible basis \(handsOnAFeasibleBasis)"
            #expect(result == .dualInfeasible && subproblem > 0 && (handedOn == 0) == handsOnAFeasibleBasis, "\(name): \(result), \(subproblem), \(handedOn)")
            #expect(run.analysis.status == .unbounded && run.installs == 0, "\(name): \(run.analysis.status), \(run.installs)")
            if handsOnAFeasibleBasis {
                #expect(counted == subproblem, "\(name): \(counted), the subproblem's \(subproblem)")
            } else {
                #expect(counted > subproblem, "\(name): \(counted), the subproblem's \(subproblem)")
            }
        }
    }
}

// MARK: - The hook of the fallback (STB-05.6): the review's fix cycle

extension PhaseOneRunTests {
    /// The review's finding 1. The hook is counted from the call, not from the run's start:
    /// with 7 iterations behind it, a hook of 1 gives phase 1 one pivot, after which the ±1e6
    /// boxes take over, with the warning, and the run reaches the optimum. Read as an absolute
    /// count, a hook of 1 would stop phase 1 before its first pivot.
    @Test func theHookIsCountedFromTheCall() async throws {
        let member = DualPhaseOneTests.family[0]
        var engine = try Self.engine(on: member.instance.lp, DualPhaseOneTests.strategy(scaled: member.scaled))
        engine.faults.phaseOneIterationLimit = 1
        engine.iterations = 7
        var gate = WorkGate(deadline: .none)
        let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
        let (counted, installs, warnings) = (engine.phase1Iterations, engine.artificialBoundInstalls, engine.warnings)
        #expect(status == .optimal && counted == 1 && installs == 1, "\(status), \(counted), \(installs)")
        #expect(warnings == [DualPhaseOneTests.fallbackWarning], "\(warnings)")
    }

    /// The review's finding 2, demonstrated: a hook at or above what is left of the run's cap
    /// is the cap, and at the cap nothing takes over. On the first LP of the family whose
    /// phase 1 needs more than one pivot, entered with 7 iterations behind it and a cap of 8,
    /// a hook of 1 (what is left) and one of 5 end the start as no hook does: at the limit
    /// after one pivot of phase 1, with no install and no warning, on the same basis and the
    /// same values.
    @Test func demonstration_aHookAtOrAboveWhatIsLeftOfTheCapIsTheCap() async throws {
        var gate = WorkGate(deadline: .none)
        var chosen: Int? = nil
        for (number, member) in DualPhaseOneTests.family.enumerated() {
            var control = try Self.engine(on: member.instance.lp, DualPhaseOneTests.strategy(scaled: member.scaled))
            _ = try await control.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
            if control.phase1Iterations >= 2 {
                chosen = number
                break
            }
        }
        guard let number = chosen else {
            Issue.record("no LP of the family needs two pivots of phase 1")
            return
        }
        let member = DualPhaseOneTests.family[number]
        var reference: (head: [Int32], x: [Double])? = nil
        for hook in [nil, 1, 5] as [Int?] {
            var engine = try Self.engine(on: member.instance.lp, DualPhaseOneTests.strategy(scaled: member.scaled))
            engine.faults.phaseOneIterationLimit = hook
            engine.iterations = 7
            let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: 8, gate: &gate)
            let (total, counted, installs, warnings) = (engine.iterations, engine.phase1Iterations, engine.artificialBoundInstalls, engine.warnings)
            let name = "LP \(number), hook \(String(describing: hook))"
            #expect(status == .iterationLimit && total == 8 && counted == 1, "\(name): \(status), \(total), \(counted)")
            #expect(installs == 0 && warnings.isEmpty, "\(name): \(installs), \(warnings)")
            if let reference {
                #expect(engine.head == reference.head && engine.x == reference.x, "\(name)")
            } else {
                reference = (engine.head, engine.x)
            }
        }
    }

    /// Found sound in the review (B): the start can be entered with the run's cap already
    /// passed, as after one of `drive`'s clean-ups, which run past the cap. Phase 1 then makes
    /// no pivot, and the start returns `.iterationLimit` at once, with no install and no
    /// warning, with or without the hook, on the true bounds and in a state that is that of its
    /// basis.
    @Test func aStartEnteredPastTheCapReturnsAtOnce() async throws {
        for hook in [nil, 0] as [Int?] {
            let member = DualPhaseOneTests.family[0]
            var engine = try Self.engine(on: member.instance.lp, DualPhaseOneTests.strategy(scaled: member.scaled))
            engine.faults.phaseOneIterationLimit = hook
            engine.iterations = 9
            var gate = WorkGate(deadline: .none)
            let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: 8, gate: &gate)
            let (total, counted, installs, warnings) = (engine.iterations, engine.phase1Iterations, engine.artificialBoundInstalls, engine.warnings)
            let name = "hook \(String(describing: hook))"
            #expect(status == .iterationLimit && total == 9 && counted == 0, "\(name): \(status), \(total), \(counted)")
            #expect(installs == 0 && warnings.isEmpty, "\(name): \(installs), \(warnings)")
            #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper && engine.cost == engine.trueCost, "\(name)")
            let distance = try Self.distanceFromItsBasis(&engine)
            #expect(distance.rows <= 1e-9 && distance.values <= 1e-9 && distance.duals <= 1e-9, "\(name): \(distance)")
        }
    }
}

// MARK: - Phase 1's own budget (the regression found by STB-05.7 on `israel`)

extension PhaseOneRunTests {
    /// netlib `israel` (174 rows, 142 columns), without presolve and scaling: m + n = 316.
    private static func israel() throws -> (lp: CompiledLP, optimum: Double) {
        let lp = try NetlibFixtures.load("israel")
        let published = try #require(ReferenceValues.netlib.first { $0.name == "israel" }).optimalObjective
        return (lp, published)
    }

    /// Found by the corpus check of STB-05.7 (2026-12-09), red until phase 1 had a budget of
    /// its own (that step's fix cycle); the body is the finding's, unchanged. On netlib's
    /// `israel` without presolve and scaling the dual method's run on the phase-1 subproblem
    /// stalls: within its first 100 pivots the subproblem's objective is −1, and it stays
    /// there, although the model has an optimum and the subproblem's minimum is therefore 0.
    /// Without a budget, with `perturbation: .off`, nothing ended the stall: phase 1 was still
    /// running after 20,000 iterations, the run spent its whole iteration cap there and ended
    /// at the limit. With the default `.onStall` the dual method perturbed its costs after
    /// 1,000 iterations without growth; phase 1 then ended after 1,325 iterations and the run
    /// took 1,499. The start before phase 1 existed, which the hook at 0 gives, takes 228
    /// iterations with either setting. Under `.always` (the group's closing review, finding 2)
    /// the subproblem runs as under `.off`: it is not perturbed at its start (STB-05.3), and
    /// both stall rules of the dual method ask for `.onStall` or `.automatic`. The ±1e6 run
    /// after the fallback is perturbed at its start and takes 223 iterations (539 in all). Whether
    /// `.always` should perturb the subproblem is the owner's question; this test asks only
    /// for the optimum.
    ///
    /// Why the subproblem stalls, as the reviewer's model of the dual loop measured it (a
    /// re-implementation in Python with numpy, `review-stb05-group/models/trace_israel.py` and
    /// `israel_bland.py`; not measured on the engine). Row B174 is the cost row except for five
    /// columns. Under the boxes its logical holds the subproblem's objective (−3,593 in a box
    /// [−1, 0]), so it is the most violated row and is taken first. Its ratio test is an
    /// 84-way tie at ratio 1: the step makes those 84 reduced costs 0 at once, and the
    /// logical leaves at −1 with d = +1, the one dual infeasibility left: the objective is −1.
    /// From there every ratio test ties at 0, and nothing breaks the ties: there is no
    /// perturbation, and Bland's rule waits for an exact repeat of the basis and of the
    /// columns at their upper bounds, which the long step's flips on boxes of width 1 make
    /// rare. On the engine: the start's objective −3,593 and −1 at pivots 100 and 300
    /// (`demonstration_israelsSubproblemIsAtMinusOneAtPivots100And300`).
    ///
    /// What holds, for the three settings: with a cap of 600 iterations, more than twice what
    /// the fallback needs, the dual method reaches the optimum of `israel`. The control is the
    /// fallback under the same cap.
    @Test(arguments: [Simplex.Perturbation.off, .onStall, .always])
    func phaseOneEndsOnIsrael(_ perturbation: Simplex.Perturbation) async throws {
        let lp = try NetlibFixtures.load("israel")
        let published = try #require(ReferenceValues.netlib.first { $0.name == "israel" }).optimalObjective
        let strategy = Simplex(.dual, perturbation: perturbation, maxIterations: 600, presolve: false, scaling: .none)

        let before = try await DualPhaseOneTests.dualRun(lp, strategy, phaseOneIterationLimit: 0)
        let error = ReferenceValues.relativeError(before.analysis.objectiveValue ?? .infinity, reference: published)
        #expect(before.analysis.status == .optimal && error <= ReferenceValues.relativeTolerance, "\(before.analysis.status), \(error)")

        let run = try await DualPhaseOneTests.dualRun(lp, strategy)
        #expect(
            run.analysis.status == .optimal,
            "\(run.analysis.status) after \(run.analysis.iterations) iterations, \(run.analysis.phase1Iterations) of them in phase 1; the fallback: \(before.analysis.iterations)")
    }

    /// What `phaseOneEndsOnIsrael` does not assert. With a cap of 600, in the three settings,
    /// phase 1 spends exactly its budget, m + n = 316 iterations, and the run falls back: one
    /// install of the ±1e6 boxes, the warning once. The fallback starts from the basis the
    /// start was entered with, so it is the start before phase 1 existed: the run takes 316
    /// iterations and then as many as the hook at 0 takes (228 under `.off` and `.onStall`,
    /// 544 in all; 223 under `.always`, whose run inside the ±1e6 boxes is perturbed at its
    /// start, 539 in all; measured 2026-12-09), and reaches the published optimum.
    @Test(arguments: [Simplex.Perturbation.off, .onStall, .always])
    func israelFallsBackAtTheBudgetFromItsStart(_ perturbation: Simplex.Perturbation) async throws {
        let (lp, optimum) = try Self.israel()
        let strategy = Simplex(.dual, perturbation: perturbation, maxIterations: 600, presolve: false, scaling: .none)
        let budget = SimplexEngine.phaseOneBudgetFactor * (lp.m + lp.n)
        let alone = try await DualPhaseOneTests.dualRun(lp, strategy, phaseOneIterationLimit: 0)
        let run = try await DualPhaseOneTests.dualRun(lp, strategy, phaseOneIterationLimit: nil)
        let (iterations, counted, installs) = (run.analysis.iterations, run.analysis.phase1Iterations, run.installs)
        let warned = run.analysis.warnings.filter { $0 == DualPhaseOneTests.fallbackWarning }.count
        let error = ReferenceValues.relativeError(run.analysis.objectiveValue ?? .infinity, reference: optimum)
        #expect(budget == 316 && counted == budget && installs == 1 && warned == 1, "\(budget), \(counted), \(installs), \(warned)")
        #expect(iterations == budget + alone.analysis.iterations && iterations <= 600, "\(iterations), the fallback alone \(alone.analysis.iterations)")
        #expect(run.analysis.status == .optimal && error <= ReferenceValues.relativeTolerance && !run.leftABox, "\(run.analysis.status), \(error)")
    }

    /// The budget is counted from the call: entered with 100 iterations behind it and a cap of
    /// 10,000, phase 1 on `israel` spends 316 more, and the fallback then takes what it takes
    /// from a fresh start.
    @Test func theBudgetIsCountedFromTheCall() async throws {
        let (lp, _) = try Self.israel()
        let strategy = Simplex(.dual, presolve: false, scaling: .none)
        var gate = WorkGate(deadline: .none)
        var alone = try Self.engine(on: lp, strategy)
        alone.faults.phaseOneIterationLimit = 0
        let control = try await alone.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)

        var engine = try Self.engine(on: lp, strategy)
        engine.iterations = 100
        let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
        let (iterations, counted, installs) = (engine.iterations, engine.phase1Iterations, engine.artificialBoundInstalls)
        #expect(control == .optimal && status == .optimal && counted == lp.m + lp.n && installs == 1, "\(control), \(status), \(counted), \(installs)")
        #expect(iterations == 100 + counted + alone.iterations, "\(iterations), the fallback alone \(alone.iterations)")
    }

    /// The run's cap rules when less of it is left than the budget: with a cap of 200 phase 1
    /// spends all 200 on `israel`, and nothing falls back.
    @Test func aCapUnderTheBudgetRules() async throws {
        let (lp, _) = try Self.israel()
        let run = try await DualPhaseOneTests.dualRun(
            lp, Simplex(.dual, maxIterations: 200, presolve: false, scaling: .none), phaseOneIterationLimit: nil)
        let (iterations, counted, installs) = (run.analysis.iterations, run.analysis.phase1Iterations, run.installs)
        let warned = run.analysis.warnings.contains(DualPhaseOneTests.fallbackWarning)
        #expect(iterations == 200 && counted == 200 && installs == 0 && !warned, "\(run.analysis.status), \(iterations), \(counted), \(installs), \(warned)")
        #expect(run.analysis.status == .noSolution(stoppedBy: .iterationLimit) && !run.leftABox, "\(run.analysis.status)")
    }

    /// A test's hook replaces the budget both ways on `israel`: at 0 phase 1 makes no pivot
    /// and the run falls back at once; above the budget phase 1 runs past it and ends, under
    /// `.onStall`, without falling back (1,325 iterations in phase 1, as before the budget).
    @Test func theHookReplacesTheBudget() async throws {
        let (lp, optimum) = try Self.israel()
        let strategy = Simplex(.dual, presolve: false, scaling: .none)
        for hook in [0, 10_000] {
            let run = try await DualPhaseOneTests.dualRun(lp, strategy, phaseOneIterationLimit: hook)
            let (counted, installs) = (run.analysis.phase1Iterations, run.installs)
            let warned = run.analysis.warnings.filter { $0 == DualPhaseOneTests.fallbackWarning }.count
            let error = ReferenceValues.relativeError(run.analysis.objectiveValue ?? .infinity, reference: optimum)
            #expect(run.analysis.status == .optimal && error <= ReferenceValues.relativeTolerance, "hook \(hook): \(run.analysis.status), \(error)")
            if hook == 0 {
                #expect(counted == 0 && installs == 1 && warned == 1, "hook 0: \(counted), \(installs), \(warned)")
            } else {
                #expect(counted > lp.m + lp.n && installs == 0 && warned == 0, "hook \(hook): \(counted), \(installs), \(warned)")
            }
        }
    }

    /// The fallback after a stop at the budget is the old start, exactly. On each LP of the
    /// family, with the hook at k = 1 and 2 where phase 1 makes k pivots and then falls back,
    /// the start ends with the same status, basis and values, and the same number of iterations
    /// after phase 1's k, as with the hook at 0, where phase 1 makes none
    /// (`DualPhaseOneTests.theFallbackIsTheStartBeforePhaseOne`).
    @Test func theFallbackAfterABudgetStopIsTheOldStart() async throws {
        var compared = 0
        for (number, member) in DualPhaseOneTests.family.enumerated() {
            let strategy = DualPhaseOneTests.strategy(scaled: member.scaled)
            var gate = WorkGate(deadline: .none)
            var old = try Self.engine(on: member.instance.lp, strategy)
            old.faults.phaseOneIterationLimit = 0
            let expected = try await old.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
            for k in [1, 2] {
                var engine = try Self.engine(on: member.instance.lp, strategy)
                engine.faults.phaseOneIterationLimit = k
                let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
                guard engine.artificialBoundInstalls == 1 else { continue }
                compared += 1
                let name = "LP \(number), hook \(k)"
                let moved = zip(engine.x, old.x).map { abs($0 - $1) }.max() ?? .infinity
                #expect(status == expected && status == .optimal && engine.head == old.head, "\(name): \(status), \(expected)")
                #expect(engine.iterations - k == old.iterations, "\(name): \(engine.iterations) after \(k) in phase 1, \(old.iterations) with the hook at 0")
                #expect(moved == 0, "\(name): \(moved)")
            }
        }
        #expect(compared >= 20, "\(compared) runs fell back")
    }

    /// The edge of the budget, shown with the hook, its equivalent (no small LP is known whose
    /// phase 1 needs exactly m + n pivots): a phase 1 that needs exactly k pivots, given k,
    /// falls back, because the dual method tests its limit before optimality
    /// (`demonstration_aDualFeasibleBasisOnTheLastAllowedPivotIsReportedAsTheLimit`); given
    /// k + 1 it ends and nothing falls back. On the first LP of the family.
    @Test func demonstration_aPhaseOneThatNeedsExactlyItsBudgetFallsBack() async throws {
        let member = DualPhaseOneTests.family[0]
        let strategy = DualPhaseOneTests.strategy(scaled: member.scaled)
        var gate = WorkGate(deadline: .none)
        var control = try Self.engine(on: member.instance.lp, strategy)
        _ = try await control.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
        let needed = control.phase1Iterations
        #expect(needed > 0 && control.artificialBoundInstalls == 0, "\(needed)")
        for (hook, fallsBack) in [(needed, true), (needed + 1, false)] {
            var engine = try Self.engine(on: member.instance.lp, strategy)
            engine.faults.phaseOneIterationLimit = hook
            let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
            let (counted, installs) = (engine.phase1Iterations, engine.artificialBoundInstalls)
            #expect(status == .optimal && counted == needed && installs == (fallsBack ? 1 : 0), "hook \(hook): \(status), \(counted), \(installs)")
        }
    }

    /// If the basis the start was entered with is refused when it is factored again for the
    /// fallback, the start goes on as its own factorization does (`refactorize`: a repair, or
    /// the all-logical basis, and a new attempt): on the first LP of the family, with the hook
    /// at 1 and that factorization refused once as singular, the run reaches the optimum the
    /// run without the refusal reaches.
    @Test func aRefusedFactorizationOfTheStartsBasisIsRepairedAsTheStartRepairsIt() async throws {
        let member = DualPhaseOneTests.family[0]
        let strategy = DualPhaseOneTests.strategy(scaled: member.scaled)
        var gate = WorkGate(deadline: .none)
        var count = try DualPhaseOneTests.engine(on: member.instance.lp, strategy, factorization: StagedBasis())
        if count.restoreDualFeasibilityByFlipping().flipped { count.computePrimals() }
        _ = try await count.runDualPhaseOne(iterationLimit: count.iterations + 1, gate: &gate)
        let before = (count.factor as? StagedBasis)?.calls ?? 0
        var plain = try Self.engine(on: member.instance.lp, strategy)
        plain.faults.phaseOneIterationLimit = 1
        _ = try await plain.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
        let reached = plain.objectiveValue()

        for naming in [true, false] {
            let staged = StagedBasis(rejectAt: before + 1, naming: naming)
            var engine = try DualPhaseOneTests.engine(on: member.instance.lp, strategy, factorization: staged)
            engine.faults.phaseOneIterationLimit = 1
            let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
            let calls = (engine.factor as? StagedBasis)?.calls ?? 0
            let objective = engine.objectiveValue()
            let error = abs(objective - reached) / (1 + abs(reached))
            let name = "naming \(naming)"
            #expect(calls > before + 1 && engine.artificialBoundInstalls == 1, "\(name): \(calls), refused at \(before + 1)")
            #expect(status == .optimal && error <= 1e-9, "\(name): \(status), \(objective), without the refusal \(reached)")
        }
    }

    /// The cap may be anything the caller gives, a negative `maxIterations` included, and the
    /// start may be entered past it (review of STB-05.6, B). Entered with 1 iteration behind
    /// it and a cap of `Int.min`, the start returns `.iterationLimit` at once; the budget's
    /// comparison with what is left of the cap is not made, so `cap − iterations` cannot
    /// overflow.
    @Test func aStartPastANegativeCapDoesNotOverflow() async throws {
        let member = DualPhaseOneTests.family[0]
        var engine = try Self.engine(on: member.instance.lp, DualPhaseOneTests.strategy(scaled: member.scaled))
        engine.iterations = 1
        var gate = WorkGate(deadline: .none)
        let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: Int.min, gate: &gate)
        #expect(status == .iterationLimit && engine.iterations == 1 && engine.artificialBoundInstalls == 0, "\(status), \(engine.iterations)")
    }
}

// MARK: - The group's closing review (STB-05, 2026-12-09)

extension PhaseOneRunTests {
    /// Finding 1 of the group's closing review, in the reviewer's words and setting: on
    /// `israel` under `.off` with a cap of 5,000, phase 1 stopped after 1 pivot or after 316
    /// (= m + n, the budget) hands over to the ±1e6 fallback, which reaches the optimum with
    /// one install. Before STB-05.7's fix cycle the fallback started from the basis phase 1
    /// stopped on, which stalls inside the boxes as well (the reviewer's model: −1,000,000
    /// for thousands of pivots, the run ending at its limit); it now starts from the basis
    /// the start was entered with, so the name says when the fallback begins, not where.
    /// Beyond the reviewer's assertions: the run takes the hook's iterations and then as many
    /// as the hook at 0 takes (229 and 544 in all, measured 2026-12-09). From where phase 1
    /// stopped (mutant R0 of STB-05.7's fix cycle) the run ends at the cap with the hook at 1,
    /// and optimal after 4,994 iterations with it at 316.
    @Test(arguments: [1, 316])
    func theFallbackSolvesIsraelFromWherePhaseOneStopped(_ hook: Int) async throws {
        let (lp, optimum) = try Self.israel()
        let strategy = Simplex(.dual, perturbation: .off, maxIterations: 5_000, presolve: false, scaling: .none)
        let alone = try await DualPhaseOneTests.dualRun(lp, strategy, phaseOneIterationLimit: 0)
        let run = try await DualPhaseOneTests.dualRun(lp, strategy, phaseOneIterationLimit: hook)
        let error = ReferenceValues.relativeError(run.analysis.objectiveValue ?? .infinity, reference: optimum)
        let record: Comment =
            "hook \(hook): \(run.analysis.status) after \(run.analysis.iterations) iterations, \(run.analysis.phase1Iterations) in phase 1, \(run.installs) installs, error \(error); the hook at 0: \(alone.analysis.iterations)"
        #expect(run.analysis.status == .optimal && run.installs == 1, record)
        #expect(error <= ReferenceValues.relativeTolerance && !run.leftABox, record)
        #expect(run.analysis.iterations == hook + alone.analysis.iterations, record)
    }

    /// The plateau of finding 2, on the engine (the cause is the reviewer's model's, in the
    /// doc of `phaseOneEndsOnIsrael`): `israel`'s subproblem under `.off`, from the
    /// all-logical basis after the start's flips, run by the dual method under the boxes up to
    /// pivot 100 and then, in a second call, up to pivot 300, has the objective −1 at both
    /// stops. A demonstration: two calls of `runDual`, each starting its loop afresh, not one
    /// run of `runDualPhaseOne`.
    @Test func demonstration_israelsSubproblemIsAtMinusOneAtPivots100And300() async throws {
        let (lp, _) = try Self.israel()
        var engine = try Self.engine(on: lp, Simplex(.dual, perturbation: .off, presolve: false, scaling: .none))
        if engine.restoreDualFeasibilityByFlipping().flipped { engine.computePrimals() }
        engine.installPhaseOneBounds()
        engine.computePrimals()
        let start = engine.objectiveValue()
        var gate = WorkGate(deadline: .none)
        let first = try await engine.runDual(iterationLimit: 100, cutoff: nil, gate: &gate)
        let at100 = (engine.iterations, engine.objectiveValue())
        let second = try await engine.runDual(iterationLimit: 300, cutoff: nil, gate: &gate)
        let at300 = (engine.iterations, engine.objectiveValue())
        let record: Comment = "start \(start); \(first) at \(at100.0): \(at100.1); \(second) at \(at300.0): \(at300.1)"
        #expect(first == .iterationLimit && second == .iterationLimit && at100.0 == 100 && at300.0 == 300, record)
        #expect(abs(at100.1 + 1) <= 1e-9 && abs(at300.1 + 1) <= 1e-9, record)
    }

    /// Finding 3 of the group's closing review: a node that enters phase 1 keeps its bounds
    /// through the removal of the boxes. The LP: minimize −x + 2y, x − y ≤ 1, x + y ≥ 1,
    /// x, y ≥ 0; the node holds y in [1/4, 3] and starts from the all-logical basis, which is
    /// primal infeasible (x + y = 1/4 < 1) and dual infeasible (d_x = −1 on a lower-only
    /// column), so it enters phase 1. Under an iteration limit, as branch and bound solves a
    /// node, it ends optimal at (5/4, 1/4) with the objective −3/4, the node's optimum
    /// (`NodeKeepsItsBounds.node_optimum`), on y's bounds [1/4, 3], with no install. A removal
    /// that put back the problem's bounds would end at the root's optimum (1, 0), −1
    /// (`root_optimum`, `root_point_is_not_a_node_point`).
    @Test func aNodeThatEntersPhaseOneKeepsItsBounds() async throws {
        let lp = denseLP(c: [-1, 2], rows: [[1, -1], [1, 1]], rl: [-inf, 1], ru: [1, inf])
        var engine = try Self.engine(on: lp)
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(
            method: .dual,
            warmStart: .incremental(parent: Basis.allLogical(for: lp), changes: [BoundChange(column: 1, lower: 0.25, upper: 3)]),
            cutoff: nil, iterationLimit: 100, gate: &gate)
        let record: Comment =
            "\(outcome.status), x \(Array(outcome.x.prefix(2))), objective \(outcome.objective), phase 1 \(outcome.phase1Iterations), installs \(engine.artificialBoundInstalls), y in [\(engine.lower[1]), \(engine.upper[1])]"
        #expect(outcome.status == .optimal && outcome.phase1Iterations > 0 && engine.artificialBoundInstalls == 0, record)
        #expect(abs(outcome.x[0] - 1.25) <= 1e-12 && abs(outcome.x[1] - 0.25) <= 1e-12 && abs(outcome.objective + 0.75) <= 1e-12, record)
        #expect(engine.lower[1] == 0.25 && engine.upper[1] == 3 && engine.trueLower[1] == 0.25 && engine.trueUpper[1] == 3, record)
    }

    /// Finding 4 of the group's closing review: the walk of
    /// `DualPhaseOneTests.noNodeLPOfTheseModelsEntersPhaseOne`, with each node LP solved as
    /// branch and bound solves it (`Simplex.solveNode`, which this target cannot call: the
    /// same `run`): the dual method from `.incremental(parent:changes:)` under the iteration
    /// limit branch and bound gives a first attempt, max(1,000, 10 (m + n))
    /// (`BranchAndBound.swift`, `nodeIterationLimit`), so that no node LP is refined, and with
    /// a cutoff once the walk has an incumbent: the best objective of a node whose values are
    /// integral, less the default gap's slack, max(1e-6, 1e-4 max(1, |incumbent|)) (`Gap`,
    /// `TreeSearch.cutoff(for:)`; the step cutoff of integral objectives is not modelled). A
    /// node that stops at the cutoff or at the limit is not branched on. A measurement, not a
    /// theorem, counted as the walk counts.
    @Test func noNodeLPSolvedAsBranchAndBoundSolvesItEntersPhaseOne() async throws {
        var (nodes, notDualFeasible, entering, withPhaseOneIterations, installs) = (0, 0, 0, 0, 0)
        var (cutOff, limited, incumbents) = (0, 0, 0)
        var witness: String?
        for (number, (lp, integer)) in DualPhaseOneTests.branchingModels.enumerated() {
            let relaxed = lp.relaxed()
            var engine = try DualPhaseOneTests.engine(on: relaxed, Simplex(.dual, presolve: false))
            let limit = Swift.max(1_000, 10 * (relaxed.m + relaxed.n))
            var gate = WorkGate(deadline: .none)
            let root = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            #expect(root.status == .optimal, "\(root.status)")
            var open: [(basis: Basis, changes: [BoundChange], x: [Double], objective: Double)] = [(root.basis, [], root.x, root.objective)]
            var incumbent = Double.infinity
            var solved = 0
            while let node = open.popLast(), solved < 60 {
                guard let j = integer.first(where: { abs(node.x[$0] - node.x[$0].rounded()) > 1e-6 }) else {
                    if node.objective < incumbent {
                        incumbent = node.objective
                        incumbents += 1
                    }
                    continue
                }
                let cutoff: Double? =
                    incumbent < .infinity ? incumbent - Swift.max(1e-6, 1e-4 * Swift.max(1, Swift.abs(incumbent))) : nil
                let held = node.changes.first { $0.column == Int32(j) }
                let (lower, upper) = (held?.lower ?? lp.xl[j], held?.upper ?? lp.xu[j])
                for bounds in [(lower, node.x[j].rounded(.down)), (node.x[j].rounded(.up), upper)] where bounds.0 <= bounds.1 {
                    let changes = node.changes.filter { $0.column != Int32(j) } + [BoundChange(column: Int32(j), lower: bounds.0, upper: bounds.1)]
                    let start = WarmStart.incremental(parent: node.basis, changes: changes)
                    engine.prepare(start)
                    if !engine.hasFactor { try engine.refactorize() }
                    engine.computePrimals()
                    engine.computeDuals()
                    let flips = engine.restoreDualFeasibilityByFlipping()
                    if flips.flipped { engine.computePrimals() }
                    var enters = false
                    if flips.remaining > engine.tol.dualFeasibility {
                        notDualFeasible += 1
                        if engine.primalInfeasibility().max > 0 {
                            entering += 1
                            enters = true
                        }
                    }
                    let outcome = try await engine.run(method: .dual, warmStart: start, cutoff: cutoff, iterationLimit: limit, gate: &gate)
                    nodes += 1
                    solved += 1
                    installs += engine.artificialBoundInstalls
                    if outcome.phase1Iterations > 0 { withPhaseOneIterations += 1 }
                    if enters || outcome.phase1Iterations > 0, witness == nil {
                        witness = "model \(number), node \(solved), changes \(changes.map { ($0.column, $0.lower, $0.upper) }), \(outcome.status), phase 1 \(outcome.phase1Iterations)"
                    }
                    switch outcome.status {
                    case .optimal: open.append((outcome.basis, changes, outcome.x, outcome.objective))
                    case .cutoff: cutOff += 1
                    case .iterationLimit: limited += 1
                    default: break
                    }
                }
            }
        }
        let counts: Comment =
            "of \(nodes) node LPs: \(notDualFeasible) not dual feasible after the flips, \(entering) entering phase 1, \(withPhaseOneIterations) with phase-1 iterations, \(installs) installs; \(cutOff) at the cutoff, \(limited) at the limit, \(incumbents) incumbents; witness \(witness ?? "none")"
        #expect(nodes >= 1_000, counts)
        #expect(notDualFeasible == 0 && entering == 0 && withPhaseOneIterations == 0 && installs == 0, counts)
    }

    /// Finding 5 of the group's closing review, found sound as built since STB-05.7's fix
    /// cycle: after a phase 1 stopped by its budget, the fallback puts back the basis the start
    /// was entered with, and the ±1e6 install then moves only what is dual infeasible there.
    /// On `israel` (no presolve, no scaling) the driver's fallback is made from the engine's
    /// pieces in the driver's order (the start's flips, phase 1 to its budget of 316, the
    /// entry basis put back, factored, its values, reduced costs and flips); every nonbasic the
    /// install puts on an artificial ±1e6 bound has a reduced cost beyond the dual tolerance on
    /// the wrong side for the bound it sat on, and every such nonbasic is put on one (the
    /// reviewer counted 24 of 24). The run then goes on as the driver goes on and ends as the
    /// engine's own start ends: same status, iterations, basis and values.
    @Test func theFallbackMovesOnlyWhatIsDualInfeasible() async throws {
        let (lp, _) = try Self.israel()
        let strategy = Simplex(.dual, presolve: false, scaling: .none)
        let cap = 10_000
        var gate = WorkGate(deadline: .none)
        var real = try Self.engine(on: lp, strategy)
        let realStatus = try await real.runDualFromAnyStart(cutoff: nil, cap: cap, gate: &gate)

        var engine = try Self.engine(on: lp, strategy)
        if engine.restoreDualFeasibilityByFlipping().flipped { engine.computePrimals() }
        let entered: SimplexEngine.Answer = (
            status: engine.status, head: engine.head, pos: engine.pos, x: engine.x, y: engine.y, d: engine.d)
        let phaseOne = try await engine.runDualPhaseOne(
            iterationLimit: engine.iterations + SimplexEngine.phaseOneBudgetFactor * (lp.m + lp.n), gate: &gate)
        engine.reinstate(entered)
        engine.hasFactor = false
        try engine.refactorize()
        engine.computePrimals()
        engine.computeDuals()
        if engine.restoreDualFeasibilityByFlipping().flipped { engine.computePrimals() }
        let (before, d, tolerance) = (engine.status, engine.d, engine.tol.dualFeasibility)
        engine.installArtificialBounds()
        var (moved, infeasible, both) = (0, 0, 0)
        for j in 0..<engine.total where engine.pos[j] < 0 {
            let onArtificial =
                (engine.status[j] == .atLower && engine.trueLower[j] == -.infinity)
                || (engine.status[j] == .atUpper && engine.trueUpper[j] == .infinity)
            let wrongSide: Bool
            switch before[j] {
            case .atLower: wrongSide = d[j] < -tolerance
            case .atUpper: wrongSide = d[j] > tolerance
            case .free: wrongSide = abs(d[j]) > tolerance
            default: wrongSide = false
            }
            if onArtificial { moved += 1 }
            if wrongSide { infeasible += 1 }
            if onArtificial && wrongSide { both += 1 }
        }
        let boxed = try await engine.runDual(iterationLimit: cap, cutoff: nil, gate: &gate)
        engine.removeArtificialBounds()
        if !engine.hasFactor {
            try engine.refactorize()
            engine.computePrimals()
        }
        engine.computeDuals()
        let status = boxed == .optimal || boxed == .infeasible ? try await engine.runPrimal(iterationLimit: cap, gate: &gate) : boxed
        let record: Comment =
            "phase 1 \(phaseOne) after \(engine.phase1Iterations); moved \(moved), dual infeasible \(infeasible), both \(both); \(status) after \(engine.iterations), the start's own \(realStatus) after \(real.iterations)"
        #expect(phaseOne == .iterationLimit && moved == infeasible && both == moved && moved > 0, record)
        #expect(status == realStatus && status == .optimal && engine.iterations == real.iterations, record)
        #expect(engine.head == real.head && engine.x == real.x && real.artificialBoundInstalls == 1, record)
    }

    /// Finding 6 of the group's closing review: what follows phase 1 runs under the run's cap,
    /// not under phase 1's own limit. On each LP of the family, and on the unbounded LP of
    /// STB-05.4 whose phase 1 hands over to the primal method after 1 pivot, phase 1 alone
    /// makes p pivots and the start makes at least 2 more; with the hook at p + 1, so that
    /// phase 1's limit is passed by anything after it, the start ends as it ends without the
    /// hook: the same status (`.optimal`, or `.unbounded` after the hand-over) after the same
    /// iterations, with no install. Without this test only runs longer than phase 1's budget
    /// of m + n showed it (with a budget factor of 10 the hand-over's line survived every
    /// test, measured 2026-12-09).
    @Test func phaseTwoRunsUnderTheRunsCap() async throws {
        let plain = Simplex(.dual, presolve: false, scaling: .none)
        let cases: [(name: String, lp: CompiledLP, strategy: Simplex)] =
            DualPhaseOneTests.family.enumerated().map { ("family LP \($0.offset)", $0.element.instance.lp, DualPhaseOneTests.strategy(scaled: $0.element.scaled)) }
            + DualPhaseOneTests.unboundedThroughPhaseOne.enumerated().map { ("unbounded LP \($0.offset)", $0.element.lp, plain) }
        var gate = WorkGate(deadline: .none)
        var (shown, handedOver) = (0, 0)
        for (name, lp, strategy) in cases {
            var alone = try DualPhaseOneTests.engine(on: lp, strategy)
            if alone.restoreDualFeasibilityByFlipping().flipped { alone.computePrimals() }
            let ended = try await alone.runDualPhaseOne(iterationLimit: 10_000, gate: &gate)
            let pivots = alone.iterations
            var control = try DualPhaseOneTests.engine(on: lp, strategy)
            let expected = try await control.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
            guard ended != .iterationLimit, control.iterations >= pivots + 2 else { continue }
            var engine = try DualPhaseOneTests.engine(on: lp, strategy)
            engine.faults.phaseOneIterationLimit = pivots + 1
            let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
            let record: Comment =
                "\(name): phase 1 \(ended) after \(pivots); with the hook at \(pivots + 1) \(status) after \(engine.iterations), without \(expected) after \(control.iterations)"
            #expect(expected == (ended == .dualFeasible ? .optimal : .unbounded), record)
            #expect(status == expected && engine.iterations == control.iterations && engine.artificialBoundInstalls == 0, record)
            shown += 1
            if ended == .dualInfeasible { handedOver += 1 }
        }
        #expect(shown == 16 && handedOver == 1, "\(shown) shown, \(handedOver) of them after a hand-over")
    }

    /// The doc of `phaseOneBudgetFactor`, on the engine: which of the budget and the dual
    /// loop's stall perturbation ends a long phase 1 first. On `israel`'s subproblem under
    /// `.onStall` (no presolve, no scaling, from the all-logical basis after the start's flips)
    /// the dual method has perturbed nothing after 1,099 pivots and has after 1,100: the
    /// objective last grew at the check of pivot 100 (from −3,593 to −1), so the second stall
    /// rule fires 1,000 later. The first, which also asks for more than 0.3 of the basic
    /// variables on a bound, does not: at most 0.3 sit on one at pivot 1,000 (until the repair
    /// of `StallRuleTests` that alone kept it from firing there). Through the
    /// driver, with the hook in place of the budget: at 1,000 phase 1 ends before the
    /// perturbation and the run falls back; at 1,100 right after it, and the run falls back;
    /// at 1,400 the perturbed subproblem ends on its own after 1,238 pivots, as with no limit
    /// (1,325 until step SPX-01.1 made the ratio test's order of equal ratios explicit: the
    /// pivots of this run move, its status and its objective, −896,644.8218630463, do not;
    /// the whole run took 1,475 iterations and 16 factorizations, and takes 1,346 and 15).
    @Test func demonstration_onIsraelTheStallPerturbationComesAfterPivot1100() async throws {
        let (lp, _) = try Self.israel()
        let strategy = Simplex(.dual, perturbation: .onStall, presolve: false, scaling: .none)
        var gate = WorkGate(deadline: .none)
        var seen: [(pivots: Int, perturbed: Bool, degeneracy: Double)] = []
        for limit in [1_000, 1_099, 1_100] {
            var engine = try Self.engine(on: lp, strategy)
            if engine.restoreDualFeasibilityByFlipping().flipped { engine.computePrimals() }
            engine.installPhaseOneBounds()
            engine.computePrimals()
            let ended = try await engine.runDual(iterationLimit: limit, cutoff: nil, gate: &gate)
            #expect(ended == .iterationLimit && engine.iterations == limit, "\(limit): \(ended), \(engine.iterations)")
            seen.append((engine.iterations, engine.costsPerturbed, engine.degeneracyFraction()))
        }
        #expect(!seen[0].perturbed && seen[0].degeneracy <= 0.3 && !seen[1].perturbed && seen[2].perturbed, "\(seen)")

        var ends: [(counted: Int, installs: Int)] = []
        for hook in [1_000, 1_100, 1_400] {
            let run = try await DualPhaseOneTests.dualRun(lp, strategy, phaseOneIterationLimit: hook)
            #expect(run.analysis.status == .optimal, "hook \(hook): \(run.analysis.status)")
            ends.append((run.analysis.phase1Iterations, run.installs))
        }
        // Read again in step SPX-01.1 (2026-12-22): it was `ends[2] == (1_325, 0)`.
        #expect(ends[0] == (1_000, 1) && ends[1] == (1_100, 1) && ends[2] == (1_238, 0), "\(ends)")
    }

    /// Finding 7 of the group's closing review: a run's phase-1 iterations and the absence of
    /// the ±1e6 boxes do not show that dual phase 1 ran. Each of the two unbounded LPs that
    /// reach phase 1 (`DualPhaseOneTests.unboundedThroughPhaseOne`), solved by the primal
    /// method alone, which never enters dual phase 1, answers `.unbounded` with phase-1
    /// iterations, the primal method's own, and no install.
    @Test func demonstration_thePrimalMethodAloneShowsPhaseOneIterationsAndNoInstall() async throws {
        for (number, (lp, _)) in DualPhaseOneTests.unboundedThroughPhaseOne.enumerated() {
            var engine = try DualPhaseOneTests.engine(on: lp, Simplex(.primal, presolve: false, scaling: .none))
            var gate = WorkGate(deadline: .none)
            let outcome = try await engine.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            #expect(
                outcome.status == .unbounded && outcome.phase1Iterations > 0 && engine.artificialBoundInstalls == 0,
                "LP \(number): \(outcome.status), \(outcome.phase1Iterations), \(engine.artificialBoundInstalls)")
        }
    }
}
