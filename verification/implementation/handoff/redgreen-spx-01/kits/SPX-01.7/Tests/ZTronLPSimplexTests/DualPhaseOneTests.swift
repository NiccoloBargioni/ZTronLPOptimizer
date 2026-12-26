import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// Dual phase 1 by the boxed subproblem (specification v0.2 §4.5, group STB-05). The
// mathematics is proved in exact arithmetic in `verification/lean/DualPhaseOne.lean`; each
// test names the theorem it rests on.

@Suite struct DualPhaseOneTests {
    /// The box §4.5's table gives each kind of true bounds, in the order the model below
    /// uses: free, lower only, upper only, boxed, fixed.
    static let boxes: [(lower: Double, upper: Double)] = [(-1000, 1000), (0, 1), (-1, 0), (0, 0), (0, 0)]

    /// One column and one row of each kind, in that order: column j and the logical of row j
    /// (index 5 + j) are of kind j. No true bound is 0, 1 or −1, so no box is a true bound by
    /// coincidence. The matrix is unit upper triangular with small integers: the basis of the
    /// five structural columns is solved without rounding.
    static func fiveKinds(c: [Double]) -> CompiledLP {
        denseLP(
            c: c,
            rows: [[1, 1, 0, 0, 0], [0, 1, 2, 0, 0], [0, 0, 1, -1, 0], [0, 0, 0, 1, 1], [0, 0, 0, 0, 1]],
            rl: [-inf, 3, -inf, -2, 4], ru: [inf, inf, 7, 9, 4],
            xl: [-inf, 2, -inf, -4, 5], xu: [inf, inf, 3, 6, 5])
    }

    /// minimize −x + 2y with x − y ≤ 1 and x, y ≥ 0: the optimum is −1 at (1, 0), the
    /// all-logical basis has d = (−1, 2, 0) and is not dual feasible, and the minimum over the
    /// boxes is 0 (`finite_example_optimum`, `finite_example_slack_basis`,
    /// `finite_example_subproblem_minimum`).
    static func finiteExample() -> CompiledLP {
        denseLP(c: [-1, 2], rows: [[1, -1]], rl: [-inf], ru: [1])
    }

    /// An engine on `lp` as it is given (no presolve, no scaling), factored, with the values
    /// and the reduced costs of its basis: the all-logical one, or that of the structural
    /// columns (as many as rows), which leaves every logical nonbasic.
    static func engine(on lp: CompiledLP, structuralBasis: Bool = false) throws -> SimplexEngine {
        let strategy = Simplex(.dual, presolve: false, scaling: .none)
        let unscaled = Scaler.scale(lp, mode: .none)
        var engine = SimplexEngine(
            lp: unscaled, strategy: strategy, factorization: strategy.makeFactorization(rows: unscaled.m))
        if structuralBasis {
            let status = [BasisStatus](repeating: .basic, count: lp.n) + [BasisStatus](repeating: .atLower, count: lp.m)
            engine.loadBasis(Basis(status: status, basic: (0..<lp.n).map { Int32($0) }))
        }
        try engine.refactorize()
        engine.computePrimals()
        engine.computeDuals()
        return engine
    }

