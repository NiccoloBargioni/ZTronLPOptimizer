import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// What a proof of "infeasible" may not call a violation (specification v0.2 §4.3, §13.17 item
// 85 (b); `SimplexEngine+RowSides.swift`, `verification/lean/SideRounding.lean`): a row of large
// numbers is missed by a few units in its last place at every point the model was made for. The
// findings that asked for it are in `PresolveGrowthRepairFindingSearchTests`
// (ZTronLPBranchAndBoundTests).

@Suite("Simplex, the sides of a row and their last places")
struct RowSideRoundingTests {
    /// How the row of a test leans on its side: both sides, the lower one alone, or the upper one
    /// alone, which is the same row times −1.
    enum Form: CaseIterable, Sendable { case equality, lower, upper }

    /// Minimize x + y with 1e-5·x + 79759·z = 159518.00002, x + y ≥ 1, z = 2, 0 ≤ x ≤ 2 and
    /// 0 ≤ y ≤ 5: the model of the finding `theEngineFindsThePointOfACancelledRow`. As typed,
    /// (2, 0, 2) holds the row exactly; as stored, it misses it by 0.23 units in the last place of
    /// the side (2⁻³⁵). `units` moves the side out of reach by that many of them, so that the best
    /// point misses it by `units` + 0.23. Columns: x, z, y. The optimum is 2; four units of the
    /// side are worth `reach` in x, whose factor is 1e-5.
    static func cancelledRow(_ form: Form, units: Int = 0) -> CompiledLP {
        let side = 159518.00002 + Double(units) * (159518.00002).ulp
        let row: [Double] = [1e-5, 79759, 0]
        let beside: [Double] = [1, 0, 1]
        switch form {
        case .equality:
            return denseLP(c: [1, 0, 1], rows: [row, beside], rl: [side, 1], ru: [side, inf], xl: [0, 2, 0], xu: [2, 2, 5])
        case .lower:
            return denseLP(c: [1, 0, 1], rows: [row, beside], rl: [side, 1], ru: [inf, inf], xl: [0, 2, 0], xu: [2, 2, 5])
        case .upper:
            return denseLP(
                c: [1, 0, 1], rows: [row.map { -$0 }, beside], rl: [-inf, 1], ru: [-side, inf], xl: [0, 2, 0], xu: [2, 2, 5])
        }
    }

    static let reach = 4 * (159518.00002).ulp / 1e-5

    /// An engine on `lp` as it is, without presolve and scaling.
    static func engine(on lp: CompiledLP, _ method: Simplex.Method) -> SimplexEngine {
        Simplex(method, presolve: false, scaling: .none).makeEngine(for: lp, context: SolveContext())
    }

    /// One run of `engine`.
    static func run(
        _ engine: inout SimplexEngine, _ method: Simplex.Method, start: WarmStart = .none,
        faults: SimplexFaultInjection = SimplexFaultInjection()
    ) async throws -> SimplexOutcome {
        engine.faults = faults
        var gate = WorkGate(deadline: .none)
        return try await engine.run(method: method, warmStart: start, cutoff: nil, iterationLimit: nil, gate: &gate)
    }

    /// What a run on moved sides may not leave in `engine`: a row whose sides, true or working, are
    /// not those of its problem, a row among the modified columns, a side or a claim set aside.
    static func leftovers(_ engine: borrowing SimplexEngine) -> [String] {
        var left: [String] = []
        for i in 0..<engine.m {
            let j = engine.n + i
            let given = (engine.lp.rl[i], engine.lp.ru[i])
            if (engine.trueLower[j], engine.trueUpper[j]) != given { left.append("true sides of row \(i)") }
            if (engine.lower[j], engine.upper[j]) != given { left.append("working sides of row \(i)") }
            if engine.isModified[j] || engine.modifiedColumns.contains(Int32(j)) { left.append("row \(i) modified") }
        }
        if !engine.sidesAsGiven.isEmpty { left.append("sides set aside") }
        if engine.claimAsStored != nil { left.append("a claim set aside") }
        return left
    }

