// Tests that close the gaps which the reviews of group CUT-19 found in `MIRCutTests`: places
// where the code was right and no test would have failed had it been wrong. Each test names
// the review's finding and the change to the source (the mutant) that it fails on; the runs
// against those mutants are in `verification/implementation/handoff/redgreen-cut19/`.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

extension MIRCutTests {
    // MARK: Review of CUT-19.1 (the mixed optimum)

    /// Finding 2 (a): an integer within 1e-9 outside a bound that is not an integer is listed,
    /// one that is 2e-9 outside is not. Mutant: the tolerance left out of `integerBox`.
    @Test func anIntegerWithinTheToleranceOfABoundIsListed() async throws {
        var asked: [Double] = []
        let record: (CompiledLP) async throws -> SimplexAnalysis = { assignment in
            asked.append(assignment.xl[0])
            #expect(assignment.xl[0] == assignment.xu[0], "the integer column is fixed")
            return try await Self.simplex.solve(assignment)
        }
        // maximize x over x ≤ 10, x an integer in [0.0000000005, 2.9999999995]: 0 and 3 are
        // 5e-10 outside the bounds, so 0, 1, 2 and 3 are listed and the optimum is 3.
        let near = denseMIP(
            c: [1], rows: [[1]], rl: [-inf], ru: [10], xl: [0.000_000_000_5], xu: [2.999_999_999_5],
            integer: [0], sense: .maximize)
        let widest = try await IntegerEnumeration.mixedOptimum(of: near, lp: record)
        #expect(asked == [0, 1, 2, 3])
        #expect(widest != nil && abs(widest!.objective - 3) <= 1e-9 && widest!.point == [3])
        // In [0.000000002, 2.999999998] they are 2e-9 outside: 1 and 2 are listed, optimum 2.
        asked = []
        let far = denseMIP(
            c: [1], rows: [[1]], rl: [-inf], ru: [10], xl: [0.000_000_002], xu: [2.999_999_998],
            integer: [0], sense: .maximize)
        let inner = try await IntegerEnumeration.mixedOptimum(of: far, lp: record)
        #expect(asked == [1, 2])
        #expect(inner != nil && abs(inner!.objective - 2) <= 1e-9 && inner!.point == [2])
    }

    /// Finding 3: with two integer columns the last one turns fastest, and among equal optima
    /// the first assignment in that order is returned. Mutant: `advance` stepping the first
    /// position first.
    @Test func theLastIntegerColumnTurnsFastest() async throws {
        var asked: [[Double]] = []
        let record: (CompiledLP) async throws -> SimplexAnalysis = { assignment in
            asked.append([assignment.xl[0], assignment.xl[1]])
            return try await Self.simplex.solve(assignment)
        }
        // minimize x + y + t over x + y ≥ 1, x an integer in [0, 1], y an integer in [0, 2],
        // t in [0, 1]. (0, 0) has no point; (0, 1) and (1, 0) both give 1 with t = 0, and
        // (0, 1) is listed first.
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[1, 1, 0]], rl: [1], ru: [inf], xu: [1, 2, 1], integer: [0, 1])
        let best = try await IntegerEnumeration.mixedOptimum(of: lp, lp: record)
        #expect(asked == [[0, 0], [0, 1], [0, 2], [1, 0], [1, 1], [1, 2]])
        #expect(best != nil && abs(best!.objective - 1) <= 1e-9)
        #expect(best?.point[0] == 0 && best?.point[1] == 1)
    }

    /// Finding 4: what the closure answers decides. A stub answers in place of a solver, by
    /// the value x is fixed at, on the model `maximize x + t`, x in 0…3. Mutants: the
    /// objective guard removed; an optimal answer without a point passed over; the length of
    /// the point not looked at; the solver's own objective read; a status without an answer
    /// passed over.
    @Test func onlyAnOptimalAnswerWithItsPointIsAnOptimum() async throws {
        let lp = Self.twoColumnModel()
        var calls = 0
        func answering(_ answer: @escaping (Double) -> SolveRecord) -> (CompiledLP) async throws -> SolveRecord {
            { assignment in
                calls += 1
                return answer(assignment.xl[0])
            }
        }
        func optimal(_ point: [Double]?, objective: Double? = nil) -> SolveRecord {
            SolveRecord(status: .optimal, objectiveValue: objective, primal: point)
        }

        // The objective is the model's at the point returned, not the solver's own figure:
        // every assignment answers (x, 0) and claims 999; the best is 3 at (3, 0).
        let figure = try await IntegerEnumeration.mixedOptimum(
            of: lp, lp: answering { x in optimal([x, 0], objective: 999) })
        #expect(figure?.objective == 3 && figure?.point == [3, 0])
        #expect(calls == 4)

        // An infeasible assignment is passed over, wherever it comes: only x = 2 has a point.
        calls = 0
        let one = try await IntegerEnumeration.mixedOptimum(
            of: lp, lp: answering { x in x == 2 ? optimal([2, 0.5]) : SolveRecord(status: .infeasible) })
        #expect(one?.objective == 2.5 && one?.point == [2, 0.5])
        #expect(calls == 4)

        // An objective that is not a finite number, at the first assignment: no optimum, at
        // once. (A NaN that became the incumbent would never be replaced.)
        for bad in [Double.nan, .infinity, -.infinity] {
            calls = 0
            let answer = try await IntegerEnumeration.mixedOptimum(
                of: lp, lp: answering { x in optimal([x, x == 0 ? bad : 0]) })
            #expect(answer == nil, "t = \(bad)")
            #expect(calls == 1, "t = \(bad)")
        }

        // "Optimal" without a point, or with a point of another length: no optimum, at once,
        // though the assignments after it have one.
        for point in [nil, [1], [1, 0, 0]] as [[Double]?] {
            calls = 0
            let answer = try await IntegerEnumeration.mixedOptimum(
                of: lp, lp: answering { x in x == 1 ? optimal(point) : optimal([x, 0]) })
            #expect(answer == nil, "\(String(describing: point))")
            #expect(calls == 2, "\(String(describing: point))")
        }

        // Every status that is neither "optimal" nor "infeasible" ends the list with `nil`,
        // a stopped solve with a feasible point too.
        let unsettled: [SolveRecord] = [
            SolveRecord(status: .unbounded),
            SolveRecord(status: .infeasibleOrUnbounded),
            SolveRecord(status: .feasible(stoppedBy: .timeLimit), objectiveValue: 1, primal: [1, 0]),
            SolveRecord(status: .noSolution(stoppedBy: .iterationLimit)),
            SolveRecord(status: .numericalFailure("stub")),
        ]
        for record in unsettled {
            calls = 0
            let answer = try await IntegerEnumeration.mixedOptimum(
                of: lp, lp: answering { x in x == 1 ? record : optimal([x, 0]) })
            #expect(answer == nil, "\(record.status)")
            #expect(calls == 2, "\(record.status)")
        }
    }

    /// Finding 5: a bound of an integer column beyond 2⁵³, and a box whose number of
    /// assignments overflows, are refused and trap nothing. Mutants: the 2⁵³ guard removed;
    /// the product taken without its overflow check.
    @Test func aBoxThatCannotBeCountedIsRefused() async throws {
        var asked: [Double] = []
        // A stub: the first column as it is fixed, the others at their lower bounds.
        let stub: (CompiledLP) async throws -> SolveRecord = { assignment in
            asked.append(assignment.xl[0])
            return SolveRecord(status: .optimal, primal: assignment.xl)
        }
        let top = 9_007_199_254_740_992.0  // 2⁵³
        func model(xl: Double, xu: Double) -> CompiledLP {
            denseMIP(c: [0, 1], rows: [[0, 1]], rl: [-inf], ru: [2.5], xl: [xl, 0], xu: [xu, 1], integer: [0])
        }
        // A bound that no `Int` holds, and the first double beyond 2⁵³: refused, no LP.
        #expect(try await IntegerEnumeration.mixedOptimum(of: model(xl: 0, xu: 1e300), lp: stub) == nil)
        #expect(try await IntegerEnumeration.mixedOptimum(of: model(xl: -1e300, xu: 0), lp: stub) == nil)
        #expect(try await IntegerEnumeration.mixedOptimum(of: model(xl: top - 1, xu: top + 2), lp: stub) == nil)
        #expect(asked.isEmpty)
        // At 2⁵³ itself the column is listed: 2⁵³ − 1 and 2⁵³.
        let edge = try await IntegerEnumeration.mixedOptimum(of: model(xl: top - 1, xu: top), lp: stub)
        #expect(asked == [top - 1, top])
        #expect(edge?.objective == 0 && edge?.point == [top - 1, 0])
        // Two integer columns of 2⁵⁴ + 1 values each: their product is beyond `Int`.
        asked = []
        let wide = denseMIP(
            c: [0, 0, 1], rows: [[0, 0, 1]], rl: [-inf], ru: [1], xl: [-top, -top, 0], xu: [top, top, 1],
            integer: [0, 1])
        #expect(try await IntegerEnumeration.mixedOptimum(of: wide, limit: .max, lp: stub) == nil)
        #expect(asked.isEmpty)
    }
}