    /// The row's test (STB-05.1). On the all-logical basis the reduced costs are the costs: a
    /// free column with d = 3, a lower-only one with d = −2 and an upper-only one with d = 5
    /// are dual infeasibilities that no flip repairs, the largest of them 5. On the basis of
    /// the structural columns the reduced costs of the logicals are the row duals
    /// (3, −5, 15, 16, −17), and the largest is 15. On both, every column and every logical,
    /// basic or not, gets the box of the table, and nothing is left to flip
    /// (`placement_is_dual_feasible_in_the_box`).
    @Test func phaseOneBoxesFollowTheTable() throws {
        #expect(SimplexEngine.phase1FreeBox == 1000)
        for (structuralBasis, infeasibility) in [(false, 5.0), (true, 15.0)] {
            var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]), structuralBasis: structuralBasis)
            let before = engine.restoreDualFeasibilityByFlipping()
            #expect(abs(before.remaining - infeasibility) <= 1e-9 && !before.flipped, "\(before)")
            engine.installPhaseOneBounds()
            let flag = engine.phaseOneBounds
            #expect(flag)
            for kind in 0..<5 {
                for j in [kind, 5 + kind] {
                    let (lower, upper) = (engine.lower[j], engine.upper[j])
                    #expect(
                        lower == Self.boxes[kind].lower && upper == Self.boxes[kind].upper,
                        "structural basis \(structuralBasis), variable \(j): [\(lower), \(upper)]")
                }
            }
            let after = engine.restoreDualFeasibilityByFlipping()
            #expect(after.remaining == 0 && !after.flipped, "structural basis \(structuralBasis): \(after)")
        }
    }

    /// The placement rule of the row, for a nonbasic column and a nonbasic logical of each
    /// kind and each sign of d, 0 included: fixed at 0 on a [0, 0] box, else at the lower end
    /// of the box if d ≥ 0 and at the upper end if d < 0 (the `place` of the Lean file, which
    /// knows no tolerance: a d of −1e-9, inside the dual feasibility tolerance, is negative).
    /// The basic ones keep their status, the hash of the basis follows the statuses, and
    /// nothing is left to flip (`placement_is_dual_feasible_in_the_box`).
    @Test func aNonbasicIsPlacedByTheSignOfItsReducedCost() throws {
        let atLower: (status: [BasisStatus], x: [Double]) = ([.atLower, .atLower, .atLower, .fixed, .fixed], [-1000, 0, -1, 0, 0])
        let atUpper: (status: [BasisStatus], x: [Double]) = ([.atUpper, .atUpper, .atUpper, .fixed, .fixed], [1000, 1, 0, 0, 0])
        for (d, expected) in [(-3.0, atUpper), (-1e-9, atUpper), (0.0, atLower), (2.0, atLower)] {
            for logicals in [false, true] {
                var engine = try Self.engine(on: Self.fiveKinds(c: [0, 0, 0, 0, 0]), structuralBasis: logicals)
                let nonbasic = logicals ? 5 : 0
                for kind in 0..<5 { engine.d[nonbasic + kind] = d }
                engine.installPhaseOneBounds()
                let (status, x) = (engine.status, engine.x)
                let name = "d = \(d), \(logicals ? "logicals" : "columns")"
                #expect(Array(status[nonbasic..<nonbasic + 5]) == expected.status, "\(name): \(status)")
                #expect(Array(x[nonbasic..<nonbasic + 5]) == expected.x, "\(name): \(x)")
                #expect(status[(5 - nonbasic)..<(10 - nonbasic)].allSatisfy { $0 == .basic }, "\(name): \(status)")
                let hash = engine.basisHash
                engine.rebuildHash()
                #expect(engine.basisHash == hash, "\(name)")
                #expect(engine.restoreDualFeasibilityByFlipping().remaining == 0, "\(name)")
            }
        }
    }

    /// With every nonbasic placed by the rule, the objective of the basis's vertex is
    /// −Σ w·(true dual infeasibility), w = `phase1FreeBox` for a free variable and 1 for a
    /// one-sided one (`phase_one_objective_formula`): never positive, and negative on a basis
    /// that is not dual feasible for the true bounds (`phase_one_objective_nonpositive`,
    /// `phase_one_objective_zero_iff_dual_feasible`). On the all-logical basis that is
    /// −(1000·3 + 2 + 5); on the basis of the structural columns the row duals are
    /// (3, −5, 15, 16, −17) and it is −(1000·3 + 5 + 15).
    @Test func theObjectiveIsMinusTheWeightedDualInfeasibility() throws {
        for (structuralBasis, value) in [(false, -3007.0), (true, -3020.0)] {
            var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]), structuralBasis: structuralBasis)
            // The true dual infeasibilities, from the reduced costs the engine holds: |d| for
            // a free variable, max(−d, 0) for a lower-only and max(d, 0) for an upper-only one.
            var weighted = 0.0
            for j in 0..<10 {
                let d = engine.d[j]
                weighted += [1000 * abs(d), max(-d, 0), max(d, 0), 0, 0][j % 5]
            }
            #expect(abs(weighted + value) <= 1e-9, "structural basis \(structuralBasis): \(weighted)")
            engine.installPhaseOneBounds()
            engine.computePrimals()
            let objective = engine.objectiveValue()
            #expect(abs(objective - value) <= 1e-9, "structural basis \(structuralBasis): \(objective)")
        }
    }

    /// The table reads the true bounds. Working bounds that are not the true ones (as a
    /// perturbation or the ±1e6 boxes leave them) do not change a column's kind, and the
    /// bounds of a branch-and-bound node are true bounds: a lower-only column the node boxes
    /// gets [0, 0].
    @Test func theBoxIsChosenByTheTrueBounds() throws {
        var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]))
        engine.lower[0] = -1e6
        engine.upper[0] = 1e6
        engine.applyBoundChanges([BoundChange(column: 1, lower: 2, upper: 8)])
        engine.installPhaseOneBounds()
        let (lower, upper, status, x) = (engine.lower, engine.upper, engine.status, engine.x)
        #expect(lower[0] == -1000 && upper[0] == 1000, "[\(lower[0]), \(upper[0])]")
        #expect(lower[1] == 0 && upper[1] == 0 && status[1] == .fixed && x[1] == 0, "[\(lower[1]), \(upper[1])] \(status[1])")
    }

    // MARK: The flag (`phaseOneBounds`): boxes that a run leaves behind

    /// `restoreTrueData` takes the boxes off as it takes a perturbation and the ±1e6 boxes
    /// off: the working bounds are the true ones, every nonbasic value is inside them, and
    /// the flag is down.
    @Test func theTrueDataComesBackFromTheBoxes() throws {
        var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]))
        engine.installPhaseOneBounds()
        engine.restoreTrueData()
        let (flag, respected) = (engine.phaseOneBounds, engine.boundsRespected())
        #expect(!flag)
        #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper)
        #expect(respected)
        let hash = engine.basisHash
        engine.rebuildHash()
        #expect(engine.basisHash == hash)
    }

    /// A run that is stopped while the boxes are in place is concluded on the true bounds:
    /// the values it returns are inside the bounds of their columns, and the engine is left
    /// on the true bounds.
    @Test func aStoppedRunIsConcludedOnTheTrueBounds() throws {
        var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]))
        engine.installPhaseOneBounds()
        let outcome = engine.conclude(.stopped(.cancelled))
        let flag = engine.phaseOneBounds
        #expect(!flag)
        #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper)
        let x = outcome.x
        #expect(x[1] >= 2 && x[2] <= 3 && x[3] >= -4 && x[3] <= 6 && x[4] == 5, "\(x)")
    }

    /// An engine left with the boxes in place solves the true problem in its next run, as a
    /// branch-and-bound worker's engine must: −1 at (1, 0) (`finite_example_optimum`), and
    /// not the 0 at (0, 0) of the subproblem (`finite_example_subproblem_minimum`).
    @Test func theNextRunSolvesTheTrueProblem() async throws {
        var engine = try Self.engine(on: Self.finiteExample())
        engine.installPhaseOneBounds()
        let basis = engine.basis
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(method: .dual, warmStart: .basis(basis), cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(outcome.status == .optimal, "\(outcome.status)")
        #expect(abs(outcome.objective + 1) <= 1e-9 && abs(outcome.x[0] - 1) <= 1e-9 && abs(outcome.x[1]) <= 1e-9, "\(outcome.objective) at \(outcome.x)")
    }

    /// The dual method does not measure the objective of the subproblem against a cutoff,
    /// which is a value of the true problem's objective: under the boxes the first vertex has
    /// the objective −1, above a cutoff of −100, and the run goes on.
    @Test func aCutoffDoesNotEndARunUnderTheBoxes() async throws {
        var engine = try Self.engine(on: Self.finiteExample())
        engine.installPhaseOneBounds()
        var gate = WorkGate(deadline: .none)
        let status = try await engine.runDual(iterationLimit: 100, cutoff: -100, gate: &gate)
        #expect(status != .cutoff, "\(status)")
    }
}

// MARK: - Taking the boxes off (STB-05.2)

extension DualPhaseOneTests {
    /// The row's test (STB-05.2), on nonbasic columns and on nonbasic logicals of the five
    /// kinds. The first two cases are the nonbasics that sat at 0: a lower-only one (d ≥ 0), an
    /// upper-only one (d < 0), a boxed and a fixed one. The boxed one takes the bound the sign
    /// of d asks for, at lower for d = 0 and at upper for d = −1e-9
    /// (`removal_boxed_status_by_sign`). The third case is the others, placed away from 0 (free
    /// at 1000, lower-only at 1, upper-only at −1) on reduced costs that the pivots since then
    /// have brought to 0. In all three the objective of the subproblem is 0 at the removal, so
    /// the basis is dual feasible for the true bounds with nothing to flip
    /// (`removal_keeps_status_rule_unless_boxed`, `removal_boxed_status_by_sign`): a boxed one
    /// left on the bound nearest to 0 would need the flip
    /// (`removal_status_rule_boxed_counterexample`).
    @Test func removingRestoresTheTrueBounds() throws {
        let lp = Self.fiveKinds(c: [0, 0, 0, 0, 0])
        let (lower, upper) = (lp.xl + lp.rl, lp.xu + lp.ru)
        // By kind: the reduced costs at the install, those at the removal, the statuses after it.
        let cases: [(installed: [Double], removed: [Double], status: [BasisStatus])] = [
            ([0, 2, -3, 0, -3], [0, 2, -3, 0, -3], [.free, .atLower, .atUpper, .atLower, .fixed]),
            ([0, 0, -3, -1e-9, 2], [0, 0, -3, -1e-9, 2], [.free, .atLower, .atUpper, .atUpper, .fixed]),
            ([-3, -3, 2, -3, 2], [0, 0, 0, -3, 2], [.free, .atLower, .atUpper, .atUpper, .fixed]),
        ]
        for (number, example) in cases.enumerated() {
            for logicals in [false, true] {
                var engine = try Self.engine(on: lp, structuralBasis: logicals)
                let first = logicals ? 5 : 0
                for kind in 0..<5 { engine.d[first + kind] = example.installed[kind] }
                engine.installPhaseOneBounds()
                // Σ d·x over the nonbasics is the objective (`objective_is_reduced_cost_sum`).
                var objective = 0.0
                for kind in 0..<5 {
                    engine.d[first + kind] = example.removed[kind]
                    objective += example.removed[kind] * engine.x[first + kind]
                }
                engine.removePhaseOneBounds()
                let name = "case \(number), \(logicals ? "logicals" : "columns")"
                let (status, x, flag) = (engine.status, engine.x, engine.phaseOneBounds)
                #expect(objective == 0 && !flag, "\(name): objective \(objective), flag \(flag)")
                #expect(engine.lower == lower && engine.upper == upper, "\(name)")
                for kind in 0..<5 {
                    let j = first + kind
                    let expected = example.status[kind]
                    let value = expected == .atUpper ? upper[j] : (expected == .free ? 0 : lower[j])
                    #expect(status[j] == expected && x[j] == value, "\(name), kind \(kind): \(status[j]) at \(x[j])")
                }
                let hash = engine.basisHash
                engine.rebuildHash()
                #expect(engine.basisHash == hash, "\(name)")
                let flips = engine.restoreDualFeasibilityByFlipping()
                #expect(flips.remaining == 0 && !flips.flipped, "\(name): \(flips)")
            }
        }
    }