    // MARK: - The two sides of the line

    /// The defect: a miss of less than four units in the last place is not proof that there is no
    /// point. Before the repair every one of these was "infeasible".
    @Test(arguments: bothMethods, Form.allCases)
    func aRowMissedByLessThanItsLastPlacesIsNoProofThatThereIsNoPoint(_ method: Simplex.Method, _ form: Form) async throws {
        for units in 0..<4 {
            let lp = Self.cancelledRow(form, units: units)
            for scaling in [ScalingMode.none, .geometricEquilibration] {
                let answer = try await Simplex(method, presolve: false, scaling: scaling).solve(lp)
                #expect(answer.status == .optimal, "\(units) units, \(scaling): \(answer.status)")
                let value = answer.objectiveValue ?? .nan
                #expect(value <= 2 + 1e-7 && value >= 2 - Self.reach - 1e-7, "\(units) units, \(scaling): \(value)")
                let miss = answer.primal.map { lp.maxViolation(at: $0) } ?? (bounds: .nan, rows: .nan)
                #expect(miss.bounds <= 1e-7 && miss.rows <= 5 * (159518.00002).ulp, "\(units) units, \(scaling): \(miss)")
                #expect(answer.warnings.filter { $0 == Simplex.claimIsWithinRoundingWarning }.count == 1, "\(answer.warnings)")
            }
        }
    }

    /// The healthy side of the line: a miss of more than four units is what it was, "infeasible"
    /// with a ray that proves it, at once and without a warning.
    @Test(arguments: bothMethods, Form.allCases)
    func aRowMissedByMoreThanItsLastPlacesStaysInfeasible(_ method: Simplex.Method, _ form: Form) async throws {
        for units in [4, 5, 6, 8, 16, 64, 4096, 1 << 20] {
            let lp = Self.cancelledRow(form, units: units)
            var engine = Self.engine(on: lp, method)
            let outcome = try await Self.run(&engine, method)
            #expect(outcome.status == .infeasible, "\(units) units: \(outcome.status)")
            #expect(lp.farkasCheck(try #require(outcome.dualRay)).certifies, "\(units) units")
            #expect(outcome.warnings.isEmpty, "\(units) units: \(outcome.warnings)")
        }
    }

    // MARK: - Families

    /// SplitMix64.
    struct Random {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func unit() -> Double { Double(next() >> 11) * 0x1p-53 }
    }

    /// Four columns with whole values of up to 10^`decade`, two rows of factors from 1 to 10
    /// whose sides are their sums at those values, in plain double arithmetic: an equality and a
    /// lower side. Every column is fixed at its value, or, with `roomy`, two of them have a range
    /// of 1 that ends there. `units` moves the equality's side by that many units in the last
    /// place of the row's terms.
    static func planted(decade: Int, seed: Int, units: Int = 0, roomy: Bool = false) -> (lp: CompiledLP, point: [Double]) {
        var random = Random(state: UInt64(decade) << 32 | UInt64(seed))
        var bound: UInt64 = 1
        for _ in 0..<decade { bound *= 10 }
        var point: [Double] = []
        for _ in 0..<4 {
            let size = Double(1 + random.next() % bound)
            point.append(random.next() & 1 == 1 ? -size : size)
        }
        var rows: [[Double]] = []
        for i in 0..<2 {
            var row: [Double] = []
            for _ in 0..<4 {
                let factor = 1 + 9 * random.unit()
                row.append(random.next() & 1 == 1 ? -factor : factor)
            }
            row[1 + i] = -1
            rows.append(row)
        }
        var sides: [Double] = []
        var sizes: [Double] = []
        for row in rows {
            var side = 0.0
            var size = 0.0
            for j in 0..<4 {
                side += row[j] * point[j]
                size += abs(row[j] * point[j])
            }
            sides.append(side)
            sizes.append(size)
        }
        sides[0] += Double(units) * sizes[0].ulp
        var xl = point
        var xu = point
        if roomy {
            xl[2] -= 1
            xu[3] += 1
        }
        let lp = denseLP(c: [1, 0, 1, -1], rows: rows, rl: sides, ru: [sides[0], inf], xl: xl, xu: xu)
        return (lp, point)
    }