extension MIRCutTests {
    // MARK: Review of CUT-19.2 (the worst violation)

    /// A stub in place of the solver for `worstCutViolation` on `x + t ≤ 2.5`, x in 0…3: it
    /// answers by the value x is fixed at and counts its calls.
    private static func worst(
        _ calls: inout Int, columns: [Int32] = [0], coefficients: [Double] = [-1], atLeast: Double = -2,
        answer: @escaping (Double) throws -> SolveRecord
    ) async throws -> Double? {
        var count = 0
        defer { calls = count }
        return try await IntegerEnumeration.worstCutViolation(
            columns: columns, coefficients: coefficients, atLeast: atLeast, on: twoColumnModel()
        ) { assignment in
            count += 1
            return try answer(assignment.xl[0])
        }
    }

    private static func optimalAt(_ point: [Double]?) -> SolveRecord { SolveRecord(status: .optimal, primal: point) }

    /// Finding 3: a solve that is stopped or fails settles nothing, and the answer is `nil` at
    /// once, though the assignments after it have a number. Mutant: `default: break`, which
    /// counts such an assignment as infeasible.
    @Test func aSolveWithoutAnAnswerGivesNoWorstViolation() async throws {
        let unsettled: [SolveRecord] = [
            SolveRecord(status: .infeasibleOrUnbounded),
            SolveRecord(status: .feasible(stoppedBy: .timeLimit), objectiveValue: -1, primal: [1, 0]),
            SolveRecord(status: .noSolution(stoppedBy: .iterationLimit)),
            SolveRecord(status: .numericalFailure("stub")),
        ]
        for record in unsettled {
            var calls = 0
            // The cut −x ≥ −2: the stub answers (x, 0), which gives −2, …; x = 1 is unsettled.
            let answer = try await Self.worst(&calls) { x in x == 1 ? record : Self.optimalAt([x, 0]) }
            #expect(answer == nil, "\(record.status)")
            #expect(calls == 2, "\(record.status)")
        }
        // With every assignment settled the same stub gives the number: −2 + x at x = 3.
        var calls = 0
        let settled = try await Self.worst(&calls) { x in Self.optimalAt([x, 0]) }
        #expect(settled == 1 && calls == 4)
    }

    /// Finding 4 (a) and (b): "optimal" without a point of the model's length, or with a point
    /// at which the activity is a NaN, gives `nil` at once, first or later in the list.
    /// Mutants: the length not looked at; such an answer passed over; the NaN guard removed.
    @Test func anOptimalAnswerWithoutAUsablePointGivesNoWorstViolation() async throws {
        for point in [nil, [1], [1, 0, 0], [.nan, 0]] as [[Double]?] {
            for at in [0.0, 1.0] {
                var calls = 0
                let answer = try await Self.worst(&calls) { x in
                    x == at ? Self.optimalAt(point) : Self.optimalAt([x, 0])
                }
                #expect(answer == nil, "\(String(describing: point)) at x = \(at)")
                #expect(calls == Int(at) + 1, "\(String(describing: point)) at x = \(at)")
            }
        }
    }

    /// Finding 4 (c): the coefficients of one column are summed before anything is solved, and
    /// a sum that is not finite gives `nil` without an LP. Mutant: the guard on the summed
    /// coefficients removed.
    @Test func coefficientsThatSumToInfinityGiveNoWorstViolation() async throws {
        var calls = 0
        let answer = try await Self.worst(
            &calls, columns: [1, 1], coefficients: [1e308, 1e308], atLeast: 0
        ) { x in Self.optimalAt([x, 0]) }
        #expect(answer == nil)
        #expect(calls == 0)
        // Two that cancel are a column the cut does not hold: −x + 1e308·t − 1e308·t ≥ −2.
        let cancelled = try await Self.worst(
            &calls, columns: [0, 1, 1], coefficients: [-1, 1e308, -1e308], atLeast: -2
        ) { x in Self.optimalAt([x, 1]) }
        #expect(cancelled == 1 && calls == 4)
    }

    /// Finding 4 (d): what the closure throws comes out, at the assignment that threw.
    /// Mutant: `try?` with `nil` for a throw.
    @Test func theWorstViolationRethrows() async {
        struct Stop: Error {}
        var calls = 0
        await #expect(throws: Stop.self) {
            _ = try await Self.worst(&calls) { x in
                if x == 1 { throw Stop() }
                return Self.optimalAt([x, 0])
            }
        }
        #expect(calls == 2)
    }

    /// Findings 4 (e) and 5: the first assignment that ends the list decides. An unbounded one
    /// gives `+∞` at once, whatever comes after it; an unsettled one before it gives `nil`.
    /// Mutant: `+∞` kept as the worst so far and the list gone on with.
    @Test func theFirstAssignmentThatEndsTheListDecides() async throws {
        let unbounded = SolveRecord(status: .unbounded)
        let failed = SolveRecord(status: .numericalFailure("stub"))
        var calls = 0
        let first = try await Self.worst(&calls) { x in x == 0 ? unbounded : failed }
        #expect(first == .infinity && calls == 1)
        let second = try await Self.worst(&calls) { x in x == 0 ? failed : unbounded }
        #expect(second == nil && calls == 1)
        // After a settled assignment too: (0, 0) gives −2, then x = 1 is unbounded.
        let later = try await Self.worst(&calls) { x in
            x == 0 ? Self.optimalAt([0, 0]) : x == 1 ? unbounded : failed
        }
        #expect(later == .infinity && calls == 2)
    }
}

extension MIRCutTests {
    // MARK: Review of CUT-19.3 (the base inequalities)