    /// The others when the objective of the subproblem is negative: on the costs
    /// (3, −2, 5, 1, −1) a free one sits at −1000 with d = 3, a lower-only one at 1 with d = −2,
    /// an upper-only one at −1 with d = 5 (on the structural basis the logicals: 3, −5, 15). The
    /// true bounds leave each a single status: free at 0, at its lower bound, at its upper
    /// bound, and the dual infeasibility it had before the boxes, the largest 5 (15), with
    /// nothing a flip repairs. Install and removal together give the start back: statuses,
    /// bounds, hash, and the basic values, which are recomputed.
    @Test func removingFromANegativeObjectiveGivesTheStartBack() throws {
        for (logicals, infeasibility) in [(false, 5.0), (true, 15.0)] {
            var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]), structuralBasis: logicals)
            let start = (status: engine.status, x: engine.x, lower: engine.lower, upper: engine.upper, hash: engine.basisHash)
            engine.installPhaseOneBounds()
            engine.computePrimals()
            let objective = engine.objectiveValue()
            engine.removePhaseOneBounds()
            let moved = zip(engine.x, start.x).map { abs($0 - $1) }.max() ?? .infinity
            #expect(objective < 0 && moved <= 1e-9, "logicals \(logicals): objective \(objective), moved \(moved)")
            #expect(engine.status == start.status && engine.basisHash == start.hash, "logicals \(logicals)")
            #expect(engine.lower == start.lower && engine.upper == start.upper, "logicals \(logicals)")
            let flips = engine.restoreDualFeasibilityByFlipping()
            #expect(abs(flips.remaining - infeasibility) <= 1e-9 && !flips.flipped, "logicals \(logicals): \(flips)")
        }
    }

    /// "Recompute x_B" needs the factorization of the basis. Without one the bounds, the
    /// statuses and the nonbasic values are restored all the same, and the basic values are
    /// left as they are: those of the vertex inside the boxes, stale, and not the result of a
    /// solve with factors that are not the basis's.
    @Test func withoutAFactorizationTheBasicValuesAreLeftAsTheyAre() throws {
        var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]))
        engine.installPhaseOneBounds()
        engine.computePrimals()
        engine.hasFactor = false
        let basic = Array(engine.x[5...])
        engine.removePhaseOneBounds()
        let (x, flag) = (engine.x, engine.phaseOneBounds)
        #expect(Array(x[5...]) == basic && basic == [-999, -1, -1, 0, 0] && !flag, "\(x), flag \(flag)")
        #expect(Array(x[..<5]) == [0, 2, 3, -4, 5], "\(x)")
        #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper)
    }

    /// Without the boxes in place the removal changes nothing: a boxed column at its lower
    /// bound with d = −3 stays there (the flip is the dual method's to make).
    @Test func removingWithoutTheBoxesChangesNothing() throws {
        var engine = try Self.engine(on: Self.fiveKinds(c: [0, 0, 0, -3, 0]))
        let start = (status: engine.status, x: engine.x)
        engine.removePhaseOneBounds()
        #expect(engine.status == start.status && engine.x == start.x)
    }
}

// MARK: - The run of the subproblem (STB-05.3)

import ZTronLPTestSupport

/// A dense LU basis that refuses its first update, as a factorization refuses a pivot it
/// finds too small: the engine is then left with a basis that has no factors.
private struct RefusingBasis: BasisFactorization {
    var inner = DenseLUBasis()
    var refused = false

    mutating func refactor(basic: [Int32], lp: CompiledLP) throws(NumericalError) { try inner.refactor(basic: basic, lp: lp) }
    func ftran(_ rhs: inout [Double]) { inner.ftran(&rhs) }
    func btran(_ rhs: inout [Double]) { inner.btran(&rhs) }
    mutating func update(alpha: [Double], leaving r: Int) throws(NumericalError) {
        guard refused else {
            refused = true
            throw NumericalError.unstableUpdate(pivot: 0)
        }
        try inner.update(alpha: alpha, leaving: r)
    }
    var updatesSinceRefactor: Int { inner.updatesSinceRefactor }
    var needsRefactor: Bool { inner.needsRefactor }
    func conditionEstimate() -> Double? { inner.conditionEstimate() }
}

extension DualPhaseOneTests {
    /// The row's family: 20 LPs with a known finite optimum (`InstanceGenerator.constructedOptimum`,
    /// seeds 500 to 520 without 517, whose LP has no free column), free columns among
    /// one-sided and boxed ones, every fourth with ranged rows. Every second one has its rows
    /// and columns spread over four decades and is run on an engine that scales.
    static let family: [(scaled: Bool, instance: ConstructedInstance)] = (0...20).filter { $0 != 17 }.map { k in
        var options = ConstructedOptions()
        options.freeColumns = true
        options.density = 0.3
        options.rangeRows = k % 4 == 3
        options.scaleSpread = k % 2 == 1 ? 2 : 0
        let instance = InstanceGenerator.constructedOptimum(
            rows: 6 + k % 5, columns: 10 + k % 7, seed: UInt64(500 + k), options: options)
        return (k % 2 == 1, instance)
    }

    /// The dual method without presolve, with the default scaling or none.
    static func strategy(scaled: Bool) -> Simplex {
        scaled ? Simplex(.dual, presolve: false) : Simplex(.dual, presolve: false, scaling: .none)
    }

    /// An engine on `lp`, scaled as `strategy` asks, on the all-logical basis, factored, with
    /// the values and the reduced costs of that basis.
    static func engine(
        on lp: CompiledLP, _ strategy: Simplex, factorization: (any BasisFactorization)? = nil
    ) throws -> SimplexEngine {
        let working = Scaler.scale(lp, mode: strategy.scaling)
        var engine = SimplexEngine(
            lp: working, strategy: strategy, factorization: factorization ?? strategy.makeFactorization(rows: working.m))
        try engine.refactorize()
        engine.computePrimals()
        engine.computeDuals()
        return engine
    }

    /// The dual method on the subproblem of `lp` from the all-logical basis, stopped after
    /// every pivot by the iteration limit of `runDual`, which is the only seam: how it ended,
    /// and the largest magnitude among the values of every vertex it passed (in the engine's
    /// space), among the nonbasic ones, and at the last vertex. Each call of `runDual`
    /// recomputes the values and the reduced costs, so this is a run of the subproblem and
    /// not, pivot for pivot, the one inside `runDualPhaseOne`.
    static func steppedSubproblem(
        of lp: CompiledLP, _ strategy: Simplex
    ) async throws -> (ended: SimplexOutcome.Status, largest: Double, nonbasic: Double, last: Double) {
        var engine = try engine(on: lp, strategy)
        _ = engine.restoreDualFeasibilityByFlipping()
        engine.installPhaseOneBounds()
        engine.computePrimals()
        var gate = WorkGate(deadline: .none)
        var (largest, nonbasic, last) = (0.0, 0.0, 0.0)
        var ended = SimplexOutcome.Status.iterationLimit
        while true {
            last = 0
            for j in 0..<engine.total {
                last = max(last, abs(engine.x[j]))
                if engine.pos[j] < 0 { nonbasic = max(nonbasic, abs(engine.x[j])) }
            }
            largest = max(largest, last)
            guard ended == .iterationLimit else { break }
            ended = try await engine.runDual(iterationLimit: engine.iterations + 1, cutoff: nil, gate: &gate)
        }
        return (ended, largest, nonbasic, last)
    }

