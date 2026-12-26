// Found by the group review of DEF-04 (families lpbig, mipwide, mipbig of its probe): models
// that `BranchAndBound(presolve: .reduce)` calls infeasible where the default search returns an
// optimum. The Core twin of this file is `PresolveGrowthRepairFindingTests.swift`; the search is
// only here. The three the presolve said itself (models 370, 375, 109), and the two of the
// default search met on the way, were repaired on 2026-12-23 (`PresolveVerdict.swift`;
// `HandedOnEndsTests`); what the default LP solve did to a row that rule P2 removed, on
// 2026-12-24 (`RemovedRowsHoldTests`); the same day what an engine says by itself, of model 66 (in
// both of its sizes), of the row with a cancelled side and of a model of rows of 1e9
// (`RowSideRoundingTests`), and what the search makes of that behind `.reduce`, and a search that
// ended on a point which a row it freed refuses (`SearchRepair5Tests`). Open: a model whose optimum
// comes back outside the checker's limit; a model without a point that the presolve no longer
// calls infeasible; and a search on the reduced problem that drops the optimum and ends with less.

import Testing
@testable import ZTronLPCore
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

@Suite struct PresolveGrowthRepairFindingSearchTests {
    /// The model has the point the default search returns for it (within the checker's 1e-6 of
    /// every side and bound, relative to max(1, its size)), so with `.reduce` neither the
    /// presolve nor the search, on either engine, says "infeasible"; an optimum is that one.
    private func isNotCalledInfeasible(
        _ rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xu: [Double], integer: [Int32] = [],
        point: [Double], objective: Double
    ) async throws {
        let entries = rows.enumerated().flatMap { i, row in
            row.enumerated().filter { $0.element != 0 }.map { (row: i, col: $0.offset, value: $0.element) }
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, c0: 0, sense: .minimize,
            xl: [Double](repeating: 0, count: c.count), xu: xu, rl: rl, ru: ru, integerColumns: integer)
        let activity = lp.compensatedRowActivity(at: point)
        func misses(_ value: Double, _ lower: Double, _ upper: Double) -> Bool {
            lower.isFinite && lower - value > 1e-6 * max(1, abs(lower))
                || upper.isFinite && value - upper > 1e-6 * max(1, abs(upper))
        }
        try #require(!(0..<lp.m).contains { misses(activity[$0], rl[$0], ru[$0]) })
        try #require(!(0..<lp.n).contains { misses(point[$0], 0, xu[$0]) })
        try #require(integer.allSatisfy { point[Int($0)] == point[Int($0)].rounded() })
        try #require(abs(lp.internalObjective(at: point) - objective) <= 1e-9 * abs(objective))
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        if case .infeasible(let reason) = pre.outcome { Issue.record("the presolve: \(reason)") }
        for method in [Simplex.Method.primal, .dual] {
            let answer = try await BranchAndBound(engine: Simplex(method), presolve: .reduce, deterministic: true)
                .solve(lp, context: SolveContext())
            #expect(answer.status != .infeasible, "\(method)")
            if answer.status == .optimal {
                #expect(abs((answer.objectiveValue ?? .nan) - objective) <= 1e-6 * abs(objective), "\(method)")
            }
        }
    }

    /// High (behind the option `.reduce`), family lpbig, model 370: `2.802·x_2` stands beside
    /// `5778·x_0` in an equation of 1.02e8, which gives x_2 to 2.1e-8 only; row 3 then misses
    /// its side by 1.6e-8 for x_2, and the presolve calls the two ends of x_2 crossed.
    @Test func anEndBehindARowOfAHundredMillionDoesNotMakeAModelInfeasible() async throws {
        let inf = Double.infinity
        try await isNotCalledInfeasible(
            [
                [0, 0.0035357, 0], [-0.43754000000000004, 0.0012634, 0], [-0.008820499999999998, 0, 0], [0, 0, -7.5649],
                [0, 780.12, 2.8124], [-5778, 0, -2.802], [0, -0.023180000000000003, 142.34],
            ],
            rl: [0.17893471337854, -7736.949213740421, -155.97276707557998, -inf, -inf, -102172492.53187038, 10493.409331844805],
            ru: [0.17893471337854, inf, -155.97276707557998, -557.752329558963, 39687.67004800079, -102172492.53187038, inf],
            c: [4.197, 3.251, 1.99], xu: [90219.31, 163.25162, 82.74857],
            point: [17682.98476, 50.6080022, 73.72897587], objective: 74526.73431485349)
    }