    /// Finding 2: a stored −0.0 is no term either, on both sides of a row. Mutant: the test for
    /// a zero entry removed from `mirBases` (with the row's own test, whose zero is now stored).
    @Test func aStoredNegativeZeroIsNoTerm() {
        // Row 0: −0.0·x + 3y ≤ 5. Row 1: 1 ≤ 2x + 0·y, as −2x ≤ −1. Column by column.
        let a = SparseCSC(rows: 2, cols: 2, colStart: [0, 2, 4], rowIndex: [0, 1, 0, 1], values: [-0.0, 2, 3, 0])
        let lp = CompiledLP(
            a: a, c: [0, 0], xl: [0, 0], xu: [1, 1], rl: [-inf, 1], ru: [5, inf], integerColumns: [])
        #expect(lp.aT.values.count == 4, "both zeros are stored")
        #expect(MIRCuts.mirBases(row: 0, lp: lp) == [MIRBase(columns: [1], coefficients: [3], rhs: 5)])
        #expect(MIRCuts.mirBases(row: 1, lp: lp) == [MIRBase(columns: [0], coefficients: [-2], rhs: -1)])
    }

    /// Finding 3: what `isWellFormed` checks, on bases built by hand. Mutants: the property
    /// always true; the order not looked at; the counts not looked at.
    @Test func whatAWellFormedBaseIs() {
        #expect(MIRBase(columns: [0, 2], coefficients: [1, -1], rhs: 0).isWellFormed)
        #expect(MIRBase(columns: [], coefficients: [], rhs: 0).isWellFormed)
        // Columns out of order, a column twice, more columns than coefficients, and fewer.
        #expect(!MIRBase(columns: [1, 0], coefficients: [1, 1], rhs: 0).isWellFormed)
        #expect(!MIRBase(columns: [1, 1], coefficients: [1, 1], rhs: 0).isWellFormed)
        #expect(!MIRBase(columns: [0, 1], coefficients: [1], rhs: 0).isWellFormed)
        #expect(!MIRBase(columns: [0], coefficients: [1, 1], rhs: 0).isWellFormed)
        // A zero coefficient is promised away by the type and not looked for by the property.
        #expect(MIRBase(columns: [0], coefficients: [0], rhs: 0).isWellFormed)
    }

    /// Finding 4: a side that is infinite the wrong way round is no side, like one that is
    /// infinite the usual way. Mutants: `rl > −∞` and `ru < +∞` in place of "finite".
    @Test func aSideThatIsInfiniteEitherWayIsNoSide() {
        // x + y with rl = +∞, ru = 2; with rl = 1, ru = −∞; with rl = +∞, ru = −∞.
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1], [1, 1], [1, 1]], rl: [inf, 1, inf], ru: [2, -inf, -inf], xu: [1, 1],
            integer: [])
        #expect(MIRCuts.mirBases(row: 0, lp: lp) == [MIRBase(columns: [0, 1], coefficients: [1, 1], rhs: 2)])
        #expect(MIRCuts.mirBases(row: 1, lp: lp) == [MIRBase(columns: [0, 1], coefficients: [-1, -1], rhs: -1)])
        #expect(MIRCuts.mirBases(row: 2, lp: lp).isEmpty)
    }
}

extension MIRCutTests {
    // MARK: Review of CUT-19.4 (the variable upper bounds)

    /// The bounds read from one row on a continuous column (0, in [0, 10]) and a binary (1).
    private static func vub(_ row: [Double], rl: Double, ru: Double) -> [Int32: (binary: Int32, bound: Double)] {
        MIRCuts.variableUpperBounds(
            of: denseMIP(c: [0, 0], rows: [row], rl: [rl], ru: [ru], xu: [10, 1], integer: [1]))
    }

    /// Finding 1: each side is read with one pair of signs, and the other three give nothing.
    /// Mutants: the sign of `a_x` not looked at on the upper side; the sign of `a_x`, and that
    /// of `a_y`, not looked at on the lower side.
    @Test func eachSideIsReadWithOnePairOfSigns() {
        // The upper side, a_x·x + a_y·y ≤ 0.
        #expect(Self.vub([1, -5], rl: -inf, ru: 0)[0]?.bound == 5)  // x ≤ 5y
        #expect(Self.vub([1, 5], rl: -inf, ru: 0).isEmpty)  // x ≤ −5y: not above 0
        #expect(Self.vub([-1, 5], rl: -inf, ru: 0).isEmpty)  // x ≥ 5y: a bound from below
        #expect(Self.vub([-1, -5], rl: -inf, ru: 0).isEmpty)  // x ≥ −5y: (10, 0) is a point, x ≤ 5y fails there
        // The lower side, 0 ≤ a_x·x + a_y·y.
        #expect(Self.vub([-1, 5], rl: 0, ru: inf)[0]?.bound == 5)  // x ≤ 5y
        #expect(Self.vub([-1, -5], rl: 0, ru: inf).isEmpty)  // x ≤ −5y
        #expect(Self.vub([1, -5], rl: 0, ru: inf).isEmpty)  // x ≥ 5y
        #expect(Self.vub([1, 5], rl: 0, ru: inf).isEmpty)  // x ≥ −5y: (10, 0) again
    }

    /// Finding 3: a side below 0 states `x ≤ u·y − c`, which is stronger than `x ≤ u·y`; it is
    /// left unread, because the specification's row reads sides of 0. (A choice, pinned here;
    /// the theorem `V6_nonzero_side` is about a side above 0.)
    @Test func aSideBelowZeroIsLeftUnread() {
        #expect(Self.vub([1, -5], rl: -inf, ru: -1).isEmpty)  // x ≤ 5y − 1
        #expect(Self.vub([-1, 5], rl: 0.5, ru: inf).isEmpty)  // x ≤ 5y − 0.5
        #expect(Self.vub([1, -5], rl: -inf, ru: 1).isEmpty)  // x ≤ 5y + 1: V6
    }

    /// Finding 5: an entry that is infinite or a NaN, and a quotient beyond the largest
    /// double, give no bound. Mutants: the guard on finite entries removed (an infinite `a_x`
    /// then stores the smallest double above 0); the guard on a finite quotient removed.
    @Test func entriesThatAreNotFiniteAndAQuotientThatOverflowsGiveNoBound() {
        #expect(Self.vub([.infinity, -5], rl: -inf, ru: 0).isEmpty)
        #expect(Self.vub([1, -.infinity], rl: -inf, ru: 0).isEmpty)
        #expect(Self.vub([-.infinity, 5], rl: 0, ru: inf).isEmpty)
        #expect(Self.vub([.nan, -5], rl: -inf, ru: 0).isEmpty)
        #expect(Self.vub([1, .nan], rl: -inf, ru: 0).isEmpty)
        // 1e300 / 1e-10 is beyond the largest double; 1e300 / 1 is not.
        #expect(Self.vub([1e-10, -1e300], rl: -inf, ru: 0).isEmpty)
        #expect(Self.vub([1, -1e300], rl: -inf, ru: 0)[0]?.bound == 1e300)
    }

    /// Finding 6 (a): an entry that is stored as 0 is no entry of the row: `x − 5y + 0·z ≤ 0`
    /// is read as `x − 5y ≤ 0`. Mutant: every stored entry counted.
    @Test func aStoredZeroIsNoEntryOfTheRow() {
        // Columns x (continuous), y (binary), z (continuous); the matrix by its arrays, so
        // that the zero is stored. Row 1 has the zero first: 0·x + z − 3y ≤ 0.
        let a = SparseCSC(
            rows: 2, cols: 3, colStart: [0, 2, 4, 6], rowIndex: [0, 1, 0, 1, 0, 1], values: [1, 0, -5, -3, 0, 1])
        let lp = CompiledLP(
            a: a, c: [0, 0, 0], xl: [0, 0, 0], xu: [10, 1, 10], rl: [-inf, -inf], ru: [0, 0], integerColumns: [1])
        #expect(lp.aT.values.count == 6, "both zeros are stored")
        let found = MIRCuts.variableUpperBounds(of: lp)
        #expect(found.count == 2)
        #expect(found[0]?.binary == 1 && found[0]?.bound == 5)
        #expect(found[2]?.binary == 1 && found[2]?.bound == 3)
    }