    /// The row's test (STB-05.3). Each LP of the family has a free and a lower-only column and
    /// an all-logical basis that no flip makes dual feasible. Phase 1 ends `.dualFeasible`
    /// after at least one iteration, all of them counted, with the boxes off and the true
    /// costs in place, and the basis is dual feasible on a fresh factorization.
    ///
    /// Of the row's "no value above 1,000 during the run" this test holds what is proved: a
    /// nonbasic value is at most 1,000 at every vertex
    /// (`nonbasic_values_are_bounded_by_the_free_box`), and so is every value at the
    /// subproblem's optimum, which lies inside the boxes (`box_feasible_values_are_bounded`).
    /// A basic value on the way is not (`values_are_bounded_by_the_free_box_false`):
    /// `PhaseOneValuesFindingTests` has the row's sentence.
    @Test func aFiniteLPGetsADualFeasibleBasis() async throws {
        #expect(Self.family.count == 20 && Self.family.contains { $0.scaled })
        for (number, member) in Self.family.enumerated() {
            let lp = member.instance.lp
            let strategy = Self.strategy(scaled: member.scaled)
            var engine = try Self.engine(on: lp, strategy)
            let free = (0..<lp.n).contains { lp.xl[$0] == -inf && lp.xu[$0] == inf }
            let lowerOnly = (0..<lp.n).contains { lp.xl[$0] > -inf && lp.xu[$0] == inf }
            let before = engine.restoreDualFeasibilityByFlipping()
            #expect(free && lowerOnly && before.remaining > 1e-7, "LP \(number): \(before)")
            var gate = WorkGate(deadline: .none)
            let result = try await engine.runDualPhaseOne(iterationLimit: 10_000, gate: &gate)
            let (counted, iterations, flag) = (engine.phase1Iterations, engine.iterations, engine.phaseOneBounds)
            #expect(result == .dualFeasible && counted > 0 && counted == iterations, "LP \(number): \(result), \(counted) of \(iterations)")
            #expect(!flag && engine.lower == engine.trueLower && engine.upper == engine.trueUpper, "LP \(number)")
            #expect(engine.cost == engine.trueCost, "LP \(number)")
            try engine.refactorize()
            engine.computeDuals()
            let infeasibility = engine.dualInfeasibility()
            #expect(infeasibility <= 1e-7, "LP \(number): \(infeasibility)")

            let stepped = try await Self.steppedSubproblem(of: lp, strategy)
            #expect(stepped.ended == .optimal, "LP \(number): \(stepped.ended)")
            #expect(stepped.nonbasic <= 1000 && stepped.last <= 1000 + 1e-6, "LP \(number): \(stepped)")
        }
    }

    /// The iteration limit, reached right after a pivot whose update the factorization
    /// refused: `runDual` returns with the new basis and no factors of it. The result is the
    /// limit itself, the pivot is counted, the boxes are off, and the basis is factored: the
    /// reduced costs and the values are those a fresh factorization gives, not what the old
    /// factors make of the new basis.
    @Test func phaseOneRecomputesDualsOnAFactoredBasis() async throws {
        let strategy = Simplex(.dual, presolve: false, scaling: .none)
        var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]), strategy, factorization: RefusingBasis())
        var gate = WorkGate(deadline: .none)
        let result = try await engine.runDualPhaseOne(iterationLimit: 1, gate: &gate)
        let (d, x, counted, flag, factored) = (engine.d, engine.x, engine.phase1Iterations, engine.phaseOneBounds, engine.hasFactor)
        #expect(result == .iterationLimit && counted == 1 && !flag && factored, "\(result), \(counted), \(flag), \(factored)")
        #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper)
        try engine.refactorize()
        engine.computePrimals()
        engine.computeDuals()
        let moved = zip(d + x, engine.d + engine.x).map { abs($0 - $1) }.max() ?? .infinity
        #expect(moved <= 1e-9, "\(moved)")
    }

    /// An end that is not a verdict. minimize −y with 1e4·x + 5e-7·y ≤ 1, 0 ≤ x ≤ 1, y ≥ 0 has
    /// the optimum −2e6. Under the boxes y sits at 1 and the row at 5e-7, above its box by
    /// more than the tolerance, and the one entry that could repair it is too small beside
    /// 1e4 for a pivot: `runDual` says "infeasible" of a subproblem that has the point 0, and
    /// leaves a ray. Phase 1 reads the basis it ended on, which is not dual feasible, and
    /// drops the ray.
    @Test func anInfeasibleSubproblemIsNotAVerdict() async throws {
        let lp = denseLP(c: [0, -1], rows: [[1e4, 5e-7]], rl: [-inf], ru: [1], xl: [0, 0], xu: [1, inf])
        var gate = WorkGate(deadline: .none)
        var control = try Self.engine(on: lp)
        control.installPhaseOneBounds()
        let ended = try await control.runDual(iterationLimit: 100, cutoff: nil, gate: &gate)
        let ray = control.lastDualRay
        #expect(ended == .infeasible && ray != nil, "\(ended)")

        var engine = try Self.engine(on: lp)
        let result = try await engine.runDualPhaseOne(iterationLimit: 100, gate: &gate)
        let (left, flag) = (engine.lastDualRay, engine.phaseOneBounds)
        #expect(result == .dualInfeasible && left == nil && !flag, "\(result)")
        #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper)
    }

    /// A stop signal and a failure inside the run are thrown on with the boxes in place, and
    /// the run's conclusion takes them off (STB-05.1). The failure is three failed residual
    /// checks, planted to come after the first pivot, which is counted.
    @Test func aThrowLeavesTheBoxesToTheConclusion() async throws {
        for failure in [false, true] {
            var engine = try Self.engine(on: Self.finiteExample())
            var gate = WorkGate(deadline: .none)
            if failure {
                // Until step SPX-01.7 (2026-12-22) the line here was
                // `engine.iterationsSinceResidualCheck = 49`: it made the check that came every
                // 50 iterations come after the first pivot. The dual loop has not read that
                // count since SPX-01.6 and the count is gone with SPX-01.7. The three failures
                // are taken by the first check the run makes, which on this model comes after
                // its first pivot too: the expectation below is as it was.
                engine.faults.failingResidualChecks = 3
            } else {
                let flag = StopFlag()
                flag.set()
                gate.stopFlag = flag
            }
            var thrown: (any Error)? = nil
            do { _ = try await engine.runDualPhaseOne(iterationLimit: 100, gate: &gate) } catch { thrown = error }
            let (flag, counted) = (engine.phaseOneBounds, engine.phase1Iterations)
            #expect(failure ? thrown is EngineFailure : thrown as? StopSignal == .cancelled, "\(String(describing: thrown))")
            #expect(flag && counted == (failure ? 1 : 0), "failure \(failure): \(flag), \(counted)")
            _ = engine.conclude(failure ? .numericalFailure("planted") : .stopped(.cancelled))
            let after = engine.phaseOneBounds
            #expect(!after && engine.lower == engine.trueLower && engine.upper == engine.trueUpper, "failure \(failure)")
        }
    }

    /// The verdict is taken on the true costs, after a perturbation made inside the run (as a
    /// stall under `.onStall` makes one; here `faults.costPerturbationAfter` makes it after the
    /// run's first pivot, the control shows it). The model is the finite example with a free
    /// column f of cost 0 and no entries: its true reduced cost is 0, the perturbation gives it
    /// 5e-7 to 1e-6, beyond the tolerance 1e-7, and a free column cannot be flipped. After the
    /// run the true costs come back, the reduced costs are those of the true costs,
    /// d = (0, 1, 0, −1), and the result is `.dualFeasible`; measured on the perturbed costs it
    /// would be `.dualInfeasible`.
    @Test func theVerdictIsTakenOnTheTrueCosts() async throws {
        let lp = denseLP(c: [-1, 2, 0], rows: [[1, -1, 0]], rl: [-inf], ru: [1], xl: [0, 0, -inf], xu: [inf, inf, inf])
        var gate = WorkGate(deadline: .none)
        var control = try Self.engine(on: lp)
        control.faults.costPerturbationAfter = 1
        control.installPhaseOneBounds()
        let ended = try await control.runDual(iterationLimit: 100, cutoff: nil, gate: &gate)
        let (perturbed, free) = (control.costsPerturbed, control.d[2])
        #expect(ended == .optimal && perturbed && free > 1e-7, "\(ended), perturbed \(perturbed), d_f \(free)")

        var engine = try Self.engine(on: lp)
        engine.faults.costPerturbationAfter = 1
        let result = try await engine.runDualPhaseOne(iterationLimit: 100, gate: &gate)
        let (after, d, iterations) = (engine.costsPerturbed, engine.d, engine.iterations)
        #expect(result == .dualFeasible && iterations == 1 && !after && engine.cost == engine.trueCost, "\(result) after \(iterations)")
        #expect(d == [0, 1, 0, -1], "\(d)")
    }

    /// `Simplex.Perturbation.always` perturbs the costs at the start of a dual run, and not
    /// at the start of the run under the boxes.
    @Test func theSubproblemIsNotPerturbedAtItsStart() async throws {
        let strategy = Simplex(.dual, perturbation: .always, presolve: false, scaling: .none)
        var gate = WorkGate(deadline: .none)
        var control = try Self.engine(on: Self.finiteExample(), strategy)
        _ = try await control.runDual(iterationLimit: 0, cutoff: nil, gate: &gate)
        let perturbed = control.costsPerturbed
        #expect(perturbed)

        var engine = try Self.engine(on: Self.finiteExample(), strategy)
        engine.installPhaseOneBounds()
        _ = try await engine.runDual(iterationLimit: 1, cutoff: nil, gate: &gate)
        let under = engine.costsPerturbed
        #expect(!under && engine.cost == engine.trueCost)
    }
}