    /// No model that was made around a point is called infeasible, whatever the size of its
    /// numbers: 60 models in each decade, with every column fixed and with room.
    @Test(arguments: [6, 8, 9, 10, 11, 12, 13])
    func aModelMadeAroundAPointIsNotCalledInfeasible(decade: Int) async throws {
        var called = 0
        for seed in 0..<60 {
            for roomy in [false, true] {
                let (lp, point) = Self.planted(decade: decade, seed: seed, roomy: roomy)
                let floors = lp.roundingFloors(at: point)
                let activity = lp.compensatedRowActivity(at: point)
                for i in 0..<lp.m {
                    try #require(max(lp.rl[i] - activity[i], activity[i] - lp.ru[i]) <= floors[i], "row \(i) of seed \(seed)")
                }
                for method in bothMethods {
                    for presolve in [false, true] {
                        let answer = try await Simplex(method, presolve: presolve).solve(lp)
                        if case .optimal = answer.status { continue }
                        called += 1
                        Issue.record("seed \(seed), roomy \(roomy), \(method), presolve \(presolve): \(answer.status)")
                    }
                }
            }
        }
        #expect(called == 0)
    }

    /// The same models with the equality's side 8 and 64 units in the last place of its terms
    /// away from the only point the bounds leave: still "infeasible", with a ray that proves it.
    @Test(arguments: [10, 11, 12, 13])
    func aModelWhosePointMissesByMoreThanTheLastPlacesStaysInfeasible(decade: Int) async throws {
        for seed in 0..<60 {
            for units in [8, 64] {
                let (lp, _) = Self.planted(decade: decade, seed: seed, units: units)
                for method in bothMethods {
                    let answer = try await Simplex(method, presolve: false).solve(lp)
                    #expect(answer.status == .infeasible, "seed \(seed), \(units) units, \(method): \(answer.status)")
                    let proven = answer.dualRay.map { lp.farkasCheck($0).certifies } ?? false
                    #expect(proven, "seed \(seed), \(units) units, \(method)")
                }
            }
        }
    }

    /// A claim that neither method can prove is given to the pass for the point it may have
    /// overlooked, and for nothing else. These three rows, two of them one row but for its side,
    /// have a point that misses each by 4.5e-8 (exact arithmetic): both methods conclude
    /// "infeasible" without a proof, and so does the pass, with one that holds beyond the last
    /// places and not beyond the tolerance. The proof is that of the run past the claim
    /// (`Simplex.pastTheCertificate`), which leaves nothing out: the model has no point.
    // Read again on 2026-12-25 (§13.17 item 108; its twin is
    // `UnprovenClaimTests.aProofThatNeitherMethodHadIsFoundPastTheClaim`). Before that run looked at such a claim
    // the comment ended: "The answer is no "infeasible". (The solve ends in a numerical failure, as it did before
    // there was such a pass.)", and the test asked for `answer.status != .infeasible`: the solve ended in the
    // failure `Simplex.uncertifiedInfeasibility`.
    @Test(arguments: bothMethods, [false, true])
    func thePassDoesNotProveWhatNeitherMethodCould(_ method: Simplex.Method, _ presolve: Bool) async throws {
        let lp = denseLP(
            c: [1, -1, 1], rows: [[0.0005, 9.9999999991e-05, -0.002], [0.499999999955, 0.1, -2], [-0.5, -0.1, 2]],
            rl: [0.00099999985, 1, -0.99999991], ru: [0.00099999985, 1, -0.99999991], xl: [0, 0, -1e4], xu: [10, inf, 1e4])
        let answer = try await Simplex(method, presolve: presolve).solve(lp)
        #expect(answer.status == .infeasible, "\(answer.status)")
        #expect(answer.warnings.contains(Simplex.claimIsWithinRoundingWarning), "\(answer.warnings)")
        #expect(answer.warnings.contains(Simplex.proofPastTheClaimWarning), "\(answer.warnings)")
    }