    /// Finding 6 (b): a scaled working copy stops the process. Mutant: the precondition removed.
    @Test func theVariableUpperBoundsOfAScaledProblemStopTheProcess() async {
        let lp = denseMIP(c: [1, 1], rows: [[4, -20]], rl: [-inf], ru: [0], xu: [10, 1], integer: [1])
        #expect(Scaler.scale(lp, mode: .equilibration).scaling != nil, "the copy below is a scaled one")
        #expect(MIRCuts.variableUpperBounds(of: lp)[0]?.bound == 5, "and the problem itself is read")
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(
                c: [1, 1], rows: [[4, -20]], rl: [-Double.infinity], ru: [0], xu: [10, 1], integer: [1])
            _ = MIRCuts.variableUpperBounds(of: Scaler.scale(lp, mode: .equilibration))
        }
    }

    /// Finding 2, a fact for CUT-20: the bound holds at the points that satisfy its row
    /// exactly. At a point admitted with a tolerance on the row the distance `u·y − x` is
    /// below 0 by the tolerance over `|a_x|`: here by 0.001 for a row missed by 1e-9.
    @Test func atAPointAdmittedWithAToleranceTheDistanceIsBelowZero() {
        // 1e-6·x − 5e-6·y ≤ 0 reads x ≤ 5y, the 5 rounded upward. At (0.001, 0) the row's
        // activity is 1e-9.
        let lp = denseMIP(c: [0, 0], rows: [[1e-6, -5e-6]], rl: [-inf], ru: [0], xu: [10, 1], integer: [1])
        let bound = MIRCuts.variableUpperBounds(of: lp)[0]?.bound
        #expect(bound != nil && bound! >= 5 && bound! <= 5.000_000_000_000_01)
        let point = [0.001, 0.0]
        let missed = lp.maxViolation(at: point)
        #expect(missed.bounds == 0 && missed.rows > 0 && missed.rows <= 1.000_000_1e-9)
        if let bound { #expect(bound * point[1] - point[0] == -0.001) }
    }
}

extension MIRCutTests {
    // MARK: Review of CUT-19.5 (the continuous substitution)

    /// The kinds of the continuous terms of a substituted row.
    private static func kinds(_ row: ContinuousSubstitution?) -> [ContinuousSubstitution.Kind]? {
        row?.continuousTerms.map(\.kind)
    }