// MARK: - A primal-unbounded LP (STB-05.4)

extension DualPhaseOneTests {
    /// The row's model, minimize −x with x − y ≤ 1 and x, y ≥ 0: unbounded along (1, 1), with
    /// no dual feasible multipliers (`spec_example_unbounded`, `spec_example_no_dual_feasible`).
    /// With `yUnit` 16 it is the same model with y counted in sixteenths, x − 16·y ≤ 1, for an
    /// engine that scales.
    static func unboundedExample(yUnit: Double = 1) -> CompiledLP {
        denseLP(c: [-1, 0], rows: [[1, -yUnit]], rl: [-inf], ru: [1])
    }

    /// The model as it is on an engine that does not scale, and in sixteenths on one that does.
    static let unboundedCases: [(lp: CompiledLP, scaled: Bool)] = [(unboundedExample(), false), (unboundedExample(yUnit: 16), true)]

    /// The row's test (STB-05.4): phase 1 returns `.dualInfeasible`, and the working bounds
    /// are the true ones again, which are the problem's.
    @Test func anUnboundedLPIsDualInfeasible() async throws {
        for (lp, scaled) in Self.unboundedCases {
            var engine = try Self.engine(on: lp, Self.strategy(scaled: scaled))
            var gate = WorkGate(deadline: .none)
            let result = try await engine.runDualPhaseOne(iterationLimit: 100, gate: &gate)
            let flag = engine.phaseOneBounds
            #expect(result == .dualInfeasible && !flag, "scaled \(scaled): \(result)")
            #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper, "scaled \(scaled)")
            #expect(engine.lower == engine.lp.xl + engine.lp.rl && engine.upper == engine.lp.xu + engine.lp.ru, "scaled \(scaled)")
        }
    }

    /// What the result rests on: the subproblem solved to optimality. The dual method under
    /// the boxes ends "optimal" on a point inside every box with a negative objective, which
    /// is what refutes dual feasibility for the true bounds
    /// (`negative_value_refutes_dual_feasibility`); on the row's model it is the point
    /// (1, 1, 0) with the objective −1 (`spec_example_subproblem_minimum`). The run inside
    /// `runDualPhaseOne` makes as many pivots from the same start; that it ends where this run
    /// ends is `PhaseOneRunTests.theFunctionHandsOnWhereTheSubproblemsRunEnded`.
    @Test func theResultRestsOnTheSubproblemsOptimum() async throws {
        for (lp, scaled) in Self.unboundedCases {
            var gate = WorkGate(deadline: .none)
            var subproblem = try Self.engine(on: lp, Self.strategy(scaled: scaled))
            subproblem.installPhaseOneBounds()
            let ended = try await subproblem.runDual(iterationLimit: 100, cutoff: nil, gate: &gate)
            let (x, objective, pivots) = (subproblem.x, subproblem.objectiveValue(), subproblem.iterations)
            let (lower, upper) = (subproblem.lower, subproblem.upper)
            let inside = (0..<3).allSatisfy { x[$0] >= lower[$0] - 1e-9 && x[$0] <= upper[$0] + 1e-9 }
            #expect(ended == .optimal && inside && objective < 0, "scaled \(scaled): \(ended), \(x), \(objective)")
            if !scaled {
                let distance = zip(x, [1, 1, 0]).map { abs($0 - $1) }.max() ?? .infinity
                #expect(distance <= 1e-9 && abs(objective + 1) <= 1e-9, "\(x), \(objective)")
            }

            var engine = try Self.engine(on: lp, Self.strategy(scaled: scaled))
            _ = try await engine.runDualPhaseOne(iterationLimit: 100, gate: &gate)
            let counted = engine.phase1Iterations
            #expect(counted == pivots && pivots > 0, "scaled \(scaled): \(counted), \(pivots)")
        }
    }

