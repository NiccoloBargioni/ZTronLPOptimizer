import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// The boxes of dual phase 1 (specification v0.2 §4.5, row STB-05.1): the tests of the review's
// fix cycle (2026-12-09). The mathematics is in `verification/lean/DualPhaseOne.lean`. The
// suite is in a file of its own so that the row's filter (`DualPhaseOneTests`) does not
// reach it; its helpers are private copies of those of `DualPhaseOneTests`.

@Suite struct PhaseOneBoundsTests {
    /// One column and one row of each kind (free, lower only, upper only, boxed, fixed), as
    /// `DualPhaseOneTests.fiveKinds`: column j and the logical of row j (index 5 + j) are of
    /// kind j.
    private static func fiveKinds(c: [Double]) -> CompiledLP {
        denseLP(
            c: c,
            rows: [[1, 1, 0, 0, 0], [0, 1, 2, 0, 0], [0, 0, 1, -1, 0], [0, 0, 0, 1, 1], [0, 0, 0, 0, 1]],
            rl: [-inf, 3, -inf, -2, 4], ru: [inf, inf, 7, 9, 4],
            xl: [-inf, 2, -inf, -4, 5], xu: [inf, inf, 3, 6, 5])
    }

    /// An engine on `lp` as it is given (no presolve, no scaling), factored, with the values
    /// and the reduced costs of its basis: the all-logical one, or that of the structural
    /// columns (as many as rows), as `DualPhaseOneTests.engine`.
    private static func engine(on lp: CompiledLP, structuralBasis: Bool = false) throws -> SimplexEngine {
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

    /// The placement of the five kinds' nonbasic columns (or logicals) when every one has the
    /// reduced cost `d`, from the all-logical basis (columns) or the structural one (logicals).
    private static func placement(d: Double, logicals: Bool) throws -> (status: [BasisStatus], x: [Double], d: [Double]) {
        var engine = try engine(on: fiveKinds(c: [0, 0, 0, 0, 0]), structuralBasis: logicals)
        let nonbasic = logicals ? 5 : 0
        for kind in 0..<5 { engine.d[nonbasic + kind] = d }
        let given = Array(engine.d[nonbasic..<nonbasic + 5])
        engine.installPhaseOneBounds()
        return (Array(engine.status[nonbasic..<nonbasic + 5]), Array(engine.x[nonbasic..<nonbasic + 5]), given)
    }

    // MARK: The pushing of duals (`pushDuals`, `SimplexEngine+Crossover.swift`)

    /// `pushDuals` (`SimplexEngine+Crossover.swift`, line 58) restores the true data before it
    /// reads the bounds when one of the flags it names itself is up. Found while STB-05.1 was
    /// built: the flag STB-05.1 adds, `phaseOneBounds`, was not among them, so a push on an
    /// engine left under the boxes read the boxes as bounds; repaired in the review's fix
    /// cycle by naming the flag there. No run reaches the line with the boxes in place as
    /// long as the phase-1 run takes them off before it returns; the line is the guard for
    /// the day one does not. What should hold: the push starts from the true bounds.
    @Test func pushingDualsStartsFromTheTrueBounds() async throws {
        // Control: the ±1e6 boxes, which the line names, are taken off.
        var control = try DualPhaseOneTests.engine(on: DualPhaseOneTests.fiveKinds(c: [3, -2, 5, 1, -1]))
        control.installArtificialBounds()
        var gate = WorkGate(deadline: .none)
        try await control.pushDuals([0, 0, 0, 0, 0], iterationLimit: 10, gate: &gate)
        #expect(control.lower == control.trueLower && control.upper == control.trueUpper)

        var engine = try DualPhaseOneTests.engine(on: DualPhaseOneTests.fiveKinds(c: [3, -2, 5, 1, -1]))
        engine.installPhaseOneBounds()
        try await engine.pushDuals([0, 0, 0, 0, 0], iterationLimit: 10, gate: &gate)
        #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper)
    }

    // MARK: The working bounds (`SimplexEngine.swift`, "Working bounds")

    /// The sentence on the working bounds: under the boxes of dual phase 1 they are neither
    /// the true bounds, nor perturbed, nor made artificially finite — the boxes replace finite
    /// true bounds too. Column 1 of `fiveKinds` is lower-only with a true lower bound of 2:
    /// under the boxes its working bounds are [0, 1], its true bounds stay [2, ∞), and of
    /// the three flags only `phaseOneBounds` is up.
    @Test func demonstration_theBoxesOfDualPhaseOneReplaceAFiniteTrueBound() throws {
        var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]))
        let before = (engine.lower[1], engine.upper[1])
        #expect(before.0 == 2 && before.1 == .infinity, "\(before)")
        engine.installPhaseOneBounds()
        let working = (engine.lower[1], engine.upper[1])
        let truth = (engine.trueLower[1], engine.trueUpper[1])
        let flags = (engine.phaseOneBounds, engine.boundsPerturbed, engine.artificialBounds)
        #expect(working.0 == 0 && working.1 == 1, "\(working)")
        #expect(truth.0 == 2 && truth.1 == .infinity, "\(truth)")
        #expect(flags.0 && !flags.1 && !flags.2, "\(flags)")
    }

    // MARK: Edge values of the placement (`installPhaseOneBounds`)

    /// A reduced cost of −0.0 is placed like 0: at the lower end of its box, fixed on a
    /// [0, 0] box. `−0.0 >= 0` holds in IEEE 754, as `d = 0` goes to the lower end in the
    /// `place` of `verification/lean/DualPhaseOne.lean` (`placement_is_dual_feasible_in_the_box`).
    @Test func aReducedCostOfMinusZeroIsPlacedLikeZero() throws {
        for logicals in [false, true] {
            let minusZero = try Self.placement(d: -0.0, logicals: logicals)
            let zero = try Self.placement(d: 0.0, logicals: logicals)
            let name = logicals ? "logicals" : "columns"
            #expect(minusZero.d.allSatisfy { $0 == 0 && $0.sign == .minus }, "\(name): \(minusZero.d)")
            #expect(minusZero.status == [.atLower, .atLower, .atLower, .fixed, .fixed], "\(name): \(minusZero.status)")
            #expect(minusZero.x == [-1000, 0, -1, 0, 0], "\(name): \(minusZero.x)")
            #expect(minusZero.status == zero.status && minusZero.x == zero.x, "\(name)")
        }
    }

    /// What the code does with a reduced cost that is not a number: `.nan >= 0` is false, so
    /// the nonbasic goes to the upper end of its box (fixed on a [0, 0] box). Nothing
    /// promises a placement for NaN; this shows today's behaviour, not that it is right.
    @Test func demonstration_aReducedCostThatIsNotANumberIsPlacedAtTheUpperEnd() throws {
        for logicals in [false, true] {
            let placed = try Self.placement(d: .nan, logicals: logicals)
            let name = logicals ? "logicals" : "columns"
            #expect(placed.d.allSatisfy { $0.isNaN }, "\(name): \(placed.d)")
            #expect(placed.status == [.atUpper, .atUpper, .atUpper, .fixed, .fixed], "\(name): \(placed.status)")
            #expect(placed.x == [1000, 1, 0, 0, 0], "\(name): \(placed.x)")
        }
    }

    /// What the code does with a huge finite true bound (an open question for the owner, from
    /// the review of STB-05.1): the kind is read from whether a true bound is ±∞, so ±1e300
    /// and ±`greatestFiniteMagnitude` count as finite. A column whose only finite bound is
    /// huge is lower-only ([0, 1]) or upper-only ([−1, 0]); one with huge bounds on both
    /// sides is boxed ([0, 0]); and one with the bound 2 below and a huge finite bound above
    /// is boxed too, gets [0, 0] and is fixed there, where a column with the bound 2 and
    /// nothing above gets [0, 1]. Whether such a bound should count as infinite (the MPS
    /// reader's 1e20) is not decided: this shows today's behaviour, not that it is right.
    @Test func demonstration_aHugeFiniteTrueBoundCountsAsFinite() throws {
        var xl: [Double] = []
        var xu: [Double] = []
        var expected: [(lower: Double, upper: Double, status: BasisStatus)] = []
        for huge in [1e300, Double.greatestFiniteMagnitude] {
            xl += [-huge, -inf, -huge, 2]
            xu += [inf, huge, huge, huge]
            expected += [(0, 1, .atLower), (-1, 0, .atLower), (0, 0, .fixed), (0, 0, .fixed)]
        }
        // Control: the bound 2 below and nothing above.
        xl.append(2)
        xu.append(inf)
        expected.append((0, 1, .atLower))
        let n = xl.count
        let lp = denseLP(
            c: [Double](repeating: 0, count: n), rows: [[Double](repeating: 0, count: n)], rl: [-inf], ru: [inf],
            xl: xl, xu: xu)
        var engine = try Self.engine(on: lp)
        let truth = (engine.trueLower, engine.trueUpper)
        #expect(truth.0 == xl + [-inf] && truth.1 == xu + [inf], "\(truth)")
        engine.installPhaseOneBounds()
        let (lower, upper, status) = (engine.lower, engine.upper, engine.status)
        for j in 0..<n {
            #expect(
                lower[j] == expected[j].lower && upper[j] == expected[j].upper && status[j] == expected[j].status,
                "column \(j), true [\(xl[j]), \(xu[j])]: [\(lower[j]), \(upper[j])] \(status[j])")
        }
    }
}

