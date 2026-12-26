// The point and the ray that come with "unbounded" (specification v0.2 §4.1 and §13.4): where the checker refuses
// the point, what the solve may answer then (`Simplex.unboundedWithinTheCheck`; the repair of the finding
// `anUnboundedAnswerHasAPointThatTheCheckerAccepts`). The seeded families are in `UnboundedPointFamiliesTests`
// of the search's target, and the models that are left in `UnboundedNotProvedFindingTests` there.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct UnboundedPointTests {
    static let inf = Double.infinity

    /// Models of the nearly parallel rows. Over the points that the checker accepts 330 is unbounded in exact
    /// arithmetic, by a ray in whole numbers. 756 has an optimum there and no point as given: the direction
    /// (500, 1) moves its row 2 by 5e-8 a step, which the check of a ray lets pass (`CompiledLP.rayCheck`) and
    /// which is not 0. 2851 and 9804 have an optimum as given, 9804 at x = 1.7e9. 2947 is unbounded, by a direction that
    /// is not found in whole numbers. Of 18944 the checker accepts no point, the nearest is at 1.00002 of its
    /// limit, and no run has a certificate that proves it. 1254 has an optimum as given, at entries of 8.9e6.
    static let parallel: [Int: CompiledLP] = [
        330: denseLP(
            c: [0.5, 0.5], rows: [[-1000, -1], [-500, -0.5], [3000, 3]], rl: [1e-06, -inf, 2.7e-07],
            ru: [1e-06, 4.5e-08, 2.7e-07], xl: [-inf, -inf], xu: [inf, inf]),
        756: denseLP(
            c: [-1, 0.5], rows: [[14, -7000], [2, -1000.00000005], [14, -7000], [-2, 1000]],
            rl: [-7e-06, 5e-08, -inf, 1.5e-07], ru: [inf, 5e-08, -7e-06, 1.5e-07], xl: [-inf, 0], xu: [inf, inf]),
        1254: denseLP(
            c: [0, -1, 0.5],
            rows: [
                [3000.0000001500002, 1000, 1_000_000], [9, 3, 2999.99999973], [3, 1, 1000],
                [0.8999999999999999, 0.3, 299.999999973],
            ],
            rl: [8.999999999999999e-05, -inf, -inf, -inf], ru: [8.999999999999999e-05, 9e-07, 0.001, 4.5e-08],
            xl: [-inf, 0, 0], xu: [inf, inf, inf]),
        2851: denseLP(
            c: [0, 0.5, 0], rows: [[2.99999999973, 1000, 1], [0.8999999999999999, 299.999999973, 0.3]],
            rl: [0.99999995, 0.3], ru: [1.00000005, 0.3], xl: [-10000, -inf, 0], xu: [10000, inf, inf]),
        2947: denseLP(
            c: [0.5, -1, -1], rows: [[1_000_000, 100, -2000], [3000, 0.29999999997300003, -6]], rl: [0.001, 9e-07],
            ru: [inf, 1.2e-06], xl: [0, -inf, 0], xu: [10, inf, inf]),
        9804: denseLP(
            c: [1, 0], rows: [[3000.0000001500002, 1_000_000], [9, 3000], [1, -1]], rl: [-0.001, 3e-06, -inf],
            ru: [-0.001, 0.750003, 3], xl: [-inf, -inf], xu: [inf, inf]),
        18944: denseLP(
            c: [0.5, -1], rows: [[1000.00000005, -2], [3000, -6], [3000, -6], [300.00000000000006, -0.6]],
            rl: [-inf, 2.9999991, 3.0000029999999995, 0.2999997],
            ru: [0.999999, 2.9999991, 3.0000029999999995, 0.29999972999999996], xl: [-inf, 0], xu: [inf, inf]),
    ]

    /// What a warning of the step says that the answer is.
    enum Way: Equatable {
        /// "Unbounded" at another point, beside the first answer's ray in whole numbers.
        case point
        /// The optimum of a run with the costs.
        case optimum
        /// "Unbounded" at the point and by the ray of a run with the costs.
        case laterRay
        /// "Infeasible": the checker accepts no point.
        case noPoint
        /// As it was, and not proved.
        case left
        case unknown
    }

    static func ways(_ answer: SimplexAnalysis) -> [Way] {
        let ends: [(String, Way)] = [
            ("times that, and a ray that holds with no tolerance", .point),
            ("and its ray, which holds with no tolerance", .laterRay), ("it accepts no point", .noPoint),
            ("the answer is as it was, and is not proved", .left),
        ]
        return answer.warnings.filter { $0.hasPrefix("the point of \"unbounded\" misses") }.map { text in
            if text.contains("and the answer is the optimum of that run, whose basis holds with no tolerance") {
                return .optimum
            }
            return ends.first { text.hasSuffix($0.0) }?.1 ?? .unknown
        }
    }

    /// Whether `answer` is "unbounded" at a point that the checker accepts on `lp`, by a ray that holds with no
    /// tolerance.
    static func holds(_ answer: SimplexAnalysis, on lp: CompiledLP) -> Bool {
        guard answer.status == .unbounded, let x = answer.primal, let ray = answer.primalRay else { return false }
        return x.count == lp.n && WithinTheCheckTests.miss(x, lp) <= 1 && lp.wholeRay(near: ray) == ray
            && answer.objectiveValue == nil && answer.dualRay == nil
    }

    /// Whether `basis` is one of an optimum of `lp` with no tolerance, asked with the numbers as they are and scaled:
    /// where it cannot be factored in one way the check says no there, and a yes is a proof in either.
    static func isOptimalWithNoTolerance(_ basis: Basis, on lp: CompiledLP) -> Bool {
        [ScalingMode.none, .geometricEquilibration].contains { mode in
            Simplex(scaling: mode).holdsWithNoTolerance(basis, on: Scaler.scale(lp, mode: mode), isOptimal: true)
        }
    }

    /// The defect where the claim is true: 330 was "unbounded" at a point that misses a row by 1.09 times the
    /// limit, and nothing was said. It is so at a point that the checker accepts, and the warning names both misses.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func anUnboundedAnswerComesWithAnAcceptedPoint(_ method: Simplex.Method) async throws {
        for presolve in [true, false] {
            for flip in [false, true] {
                let problem = UnprovenClaimTests.twin(of: try #require(Self.parallel[330]), flip: flip)
                let answer = try await Simplex(method, presolve: presolve).solve(problem, context: SolveContext())
                #expect(Self.holds(answer, on: problem), "\(answer.status) \(answer.primal ?? [])")
                #expect(Self.ways(answer) == [.point], "\(answer.warnings)")
                #expect(answer.warnings.contains { $0.contains("by 1.09") }, "\(answer.warnings)")
            }
        }
    }

    /// The defect where the claim is false: 756 and 2851 were "unbounded" at points that miss a row by 5.95 and by
    /// 2.65 times the limit, by directions that cross a row by a little. They are optimal, from a basis that holds
    /// with no tolerance: 2851 as given, and 756 with every bound moved out by 0.999 of the limit, which its
    /// warning says. The optima are those of exact arithmetic.
    @Test(arguments: [(756, 0.999, -916.224987031267), (2851, 0, -15.277775767519323)], [Simplex.Method.dual, .primal])
    func anOptimumIsFoundBehindARayThatProvesNothing(
        _ set: (model: Int, share: Double, optimum: Double), _ method: Simplex.Method
    ) async throws {
        for presolve in [true, false] {
            for flip in [false, true] {
                let problem = UnprovenClaimTests.twin(of: try #require(Self.parallel[set.model]), flip: flip)
                let answer = try await Simplex(method, presolve: presolve).solve(problem, context: SolveContext())
                try #require(answer.status == .optimal, "\(answer.status) \(answer.warnings)")
                #expect(Self.ways(answer) == [.optimum], "\(answer.warnings)")
                #expect(WithinTheCheckTests.miss(answer.primal ?? [], problem) <= 1 && answer.primal?.count == problem.n)
                let value = (answer.objectiveValue ?? .nan) * (flip ? -1 : 1)
                #expect(abs(value - set.optimum) <= 1e-9 * abs(set.optimum), "\(value)")
                #expect(answer.primalRay == nil && answer.dualRay == nil)
                let solved = set.share > 0 ? Simplex.withEveryBoundMovedOut(problem, by: set.share) : problem
                #expect(Self.isOptimalWithNoTolerance(answer.basis, on: solved), "\(answer.basis.basic)")
                let isMoved = answer.warnings.contains { $0.contains("with every bound moved out by 0.999 of it") }
                #expect(isMoved == (set.share > 0), "\(answer.warnings)")
            }
        }
    }

    /// A basis that holds, and a vertex that only the rounding of its entries keeps beyond the limit. The optimum of
    /// 1254 misses row 1 in doubles by 1.35 times the limit as given and by 1.0001 with every bound moved out by the
    /// most, and is within it with a quarter of that. The step by itself, on an answer at the origin, which misses
    /// row 1 by 90 times the limit, with the ray that the default solve ends with.
    @Test func aVertexThatItsRoundingKeepsBeyondTheLimitIsLookedForAtAnotherShare() async throws {
        let lp = try #require(Self.parallel[1254])
        let first = SimplexAnalysis(
            base: SolveRecord(status: .unbounded, primal: [0, 0, 0], seconds: 0, warnings: []), method: .dual,
            basis: Basis.allLogical(for: lp), iterations: 0, phase1Iterations: 0, refactorizations: 0, degeneracy: 0,
            primalRay: [-8, 24.0000000012, 0], dualRay: nil)
        #expect(abs(WithinTheCheckTests.miss([0, 0, 0], lp) - 90) <= 1e-9 && lp.wholeRay(near: [-8, 24.0000000012, 0]) == nil)
        let answer = try await Simplex().unboundedWithinTheCheck(
            first, on: lp, context: SolveContext(), sink: EventSink(nil), started: Deadline.now, deadline: .none)
        #expect(answer.status == .optimal && Self.ways(answer) == [.optimum], "\(answer.status) \(answer.warnings)")
        #expect(answer.warnings.contains { $0.contains("with every bound moved out by 0.24975 of it") }, "\(answer.warnings)")
        #expect(WithinTheCheckTests.miss(answer.primal ?? [], lp) <= 1 && answer.primal?.count == lp.n)
        // The optimum with the bounds there, in exact arithmetic; as given it is −8883150.987910617.
        #expect(abs((answer.objectiveValue ?? .nan) + 8887981.15243975) <= 1e-9 * 8887981, "\(answer.objectiveValue ?? .nan)")
        #expect(Self.isOptimalWithNoTolerance(answer.basis, on: Simplex.withEveryBoundMovedOut(lp, by: 0.24975)))
    }

    /// 756 with one more column, which is in no row and improves the cost forever: unbounded over the points that
    /// the checker accepts, but not by the direction that the first run ends with. The run with the costs
    /// goes past the optimum of the others and ends with the ray that proves it.
    @Test(arguments: [-0.1, -10], [Simplex.Method.dual, .primal])
    func theRayOfALaterRunProvesTheClaim(_ cost: Double, _ method: Simplex.Method) async throws {
        let lp = try #require(Self.parallel[756])
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                entries.append((row: Int(lp.a.rowIndex[p]), col: j, value: lp.a.values[p]))
            }
        }
        let wider = CompiledLP(
            a: SparseCSC.fromTriplets(rows: lp.m, cols: lp.n + 1, entries), c: lp.c + [cost],
            xl: lp.xl + [0], xu: lp.xu + [Self.inf], rl: lp.rl, ru: lp.ru, integerColumns: [])
        for presolve in [true, false] {
            let answer = try await Simplex(method, presolve: presolve).solve(wider, context: SolveContext())
            #expect(Self.holds(answer, on: wider), "\(answer.status)")
            #expect(Self.ways(answer) == [.laterRay], "\(answer.warnings)")
            #expect(answer.primalRay == [Double](repeating: 0, count: lp.n) + [1], "\(answer.primalRay ?? [])")
        }
    }

    /// What nothing proves keeps the point that the checker refuses, and its ray, and says so: an optimum so
    /// far out that no point in doubles holds it, an unbounded model whose ray is not found, and one of which
    /// the checker accepts no point. The step changes nothing in such an answer: asked again, it hands back the
    /// same point, ray and basis.
    @Test(arguments: [2947, 9804, 18944])
    func whatIsNotProvedKeepsItsRefusedPoint(_ model: Int) async throws {
        let lp = try #require(Self.parallel[model])
        for presolve in [true, false] {
            let strategy = Simplex(.dual, presolve: presolve)
            let answer = try await strategy.solve(lp, context: SolveContext())
            #expect(answer.status == .unbounded && Self.ways(answer) == [.left], "\(answer.status) \(answer.warnings)")
            let x = try #require(answer.primal)
            let ray = try #require(answer.primalRay)
            #expect(WithinTheCheckTests.miss(x, lp) > 1 && lp.wholeRay(near: ray) == nil)
            let again = try await strategy.unboundedWithinTheCheck(
                answer, on: lp, context: SolveContext(), sink: EventSink(nil), started: Deadline.now, deadline: .none)
            #expect(again.status == .unbounded && again.primal == x && again.primalRay == ray)
            #expect(again.basis == answer.basis && Self.ways(again) == [.left, .left], "\(again.warnings)")
        }
    }

    /// Presolve alone can answer "unbounded", at a point by its own tolerances: y is in no row and its cost is
    /// −1, and x has two rows that contradict each other. The checker accepts x where they do by 1.5e-6, and by
    /// 5e-5 it accepts none. The engine is not needed for the first answer.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func thePointOfPresolvesOwnClaimIsHeldToTheLimitToo(_ method: Simplex.Method) async throws {
        for (gap, isAccepted) in [(1.5e-6, true), (5e-5, false)] {
            let lp = denseLP(
                c: [0, -1], rows: [[1000, 0], [1000, 0]], rl: [gap, -Self.inf], ru: [Self.inf, 0], xl: [-Self.inf, 0],
                xu: [Self.inf, Self.inf])
            #expect(Presolve.run(lp).outcome == .solved)
            for presolve in [true, false] {
                let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
                #expect(Self.ways(answer) == (isAccepted ? [.point] : [.noPoint]), "\(gap): \(answer.warnings)")
                #expect(isAccepted ? Self.holds(answer, on: lp) : answer.status == .infeasible, "\(answer.status)")
            }
        }
    }

    /// The bound of a column gives way too: 1000x ≥ 5e-5 with x ≤ 0 has the point x = 5e-8 for the checker, and
    /// the row alone would have to give way by 50 times its limit.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theBoundOfAColumnGivesWayToo(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [0, -1], rows: [[1000, 0]], rl: [5e-5], ru: [Self.inf], xl: [-1, 0], xu: [0, Self.inf])
        let answer = try await Simplex(method, presolve: false).solve(lp, context: SolveContext())
        #expect(Self.holds(answer, on: lp) && Self.ways(answer) == [.point], "\(answer.status) \(answer.warnings)")
        #expect((answer.primal?[0] ?? 0) > 4.8e-8)
        let presolved = try await Simplex(method).solve(lp, context: SolveContext())
        #expect(Self.holds(presolved, on: lp))
    }

    /// Rows that contradict each other by `gap`, over columns from 0 without an upper bound, at the cost −x; and
    /// the largest gap at which the checker, which lets each row miss its side by 1e-6, accepts a point. With
    /// d = c(x − y) and e = c(y − z): `d ≥ gap` beside `d ≤ 0`, beside `3d ≤ 0`, beside `e ≥ 0` and `d + e ≤ 0`.
    static func contradicting(_ shape: Int, _ c: Double, by gap: Double) -> (lp: CompiledLP, largest: Double) {
        switch shape {
        case 0:
            return (
                denseLP(
                    c: [-1, 0], rows: [[c, -c], [c, -c]], rl: [gap, -inf], ru: [inf, 0], xl: [0, 0],
                    xu: [inf, inf]), 2e-6
            )
        case 1:
            return (
                denseLP(
                    c: [-1, 0], rows: [[c, -c], [3 * c, -3 * c]], rl: [gap, -inf], ru: [inf, 0], xl: [0, 0],
                    xu: [inf, inf]), 4e-6 / 3
            )
        default:
            return (
                denseLP(
                    c: [-1, 0, 0], rows: [[c, -c, 0], [0, c, -c], [c, 0, -c]], rl: [gap, 0, -inf], ru: [inf, inf, 0],
                    xl: [0, 0, 0], xu: [inf, inf, inf]), 3e-6
            )
        }
    }

    /// Small models whose limit is known by hand: an accepted point up to it, and beyond it "infeasible" with a
    /// proof that the checker accepts none. They were "unbounded" at x = 0, up to 100 times the limit off.
    @Test(arguments: 0..<3, [1e3, 1e4, 1e5])
    func rowsThatContradictEachOtherAreJudgedByTheLimit(_ shape: Int, _ c: Double) async throws {
        for gap in [5e-7, 1.3e-6, 1.5e-6, 1.9e-6, 2.1e-6, 2.9e-6, 3.1e-6, 1e-5, 1e-4] {
            let (lp, largest) = Self.contradicting(shape, c, by: gap)
            for method in [Simplex.Method.dual, .primal] {
                for presolve in [true, false] {
                    let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
                    let what: Comment = "\(gap) \(method) \(presolve): \(answer.status) \(answer.warnings)"
                    if gap <= largest {
                        #expect(Self.holds(answer, on: lp), what)
                        #expect(Self.ways(answer) == (gap < 1e-6 ? [] : [.point]), what)
                    } else {
                        #expect(answer.status == .infeasible && Self.ways(answer) == [.noPoint], what)
                        let ray = try #require(answer.dualRay)
                        #expect(lp.farkasCheck(ray).certifies && answer.primalRay == nil && answer.objectiveValue == nil)
                        #expect(Simplex.proofThatNonePasses(ray, on: lp, exactZeros: true) == ray, what)
                    }
                }
            }
        }
    }

    /// A healthy "unbounded" keeps what it has and is not solved again, whether its ray holds with no tolerance or
    /// not: on the 20 generated unbounded models nothing is said, and the step hands back the record that it was
    /// given, its time included.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aHealthyUnboundedAnswerIsNotSolvedAgain(_ method: Simplex.Method) async throws {
        for (k, model) in UnboundedClaimTests.family.enumerated() {
            for presolve in [true, false] {
                let strategy = Simplex(method, presolve: presolve)
                let answer = try await strategy.solve(model.lp, context: SolveContext())
                #expect(answer.status == .unbounded && Self.ways(answer).isEmpty, "\(k): \(answer.status)")
                let ray = answer.primalRay ?? []
                #expect(WithinTheCheckTests.miss(answer.primal ?? [], model.lp) <= 1)
                #expect(model.lp.provingRay(from: ray, tolerance: 1e-7) == ray, "\(k): \(ray)")
                let same = try await strategy.unboundedWithinTheCheck(
                    answer, on: model.lp, context: SolveContext(), sink: EventSink(nil), started: 0, deadline: .none)
                #expect(same.seconds == answer.seconds && same.iterations == answer.iterations, "\(k)")
                #expect(same.status == answer.status && same.warnings == answer.warnings, "\(k)")
                #expect(same.primal == answer.primal && same.primalRay == answer.primalRay, "\(k)")
                #expect(same.basis == answer.basis, "\(k)")
            }
        }
    }

    /// The step by itself, on an answer to model 756 at the origin, which misses row 3 by 7 times the limit. It
    /// keeps what was said and counts the work of both. Under a deadline that has passed the answer stands, with
    /// what the run ended as, and no other is started; on a problem that carries scale factors, and for a caller
    /// whose tolerance is as wide as the limit, it comes back word for word.
    @Test func theAnswerStandsWhereTheStepCannotRun() async throws {
        let lp = try #require(Self.parallel[756])
        let first = SimplexAnalysis(
            base: SolveRecord(status: .unbounded, primal: [0, 0], seconds: 0, warnings: ["first"]), method: .dual,
            basis: Basis.allLogical(for: lp), iterations: 7, phase1Iterations: 5, refactorizations: 3, degeneracy: 0,
            primalRay: [500, 1], dualRay: nil)
        #expect(abs(WithinTheCheckTests.miss([0, 0], lp) - 7) <= 1e-9)
        // Every warning that the record gains is told to a listener as well.
        func step(_ strategy: Simplex, _ problem: CompiledLP, seconds: Double) async throws -> SimplexAnalysis {
            let sink = EventSink(nil)
            let answer = try await strategy.unboundedWithinTheCheck(
                first, on: problem, context: SolveContext(), sink: sink, started: Deadline.now,
                deadline: Deadline.after(seconds: seconds))
            let told = await sink.warnings
            #expect(told.sorted() == answer.warnings.dropFirst().sorted(), "\(told)")
            return answer
        }
        let found = try await step(Simplex(), lp, seconds: 60)
        #expect(found.status == .optimal && Self.ways(found) == [.optimum], "\(found.status) \(found.warnings)")
        #expect(found.primalRay == nil && found.warnings.first == "first")
        #expect(found.iterations >= 7 && found.refactorizations > 3)

        let stopped = try await step(Simplex(), lp, seconds: 0)
        #expect(stopped.status == .unbounded && Self.ways(stopped) == [.left], "\(stopped.warnings)")
        #expect(stopped.primal == first.primal && stopped.primalRay == first.primalRay && stopped.basis == first.basis)
        #expect(stopped.refactorizations <= 4, "\(stopped.refactorizations)")
        #expect(stopped.warnings.contains { $0.contains("the last run ended on a stop signal") }, "\(stopped.warnings)")

        let scaled = Scaler.scale(lp, mode: .geometricEquilibration)
        #expect(scaled.scaling != nil)
        var wide = Tolerances()
        wide.primalFeasibility = 1e-6
        for same in [
            try await step(Simplex(), scaled, seconds: 60), try await step(Simplex(tolerances: wide), lp, seconds: 60),
        ] {
            #expect(same.warnings == ["first"] && same.iterations == 7 && same.primal == first.primal)
        }
    }

    /// `cancelsExactly` says yes where the sum is 0, and only there: errors of products that cancel as well, a
    /// sum that a plain loop has as 0, one whose rest is beyond two doubles, products beyond the doubles; and
    /// 2,000 sums of whole numbers, each once as 0 and once as 1.
    @Test func onlyASumThatIsZeroCancels() {
        func cancels(_ entries: [Double], _ weights: [Double]) -> Bool {
            let free = [Double](repeating: Self.inf, count: entries.count)
            let lp = denseLP(c: [1], rows: entries.map { [$0] }, rl: free.map { -$0 }, ru: free)
            return Simplex.cancelsExactly(0, of: lp, weighedWith: weights)
        }
        #expect(cancels([1000, 3000], [3, -1]) && !cancels([1000, 3000], [1, -1.0 / 3]))
        #expect(cancels([0.1, 0.1], [0.3, -0.3]) && !cancels([0.1, (0.1).nextUp], [0.3, -0.3]))
        #expect(cancels([1e16, 1, 1e16, 1], [1, 1, -1, -1]) && !cancels([1e16, 1, 1e16], [1, 1, -1]))
        #expect(!cancels([1, 1e-20, 1e-40, 1, 1e-20], [1, 1, 1, -1, -1]))
        #expect(!cancels([1e-200, 1e-200], [1e-200, -1e-200]) && !cancels([1e200, 1e200], [1e200, -1e200]))
        var rng = SeededGenerator(seed: 330)
        for _ in 0..<2000 {
            let entries = (0..<4).map { _ in Double(Int.random(in: -1_000_000...1_000_000, using: &rng)) }
            let weights = (0..<4).map { _ in Double(Int.random(in: -1_000_000...1_000_000, using: &rng)) }
            let sum = zip(entries, weights).reduce(0) { $0 + Int($1.0) * Int($1.1) }
            #expect(cancels(entries + [1], weights + [Double(-sum)]))
            #expect(!cancels(entries + [1], weights + [Double(1 - sum)]))
        }
    }

    /// The multipliers in whole numbers lean on no side that a row does not have and on no bound that a column
    /// does not have; and without `exactZeros`, as the other callers of the proof ask, a column without a bound
    /// that cancels leaves nothing proved, as before.
    @Test func multipliersInWholeNumbersProveWhatRoundedOnesDoNot() {
        let lp = Self.contradicting(1, 1e4, by: 1e-4).lp
        let third = [1, -1.0 / 3]
        #expect(Simplex.wholeMultipliers(near: third, on: lp) == [3, -1])
        #expect(Simplex.wholeMultipliers(near: third, on: lp.withRowBounds(rl: [1e-4, 0], ru: [Self.inf, Self.inf])) == nil)
        let uneven = denseLP(
            c: [-1, 0], rows: [[1e4, -1e4], [29999, -3e4]], rl: [1e-4, -Self.inf], ru: [Self.inf, 0], xl: [0, 0],
            xu: [Self.inf, Self.inf])
        #expect(Simplex.wholeMultipliers(near: third, on: uneven) == nil)
        #expect(Simplex.proofThatNonePasses(third, on: lp, exactZeros: true) == [3, -1])
        #expect(Simplex.proofThatNonePasses(third, on: lp) == nil && Simplex.proofThatNonePasses([3, -1], on: lp) == nil)
        #expect(Simplex.proofThatNonePasses(third, on: Self.contradicting(1, 1e4, by: 1.3e-6).lp, exactZeros: true) == nil)
    }
}