    /// The basis phase 1 hands on is the one the subproblem ended on, with y basic, and the
    /// primal method decides from it: unbounded, with a ray that passes the engine's own
    /// check on the problem as given (`unboundedIsVerified`), as `improving_recession_direction`
    /// says there is. Only the engine's pieces are called; nothing is wired.
    @Test func thePrimalMethodDecidesFromTheBasisHandedOn() async throws {
        for (lp, scaled) in Self.unboundedCases {
            var engine = try Self.engine(on: lp, Self.strategy(scaled: scaled))
            engine.given = lp
            var gate = WorkGate(deadline: .none)
            let result = try await engine.runDualPhaseOne(iterationLimit: 100, gate: &gate)
            let basis = engine.head
            #expect(result == .dualInfeasible && basis == [1], "scaled \(scaled): \(result), \(basis)")
            let decided = try await engine.runPrimal(iterationLimit: 100, gate: &gate)
            let outcome = engine.makeOutcome(.unbounded, dualFeasible: false, primalFeasible: true)
            let verified = engine.unboundedIsVerified(outcome)
            #expect(decided == .unbounded && verified, "scaled \(scaled): \(decided), ray \(String(describing: outcome.primalRay))")
        }
    }
}

// MARK: - Phase 1 in the dual method's start (STB-05.5)

extension DualPhaseOneTests {
    /// Two unbounded LPs whose all-logical basis reaches phase 1: it is not primal feasible
    /// and, with d_x = −1 on a column without an upper bound, not dual feasible after the
    /// flips. (The row's own model is primal feasible at the origin and does not.) Both are
    /// minimize −x with x − y ≤ 1 and x, y ≥ 0, unbounded along (1, 1), with one row more
    /// that the origin misses. With x + y ≥ 1 the subproblem's optimum is (1/2, 1/2) and the
    /// basis phase 1 hands on is primal feasible. With a third column z ≥ 0 and the row
    /// z ≥ 1 the subproblem is the row's own, and the basis handed on is primal infeasible.
    static let unboundedThroughPhaseOne: [(lp: CompiledLP, handsOnAFeasibleBasis: Bool)] = [
        (denseLP(c: [-1, 0], rows: [[1, -1], [1, 1]], rl: [-inf, 1], ru: [1, inf]), true),
        (denseLP(c: [-1, 0, 0], rows: [[1, -1, 0], [0, 0, 1]], rl: [-inf, 1], ru: [1, inf]), false),
    ]

    /// One run of the dual method on `lp` prepared as `Simplex.solve` prepares it for
    /// `strategy` (relaxed, presolved if the strategy asks, scaled, the problem before
    /// scaling handed over), from the all-logical basis: the public record of the run, and
    /// the engine's count of ±1e6 installs, which no public record carries.
    static func dualRun(
        _ lp: CompiledLP, _ strategy: Simplex
    ) async throws -> (analysis: SimplexAnalysis, installs: Int) {
        let original = lp.relaxed()
        let pre = Presolve.run(original, tolerances: strategy.tolerances, mode: strategy.presolve ? .full : .off)
        #expect(pre.outcome == .reduced, "presolve left nothing to run: \(pre.outcome)")
        let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling)
        var engine = SimplexEngine(
            lp: scaled, strategy: strategy, factorization: strategy.makeFactorization(rows: scaled.m))
        engine.given = pre.reduced
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let analysis = Simplex.postsolved(outcome, presolve: pre, original: original, seconds: 0, warnings: [])
        return (analysis, engine.artificialBoundInstalls)
    }

    /// The row's test (STB-05.5). On the family of STB-05.3 the dual method reaches each
    /// optimum to 1e-9 and installs the ±1e6 boxes in no run, as `Simplex(.dual)` and without
    /// presolve, which leaves the family's free columns and its all-logical start as they
    /// are. The count is the engine's, so each run is made on an engine prepared as
    /// `Simplex.solve` prepares it (`dualRun`). The LP of STB-05.4 answers `.unbounded`.
    @Test func phaseOneReplacesTheBigBoxes() async throws {
        for strategy in [Simplex(.dual), Simplex(.dual, presolve: false)] {
            for (number, member) in Self.family.enumerated() {
                let run = try await Self.dualRun(member.instance.lp, strategy)
                let optimum = member.instance.objective
                let objective = run.analysis.objectiveValue ?? .infinity
                let name = "LP \(number), presolve \(strategy.presolve)"
                #expect(run.analysis.status == .optimal, "\(name): \(run.analysis.status)")
                #expect(abs(objective - optimum) <= 1e-9 * (1 + abs(optimum)), "\(name): \(objective), optimum \(optimum)")
                #expect(run.installs == 0, "\(name): \(run.installs)")
            }
        }
        let unbounded = try await Simplex(.dual).solve(Self.unboundedExample())
        #expect(unbounded.status == .unbounded, "\(unbounded.status)")
    }

    /// The hand-over, on the two unbounded LPs whose all-logical basis reaches phase 1:
    /// phase 1 says `.dualInfeasible`, the run goes on with the primal method, from a basis
    /// that is primal feasible on the one and not on the other, and answers `.unbounded` with
    /// a ray that passes the check on the model. That the start enters phase 1 is what the
    /// first half shows: the all-logical basis is neither dual feasible after the flips nor
    /// primal feasible, which is the start's condition for phase 1. The public run's phase-1
    /// iterations and the absence of the ±1e6 boxes do not show it on their own:
    /// `phase1Iterations` counts the primal method's own phase 1 as well, and both models
    /// start primal infeasible, so a run sent straight to the primal method shows the same
    /// two numbers (review of group STB-05, finding 7;
    /// `demonstration_thePrimalMethodAloneShowsPhaseOneIterationsAndNoInstall`).
    @Test func anUnboundedLPGoesThroughPhaseOneToThePrimalMethod() async throws {
        for (lp, handsOnAFeasibleBasis) in Self.unboundedThroughPhaseOne {
            var start = try Self.engine(on: lp)
            let flips = start.restoreDualFeasibilityByFlipping()
            let infeasibility = start.primalInfeasibility().max
            #expect(flips.remaining > 1e-7 && infeasibility > 0, "\(flips), \(infeasibility)")
            var gate = WorkGate(deadline: .none)
            let result = try await start.runDualPhaseOne(iterationLimit: 100, gate: &gate)
            let handedOn = start.primalInfeasibility().max
            #expect(result == .dualInfeasible && (handedOn == 0) == handsOnAFeasibleBasis, "\(result), \(handedOn)")

            let run = try await Self.dualRun(lp, Simplex(.dual, presolve: false))
            let (ray, counted) = (run.analysis.primalRay ?? [], run.analysis.phase1Iterations)
            #expect(run.analysis.status == .unbounded && run.installs == 0 && counted > 0, "\(run.analysis.status), \(run.installs), \(counted)")
            #expect(lp.rayCheck(ray) == nil, "\(ray)")
        }
    }

    /// From a basis phase 1 leaves dual feasible the dual method goes on with the run's
    /// cutoff: a cutoff under the optimum ends the run as `.cutoff`. (Through the ±1e6 boxes
    /// the run went on with the primal method, which knows no cutoff.)
    @Test func theDualMethodGoesOnWithTheRunsCutoff() async throws {
        for (number, member) in Self.family.enumerated() {
            var engine = try Self.engine(on: member.instance.lp, Self.strategy(scaled: member.scaled))
            let reaches = engine.primalInfeasibility().max > 0
            var gate = WorkGate(deadline: .none)
            let outcome = try await engine.run(
                method: .dual, warmStart: .none, cutoff: member.instance.objective - 1, iterationLimit: nil, gate: &gate)
            #expect(reaches && outcome.status == .cutoff, "LP \(number): reaches phase 1 \(reaches), \(outcome.status)")
        }
    }

    /// The cap is the run's own: it is compared with the run's count of iterations, not
    /// counted from the call. With 7 iterations behind it and a cap of 8, phase 1 makes one
    /// pivot and the start ends at the limit. Nothing falls back and no warning says so: with
    /// the cap spent the ±1e6 boxes could not make a pivot. What is returned is the state
    /// phase 1 left: the true bounds, the values of the basis (every row's activity is its
    /// logical's value) and its reduced costs, as a fresh factorization gives them. A hook
    /// that leaves the subproblem more than the cap does changes nothing: the smaller of the
    /// two is the limit.
    @Test func aSpentCapDoesNotFallBack() async throws {
        for hook in [nil, 1, 5] {
            let member = Self.family[0]
            var engine = try Self.engine(on: member.instance.lp, Self.strategy(scaled: member.scaled))
            engine.faults.phaseOneIterationLimit = hook
            var gate = WorkGate(deadline: .none)
            engine.iterations = 7
            let capped = try await engine.runDualFromAnyStart(cutoff: nil, cap: 8, gate: &gate)
            let (installs, total, counted, warnings) = (engine.artificialBoundInstalls, engine.iterations, engine.phase1Iterations, engine.warnings)
            let name = "hook \(String(describing: hook))"
            #expect(capped == .iterationLimit && total == 8 && counted == 1, "\(name): \(capped), \(total), \(counted)")
            #expect(installs == 0 && warnings.isEmpty, "\(name): \(installs), \(warnings)")
            #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper, "\(name)")
            let (x, d, n, m) = (engine.x, engine.d, engine.n, engine.m)
            let activity = engine.lp.a.multiply(Array(x[..<n]))
            let residual = (0..<m).map { abs(activity[$0] - x[n + $0]) }.max() ?? .infinity
            try engine.refactorize()
            engine.computeDuals()
            let drift = zip(d, engine.d).map { abs($0 - $1) }.max() ?? .infinity
            #expect(residual <= 1e-9 && drift <= 1e-9, "\(name): \(residual), \(drift)")
        }
    }

    /// Phase 1 is called on the true bounds. A perturbation of the bounds that an earlier
    /// pass left behind is taken off before the boxes go on: without that the boxes would
    /// replace the perturbed bounds, the removal would bring the true ones back, and the
    /// flag would still be up.
    @Test func aBoundPerturbationIsTakenOffBeforePhaseOne() async throws {
        let member = Self.family[0]
        var engine = try Self.engine(on: member.instance.lp, Self.strategy(scaled: member.scaled))
        engine.perturbBounds()
        var gate = WorkGate(deadline: .none)
        let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
        let (perturbed, counted, installs) = (engine.boundsPerturbed, engine.phase1Iterations, engine.artificialBoundInstalls)
        #expect(status == .optimal && !perturbed && counted > 0 && installs == 0, "\(status), \(perturbed), \(counted), \(installs)")
        #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper)
    }
}