// MARK: - Taking the boxes off (`removePhaseOneBounds`, STB-05.2): the review's fix cycle

extension PhaseOneBoundsTests {
    /// The sentence on the objective in `removePhaseOneBounds`'s doc: the cᵀx of
    /// `removal_keeps_status_rule_unless_boxed` is for the costs `d` belongs to and without the
    /// constant, and `objectiveValue()` is not that number. On `fiveKinds` with the constant 5
    /// and the costs (0, 2, −3, 1, −1), which are dual feasible for the true bounds on the
    /// all-logical basis (free 0, lower-only 2, upper-only −3, boxed 1 at its lower bound,
    /// fixed −1), cᵀx under the boxes is 0, `objectiveValue()` is 5, and the removal leaves
    /// nothing to flip.
    @Test func demonstration_theObjectiveValueUnderTheBoxesCarriesTheConstant() throws {
        let given = Self.fiveKinds(c: [0, 2, -3, 1, -1])
        let lp = CompiledLP(
            a: given.a, c: given.c, c0: 5, sense: given.sense, xl: given.xl, xu: given.xu, rl: given.rl, ru: given.ru)
        var engine = try Self.engine(on: lp)
        let start = engine.restoreDualFeasibilityByFlipping()
        #expect(start.remaining == 0 && !start.flipped, "\(start)")
        engine.installPhaseOneBounds()
        engine.computePrimals()
        let (cost, x) = (engine.cost, engine.x)
        let subproblem = zip(cost, x).reduce(0.0) { $0 + $1.0 * $1.1 }
        let objective = engine.objectiveValue()
        #expect(subproblem == 0 && objective == 5, "cᵀx \(subproblem), objectiveValue() \(objective)")
        engine.removePhaseOneBounds()
        let flips = engine.restoreDualFeasibilityByFlipping()
        #expect(flips.remaining == 0 && !flips.flipped, "\(flips)")
    }