    // MARK: - What the run leaves

    /// The sides are moved for one run: the engine has those of its problem back when it returns,
    /// a nonbasic row with one side for both is named fixed, and the bound is a bound of the
    /// model, whose optimum is 2.
    @Test(arguments: bothMethods, Form.allCases)
    func theSidesAreBackWhenTheRunReturns(_ method: Simplex.Method, _ form: Form) async throws {
        let lp = Self.cancelledRow(form)
        var engine = Self.engine(on: lp, method)
        let outcome = try await Self.run(&engine, method)
        #expect(outcome.status == .optimal, "\(outcome.status)")
        #expect(outcome.warnings.contains(Simplex.claimIsWithinRoundingWarning))
        let left = Self.leftovers(engine)
        #expect(left.isEmpty, "\(left)")
        if form == .equality, outcome.basis.status[lp.n] != .basic { #expect(outcome.basis.status[lp.n] == .fixed) }
        let bound = try #require(outcome.dualBound)
        #expect(bound <= 2 && bound >= 2 - Self.reach - 1e-7, "\(bound)")
        // The same engine once more, from the basis it ended on: the same answer.
        let again = try await Self.run(&engine, method, start: .basis(outcome.basis))
        #expect(again.status == .optimal && abs(again.objective - outcome.objective) <= 1e-9, "\(again.objective)")
        let after = Self.leftovers(engine)
        #expect(after.isEmpty, "\(after)")
    }

    /// A node of a search: its bound changes stay in place while the sides are moved, and the node
    /// after it, on the same engine, gets the answer a fresh engine gives.
    @Test(arguments: bothMethods)
    func aNodeKeepsItsBoundsAndTheNextOneItsSides(_ method: Simplex.Method) async throws {
        // At the root x may be up to 5, and the row asks 2.00000068 of it. The first node takes
        // x ≤ 2, which misses the row by 0.23 units in the last place of its side; the second
        // x ≤ 1.9, which misses it by more than 30,000 of them.
        let given = Self.cancelledRow(.equality)
        let lp = CompiledLP(
            a: given.a, c: given.c, c0: 0, sense: .minimize, xl: given.xl, xu: [5, 2, 5], rl: given.rl, ru: given.ru)
        var engine = Self.engine(on: lp, method)
        let root = try await Self.run(&engine, method)
        #expect(root.status == .optimal && root.warnings.isEmpty, "\(root.status), \(root.warnings)")
        func node(_ upper: Double) -> WarmStart {
            .incremental(parent: root.basis, changes: [BoundChange(column: 0, lower: 0, upper: upper)])
        }
        let child = try await Self.run(&engine, method, start: node(2))
        #expect(child.status == .optimal, "\(child.status)")
        #expect(child.warnings == [Simplex.claimIsWithinRoundingWarning], "\(child.warnings)")
        #expect(child.x[0] <= 2 + 1e-7 && child.x[0] >= 2 - Self.reach - 1e-7, "\(child.x)")
        let left = Self.leftovers(engine)
        #expect(left.isEmpty, "\(left)")
        #expect(engine.trueUpper[0] == 2 && engine.isModified[0], "the node's bound: \(engine.trueUpper[0])")
        let next = try await Self.run(&engine, method, start: node(1.9))
        var another = Self.engine(on: lp, method)
        let fresh = try await Self.run(&another, method, start: node(1.9))
        #expect(next.status == .infeasible && fresh.status == .infeasible, "\(next.status), \(fresh.status)")
        #expect(next.warnings.isEmpty && fresh.warnings.isEmpty, "\(next.warnings), \(fresh.warnings)")
        // Without the change the engine is at the root's answer again.
        let back = try await Self.run(&engine, method, start: node(5))
        #expect(back.status == .optimal && back.objective == root.objective, "\(back.status), \(back.objective)")
    }

    /// A pass on the moved sides that fails settles nothing, and the run answers what it answered
    /// before there was such a pass, with the ray that proves it on the numbers as stored.
    @Test(arguments: bothMethods)
    func aPassOnTheMovedSidesThatFailsLeavesTheClaimAsItWas(_ method: Simplex.Method) async throws {
        var faults = SimplexFaultInjection()
        faults.failOnMovedSides = true
        let lp = Self.cancelledRow(.equality)
        var engine = Self.engine(on: lp, method)
        let outcome = try await Self.run(&engine, method, faults: faults)
        #expect(outcome.status == .infeasible, "\(outcome.status)")
        #expect(lp.farkasCheck(try #require(outcome.dualRay)).certifies)
        #expect(outcome.warnings.contains { $0.contains("the pass on the moved sides ended in a numerical failure") })
        let left = Self.leftovers(engine)
        #expect(left.isEmpty, "\(left)")
        let next = try await Self.run(&engine, method)
        #expect(next.status == .optimal, "\(next.status)")
    }

    /// A stop signal inside the pass stops the run, claims nothing and leaves the sides as given.
    @Test(arguments: bothMethods)
    func aStopInsideThePassOnTheMovedSidesPutsTheSidesBack(_ method: Simplex.Method) async throws {
        var faults = SimplexFaultInjection()
        faults.stopOnMovedSides = true
        let lp = Self.cancelledRow(.equality)
        var engine = Self.engine(on: lp, method)
        let outcome = try await Self.run(&engine, method, faults: faults)
        #expect(outcome.status == .stopped(.cancelled), "\(outcome.status)")
        #expect(outcome.dualRay == nil)
        let left = Self.leftovers(engine)
        #expect(left.isEmpty, "\(left)")
        let next = try await Self.run(&engine, method)
        #expect(next.status == .optimal, "\(next.status)")
    }

    /// The healthy input: an infeasibility of the size the tolerances are made for is not asked
    /// again. No side has been moved, and nothing is warned of.
    @Test(arguments: bothMethods)
    func anInfeasibilityBeyondTheLastPlacesIsNotAskedAgain(_ method: Simplex.Method) async throws {
        var engine = Self.engine(on: InfeasibilityCertificateGateTests.unrepairableRow(), method)
        let outcome = try await Self.run(&engine, method)
        #expect(outcome.status == .infeasible)
        #expect(outcome.warnings.isEmpty, "\(outcome.warnings)")
        let left = Self.leftovers(engine)
        #expect(left.isEmpty, "\(left)")
    }

    // MARK: - The amount

    /// Four units in the last place of the larger of the row's terms and the side, at most the
    /// tolerance relative to the side as given, and nothing where there is no side or no number.
    @Test func aSideIsMovedByFourUnitsInItsLastPlace() {
        func rounding(_ side: Double, _ terms: Double, unit: Double = 1) -> Double {
            Simplex.sideRounding(side, terms: terms, unit: unit, tolerance: 1e-7)
        }
        #expect(rounding(159518.00002, 0) == 0x1p-33)
        #expect(rounding(-159518.00002, 1) == 0x1p-33)
        #expect(rounding(3e4, 2.7e9) == 4 * (2.7e9).ulp)
        // Four last places of 2.7e9 are 1.9e-6: more than a side of 3, or one of 0, may be missed by.
        #expect(rounding(3, 2.7e9) == 1e-7 * 3 && rounding(0, 2.7e9) == 1e-7)
        #expect(rounding(inf, 5) == 0 && rounding(-inf, 5) == 0)
        #expect(rounding(0, 0) == 0)
        // Terms that cancel from 1e30: the tolerance of the side. So for terms that overflow.
        #expect(rounding(5, 1e30) == 5e-7 && rounding(5, inf) == 5e-7)
        // A row and its copy times a power of two are known to the same places.
        #expect(rounding(0x1p20 * 159518.00002, 0x1p20 * 7e8, unit: 0x1p20) == 0x1p20 * rounding(159518.00002, 7e8))
        #expect(rounding(0x1p-20 * 0.5, 0x1p-20 * 1e12, unit: 0x1p-20) == 0x1p-20 * rounding(0.5, 1e12))
        let moved = Simplex.withMovedSides(
            lower: [0, 1, 159518.00002, -inf], upper: [1, 1, 159518.00002, 0], columns: 2, terms: [0, 0], units: nil,
            tolerance: 1e-7)
        #expect(moved.lower == [0, 1, 159518.00002 - 0x1p-33, -inf])
        #expect(moved.upper == [1, 1, 159518.00002 + 0x1p-33, 0])
    }

    // MARK: - A claim of the presolved problem

    /// The rows of family lpwide, model 66 (finding
    /// `theDefaultLPSolveAnswersTheModelWithACancelledSideAtAHundredth`), its sides and upper bounds
    /// times `factor`; `more` is added to the side of row 0.
    static func modelWithACancelledSide(factor: Double, more: Double = 0) -> CompiledLP {
        let rows: [[Double]] = [
            [0.0087851, 0.197, -39906, 0, 0], [83.902, 0, 0, 0, 0], [0.065751, 83.47899999999998, -521.02, 0.066696, -0.024889],
            [1.6166, -880.29, 4216.599999999999, 0, -0.11022000000000001], [0, 0, 39643, 0, 0], [0, 0, 0.0071549, -187.83, 2.6548],
            [0.011867, -3689.2, 0.0003795, -0.6725300000000001, -764.3],
        ]
        var sides = [
            -777445.3863972008, 37521.20550028789, -9991.19745524688, 81796.08868271469, 772326.9477929999, 3.1010555814998995,
            -6513.912381125324,
        ].map { factor * $0 }
        sides[0] += more
        var upper = sides
        upper[1] = inf
        upper[5] = inf
        return denseLP(
            c: [-3.018, 3.62, 1.758, 4.192, -4.522], rows: rows, rl: sides, ru: upper, xl: [0, 0, 0, 0, 0],
            xu: [940.0128, 1.5375707, 19.482051, 0.005479988, 1.5033033].map { factor * $0 })
    }

    /// The defect: presolve takes the fixed x_2 out of row 0, whose terms are 7.8e5, and leaves
    /// 5.34 for its side. What the reduced problem calls infeasible is no proof for the model as
    /// given beyond the last places of that row, so the model is solved again without presolve.
    /// Before the repair: a numerical failure. 2¹⁰ times the numbers: the same.
    @Test(arguments: bothMethods, [1.0, 1024])
    func aPresolvedClaimWithinTheLastPlacesIsAskedOfTheModelAsGiven(_ method: Simplex.Method, _ factor: Double) async throws {
        let lp = Self.modelWithACancelledSide(factor: factor)
        let plain = try await Simplex(method, presolve: false).solve(lp)
        try #require(plain.status == .optimal, "\(plain.status)")
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        let (given, best) = (answer.objectiveValue ?? .nan, plain.objectiveValue ?? .nan)
        #expect(abs(given - best) <= 1e-9 * abs(best), "\(given), \(best)")
        #expect(answer.warnings.contains(Simplex.reducedClaimIsWithinRoundingWarning), "\(answer.warnings)")
    }

    /// The healthy input: with 3 more on the side of row 0 every point misses a row or a bound by at
    /// least 1.46 (exact arithmetic), and the presolved problem's "infeasible" is the answer at
    /// once.
    @Test(arguments: bothMethods)
    func aPresolvedInfeasibilityBeyondTheLastPlacesIsNotSolvedAgain(_ method: Simplex.Method) async throws {
        let lp = Self.modelWithACancelledSide(factor: 1, more: 3)
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .infeasible, "\(answer.status)")
        #expect(answer.dualRay.map { lp.farkasCheck($0).certifies } == true)
        #expect(!answer.warnings.contains(Simplex.reducedClaimIsWithinRoundingWarning), "\(answer.warnings)")
    }
}