// MARK: - The fallback at phase 1's iteration limit (STB-05.6)

extension DualPhaseOneTests {
    /// The row's words.
    static var fallbackWarning: String { "dual phase 1 hit its iteration limit; continuing with artificial bounds" }

    /// `dualRun` with the hook `phaseOneIterationLimit` set: the public record, the engine's
    /// count of ±1e6 installs, and whether the run left a box behind (either flag up, or a
    /// working bound that is not the true one).
    static func dualRun(
        _ lp: CompiledLP, _ strategy: Simplex, phaseOneIterationLimit: Int?
    ) async throws -> (analysis: SimplexAnalysis, installs: Int, leftABox: Bool) {
        let original = lp.relaxed()
        let pre = Presolve.run(original, tolerances: strategy.tolerances, mode: strategy.presolve ? .full : .off)
        #expect(pre.outcome == .reduced, "presolve left nothing to run: \(pre.outcome)")
        let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling)
        var engine = SimplexEngine(
            lp: scaled, strategy: strategy, factorization: strategy.makeFactorization(rows: scaled.m))
        engine.given = pre.reduced
        engine.faults.phaseOneIterationLimit = phaseOneIterationLimit
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let analysis = Simplex.postsolved(outcome, presolve: pre, original: original, seconds: 0, warnings: [])
        let leftABox =
            engine.phaseOneBounds || engine.artificialBounds || engine.lower != engine.trueLower || engine.upper != engine.trueUpper
        return (analysis, engine.artificialBoundInstalls, leftABox)
    }

    /// The row's test (STB-05.6). With the hook at 0 phase 1 gives up before its first pivot,
    /// and with it at 1 after one, both with iterations left: the ±1e6 boxes take over. On the
    /// family, as `Simplex(.dual)` and without presolve, each run reaches its optimum to 1e-9,
    /// carries the warning once and installs the boxes once, and leaves no box behind: both
    /// flags down, the true bounds in place.
    @Test func theFallbackStillSolves() async throws {
        for strategy in [Simplex(.dual), Simplex(.dual, presolve: false)] {
            for hook in [0, 1] {
                for (number, member) in Self.family.enumerated() {
                    let run = try await Self.dualRun(member.instance.lp, strategy, phaseOneIterationLimit: hook)
                    let optimum = member.instance.objective
                    let objective = run.analysis.objectiveValue ?? .infinity
                    let warned = run.analysis.warnings.filter { $0 == Self.fallbackWarning }.count
                    let name = "LP \(number), presolve \(strategy.presolve), hook \(hook)"
                    #expect(run.analysis.status == .optimal, "\(name): \(run.analysis.status)")
                    #expect(abs(objective - optimum) <= 1e-9 * (1 + abs(optimum)), "\(name): \(objective), optimum \(optimum)")
                    #expect(warned == 1 && run.installs == 1 && !run.leftABox, "\(name): \(warned), \(run.installs), \(run.leftABox)")
                }
            }
        }
    }

    /// With the hook at 0 the fallback is the start as it was before phase 1 existed. That
    /// start is made here from the engine's pieces (the flips, the ±1e6 boxes, the dual method
    /// inside them, the boxes off, the primal method) and ends, on each LP of the family, with
    /// the same status after the same number of iterations on the same basis and the same
    /// values.
    @Test func theFallbackIsTheStartBeforePhaseOne() async throws {
        for (number, member) in Self.family.enumerated() {
            let strategy = Self.strategy(scaled: member.scaled)
            var gate = WorkGate(deadline: .none)
            var engine = try Self.engine(on: member.instance.lp, strategy)
            engine.faults.phaseOneIterationLimit = 0
            let status = try await engine.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)

            var before = try Self.engine(on: member.instance.lp, strategy)
            if before.restoreDualFeasibilityByFlipping().flipped { before.computePrimals() }
            before.installArtificialBounds()
            let boxed = try await before.runDual(iterationLimit: 10_000, cutoff: nil, gate: &gate)
            before.removeArtificialBounds()
            let old = try await before.runPrimal(iterationLimit: 10_000, gate: &gate)

            let moved = zip(engine.x, before.x).map { abs($0 - $1) }.max() ?? .infinity
            let (installs, iterations, basis) = (engine.artificialBoundInstalls, engine.iterations, engine.head)
            #expect(boxed == .optimal && status == old && status == .optimal, "LP \(number): \(boxed), \(status), \(old)")
            #expect(installs == 1 && iterations == before.iterations && basis == before.head, "LP \(number): \(installs), \(iterations), \(before.iterations)")
            #expect(moved <= 1e-12, "LP \(number): \(moved)")
        }
    }

    /// The warning comes once in a run, however often the run falls back: two starts on one
    /// engine without a new run between them install the boxes twice and warn once. The
    /// count and the warning are the run's: the next run of the same engine, with the hook
    /// off, installs nothing and carries no warning.
    @Test func theWarningComesOncePerRun() async throws {
        let member = Self.family[0]
        var engine = try Self.engine(on: member.instance.lp, Self.strategy(scaled: member.scaled))
        engine.faults.phaseOneIterationLimit = 0
        var gate = WorkGate(deadline: .none)
        _ = try await engine.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
        engine.installSlackBasis()
        _ = try await engine.runDualFromAnyStart(cutoff: nil, cap: 10_000, gate: &gate)
        let (installs, warnings) = (engine.artificialBoundInstalls, engine.warnings)
        #expect(installs == 2 && warnings == [Self.fallbackWarning], "\(installs), \(warnings)")

        engine.faults.phaseOneIterationLimit = nil
        let whole = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let after = engine.artificialBoundInstalls
        #expect(whole.status == .optimal && after == 0 && !whole.warnings.contains(Self.fallbackWarning), "\(whole.status), \(after), \(whole.warnings)")
    }
}