    /// The sentence on the factorization in `removePhaseOneBounds`'s doc: `computeDuals` does
    /// not check `hasFactor`, so the caller must factor the basis before it reads d. Made by
    /// hand as `exchange` leaves a failed update: under the boxes column 0 enters at position 0
    /// (the logical of row 0 leaves) and the factorization refuses the update (a zero pivot).
    /// `head` is the new basis, `factor` still the slack basis's. After the removal,
    /// `computeDuals` gives y = −c_B = (−3, 0, 0, 0, 0) from the old factors, so d = 1 for
    /// column 1 and −3 for the logical of row 0; after `refactorize` it gives the basis's own
    /// y = (3, 0, 0, 0, 0), d = −5 and 3.
    @Test func demonstration_computeDualsSolvesWithTheOldFactorsAfterAFailedUpdate() throws {
        var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]))
        engine.installPhaseOneBounds()
        for i in 0..<engine.m { engine.alpha[i] = 0 }
        let updated = engine.exchange(q: 0, r: 0, leavingStatus: .atLower)
        let (factored, entered) = (engine.hasFactor, engine.head[0])
        #expect(!updated && !factored && entered == 0, "updated \(updated), hasFactor \(factored), head[0] \(entered)")
        engine.removePhaseOneBounds()
        engine.computeDuals()
        let stale = (column: engine.d[1], logical: engine.d[5])
        try engine.refactorize()
        engine.computeDuals()
        let fresh = (column: engine.d[1], logical: engine.d[5])
        #expect(abs(stale.column - 1) <= 1e-12 && abs(stale.logical + 3) <= 1e-12, "old factors: \(stale)")
        #expect(abs(fresh.column + 5) <= 1e-12 && abs(fresh.logical - 3) <= 1e-12, "refactored: \(fresh)")
    }

    /// The hash of the basis after the removal is the one `rebuildHash()` counts, for all 16
    /// (before, after) pairs of nonbasic statuses (the row's tests reach 9; review of STB-05.2,
    /// C). Made by hand: under the boxes every nonbasic of the five kinds is given each of the
    /// four statuses, with d = 1 and d = −1, so that after the removal the kinds give `.free`,
    /// `.atLower`, `.atUpper`, `.atLower` or `.atUpper` (boxed), and `.fixed`.
    @Test func theHashFollowsEveryPairOfStatusesOnRemoval() throws {
        var pairs = Set<String>()
        for before in [BasisStatus.atLower, .atUpper, .fixed, .free] {
            for d in [1.0, -1.0] {
                for logicals in [false, true] {
                    var engine = try Self.engine(on: Self.fiveKinds(c: [0, 0, 0, 0, 0]), structuralBasis: logicals)
                    let first = logicals ? 5 : 0
                    engine.installPhaseOneBounds()
                    for j in first..<first + 5 {
                        engine.status[j] = before
                        engine.placeNonbasic(j)
                        engine.d[j] = d
                    }
                    engine.rebuildHash()
                    engine.removePhaseOneBounds()
                    let (hash, after) = (engine.basisHash, engine.status)
                    engine.rebuildHash()
                    let rebuilt = engine.basisHash
                    let name = "\(before), d = \(d), \(logicals ? "logicals" : "columns"): \(Array(after[first..<first + 5]))"
                    #expect(hash == rebuilt, "\(name)")
                    for j in first..<first + 5 { pairs.insert("\(before) → \(after[j])") }
                }
            }
        }
        #expect(pairs.count == 16, "\(pairs.sorted())")
    }

    /// The boxed column (3, true bounds [−4, 6]) and the boxed logical (8, [−2, 9]) with the
    /// reduced cost `d` at the removal: their status and value afterwards.
    private static func removal(d: Double, logicals: Bool) throws -> (status: BasisStatus, x: Double, given: Double, tolerance: Double) {
        var engine = try engine(on: fiveKinds(c: [0, 0, 0, 0, 0]), structuralBasis: logicals)
        let j = logicals ? 8 : 3
        engine.installPhaseOneBounds()
        engine.d[j] = d
        let given = engine.d[j]
        engine.removePhaseOneBounds()
        return (engine.status[j], engine.x[j], given, engine.tol.dualFeasibility)
    }

    /// On removal a boxed one with a reduced cost of −0.0 goes to its lower bound, like 0:
    /// `−0.0 >= 0` holds in IEEE 754, as `0 ≤ d` gives the lower bound in
    /// `removal_boxed_status_by_sign` (`verification/lean/DualPhaseOne.lean`).
    @Test func aBoxedOneWithAReducedCostOfMinusZeroGoesToItsLowerBound() throws {
        for (logicals, lower) in [(false, -4.0), (true, -2.0)] {
            let removed = try Self.removal(d: -0.0, logicals: logicals)
            #expect(removed.given == 0 && removed.given.sign == .minus, "\(removed.given)")
            #expect(removed.status == .atLower && removed.x == lower, "logicals \(logicals): \(removed.status) at \(removed.x)")
        }
    }

    /// What the code does on removal with a boxed one whose reduced cost is not a number:
    /// `.nan >= 0` is false, so it goes to its upper bound. Nothing promises a status for NaN;
    /// this shows today's behaviour, not that it is right.
    @Test func demonstration_aBoxedOneWithAReducedCostThatIsNotANumberGoesToItsUpperBound() throws {
        for (logicals, upper) in [(false, 6.0), (true, 9.0)] {
            let removed = try Self.removal(d: .nan, logicals: logicals)
            #expect(removed.given.isNaN, "\(removed.given)")
            #expect(removed.status == .atUpper && removed.x == upper, "logicals \(logicals): \(removed.status) at \(removed.x)")
        }
    }

    /// What the code does on removal with a boxed one whose reduced cost is negative but inside
    /// the dual feasibility tolerance (an open question for the owner, from the review of
    /// STB-05.2): d = −1e-12 sends it to its upper bound (6; 9 for the logical), though it sat at
    /// 0 in its box and its lower bound (−4; −2) is nearer. Within the tolerance it is dual
    /// feasible at either bound. Whether it should take the bound nearest its value is not
    /// decided: this shows today's behaviour, not that it is right.
    @Test func demonstration_aBoxedOneWithATinyNegativeReducedCostGoesToItsUpperBound() throws {
        for (logicals, lower, upper) in [(false, -4.0, 6.0), (true, -2.0, 9.0)] {
            let removed = try Self.removal(d: -1e-12, logicals: logicals)
            #expect(abs(removed.given) <= removed.tolerance, "d \(removed.given), tolerance \(removed.tolerance)")
            #expect(abs(0 - lower) < abs(upper - 0), "the lower bound is the nearer to 0")
            #expect(removed.status == .atUpper && removed.x == upper, "logicals \(logicals): \(removed.status) at \(removed.x)")
        }
    }
}