    /// Finding 3: a column exactly `vubTightness` from its variable bound is tight, and one
    /// double farther it is not. Mutant: `<` for `<=` in the test of tightness.
    @Test func aColumnExactlyAtTheTightnessIsTight() {
        let lp = Self.continuousModel()
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        let base = MIRBase(columns: [2, 4], coefficients: [0.5, 3], rhs: 10)
        // y* = 0 and v* = −1e-6: |8·0 − (−1e-6)| is the tightness exactly.
        var point: [Double] = [2, 5, -1e-6, 0, 1.5, 0]
        #expect(abs(8 * point[5] - point[2]) == MIRCuts.vubTightness)
        #expect(
            Self.kinds(MIRCuts.substituteContinuous(base, x: point, lp: lp, vubs: vubs))
                == [.variableUpperBound(binary: 5, bound: 8)])
        point[2] = (-1e-6).nextDown
        #expect(Self.kinds(MIRCuts.substituteContinuous(base, x: point, lp: lp, vubs: vubs)) == [.lowerBound])
    }

    /// Findings 4 and 1 of the review of CUT-19.5, as the closing review of the group left
    /// them (its finding 1): the coefficient of a binary is its own plus its gains, held to
    /// second order and stored not above the exact sum. Before the repair it was summed to
    /// nearest in the order of the base, and this row gave 2 where the exact sum is 3.
    @Test func theCoefficientOfABinaryIsTheExactSumWhereThatIsADouble() {
        // Columns: 0 y binary; 1 and 2 continuous, each with the bound 1·y, handed in.
        let lp = denseMIP(c: [0, 0, 0], rows: [[1, 1, 1]], rl: [-inf], ru: [inf], xu: [1, 1, 1], integer: [0])
        let vubs: [Int32: (binary: Int32, bound: Double)] = [1: (binary: 0, bound: 1), 2: (binary: 0, bound: 1)]
        // y + 1e16·v₁ − (1e16 − 2)·v₂ ≤ 0: own 1, gains 1e16 and −(1e16 − 2). To nearest, the
        // three orders of the sum give 2, 4 and 3; the exact sum is 3.
        let big = 1e16
        #expect((1 + big) - (big - 2) == 2 && (1 - (big - 2)) + big == 4 && (big - (big - 2)) + 1 == 3)
        let row = MIRCuts.substituteContinuous(
            MIRBase(columns: [0, 1, 2], coefficients: [1, big, -(big - 2)], rhs: 0), x: [1, 1, 1], lp: lp, vubs: vubs)
        #expect(row?.integerColumns == [0])
        #expect(row?.integerCoefficients == [3])
        #expect(row?.continuousTerms.map(\.coefficient) == [-big, big - 2])
        // A coefficient that cancels to nearest. −y + 1e16·v₁ − 1e16·v₂ ≤ 0: exactly y keeps
        // −1, and (−1 + 1e16) − 1e16 is 0 in doubles. Left out, the row would be stronger
        // than the base by 1 at y = 1.
        let cancelled = MIRCuts.substituteContinuous(
            MIRBase(columns: [0, 1, 2], coefficients: [-1, big, -big], rhs: 0), x: [1, 1, 1], lp: lp, vubs: vubs)
        #expect(cancelled?.integerColumns == [0])
        #expect(cancelled?.integerCoefficients == [-1])
    }

    /// Finding 1 of the review of CUT-19.5 and of the closing review: a right-hand side is
    /// stored not below the exact one, and is the exact one where that is a double. Before
    /// the repair the products were taken off to nearest, one by one.
    @Test func aSideThatCancelsKeepsWhatIsLeft() {
        // 0.1·x ≤ b with b the double product 0.1·xl and x at its lower bound xl = 10,000,001:
        // exactly the side left is b − 0.1·xl, the rounding of that product (1355443/2⁵⁵,
        // about 3.8e-11), which is a double. To nearest it is 0, and the row says x ≤ xl where
        // the base lets x go 3.8e-10 above it.
        let xl = 10_000_001.0
        let b = 0.1 * xl
        #expect(b.addingProduct(-0.1, xl) == 0x14AEB3p-55)
        let one = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [inf], xl: [xl], xu: [inf], integer: [])
        let side = MIRCuts.substituteContinuous(
            MIRBase(columns: [0], coefficients: [0.1], rhs: b), x: [xl], lp: one, vubs: [:])
        #expect(side?.rhs == 0x14AEB3p-55)
        #expect(Self.kinds(side) == [.lowerBound])
    }

    // MARK: The closing review of CUT-19, finding 1 (a stored row that is stronger than its base)

    /// The reviewer's row. `0.1·z + 0.1·x₁ − 0.1·x₂ ≤ 0.30000000000000004` with x₁ and x₂ in
    /// [6e15, 6e15 + 10]: both are shifted from 6e15 and the two products cancel exactly, so
    /// the side stays. To nearest, `b − 6e14` is a multiple of 1/8 and 0.25 came back: the
    /// point (3, 6e15, 6e15) of the base was outside the stored row, and §6.10 step 3 with
    /// δ = 0.1 made of it the cut `z + x₁ − x₂ ≤ 2`, which that point violates.
    @Test func theSideOfTheReviewersRowIsKept() {
        let b = 0.30000000000000004
        let low = 6e15
        let base = MIRBase(columns: [0, 1, 2], coefficients: [0.1, 0.1, -0.1], rhs: b)
        let point: [Double] = [2.5, low + 1, low + 1]
        // The integer columns (CUT-19.6).
        let integers = denseMIP(
            c: [0, 0, 0], rows: [[1, 1, 1]], rl: [-inf], ru: [inf], xl: [0, low, low], xu: [10, low + 10, low + 10],
            integer: [0, 1, 2])
        let first = MIRCuts.substituteContinuous(base, x: point, lp: integers, vubs: [:])
        #expect(first?.rhs == b)
        let row = first.flatMap { MIRCuts.substituteIntegers($0, x: point, lp: integers) }
        #expect(row?.integerTerms.map(\.complemented) == [false, false, false])
        #expect(row?.integerTerms.map(\.coefficient) == [0.1, 0.1, -0.1])
        #expect(row?.rhs == b)
        // The point (3, 6e15, 6e15) is x̄ = (3, 0, 0): 0.1·3 is at most the side stored.
        if let row { #expect(0.1 * 3 <= row.rhs) }
        // The same row on continuous columns (CUT-19.5), each measured from its lower bound.
        let continuous = denseMIP(
            c: [0, 0, 0], rows: [[1, 1, 1]], rl: [-inf], ru: [inf], xl: [0, low, low], xu: [10, low + 10, low + 10],
            integer: [0])
        let other = MIRCuts.substituteContinuous(base, x: point, lp: continuous, vubs: [:])
        #expect(Self.kinds(other) == [.lowerBound, .lowerBound])
        #expect(other?.rhs == b)
    }

    /// A side that does not cancel: the number stored is the least double that is not below
    /// the exact one. `0.3·x ≤ b` with x at its upper bound 1e9 and b the double `0.7 + 0.3e9`:
    /// the exact side left, `b − 0.3·1e9`, is no double. The test decides both inequalities
    /// exactly: `b − p` and `r − (b − p)` are exact differences of near doubles, `e` is the
    /// exact remainder of the product p, and the sign of a sum of two doubles is exact.
    @Test func aSideThatDoesNotCancelIsTheLeastDoubleNotBelowTheExactOne() {
        let (a, upper) = (0.3, 1e9)
        let p = a * upper
        let e = (-p).addingProduct(a, upper)  // a·upper = p + e
        let b = 0.7 + p
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [inf], xl: [0], xu: [upper], integer: [])
        let row = MIRCuts.substituteContinuous(
            MIRBase(columns: [0], coefficients: [a], rhs: b), x: [upper], lp: lp, vubs: [:])
        #expect(Self.kinds(row) == [.upperBound])
        if let r = row?.rhs {
            // exact = (b − p) − e. r ≥ exact:
            #expect((r - (b - p)) + e >= 0, "the side stored is below the exact one")
            // and the double below r is below the exact one:
            #expect((r.nextDown - (b - p)) + e < 0, "more than the rounding was given away")
        }
    }

    /// A gain that is no double: the coefficient stored is the greatest double that is not
    /// above the exact one. `0.1·v` with `v ≤ 3·y` gives y the exact product of the doubles 0.1
    /// and 3, which is below the double product 0.30000000000000004. The test decides both
    /// inequalities exactly: `e` is the exact remainder of the product p, and a difference of
    /// near doubles is exact.
    @Test func theCoefficientOfABinaryIsTheGreatestDoubleNotAboveTheExactSum() {
        let lp = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [-inf], ru: [inf], xu: [1, 10], integer: [0])
        let vubs: [Int32: (binary: Int32, bound: Double)] = [1: (binary: 0, bound: 3)]
        let row = MIRCuts.substituteContinuous(
            MIRBase(columns: [1], coefficients: [0.1], rhs: 1), x: [1, 3], lp: lp, vubs: vubs)
        #expect(Self.kinds(row) == [.variableUpperBound(binary: 0, bound: 3)])
        #expect(row?.integerColumns == [0])
        let p = 0.1 * 3
        let e = (-p).addingProduct(0.1, 3)  // 0.1·3 = p + e, and e is below 0
        #expect(e < 0)
        if let g = row?.integerCoefficients.first {
            #expect(g - p <= e, "the coefficient stored is above the exact one")
            #expect(g.nextUp - p > e, "more than the rounding was given away")
        }
        #expect(row?.rhs == 1)
    }

    /// Pairs of columns whose products cancel exactly leave the side as it was, whatever the
    /// size of the bounds: 200 rows, each with one to three pairs `a·x − a·x′` on columns with
    /// the same bounds, of size 1e12 to 9e15, and one small integer column. Exactly the side
    /// left is the base's, b. The side stored is never below b; it is b itself on most rows,
    /// and above it by no more than 4e-15 on the others: there the remainders of the products
    /// are of size 1 and an addition of them into the low part of the sum rounded (2⁻⁵³ a
    /// time), which the sum's `error` holds and the stored side pays twice over. (To nearest,
    /// before the repair, the side came back off by up to the rounding of the products, which
    /// is 1/8 at 1e15.) As first written the test asked for b or the next double; what rounds
    /// in the low part is several units in the last place of a side near 0.1, and the bound
    /// here is the one the accounting gives.
    @Test func sidesThatCancelArePreserved() {
        var generator = SeededGenerator(seed: 0xC07_19_6)
        var failures = 0
        var exact = 0
        var worst = 0.0
        for _ in 0..<200 {
            let pairs = Int.random(in: 1...3, using: &generator)
            let n = 1 + 2 * pairs
            var xl = [Double](repeating: 0, count: n)
            var xu = [Double](repeating: 10, count: n)
            var coefficients = [Double](repeating: 0, count: n)
            var point = [Double](repeating: 2.5, count: n)
            var integer: [Int] = [0]
            coefficients[0] = Double.random(in: 0.05...2, using: &generator)
            for k in 0..<pairs {
                let bound = Double(Int.random(in: 1_000_000_000_000...9_000_000_000_000_000, using: &generator))
                let a = Double.random(in: 0.01...3, using: &generator)
                let atUpper = Bool.random(using: &generator)
                let isInteger = Bool.random(using: &generator)
                for (j, sign) in [(1 + 2 * k, 1.0), (2 + 2 * k, -1.0)] {
                    // Either both from the lower bound `bound`, or both from the upper bound.
                    (xl[j], xu[j]) = atUpper ? (bound - 1024, bound) : (bound, bound + 1024)
                    coefficients[j] = sign * a
                    point[j] = atUpper ? bound - 2 : bound + 2
                    if isInteger { integer.append(j) }
                }
            }
            let b = Double.random(in: 0.1...5, using: &generator)
            let lp = denseMIP(
                c: [Double](repeating: 0, count: n), rows: [[Double](repeating: 1, count: n)], rl: [-inf], ru: [inf],
                xl: xl, xu: xu, integer: integer.sorted())
            let base = MIRBase(columns: (0..<n).map { Int32($0) }, coefficients: coefficients, rhs: b)
            let row = MIRCuts.substituteContinuous(base, x: point, lp: lp, vubs: [:])
                .flatMap { MIRCuts.substituteIntegers($0, x: point, lp: lp) }
            // Exactly the side is b. Stored: not below it, and above it by 4e-15 at most.
            guard let rhs = row?.rhs, rhs >= b, rhs - b <= 4e-15 else {
                failures += 1
                continue
            }
            if rhs == b { exact += 1 }
            worst = max(worst, rhs - b)
        }
        #expect(failures == 0)
        // Measured on 2026-12-18: 192 of the 200 sides are b itself, the worst is 4.4e-16 above.
        #expect(exact >= 180, "\(exact) of 200 sides are kept exactly; the worst is \(worst) above")
    }

    /// Finding 2: the tightness of a variable bound is absolute and in the column's own unit;
    /// it is not the tolerance of the bound's row, and it is below one unit in the last place
    /// where `u·y` is large.
    @Test func theTightnessIsAbsoluteInTheColumnsOwnUnit() {
        // (a) 0.01·v − y ≤ 0 reads v ≤ 100·y. A point that misses that row by 1e-6 has v
        // 1e-4 above 100·y: not tight, and v is measured from its lower bound.
        let small = denseMIP(c: [0, 0], rows: [[0.01, -1]], rl: [-inf], ru: [0], xu: [200, 1], integer: [1])
        let smallBounds = MIRCuts.variableUpperBounds(of: small)
        #expect(smallBounds[0]?.bound == 100)
        let over: [Double] = [50 + 1e-4, 0.5]
        let missed = small.maxViolation(at: over).rows
        #expect(missed > 0.99e-6 && missed < 1.01e-6)
        let base = MIRBase(columns: [0, 1], coefficients: [1, 1], rhs: 100)
        #expect(Self.kinds(MIRCuts.substituteContinuous(base, x: over, lp: small, vubs: smallBounds)) == [.lowerBound])
        // (b) v ≤ 2³⁴·y with y* = 1 and v* the double below 2³⁴: 1.9e-6 from its bound, one
        // unit in the last place, and not tight.
        let large = denseMIP(
            c: [0, 0], rows: [[1, -0x1p34]], rl: [-inf], ru: [0], xu: [0x1p35, 1], integer: [1])
        let largeBounds = MIRCuts.variableUpperBounds(of: large)
        #expect(largeBounds[0]?.bound == 0x1p34)
        let below: [Double] = [(0x1p34).nextDown, 1]
        #expect(large.maxViolation(at: below).rows == 0)
        #expect(0x1p34 - below[0] == 0x1p-19)
        #expect(Self.kinds(MIRCuts.substituteContinuous(base, x: below, lp: large, vubs: largeBounds)) == [.lowerBound])
        // On the bound itself it is tight.
        #expect(
            Self.kinds(MIRCuts.substituteContinuous(base, x: [0x1p34, 1], lp: large, vubs: largeBounds))
                == [.variableUpperBound(binary: 1, bound: 0x1p34)])
    }

    /// Finding 5: a term of a base built by hand with the coefficient 0 is no term, on a free
    /// column too; an entry or a side that is not finite gives no substituted form. Mutants:
    /// the zero term not skipped; the test of a finite side removed; the test of a finite
    /// coefficient removed.
    @Test func zeroTermsAreSkippedAndWhatIsNotFiniteGivesNoForm() {
        let lp = Self.continuousModel()
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        let point: [Double] = [2, 5, 4, 0, 1.5, 0.5]
        func row(_ columns: [Int32], _ coefficients: [Double], _ rhs: Double) -> ContinuousSubstitution? {
            MIRCuts.substituteContinuous(
                MIRBase(columns: columns, coefficients: coefficients, rhs: rhs), x: point, lp: lp, vubs: vubs)
        }
        // 0·x + 0·f + 3z ≤ 10: the free column f disqualifies no row it is not in.
        #expect(
            row([0, 3, 4], [0, 0, 3], 10)
                == ContinuousSubstitution(integerColumns: [4], integerCoefficients: [3], continuousTerms: [], rhs: 10))
        // 0·z: an integer column with the coefficient 0 is not stored.
        #expect(row([0, 4], [2, -0.0], 10)?.integerColumns == [])
        // An integer coefficient that is infinite or a NaN.
        #expect(row([4], [.infinity], 1) == nil)
        #expect(row([4], [.nan], 1) == nil)
        // A continuous one: through the side (x at its lower bound 1, w at its upper bound 6).
        #expect(row([0, 4], [.infinity, 3], 10) == nil)
        #expect(row([1, 4], [.nan, 3], 10) == nil)
        // Through a gain (v on its variable bound: 8·0.5 = 4).
        #expect(row([2, 4], [.infinity, 3], 10) == nil)
        #expect(row([2, 4], [-.infinity, 3], 10) == nil)
        // A side that is not finite.
        #expect(row([4], [1], .infinity) == nil)
        #expect(row([4], [1], .nan) == nil)
    }

    /// Finding 6: the flags handed in must agree with the mask the variable bounds were read
    /// with, and nothing checks it. A binary of a bound that is used comes out among the
    /// integer columns whatever its flag says; flagged continuous and held by the base, it
    /// comes out a second time, as a continuous term. (The row is still the base.)
    @Test func aBinaryFlaggedContinuousComesOutTwice() {
        let lp = Self.continuousModel()
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        let point: [Double] = [2, 5, 4, 0, 1.5, 0.5]
        var flags = lp.integerMask()
        flags[5] = false
        // 0.5v + 3z − y ≤ 10: v = 8y − t as with the true flags, and y gains 4. y's own −1
        // is a continuous term from the lower bound 0 (0.5 is as far from 1: a tie).
        let row = MIRCuts.substituteContinuous(
            MIRBase(columns: [2, 4, 5], coefficients: [0.5, 3, -1], rhs: 10), x: point, lp: lp, vubs: vubs,
            integer: flags)
        #expect(
            row
                == ContinuousSubstitution(
                    integerColumns: [4, 5], integerCoefficients: [3, 4],
                    continuousTerms: [
                        .init(column: 2, coefficient: -0.5, kind: .variableUpperBound(binary: 5, bound: 8)),
                        .init(column: 5, coefficient: -1, kind: .lowerBound),
                    ], rhs: 10))
        // And a column flagged integer is never measured from its variable bound.
        flags = lp.integerMask()
        flags[2] = true
        let kept = MIRCuts.substituteContinuous(
            MIRBase(columns: [2, 4], coefficients: [0.5, 3], rhs: 10), x: point, lp: lp, vubs: vubs, integer: flags)
        #expect(
            kept
                == ContinuousSubstitution(
                    integerColumns: [2, 4], integerCoefficients: [0.5, 3], continuousTerms: [], rhs: 10))
    }
}