    /// High (behind the option), family mipwide, model 375: `0.0013858·x_0 + 79759·x_1 + … =
    /// 159518.0027716`. With x_1 = 2 the side left for x_0 is known to 1.5e-11, over 0.0013858 to
    /// 1e-8, more than the 1e-9 an integer end is snapped by: x_0 ≥ 2.0000000029 becomes 3,
    /// above its bound 2.
    @Test func anIntegerColumnBehindASmallCoefficientKeepsItsValue() async throws {
        try await isNotCalledInfeasible(
            [
                [-0.8240500000000002, -0.65663, 0, -0.040001, -7544.8, 0.6353900000000001, 0],
                [0.0013858, 79759, 0.045375, 0, 0, 0, 0],
            ],
            rl: [-767.8660254220774, 159518.0027716], ru: [.infinity, 159518.0027716],
            c: [-3.204, 3.854, 3.87, -3.163, 1.553, 4.065, -1.187],
            xu: [2, 3, 1, 2, 0.17049129000000002, 76.87962999999999, 1], integer: [0, 1, 2, 3, 6],
            point: [2, 2, 0, 2, 0, 0, 1], objective: -6.213)
    }

    /// High (behind the option), family mipbig, model 109: once x_1 has left through row 1, row 0
    /// says `2.3e-10 = −0.0018488·x_5`, a remainder of numbers of 1.7e6 that is known to 3.4e-10:
    /// x_5 ≤ −1.3e-7, rounded down −1, below its bound 0.
    @Test func whatIsLeftOfACancelledRowDoesNotMoveAnIntegerColumn() async throws {
        let sides = [-1745059.9898643598, -117304.107885816, 150.5873574124896]
        try await isNotCalledInfeasible(
            [
                [0, -89167, 0, -440.74, 0, -0.0018488], [37588, -7840.200000000001, 0, -4.859999999999999, -726.98, 0],
                [62.157, -0.82488, 0.081515, 0, 0.24, 0.7631000000000001],
            ],
            rl: sides, ru: sides, c: [-0.434, 0.274, -2.627, -0.82, 0.382, 4.881],
            xu: [3, 105.21878, 13301.978000000001, 2, 4, 1], integer: [0, 3, 4, 5],
            point: [1, 19.570693079999998, 1276.989888, 0, 2, 0], objective: -3348.9600658720797)
    }

    /// Family lpbig, model 66: rows, sides, costs, upper bounds, the point of the default search
    /// and its objective.
    private static let modelWithACancelledSide = (
        rows: [
            [0.0087851, 0.197, -39906, 0, 0], [83.902, 0, 0, 0, 0],
            [0.065751, 83.47899999999998, -521.02, 0.066696, -0.024889],
            [1.6166, -880.29, 4216.599999999999, 0, -0.11022000000000001], [0, 0, 39643, 0, 0],
            [0, 0, 0.0071549, -187.83, 2.6548], [0.011867, -3689.2, 0.0003795, -0.6725300000000001, -764.3],
        ],
        rl: [
            -77744538.6397201, 3752120.550028789, -999119.745524688, 8179608.868271468, 77232694.7793, 310.10555814999,
            -651391.2381125323,
        ],
        ru: [
            -77744538.6397201, Double.infinity, -999119.745524688, 8179608.868271468, 77232694.7793, Double.infinity,
            -651391.2381125323,
        ],
        c: [-3.018, 3.62, 1.758, 4.192, -4.522], xu: [94001.28, 153.75707, 1948.2051000000001, 0.5479988, 150.33033],
        point: [57528.78369201483, 145.60794589997383, 1948.2051000000001, 0.5469072887941399, 150.33032802132485],
        objective: -170347.32496050067
    )

