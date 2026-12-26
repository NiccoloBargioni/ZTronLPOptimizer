// "Infeasible" by a certificate that leaves a column out: the solve goes on past it, and what it may
// answer there (`Simplex.pastTheCertificate`; the repair of the findings
// `thePrimalSimplexFindsTheOptimumOfModel399` and `aModelWithAPointIsNotCalledInfeasible`). The 1,500
// models of the family that they come from are in `LeftOutColumnsFamiliesTests` of the search's
// target.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct LeftOutColumnsTests {
    static let inf = Double.infinity

    /// Four models of the nearly parallel rows by their seeds there, with the optimum in exact
    /// arithmetic on the numbers as stored.
    enum Model: UInt64, CaseIterable, Sendable {
        case m399 = 399, m660 = 660, m1205 = 1205, m1368 = 1368

        var lp: CompiledLP {
            let inf = LeftOutColumnsTests.inf
            switch self {
            case .m399:
                return denseLP(
                    c: [1, 0.5], rows: [[-2000, 1_000_000], [13.99999999874, -7000], [-4, 2000.0000000000005]],
                    rl: [999.999, -inf, -inf], ru: [999.999, -7.007, 2.000002], xl: [-inf, 0], xu: [inf, inf])
            case .m660:
                return denseLP(
                    c: [0, 0],
                    rows: [
                        [1, 0.100000000005], [2, 0.2], [-7, -0.7000000000000001], [-7, -0.7000000000000001], [1, -1],
                    ],
                    rl: [9e-08, 0, -7e-06, -6.999999999999998e-08, -inf], ru: [2.00000009, inf, inf, 6.3e-07, 3],
                    xl: [-10000, 0], xu: [10000, inf])
            case .m1205:
                return denseLP(
                    c: [1, 0, 0.5],
                    rows: [
                        [-0.35, -1.5, -0.35], [2.0999999999999996, 9, 2.0999999999999996], [0.7, 3, 0.7],
                        [0.700000000035, 3, 0.7],
                    ],
                    rl: [2.5e-08, -inf, -9e-08, 1e-06], ru: [2.5e-08, 1.5e-07, 9.999999999999997e-09, inf],
                    xl: [-inf, -1, -inf], xu: [inf, 1, inf])
            case .m1368:
                return denseLP(
                    c: [0, 0.5, 0.5], rows: [[-1.99999999982, 0.7, 0.7], [-0.002, 0.0007, 0.0007], [-4, 1.4, 1.4]],
                    rl: [-5.0000003, -inf, -inf], ru: [inf, -0.00500000005, -10.000002], xl: [0, -inf, 0],
                    xu: [inf, inf, 10])
            }
        }

        var optimum: Double {
            switch self {
            case .m399: return 5566671.762133344
            case .m660: return 0
            case .m1205: return 14997.855901715966
            case .m1368: return 5551.983668082599
            }
        }
    }

    /// Two rows that no point holds near 0: x − y ≥ 1 and (1 − slope)·x − y ≤ 1 − gap over x, y ≥ 0. The
    /// multipliers (1, −1) say slope·x ≥ gap.
    static func wedge(slope: Double, gap: Double, c: [Double], xu: [Double] = [inf, inf]) -> CompiledLP {
        denseLP(c: c, rows: [[1, -1], [1 - slope, -1]], rl: [1, -inf], ru: [inf, 1 - gap], xl: [0, 0], xu: xu)
    }

    /// How many of the step's three warnings `answer` carries: it has the optimum or the ray of the run past
    /// the certificate, it has the better certificate of that run, it is as it was.
    static func warnings(_ answer: SimplexAnalysis) -> [Int] {
        [
            answer.warnings.filter { $0 == Simplex.pointPastTheCertificateWarning }.count,
            answer.warnings.filter { $0 == Simplex.betterCertificateWarning }.count,
            answer.warnings.filter { $0.hasSuffix("the answer is as it was, and is not proved") }.count,
        ]
    }

    // MARK: - What a certificate leaves out

    /// A multiplier of 4e-11 of its terms on a column without an upper bound is left out, one of 1e-13 is
    /// the rounding of its terms, and a column with both bounds has none that is left out. A
    /// row whose multiplier leans on a side that is not there counts for nothing, as in
    /// `CompiledLP.farkasCheck`. What does not fit is no certificate.
    @Test func aMultiplierThatIsMoreThanRoundingIsSeen() {
        let open = Self.wedge(slope: 4e-11, gap: 1e-5, c: [0, 1])
        #expect(open.farkasCheck([1, -1]).certifies)
        #expect(Simplex.leavesOutAColumn([1, -1], of: open))
        #expect(Simplex.leavesOutAColumn([3, -3], of: open))
        #expect(!Simplex.leavesOutAColumn([1, -1], of: Self.wedge(slope: 1e-13, gap: 1e-5, c: [0, 1])))
        #expect(!Simplex.leavesOutAColumn([1, -1], of: Self.wedge(slope: 4e-11, gap: 1e-5, c: [0, 1], xu: [1e9, Self.inf])))
        let third = denseLP(
            c: [0, 1], rows: [[1, -1], [1 - 4e-11, -1], [-1, 0]], rl: [1, -Self.inf, -Self.inf],
            ru: [Self.inf, 1 - 1e-5, Self.inf], xl: [0, 0], xu: [Self.inf, Self.inf])
        #expect(Simplex.leavesOutAColumn([1, -1, 1], of: third) && !Simplex.leavesOutAColumn([0, 0, 1], of: third))
        #expect(!Simplex.leavesOutAColumn([1], of: open) && !Simplex.leavesOutAColumn([], of: open))
    }

    // MARK: - A basis with no tolerance

    /// The systems F(k+1)·x + F(k)·y, F(k)·x + F(k−1)·y of the Fibonacci numbers have the determinant ±1 and a
    /// condition number of about F(k+1)²·3. With whole numbers for x and y the right-hand side is exact. The
    /// factors are those of doubles, wrong in the last place that they have; the corrections find x and y
    /// all the same, and the error that comes with each value covers what is wrong with it. Where the
    /// factors have no digit right any more, there is no solution.
    @Test func aSolutionIsKnownToTheErrorGiven() {
        var numbers = [1.0, 1.0]
        while numbers.count < 45 { numbers.append(numbers[numbers.count - 1] + numbers[numbers.count - 2]) }
        var solvedUpTo = 0
        for k in 3..<44 {
            let (a, b, d) = (numbers[k + 1], numbers[k], numbers[k - 1])
            let (x, y) = (123.0, -457.0)
            let right = [a * x + b * y, b * x + d * y]
            let l = b / a, u = d - l * b
            guard u != 0 else { continue }
            let found = Simplex.corrected(
                2,
                residual: { v in
                    var rows = [ZTronLPNumerics.CompensatedSum(), ZTronLPNumerics.CompensatedSum()]
                    for (i, row) in [[a, b], [b, d]].enumerated() {
                        rows[i].add(right[i])
                        for j in 0..<2 {
                            rows[i].addProduct(-row[j], v[j].high)
                            rows[i].addProduct(-row[j], v[j].low)
                        }
                    }
                    return rows.map(\.value)
                },
                solved: { r in
                    let second = (r[1] - l * r[0]) / u
                    r = [(r[0] - b * second) / a, second]
                })
            guard let found else {
                #expect(a * a > 1e14, "F(\(k)) has no solution")
                continue
            }
            solvedUpTo = k
            for (value, (error, exact)) in zip(found.values, zip(found.errors, [x, y])) {
                #expect(abs((value.high - exact) + value.low) <= error && error <= 1e-15, "F(\(k)): \(value) \(error)")
            }
        }
        #expect(solvedUpTo >= 33, "\(solvedUpTo)")
    }

    /// Every basis of `lp`, with each choice of a bound for what is not basic.
    static func bases(of lp: CompiledLP) -> [Basis] {
        let count = lp.n + lp.m
        let lower = lp.xl + lp.rl, upper = lp.xu + lp.ru
        return (0..<(1 << count)).filter { $0.nonzeroBitCount == lp.m }.flatMap { basic -> [Basis] in
            var found: [[BasisStatus]] = [[]]
            for j in 0..<count {
                var choices: [BasisStatus] = lower[j].isFinite ? [.atLower] : []
                if upper[j].isFinite { choices.append(.atUpper) }
                if choices.isEmpty { choices = [.free] }
                if lower[j] == upper[j] { choices = [.fixed] }
                if basic >> j & 1 == 1 { choices = [.basic] }
                found = found.flatMap { start in choices.map { start + [$0] } }
            }
            return found.map { Basis(status: $0, basic: (0..<count).filter { basic >> $0 & 1 == 1 }.map(Int32.init)) }
        }
    }

    /// Healthy input is not refused: 1,000 seeded models in small whole numbers and 1,000 in 64ths, many of them
    /// with more sides at a vertex than it needs and with columns that cost nothing. The basis that a solve
    /// ends with on its optimum holds with no tolerance.
    ///
    /// The numbers are taken as stored. In hundredths, which doubles round, such a vertex can miss a side by the
    /// last place of a number, and there is no point there: 127 of 1,000 bases did not hold on
    /// 2026-12-25. A claim on such a model stays as it was.
    @Test(arguments: [1.0, 64, 100]) func anOptimalBasisOfAHealthyModelHolds(_ unit: Double) async throws {
        var rng = SeededGenerator(seed: 1205)
        var optimal = 0, refused: [Int] = []
        for k in 0..<1000 {
            let n = rng.integer(in: 1...7), m = rng.integer(in: 1...7)
            let x = (0..<n).map { _ in rng.integer(in: 0...5) }
            let a = (0..<m).map { _ in (0..<n).map { _ in rng.integer(in: 0...2) == 0 ? 0 : rng.integer(in: -9...9) } }
            let activity = a.map { row in zip(row, x).reduce(0) { $0 + $1.0 * $1.1 } }
            let slack = a.map { _ in rng.integer(in: 0...2) }
            let lp = denseLP(
                c: x.map { _ in Double(rng.integer(in: -4...4)) }, rows: a.map { $0.map { Double($0) / unit } },
                rl: activity.map { k % 3 == 0 ? Double($0) / unit : -Self.inf },
                ru: zip(activity, slack).map { Double($0 + (k % 3 == 0 ? 0 : $1)) / unit }, xl: x.map { _ in 0 },
                xu: x.map { _ in 10 })
            let answer = try await Simplex(k % 4 < 2 ? .dual : .primal, presolve: false).solve(lp, context: SolveContext())
            guard answer.status == .optimal else { continue }
            optimal += 1
            if !Simplex().holdsWithNoTolerance(answer.basis, on: lp, isOptimal: true) { refused.append(k) }
        }
        #expect(optimal >= 995, "\(optimal)")
        #expect(unit == 100 ? (1...200).contains(refused.count) : refused.isEmpty, "\(refused.count): \(refused)")
    }

    /// Each of the four models has a basis that is optimal with no tolerance, and it is a point. Models 1205
    /// and 1368 have other points as well, 399 has no other vertex, and on 660 no column costs anything.
    @Test(arguments: Model.allCases)
    func aModelWithAnOptimumHasABasisThatHolds(_ model: Model) {
        let lp = model.lp, strategy = Simplex(), bases = Self.bases(of: model.lp)
        let points = bases.filter { strategy.holdsWithNoTolerance($0, on: lp, isOptimal: false) }
        let optimal = bases.filter { strategy.holdsWithNoTolerance($0, on: lp, isOptimal: true) }
        #expect(!optimal.isEmpty && Set(optimal).isSubset(of: points))
        let isEvery = model == .m399 || model == .m660
        #expect(isEvery == (optimal.count == points.count), "\(optimal.count) of \(points.count)")
    }

    /// Of a model without a point no basis holds, whatever a run ends at: so no run past a certificate
    /// takes its "infeasible" away.
    @Test(arguments: [0, 1]) func noBasisOfAModelWithoutAPointHolds(_ k: Int) {
        let lp = Self.withoutAPoint[k], bases = Self.bases(of: lp)
        #expect(bases.count >= 20 && !bases.contains { Simplex().holdsWithNoTolerance($0, on: lp, isOptimal: false) })
    }

    /// What does not fit the problem, and what has no factors, is refused.
    @Test func aBasisThatIsNoneIsRefused() {
        let lp = Self.wedge(slope: 0.5, gap: 0.5, c: [0, 1])
        let same = denseLP(
            c: [0, 1], rows: [[1, -1], [1, -1]], rl: [1, -Self.inf], ru: [Self.inf, 1], xl: [0, 0], xu: [Self.inf, Self.inf])
        let both = Basis(status: [.basic, .basic, .atLower, .atUpper], basic: [0, 1])
        #expect(Simplex().holdsWithNoTolerance(both, on: lp, isOptimal: true))
        #expect(!Simplex().holdsWithNoTolerance(both, on: same, isOptimal: true))
        #expect(!Simplex().holdsWithNoTolerance(Basis(status: both.status, basic: [0]), on: lp, isOptimal: true))
        #expect(!Simplex().holdsWithNoTolerance(Basis(status: [.basic, .basic], basic: [0, 1]), on: lp, isOptimal: true))
    }

    // MARK: - The solve

    /// The defect, by either method, with presolve and without: each model has the optimum of exact
    /// arithmetic, at a point that the checker accepts, and a warning that says how it was found. Before,
    /// "infeasible". Model 399 is asked of the primal method: the dual one has an optimum of it without
    /// the step, 1.4e-6 of it off, as before.
    @Test(arguments: Model.allCases, [Simplex.Method.dual, .primal])
    func theOptimumPastTheCertificateIsFound(_ model: Model, _ method: Simplex.Method) async throws {
        if model == .m399 && method == .dual { return }
        let lp = model.lp
        for presolve in [true, false] {
            for flip in [false, true] {
                let twin = CompiledLP(
                    a: lp.a, c: lp.c, sense: flip ? .maximize : .minimize, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru)
                let answer = try await Simplex(method, presolve: presolve).solve(twin, context: SolveContext())
                try #require(answer.status == .optimal, "\(answer.status)")
                let objective = try #require(answer.objectiveValue), x = try #require(answer.primal)
                let optimum = (flip ? -1 : 1) * model.optimum
                #expect(abs(objective - optimum) <= 1e-9 * max(1, abs(optimum)), "\(objective)")
                #expect(answer.dualRay == nil && answer.primalRay == nil)
                #expect(WithinTheCheckTests.miss(x, twin) <= 1e-3)
                // The factors of the problem as given are refused as singular on some of the models.
                let scaled = Scaler.scale(twin, mode: Simplex().scaling)
                #expect(Simplex().holdsWithNoTolerance(answer.basis, on: scaled, isOptimal: true))
                #expect(Self.warnings(answer) == [1, 0, 0], "\(answer.warnings)")
            }
        }
    }

    /// The run can also show that the model is unbounded: along (1, 1) x and y stay between the rows, and
    /// −x falls. Before, "infeasible".
    @Test(arguments: [Simplex.Method.dual, .primal], [true, false])
    func aModelThatIsUnboundedPastTheCertificate(_ method: Simplex.Method, presolve: Bool) async throws {
        let lp = Self.wedge(slope: 4e-11, gap: 1e-5, c: [-1, 0])
        let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
        #expect(answer.status == .unbounded && Self.warnings(answer) == [1, 0, 0], "\(answer.status) \(answer.warnings)")
        let ray = try #require(answer.primalRay), x = try #require(answer.primal)
        #expect(lp.rayCheck(ray, tolerance: 0) == nil && WithinTheCheckTests.miss(x, lp) <= 1e-3, "\(ray) \(x)")
        #expect(answer.objectiveValue == nil && answer.dualRay == nil)
    }

    /// Healthy claims stand. With y ≤ 10 the rows of the wedge show that x is at most 11, and the certificate is
    /// a proof: nothing runs, nothing is said.
    @Test(arguments: [Simplex.Method.dual, .primal], [true, false])
    func aProofThatTheRowsCompleteStands(_ method: Simplex.Method, presolve: Bool) async throws {
        let lp = Self.wedge(slope: 4e-11, gap: 1e-5, c: [0, 1], xu: [Self.inf, 10])
        #expect(Simplex.leavesOutAColumn([1, -1], of: lp))
        let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
        #expect(answer.status == .infeasible && Self.warnings(answer) == [0, 0, 0], "\(answer.status) \(answer.warnings)")
    }

    /// Models 1018 and 1476 of the nearly parallel rows, which have no point in exact arithmetic. That of
    /// 1018 would be 2.8e6 out; 1476 has points that miss a row by 1e-9.
    static let withoutAPoint = [
        denseLP(
            c: [0.5, 1, -1],
            rows: [
                [0.1, 1000, 1000], [-0.1, -1000, -1000], [0.30000000000000004, 2999.99999973, 3000],
                [-0.0500000000025, -500, -500],
            ],
            rl: [9e-08, 9e-08, -1.5, -1.25e-07], ru: [9e-08, 9e-08, -0.75, -7.5e-08], xl: [0, 0, -inf], xu: [inf, inf, inf]),
        denseLP(
            c: [1, 1], rows: [[1000.0000000000002, 1000], [2.0000000001, 2], [0.001, 0.001], [1, -1]],
            rl: [8.999999999999999e-05, -inf, 1.5e-10, -inf], ru: [8.999999999999999e-05, -6e-07, inf, 3],
            xl: [-10000, 0], xu: [10000, inf]),
    ]

    /// The certificate leaves a column out that no row bounds, and there is no point: the claim stands, and
    /// its certificate is accepted. On model 1018 the run past it ends at a certificate that leaves out
    /// nothing but rounding, which is the answer's; on 1476 at a point that a tolerance makes, and the
    /// answer says that it is not proved.
    @Test(arguments: [0, 1], [Simplex.Method.dual, .primal])
    func aModelWithoutAPointStaysInfeasible(_ k: Int, _ method: Simplex.Method) async throws {
        let lp = Self.withoutAPoint[k]
        for presolve in [true, false] {
            for flip in [false, true] {
                let twin = CompiledLP(
                    a: lp.a, c: lp.c, sense: flip ? .maximize : .minimize, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru)
                let answer = try await Simplex(method, presolve: presolve).solve(twin, context: SolveContext())
                let ray = try #require(answer.dualRay)
                #expect(answer.status == .infeasible && lp.farkasCheck(ray).certifies, "\(answer.status)")
                #expect(Self.warnings(answer) == (k == 0 ? [0, 1, 0] : [0, 0, 1]), "\(answer.warnings)")
                #expect(Simplex.leavesOutAColumn(ray, of: lp) == (k == 1))
                #expect(answer.objectiveValue == nil && answer.primalRay == nil)
            }
        }
    }

    /// The step by itself, on an answer to model 1205 that ended in a certificate. Under a deadline that has
    /// passed the claim stands, with what the run ended as; so does one without a ray, one of a problem
    /// that carries scale factors, and any answer that is no such claim, word for word.
    @Test func nothingIsLostWhereTheStepCannotRun() async throws {
        let lp = Model.m1205.lp
        let ray = [2.0, 0, 0, 1.0]
        #expect(lp.farkasCheck(ray).certifies && Simplex.leavesOutAColumn(ray, of: lp), "\(lp.farkasCheck(ray))")
        func answer(_ status: SolveStatus, _ ray: [Double]?) -> SimplexAnalysis {
            SimplexAnalysis(
                base: SolveRecord(status: status, seconds: 0, warnings: ["first"]), method: .dual,
                basis: Basis.allLogical(for: lp), iterations: 7, phase1Iterations: 5, refactorizations: 3, degeneracy: 0,
                primalRay: nil, dualRay: ray)
        }
        func step(_ answer: SimplexAnalysis, _ problem: CompiledLP, seconds: Double) async throws -> SimplexAnalysis {
            try await Simplex().pastTheCertificate(
                answer, on: problem, context: SolveContext(), sink: EventSink(nil), started: Deadline.now,
                deadline: Deadline.after(seconds: seconds))
        }
        let found = try await step(answer(.infeasible, ray), lp, seconds: 60)
        #expect(found.status == .optimal && Self.warnings(found) == [1, 0, 0] && found.warnings.first == "first")
        #expect(found.iterations > 7 && found.phase1Iterations >= 5 && found.refactorizations > 3)

        let stopped = try await step(answer(.infeasible, ray), lp, seconds: 0)
        #expect(stopped.status == .infeasible && stopped.dualRay == ray && Self.warnings(stopped) == [0, 0, 1])
        #expect(stopped.warnings.contains { $0.contains("that run ended on a stop signal") }, "\(stopped.warnings)")

        for (status, ray) in [(SolveStatus.infeasible, nil), (.optimal, ray), (.numericalFailure("x"), ray)] {
            let same = try await step(answer(status, ray), lp, seconds: 60)
            #expect(same.status == status && same.warnings == ["first"] && same.iterations == 7)
        }
        let scaled = Scaler.scale(lp, mode: .geometricEquilibration)
        let same = try await step(answer(.infeasible, ray), scaled, seconds: 60)
        #expect(scaled.scaling != nil && same.status == .infeasible && same.warnings == ["first"])
    }
}