extension MIRCutTests {
    // MARK: The closing review of CUT-19, finding 1: the coefficient of a binary whose gains cancel

    /// The counterpart of `sidesThatCancelArePreserved` for the coefficient of a binary: 200
    /// rows in which a binary y has its own coefficient g and one to three pairs of continuous
    /// columns `a·v − a·v′`, both on the variable bound `u·y` with u of size 1e12 to 9e15 and
    /// tight at the point. The gains `a·u − a·u` cancel exactly, so exactly the coefficient is
    /// g. The one stored is never above g; it is g itself on most rows and below it by no more
    /// than 4e-15 on the others, where an addition into the low part of the sum rounded and the
    /// sum's `error` is taken off. (A coefficient stored without that error is above g on some
    /// of these rows.)
    @Test func coefficientsWhoseGainsCancelAreNotAboveTheirOwn() {
        var generator = SeededGenerator(seed: 0xC07_19_7)
        var failures = 0
        var exact = 0
        var worst = 0.0
        for _ in 0..<200 {
            let pairs = Int.random(in: 1...3, using: &generator)
            let n = 1 + 2 * pairs
            var coefficients = [Double](repeating: 0, count: n)
            var vubs: [Int32: (binary: Int32, bound: Double)] = [:]
            let g = Double.random(in: 0.1...5, using: &generator)
            coefficients[0] = g
            for k in 0..<pairs {
                let bound = Double(Int.random(in: 1_000_000_000_000...9_000_000_000_000_000, using: &generator))
                let a = Double.random(in: 0.01...3, using: &generator)
                for (j, sign) in [(1 + 2 * k, 1.0), (2 + 2 * k, -1.0)] {
                    coefficients[j] = sign * a
                    vubs[Int32(j)] = (binary: 0, bound: bound)
                }
            }
            // y is 0 at the point and so is every v: each is on its variable bound, exactly.
            let lp = denseMIP(
                c: [Double](repeating: 0, count: n), rows: [[Double](repeating: 1, count: n)], rl: [-inf], ru: [inf],
                xu: [1] + [Double](repeating: inf, count: n - 1), integer: [0])
            let base = MIRBase(columns: (0..<n).map { Int32($0) }, coefficients: coefficients, rhs: 1)
            let row = MIRCuts.substituteContinuous(
                base, x: [Double](repeating: 0, count: n), lp: lp, vubs: vubs)
            guard let row, row.integerColumns == [0], row.continuousTerms.count == n - 1,
                let stored = row.integerCoefficients.first, stored <= g, g - stored <= 4e-15, row.rhs == 1
            else {
                failures += 1
                continue
            }
            if stored == g { exact += 1 }
            worst = max(worst, g - stored)
        }
        #expect(failures == 0)
        // Measured on 2026-12-18: 193 of the 200 are g itself, the worst is 8.9e-16 below.
        #expect(exact >= 180, "\(exact) of 200 coefficients are kept exactly; the worst is \(worst) below")
    }
}