// MARK: - The corpus check (STB-05.7)

extension DualPhaseOneTests {
    /// The models whose node LPs are measured, each with the columns to branch on. The first
    /// are `InstanceGenerator.randomMILP` with the sizes, seeds and bounds the branch-and-bound
    /// tests use: every column boxed, every row a ≤ row. The others are the family of
    /// STB-05.3 with every column to branch on, for node LPs with free and one-sided columns.
    static let branchingModels: [(lp: CompiledLP, integer: [Int])] = {
        var models: [CompiledLP] = [
            InstanceGenerator.randomMILP(rows: 8, columns: 30, seed: 17, upper: 1),
            InstanceGenerator.randomMILP(rows: 12, columns: 60, seed: 4242, upper: 1),
            InstanceGenerator.randomMILP(rows: 10, columns: 40, seed: 9, upper: 1),
            InstanceGenerator.randomMILP(rows: 10, columns: 40, seed: 31, upper: 1),
            InstanceGenerator.randomMILP(rows: 6, columns: 12, seed: 5_300, upper: 3),
        ]
        for seed in 0..<5 {
            models.append(InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: UInt64(5_300 + seed), upper: 3))
            models.append(InstanceGenerator.randomMILP(rows: 8, columns: 30, seed: UInt64(77 + seed), integerFraction: 0.6))
            models.append(InstanceGenerator.randomMILP(rows: 5, columns: 12, seed: UInt64(seed)))
        }
        return models.map { ($0, $0.integerColumns.map { Int($0) }) } + family.map { ($0.instance.lp, Array(0..<$0.instance.lp.n)) }
    }()

    /// A measurement, not a theorem: none of the node LPs of these models enters dual phase 1
    /// from its parent's basis. The nodes are those of a depth-first branching on the first
    /// fractional column, at most 60 node LPs a model, each solved by the dual method from
    /// `.incremental(parent:changes:)` as a whole run, with no iteration limit and no cutoff,
    /// so that each ends with the refinement pass, which branch and bound's node LPs, always
    /// given an iteration limit, never reach; `PhaseOneRunTests`'
    /// `noNodeLPSolvedAsBranchAndBoundSolvesItEntersPhaseOne` walks them as branch and bound
    /// solves them (review of group STB-05, finding 4). A node "enters phase 1" when
    /// its start, made as `runDualFromAnyStart` makes it, is not dual feasible after the flips
    /// and not primal feasible; the phase-1 iterations of the run itself are counted as well.
    /// Nothing in the start looks at the kind of warm start: a parent basis that the
    /// factorization repairs, or a reduced cost that a fresh factorization pushes past the
    /// tolerance, can send a node into phase 1 (review of STB-05.5).
    @Test func noNodeLPOfTheseModelsEntersPhaseOne() async throws {
        var (nodes, notDualFeasible, entering, withPhaseOneIterations, installs) = (0, 0, 0, 0, 0)
        for (lp, integer) in Self.branchingModels {
            var engine = try Self.engine(on: lp.relaxed(), Simplex(.dual, presolve: false))
            var gate = WorkGate(deadline: .none)
            let root = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            #expect(root.status == .optimal, "\(root.status)")
            var open: [(basis: Basis, changes: [BoundChange], x: [Double])] = [(root.basis, [], root.x)]
            var solved = 0
            while let node = open.popLast(), solved < 60 {
                guard let j = integer.first(where: { abs(node.x[$0] - node.x[$0].rounded()) > 1e-6 }) else { continue }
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
                    if flips.remaining > engine.tol.dualFeasibility {
                        notDualFeasible += 1
                        if engine.primalInfeasibility().max > 0 { entering += 1 }
                    }
                    let outcome = try await engine.run(method: .dual, warmStart: start, cutoff: nil, iterationLimit: nil, gate: &gate)
                    nodes += 1
                    solved += 1
                    installs += engine.artificialBoundInstalls
                    if outcome.phase1Iterations > 0 { withPhaseOneIterations += 1 }
                    if outcome.status == .optimal { open.append((outcome.basis, changes, outcome.x)) }
                }
            }
        }
        let counts: Comment =
            "of \(nodes) node LPs: \(notDualFeasible) not dual feasible after the flips, \(entering) entering phase 1, \(withPhaseOneIterations) with phase-1 iterations, \(installs) installs of the ±1e6 boxes"
        #expect(nodes >= 1_000, counts)
        #expect(notDualFeasible == 0 && entering == 0 && withPhaseOneIterations == 0 && installs == 0, counts)
    }

    /// The netlib set with the dual method, as `Simplex(.dual)` and without presolve and
    /// scaling (the two ways `NetlibSimplexTests` runs it): the start as it is, through
    /// phase 1, and the fallback with the hook at 0, which is the start before phase 1
    /// existed (`theFallbackIsTheStartBeforePhaseOne`), both reach the published optimum to
    /// the tolerance of the netlib tests. The start as it is installs the ±1e6 boxes in one
    /// run only: `israel` without presolve, whose phase 1 stops at its budget of m + n
    /// iterations and falls back by design (`phaseOneBudgetFactor`; the fix cycle of
    /// STB-05.7). Before the budget it installed them in no run.
    @Test func netlibAgreesThroughPhaseOneAndThroughTheFallback() async throws {
        for instance in ReferenceValues.netlib {
            let lp = try NetlibFixtures.load(instance.name)
            for strategy in [Simplex(.dual), Simplex(.dual, presolve: false, scaling: .none)] {
                let run = try await Self.dualRun(lp, strategy)
                let fallback = try await Self.dualRun(lp, strategy, phaseOneIterationLimit: 0)
                let name = "\(instance.name), presolve \(strategy.presolve)"
                #expect(run.analysis.status == .optimal && fallback.analysis.status == .optimal, "\(name): \(run.analysis.status), \(fallback.analysis.status)")
                let errors = [run.analysis, fallback.analysis].map {
                    ReferenceValues.relativeError($0.objectiveValue ?? .infinity, reference: instance.optimalObjective)
                }
                #expect(errors[0] <= ReferenceValues.relativeTolerance && errors[1] <= ReferenceValues.relativeTolerance, "\(name): \(errors)")
                let fallsBack = instance.name == "israel" && !strategy.presolve
                #expect(run.installs == (fallsBack ? 1 : 0) && !fallback.leftABox, "\(name): \(run.installs), \(fallback.leftABox)")
            }
        }
    }
}