    /// High (behind the option), family lpbig, model 66, and not the presolve's verdict: x_2 is
    /// fixed at 1948.2051 and leaves, by a rule as old as v0.1, and row 0, numbers of 7.8e7,
    /// becomes `0.0087851·x_0 + 0.197·x_1 = 534.08`. The problem that is left has a point that
    /// misses no side and no bound by more than 9.7e-9 (exact arithmetic; 5.4e-9 in the model
    /// as given), and the engine still calls it infeasible. The search takes that for the
    /// answer to the model it was given. HiGHS 1.16.1 says "Infeasible" as well, with presolve
    /// and without. Repaired 2026-12-24 (`SearchRepair5Tests`).
    @Test func aRowThatACancelledSideIsLeftOfIsNotProofThatThereIsNoPoint() async throws {
        let model = Self.modelWithACancelledSide
        try await isNotCalledInfeasible(
            model.rows, rl: model.rl, ru: model.ru, c: model.c, xu: model.xu, point: model.point, objective: model.objective)
    }

    /// Critical (the default of the search, no option): `x_0 + 1e6·x_1 = 1000000.3` with x_1
    /// fixed at 1 leaves 0.30000000004656613 for x_0 (1000000.3 is not a double: right to
    /// 5e-10), rule 2 fixes it there, and `1e5·x_0 + x_2 = 30000` leaves −4.7e-6 for x_2 ≥ 0:
    /// the presolve of the default search called that "infeasible". (0.3, 1, 0) misses row 0 by
    /// 4.7e-11, half a unit in the last place of its side, and nothing else. HiGHS 1.16.1 says
    /// "Infeasible" with presolve and "Optimal", 0.3, without. Repaired 2026-12-23
    /// (`PresolveVerdict.swift`).
    @Test func theDefaultSearchDoesNotCallAModelWithAPointInfeasible() async throws {
        let entries: [(row: Int, col: Int, value: Double)] = [(0, 0, 1), (0, 1, 1e6), (1, 0, 1e5), (1, 2, 1)]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 3, entries), c: [1, 0, 1], c0: 0, sense: .minimize,
            xl: [0, 1, 0], xu: [5, 1, 5], rl: [1_000_000.3, 30000], ru: [1_000_000.3, 30000], integerColumns: [])
        let violation = lp.maxViolation(at: [0.3, 1, 0])
        try #require(violation.bounds == 0 && violation.rows <= 1e-10, "\(violation)")
        let pre = Presolve.run(lp, mode: .boundsOnly)
        if case .infeasible(let reason) = pre.outcome { Issue.record("the presolve: \(reason)") }
        let answer = try await BranchAndBound().solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(abs((answer.objectiveValue ?? .nan) - 0.3) <= 1e-6, "\(String(describing: answer.objectiveValue))")
    }

    /// Critical (the default of the search, no option), family lpwide, model 182: 1 of 600
    /// models of numbers from 1e-2 to 1e6 that have a point (exact arithmetic: 6.5e-16 from
    /// one). M1 leaves x_2 a range of 1.2e-7 at 1661.44, rule P3 fixes it at the lower end, and
    /// row 3, with the entries 398.15 of x_2 and 0.042258 of x_3, then asks 1.2e-3 of
    /// x_3 ≤ 1.8e-5. HiGHS 1.16.1 answers this optimum with presolve and without. Repaired
    /// 2026-12-23 (`PresolveVerdict.swift`).
    @Test func theDefaultSearchFindsThePointOfAModelOfWideNumbers() async throws {
        let inf = Double.infinity
        let rows: [[Double]] = [
            [18982, 0, -0.034676, 0], [0, 0.67413, 0, 311.22999999999996], [0, 0, 0.036051, 0.188], [0, 0, 398.15, 0.042258],
            [-2.9074, 0, 0, 0.53622], [-845.5600000000001, 6745.5, 0, 0], [0, -1.9878, 0, 7839.599999999999],
            [932.3000000000001, 0, 776.89, 0.25037],
        ]
        let entries = rows.enumerated().flatMap { i, row in
            row.enumerated().filter { $0.element != 0 }.map { (row: i, col: $0.offset, value: $0.element) }
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 8, cols: 4, entries), c: [-4.701, 0.337, -1.63, 1.315], c0: 0, sense: .minimize,
            xl: [0, 0, 0, 0], xu: [17.267359, 1.1875831, 1888.0051, 0.018216413],
            rl: [327711.3962889341, 0.369935849035355, -inf, 661504.1228979698, -50.203109788595015, -inf, -1.755661898813994, 1179780.1083628882],
            ru: [327711.3962889341, 0.369935849035355, 64.82410925970004, 661504.1228979698, -50.203109788595015, -7195.9449016723775, inf, inf],
            integerColumns: [])
        let violation = lp.maxViolation(at: [17.267359, 0.540350310497075, 1661.444488, 1.82164130063355e-05])
        try #require(violation.bounds == 0 && violation.rows <= 1e-9, "\(violation)")
        let pre = Presolve.run(lp, mode: .boundsOnly)
        if case .infeasible(let reason) = pre.outcome { Issue.record("the presolve: \(reason)") }
        let answer = try await BranchAndBound().solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(abs((answer.objectiveValue ?? .nan) + 2789.1462480898) <= 1e-6 * 2789, "\(String(describing: answer.objectiveValue))")
    }

    /// High (`presolve: false`), the engine's own verdict: with x_1 = 2 the row `1e-5·x_0 +
    /// 79759·x_1 = 159518.00002` asks 2.00000068 of x_0 ≤ 2, and both simplex methods answer
    /// "infeasible". (2, 2, 0) misses the row by 6.8e-12, a quarter of a unit in the last place
    /// of its side. HiGHS 1.16.1 says "Optimal" without presolve. (With presolve the package
    /// answers it: `theDefaultLPSolveDoesNotJudgeByDigitsTheRowDoesNotHave`.)
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theEngineFindsThePointOfACancelledRow(_ method: Simplex.Method) async throws {
        let entries: [(row: Int, col: Int, value: Double)] = [(0, 0, 1e-5), (0, 1, 79759), (1, 0, 1), (1, 2, 1)]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 3, entries), c: [1, 0, 1], c0: 0, sense: .minimize,
            xl: [0, 2, 0], xu: [2, 2, 5], rl: [159518.00002, 1], ru: [159518.00002, .infinity], integerColumns: [])
        let violation = lp.maxViolation(at: [2, 2, 0])
        try #require(violation.bounds == 0 && violation.rows <= 3e-11, "\(violation)")
        let answer = try await Simplex(method, presolve: false).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
    }

    /// Critical (the default LP solve, no option), model 66 of family lpbig again: the engine
    /// over the problem the presolve leaves answers "infeasible" where it answers "optimal"
    /// over the model itself. 1 of 1,600 relaxations of the four families.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theDefaultLPSolveFindsThePointOfAModelWithACancelledSide(_ method: Simplex.Method) async throws {
        let model = Self.modelWithACancelledSide
        let entries = model.rows.enumerated().flatMap { i, row in
            row.enumerated().filter { $0.element != 0 }.map { (row: i, col: $0.offset, value: $0.element) }
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 7, cols: 5, entries), c: model.c, c0: 0, sense: .minimize,
            xl: [0, 0, 0, 0, 0], xu: model.xu, rl: model.rl, ru: model.ru, integerColumns: [])
        let without = try await Simplex(method, presolve: false).solve(lp, context: SolveContext())
        try #require(without.status == .optimal, "without presolve: \(without.status)")
        let answer = try await Simplex(method).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
    }

    /// High (the default LP solve, no option: a failure), model 66 of family lpwide: the rows
    /// and costs of the model above with its sides and upper bounds a hundredth of those. The
    /// presolve takes the same step (x_2 = 19.482051; rules 1 and 2 alone, as since v0.1) and
    /// row 0, numbers of 7.8e5, becomes `0.0087851·x_0 + 0.197·x_1 = 5.34`. The engine's
    /// "infeasible" does not pass its own check here (`farkasCheck`), so the solve ends in a
    /// failure, where the engine over the model itself answers. A point misses nothing by more
    /// than 1.1e-11 (exact arithmetic). HiGHS 1.16.1 says "Infeasible" with presolve and
    /// "Optimal" without.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theDefaultLPSolveAnswersTheModelWithACancelledSideAtAHundredth(_ method: Simplex.Method) async throws {
        let model = Self.modelWithACancelledSide
        let entries = model.rows.enumerated().flatMap { i, row in
            row.enumerated().filter { $0.element != 0 }.map { (row: i, col: $0.offset, value: $0.element) }
        }
        let sides = [
            -777445.3863972008, 37521.20550028789, -9991.19745524688, 81796.08868271469, 772326.9477929999, 3.1010555814998995,
            -6513.912381125324,
        ]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 7, cols: 5, entries), c: model.c, c0: 0, sense: .minimize,
            xl: [0, 0, 0, 0, 0], xu: [940.0128, 1.5375707, 19.482051, 0.005479988, 1.5033033], rl: sides,
            ru: sides.enumerated().map { $0.offset == 1 || $0.offset == 5 ? .infinity : $0.element }, integerColumns: [])
        let without = try await Simplex(method, presolve: false).solve(lp, context: SolveContext())
        try #require(without.status == .optimal, "without presolve: \(without.status)")
        let answer = try await Simplex(method).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
    }

    /// Critical (the default of an LP, no option, both engines): the point of an `.optimal`
    /// misses `1000·x_0 + 1000·x_2 ≤ 0.5` by 9.9e-5. The two rules behind it:
    /// `aRowThatHeldOverABoundStillHoldsWhereRuleP6LeavesTheBound` in the Core twin of this file.
    /// Repaired 2026-12-24 (there).
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theDefaultLPSolveKeepsARowItsPresolveRemoved(_ method: Simplex.Method) async throws {
        let entries: [(row: Int, col: Int, value: Double)] = [(0, 0, 1), (0, 1, -1), (1, 0, 1000), (1, 2, 1000)]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 3, entries), c: [-0.5, -0.5, -1], c0: 0, sense: .minimize,
            xl: [0, 0, -5], xu: [1, 1, -0.9995], rl: [9.9e-8, -.infinity], ru: [9.9e-8, 0.5], integerColumns: [])
        let answer = try await Simplex(method).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        let miss = answer.primal.map { lp.maxViolation(at: $0).rows } ?? .nan
        #expect(miss <= 1e-6, "\(miss)")
    }

    /// High (the default of the search: a failure), against the repair of 2026-12-23
    /// (`PresolveVerdict.swift`): "infeasible" was right here, and nobody says it now. Rows 2 and
    /// 3 are one row but for 2e-15 of x_1; they ask at least 3e-6 and at most 9e-7 of it, and
    /// row 1 asks −4.5e-7, so no point misses every row by less than 3.4e-6 (exact arithmetic).
    /// Each pass of M1 lifts x_1 by 2.3e-7, which was rounded up to a whole unit until x_1 ≥ 11
    /// met x_1 ≤ 10. The proof over the rows as given reads 2.3e-7 as 0 (integrality 1e-6), and the
    /// second run is without M1. (With 1e-9 for the proof's integrality the verdict comes back, and
    /// three optima of the same models, which have a point within 9e-8, are called infeasible
    /// again.) The search ends in `numericalFailure`: its node LP is integral, and no point of the
    /// model. 1 of 1,500 models of nearly parallel rows with ends that nearly meet
    /// (`ReviewPRE14GroupFamilies`, seed 1358, x_1 integer), 73 of which ended so before.
    @Test func aModelBeyondTheCheckersLimitIsStillCalledInfeasible() async throws {
        let inf = Double.infinity
        let rows: [[Double]] = [[1, 0.003], [1e6, 3000.0000001500002], [3000, 9.000000000000002], [3000, 9], [1, -1]]
        let entries = rows.enumerated().flatMap { i, row in row.enumerated().map { (row: i, col: $0.offset, value: $0.element) } }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 5, cols: 2, entries), c: [0.5, 0], c0: 0, sense: .minimize,
            xl: [-1e4, 0], xu: [1e4, 10], rl: [-0.0005, -0.00015, 3e-6, -inf, -inf], ru: [inf, -0.00015, inf, 9e-7, 3],
            integerColumns: [1])
        let answer = try await BranchAndBound(deterministic: true).solve(lp, context: SolveContext())
        #expect(answer.status == .infeasible, "\(answer.status)")
    }

    /// Critical (the default of the search, no option), and not the presolve's: a planted model
    /// with rows of 2.7e9, maximised, that `BranchAndBound()` calls infeasible after 3 nodes. Its
    /// anchor misses one row by 3.1e-7 (exact arithmetic), less than a unit in the last place of
    /// that row's side, and nothing else. With `Simplex(.dual)` at the nodes the search answers;
    /// without any rule of the presolve both say "infeasible". HiGHS 1.16.1 says "Optimal" with
    /// presolve and without. 1 of the 150 maximised models of the PRE-22 review, which compares
    /// two searches that were both wrong here.
    @Test func theDefaultSearchFindsThePointOfAMaximisedModel() async throws {
        let (base, anchor) = PRE21ReviewModels.model(seed: 30_111, mixed: true, minimumCoefficient: 1)
        let lp = CompiledLP(
            a: base.a, c: base.c, sense: .maximize, xl: base.xl, xu: base.xu, rl: base.rl, ru: base.ru,
            integerColumns: base.integerColumns)
        let violation = lp.maxViolation(at: anchor)
        try #require(violation.bounds == 0 && violation.rows <= 5e-7, "\(violation)")
        try #require(lp.integerColumns.allSatisfy { anchor[Int($0)] == anchor[Int($0)].rounded() })
        let answer = try await BranchAndBound(deterministic: true).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect((answer.objectiveValue ?? -.infinity) >= lp.objective(at: anchor) - 1, "\(String(describing: answer.objectiveValue))")
    }

    /// High (behind `presolveRules` without P2, P3 and P4): "infeasible" for a planted model with
    /// a row of 1.2e12, where a double is good to 2.4e-4. Rule M1 leaves the continuous column a
    /// range of 2.4e-4, with the anchor inside, and the engine finds no point of the root LP in
    /// it at its 1e-9. Without M1 the search answers the best of the 54 integer points, and so it
    /// does by default, where the presolve's first run ends infeasible and the problem is
    /// handed on as it was given.
    @Test func theSearchWithoutM2FindsThePointOfAModelOfATrillion() async throws {
        let (base, _) = PRE21ReviewModels.model(seed: 30_117, mixed: true, minimumCoefficient: 1)
        let lp = CompiledLP(
            a: base.a, c: base.c, sense: .maximize, xl: base.xl, xu: base.xu, rl: base.rl, ru: base.ru,
            integerColumns: base.integerColumns)
        let answer = try await BranchAndBound(
            deterministic: true, presolveRules: Presolve.Options.Rules.all.subtracting([.redundantRows, .forcingRows, .dominatedColumns])
        ).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(abs((answer.objectiveValue ?? .nan) + 110_657_719.7477) <= 1, "\(String(describing: answer.objectiveValue))")
    }

    /// Critical by the letter (the default of an LP; both engines, with presolve and without),
    /// small by its size: `.optimal` with a point that misses a row by 1.049e-6, 5 % more than
    /// the 1e-6 of the checker of §13.4. One number of a planted model was moved here, and no
    /// point misses the model by less than 1.3e-8: "infeasible", as the default search says, or
    /// a point within the limit is right.
    @Test(arguments: [5.0, 6]) func anOptimumOfTheDefaultLPSolveIsWithinTheCheckersLimit(decades: Double) async throws {
        let lp = HandedOnEndsTests.moved(HandedOnEndsTests.planted(294, decades: decades), 294)
        let answer = try await Simplex().solve(lp, context: SolveContext())
        guard answer.status == .optimal, let point = answer.primal else { return }
        let activity = lp.compensatedRowActivity(at: point)
        for i in 0..<lp.m {
            let below = lp.rl[i].isFinite ? (lp.rl[i] - activity[i]) / max(1, abs(lp.rl[i])) : 0
            let above = lp.ru[i].isFinite ? (activity[i] - lp.ru[i]) / max(1, abs(lp.ru[i])) : 0
            #expect(max(below, above) <= 1e-6, "row \(i): \(max(below, above))")
        }
    }

    /// High (the default of the search, the primal simplex at the nodes: a failure; with the dual
    /// one the search answers), older than the repairs named above and a consequence of
    /// `theIncumbentRuleStillGuardsARowThatP2Freed`
    /// (`ReviewPRE22SearchFindingTests`, open). The root presolve frees the row
    /// `1000·x_0 + 1000·x_2 ≥ 0`, which x_0, x_2 ≥ 0 imply. With the integer x_1 = 3 the equation
    /// `x_0 + 100·x_1 = 299.99999991` leaves x_0 = −9e-8, within the tolerance of its bound: the
    /// rule for incumbents takes that point on the search's problem, the final check refuses it
    /// on the model, whose row it misses by 9e-5, and the search ends in `numericalFailure`. With
    /// x_2 = 9e-8 the row holds, and the point is worth −2.98999995 (HiGHS 1.16.1 with presolve
    /// returns it); x_1 = 2 gives −2 and misses nothing. Repaired 2026-12-24 (`SearchRepair5Tests`).
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theSearchDoesNotEndOnAPointThatAFreedRowRefuses(_ method: Simplex.Method) async throws {
        let entries: [(row: Int, col: Int, value: Double)] = [
            (0, 0, 1), (0, 1, 100), (1, 0, 1000), (1, 2, 1000), (2, 0, 1), (2, 3, 1),
        ]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 4, entries), c: [0, -1, 0.5, 0.01], c0: 0, sense: .minimize,
            xl: [0, 0, 0, 0], xu: [1000, 3, 5, 1000], rl: [299.99999991, 0, 1],
            ru: [299.99999991, .infinity, .infinity], integerColumns: [1])
        for point in [[-9e-8, 3, 9e-8, 1.00000009], [99.99999991, 2, 0, 0]] {
            try #require(IncumbentRule.admits(point, on: lp, feasibility: Simplex(method).searchTolerances.primalFeasibility))
        }
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true)
            .solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect((answer.objectiveValue ?? .nan) <= -2 + 1e-6)
    }

    /// Medium (behind the option `.reduce`), the model above again: the presolve takes the row out,
    /// and the point of x_1 = 3 comes back with x_2 = 0. The model as given refuses it, the search
    /// drops it and ends at −2 without a proof, `.feasible(stoppedBy: .searchExhausted)`, where the
    /// default search and HiGHS 1.16.1 answer −2.98999995. It searches the model as given only when
    /// it has no point at all.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theSearchOnTheReducedProblemFindsTheOptimumBehindARowThatLeft(_ method: Simplex.Method) async throws {
        let entries: [(row: Int, col: Int, value: Double)] = [
            (0, 0, 1), (0, 1, 100), (1, 0, 1000), (1, 2, 1000), (2, 0, 1), (2, 3, 1),
        ]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 4, entries), c: [0, -1, 0.5, 0.01], c0: 0, sense: .minimize,
            xl: [0, 0, 0, 0], xu: [1000, 3, 5, 1000], rl: [299.99999991, 0, 1],
            ru: [299.99999991, .infinity, .infinity], integerColumns: [1])
        let answer = try await BranchAndBound(engine: Simplex(method), presolve: .reduce, deterministic: true)
            .solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect((answer.objectiveValue ?? .nan) <= -2.98, "\(String(describing: answer.objectiveValue))")
    }
}