extension MIRCutTests {
    // MARK: The closing review of CUT-19, findings 2, 5 and 6 (the integer step)

    /// Four integer columns in [0, 10].
    private static func fourIntegers() -> CompiledLP {
        denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 1, 1, 1]], rl: [-inf], ru: [inf], xu: [10, 10, 10, 10],
            integer: [0, 1, 2, 3])
    }

    /// Finding 5 a: the point of an integer column is read by its column, not by its place in
    /// the row. Mutant: `x[p]` for `x[j]`.
    @Test func thePointOfAnIntegerColumnIsReadByItsColumn() {
        // 2x₁ + 5x₃ ≤ 20 at x₁ = 1 (shifted) and x₃ = 9 (complemented); the columns at the
        // places 0 and 1 of the point, x₀ = 9 and x₁ = 1, would say the opposite of both.
        let row = MIRCuts.substituteIntegers(
            ContinuousSubstitution(integerColumns: [1, 3], integerCoefficients: [2, 5], continuousTerms: [], rhs: 20),
            x: [9, 1, 9, 9], lp: Self.fourIntegers())
        #expect(
            row
                == SubstitutedRow(
                    integerTerms: [
                        .init(column: 1, coefficient: 2, complemented: false, upper: 10),
                        .init(column: 3, coefficient: -5, complemented: true, upper: 10),
                    ], continuousTerms: [], rhs: -30))
    }

    /// Finding 5 b: the nearness is measured from the rounded bounds. x in [0, 3.5] at 1.9 is
    /// 1.9 from ⌊0⌋ and 2.1 from ⌈3.5⌉ = 4: shifted. From the bounds as they stand it would be
    /// 1.6 from 3.5 and complemented. Mutant: the bounds as they stand in the comparison.
    @Test func theNearnessOfAnIntegerColumnIsMeasuredFromTheRoundedBounds() {
        let lp = denseMIP(c: [0], rows: [[2]], rl: [-inf], ru: [7], xl: [0], xu: [3.5], integer: [0])
        let row = Self.substituted(MIRCuts.mirBases(row: 0, lp: lp)[0], at: [1.9], lp: lp)
        #expect(
            row
                == SubstitutedRow(
                    integerTerms: [.init(column: 0, coefficient: 2, complemented: false, upper: 4)],
                    continuousTerms: [], rhs: 7))
    }

    /// Finding 5 c: the continuous terms pass through the integer step as they are, in their
    /// order. Mutants: the terms reversed; the coefficient of a variable-bound term negated.
    @Test func theContinuousTermsPassThroughAsTheyAre() {
        let terms: [ContinuousSubstitution.Term] = [
            .init(column: 2, coefficient: -0.5, kind: .variableUpperBound(binary: 1, bound: 8)),
            .init(column: 0, coefficient: 3, kind: .lowerBound),
            .init(column: 3, coefficient: -7, kind: .upperBound),
        ]
        let row = MIRCuts.substituteIntegers(
            ContinuousSubstitution(integerColumns: [1], integerCoefficients: [4], continuousTerms: terms, rhs: 6),
            x: [0, 1, 0, 0], lp: Self.fourIntegers())
        #expect(row?.continuousTerms == terms)
        #expect(row?.integerTerms == [.init(column: 1, coefficient: 4, complemented: false, upper: 10)])
        #expect(row?.rhs == 6)
    }

    /// Finding 5 d: a term of an integer column with the coefficient 0 is no term, and its
    /// column disqualifies nothing, free or not. Mutant: the zero term not skipped.
    @Test func aZeroTermOfAnIntegerColumnIsNoTerm() {
        // Column 0 is a free integer column; 0·x₀ + 3x₁ ≤ 10 at x₁ = 1.
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-inf], ru: [inf], xl: [-inf, 0], xu: [inf, 5], integer: [0, 1])
        let row = MIRCuts.substituteIntegers(
            ContinuousSubstitution(integerColumns: [0, 1], integerCoefficients: [0, 3], continuousTerms: [], rhs: 10),
            x: [0, 1], lp: lp)
        #expect(
            row
                == SubstitutedRow(
                    integerTerms: [.init(column: 1, coefficient: 3, complemented: false, upper: 5)],
                    continuousTerms: [], rhs: 10))
        // With a coefficient the free column does disqualify the row.
        #expect(
            MIRCuts.substituteIntegers(
                ContinuousSubstitution(
                    integerColumns: [0, 1], integerCoefficients: [1, 3], continuousTerms: [], rhs: 10),
                x: [0, 1], lp: lp) == nil)
    }

    /// Finding 5 e: a side of the integer step that is not finite gives no row. Mutant: the
    /// test of a finite side removed.
    @Test func aSideOfTheIntegerStepThatIsNotFiniteGivesNoRow() {
        // 1e300·x ≤ 1e308 with x in [−1e10, 0] at its lower bound: the product taken off is
        // beyond the largest double.
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [inf], xl: [-1e10], xu: [0], integer: [0])
        func row(_ coefficient: Double, _ rhs: Double) -> SubstitutedRow? {
            MIRCuts.substituteIntegers(
                ContinuousSubstitution(
                    integerColumns: [0], integerCoefficients: [coefficient], continuousTerms: [], rhs: rhs),
                x: [-1e10], lp: lp)
        }
        #expect(row(1e300, 1e308) == nil)
        #expect(row(1, 1e308) != nil)
        // A side or a coefficient that comes in not finite.
        #expect(row(1, .infinity) == nil)
        #expect(row(1, .nan) == nil)
        #expect(row(.infinity, 1) == nil)
        #expect(row(.nan, 1) == nil)
    }

    /// Finding 5 f: a bound of an integer column that is a NaN, or infinite the wrong way
    /// round, is no bound; a point that is infinite or a NaN still picks a bound. Mutants:
    /// `upper` computed without asking whether both bounds are finite; the complement chosen
    /// without asking whether there is a lower bound.
    @Test func aBoundOfAnIntegerColumnThatIsNoNumberIsNoBound() {
        func term(xl: Double, xu: Double, at point: Double) -> SubstitutedRow.IntegerTerm?? {
            let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [inf], xl: [xl], xu: [xu], integer: [0])
            let row = MIRCuts.substituteIntegers(
                ContinuousSubstitution(integerColumns: [0], integerCoefficients: [2], continuousTerms: [], rhs: 50),
                x: [point], lp: lp)
            return row.map { $0.integerTerms.first }
        }
        let shifted = SubstitutedRow.IntegerTerm(column: 0, coefficient: 2, complemented: false, upper: inf)
        let complemented = SubstitutedRow.IntegerTerm(column: 0, coefficient: -2, complemented: true, upper: inf)
        // A NaN on one side: measured from the other, wherever the point is.
        #expect(term(xl: .nan, xu: 5, at: 0) == complemented)
        #expect(term(xl: 2, xu: .nan, at: 100) == shifted)
        // Infinite the wrong way round.
        #expect(term(xl: inf, xu: 5, at: 0) == complemented)
        #expect(term(xl: 2, xu: -inf, at: 100) == shifted)
        // No bound at all.
        #expect(term(xl: .nan, xu: .nan, at: 0) == nil)
        #expect(term(xl: inf, xu: -inf, at: 0) == nil)
        // A point that is infinite or a NaN, both bounds finite: +∞ is nearer to the upper
        // bound, −∞ to the lower one, and a NaN is shifted.
        let both = SubstitutedRow.IntegerTerm(column: 0, coefficient: 2, complemented: false, upper: 3)
        #expect(term(xl: 2, xu: 5, at: -inf) == both)
        #expect(term(xl: 2, xu: 5, at: .nan) == both)
        #expect(
            term(xl: 2, xu: 5, at: inf)
                == SubstitutedRow.IntegerTerm(column: 0, coefficient: -2, complemented: true, upper: 3))
    }

    /// Finding 2 b and c, the edges of `upper` that the type's doc names: `+∞` where the
    /// difference of two finite bounds overflows, below 0 where the bounds cross by 1 or more,
    /// and above 0 where they cross by less.
    @Test func theUpperOfAnIntegerTermAtItsEdges() {
        func upper(xl: Double, xu: Double) -> Double? {
            let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [inf], xl: [xl], xu: [xu], integer: [0])
            return MIRCuts.substituteIntegers(
                ContinuousSubstitution(integerColumns: [0], integerCoefficients: [1], continuousTerms: [], rhs: 0),
                x: [0], lp: lp)?.integerTerms.first?.upper
        }
        #expect(upper(xl: -1e308, xu: 1e308) == inf)
        #expect(upper(xl: 5, xu: 2) == -3)
        #expect(upper(xl: 2.6, xu: 2.4) == 1)
    }

    /// Finding 5 g: the preconditions of the two substitutions stop the process: a scaled
    /// working copy, a point shorter than the problem, a base out of order, flags shorter than
    /// the problem. Mutants: each precondition removed.
    @Test func thePreconditionsOfTheSubstitutionsStopTheProcess() async {
        let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-inf], ru: [6], xu: [3, 1], integer: [0])
        #expect(Scaler.scale(lp, mode: .equilibration).scaling != nil, "the copies below are scaled ones")
        // The same calls on the problem itself go through.
        #expect(Self.substituted(MIRBase(columns: [0, 1], coefficients: [4, 2], rhs: 6), at: [1, 0.5], lp: lp) != nil)
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [3, 1], integer: [0])
            _ = MIRCuts.substituteContinuous(
                MIRBase(columns: [0, 1], coefficients: [4, 2], rhs: 6), x: [1, 0.5],
                lp: Scaler.scale(lp, mode: .equilibration), vubs: [:])
        }
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [3, 1], integer: [0])
            _ = MIRCuts.substituteIntegers(
                ContinuousSubstitution(integerColumns: [0], integerCoefficients: [4], continuousTerms: [], rhs: 6),
                x: [1, 0.5], lp: Scaler.scale(lp, mode: .equilibration))
        }
        // A point without a value: the row holds an integer column alone, whose value is not
        // read, so nothing but the precondition stops it. The same for the flags below.
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [3, 1], integer: [0])
            _ = MIRCuts.substituteContinuous(MIRBase(columns: [0], coefficients: [4], rhs: 6), x: [], lp: lp, vubs: [:])
        }
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [3, 1], integer: [0])
            _ = MIRCuts.substituteIntegers(
                ContinuousSubstitution(integerColumns: [0], integerCoefficients: [4], continuousTerms: [], rhs: 6),
                x: [1], lp: lp)
        }
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [3, 1], integer: [0])
            _ = MIRCuts.substituteContinuous(
                MIRBase(columns: [1, 0], coefficients: [2, 4], rhs: 6), x: [1, 0.5], lp: lp, vubs: [:])
        }
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [3, 1], integer: [0])
            _ = MIRCuts.substituteContinuous(
                MIRBase(columns: [0], coefficients: [4], rhs: 6), x: [1, 0.5], lp: lp, vubs: [:], integer: [true])
        }
    }
}

extension MIRCutTests {
    // MARK: The closing review of CUT-19, finding 4

    /// Finding 4: the flags say what an integer column is, and nothing compares them with the
    /// problem. A continuous column flagged as an integer comes out as an integer term measured
    /// from its bound rounded outward. The row is still the base (the slack is kept); what
    /// does not hold is that x̄ is an integer, which the doc of `SubstitutedRow` now says is
    /// the caller's to keep.
    @Test func aContinuousColumnFlaggedAsAnIntegerIsTakenAsOne() {
        // 2x + 3z ≤ 9 with x continuous in [0.5, 3.5] at 0.75 and z integer in [0, 2] at 1.
        let lp = denseMIP(
            c: [0, 0], rows: [[2, 3]], rl: [-inf], ru: [9], xl: [0.5, 0], xu: [3.5, 2], integer: [1])
        let base = MIRCuts.mirBases(row: 0, lp: lp)[0]
        let point = [0.75, 1.0]
        // With the problem's own flags x is a continuous column on its lower bound, 0.5.
        let own = Self.substituted(base, at: point, lp: lp)
        #expect(own?.integerTerms == [.init(column: 1, coefficient: 3, complemented: false, upper: 2)])
        #expect(own?.continuousTerms == [.init(column: 0, coefficient: 2, kind: .lowerBound)])
        #expect(own?.rhs == 8)
        // Flagged as an integer it is measured from ⌊0.5⌋ = 0, with the range ⌈3.5⌉ − 0 = 4.
        let flagged = MIRCuts.substituteContinuous(base, x: point, lp: lp, vubs: [:], integer: [true, true])
            .flatMap { MIRCuts.substituteIntegers($0, x: point, lp: lp) }
        #expect(
            flagged
                == SubstitutedRow(
                    integerTerms: [
                        .init(column: 0, coefficient: 2, complemented: false, upper: 4),
                        .init(column: 1, coefficient: 3, complemented: false, upper: 2),
                    ], continuousTerms: [], rhs: 9))
        // The slack of the base at the point, 9 − 1.5 − 3, either way; x̄ = 0.75 is no integer.
        if let own, let flagged {
            #expect(Self.slack(of: own, at: point, lp: lp) == 4.5)
            #expect(Self.slack(of: flagged, at: point, lp: lp) == 4.5)
        }
    }
}
