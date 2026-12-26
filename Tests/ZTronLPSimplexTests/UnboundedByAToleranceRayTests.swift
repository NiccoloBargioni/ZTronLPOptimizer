// "Unbounded" at a point that the checker of specification v0.2 §13.4 accepts, by a ray that may hold within a
// tolerance only (`Simplex.unboundedWithinTheCheck` and `hasRayWithNoTolerance(beside:from:on:)`; the repair of
// the finding `aModelWithAnOptimumIsNotCalledUnbounded`, whose 33 models are used here). The seeded families
// are in `UnboundedByAToleranceRayFamiliesTests` of the search's target, and what the step leaves wrong, with a
// warning, is in `UnboundedByAToleranceRayLeftFindingTests`.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct UnboundedByAToleranceRayTests {
    typealias Finding = UnboundedByAToleranceRayFindingTests
    static let inf = Double.infinity

    /// How a warning about the ray begins where the checker accepts the point.
    static let isInQuestion = "the checker accepts the point of \"unbounded\", which may miss a bound or a row by 1e-06 "
        + "of the bound, but its ray holds within a tolerance, and nothing shows that it holds with none: the problem was "
        + "solved on from the basis of that answer with its costs and smaller pivots, "

    /// What such a warning says that the answer is.
    enum Way: Equatable {
        /// The optimum of a run with every bound moved out by this share of what the checker allows.
        case optimum(Double)
        /// As it was, but for the ray, which is one of a later run and proves the claim.
        case laterRay
        /// As it was, and not proved.
        case left
        case unknown
    }

    static func ways(_ answer: SimplexAnalysis) -> [Way] {
        answer.warnings.filter { $0.hasPrefix(isInQuestion) }.map { text in
            if text.hasSuffix("; the answer is as it was, and the claim is not proved") { return .left }
            if text.hasSuffix("which is that run's: beside it is one that holds with no tolerance") { return .laterRay }
            guard text.contains("and the answer is the optimum of that run, whose basis holds with no tolerance") else {
                return .unknown
            }
            let words = text.split(separator: " ")
            let start = words.indices.first { words[$0...].starts(with: ["bound", "moved", "out", "by"]) }
            return .optimum(start.map { Double(words[$0 + 4]) ?? .nan } ?? 0)
        }
    }

    /// Whether `one` is `other` in every part of the answer that a caller reads.
    static func isSame(_ one: SimplexAnalysis, _ other: SimplexAnalysis) -> Bool {
        one.status == other.status && one.primal == other.primal && one.primalRay == other.primalRay
            && one.basis == other.basis && one.dual == other.dual && one.dualRay == other.dualRay
            && one.objectiveValue == other.objectiveValue
    }

    /// The optimum that is found behind the ray on the models of the finding that have one within reach: in exact
    /// arithmetic, with every bound moved out by the share of the checker's limit that the warning names. As given
    /// 40, 242 and 687 have no point and 1416 has the optimum 7.6; the others have the one below as given, but
    /// for 1254, whose vertex is within the limit at a quarter of the most only.
    static let optima: [(seed: Int, share: Double, value: Double)] = [
        (40, 0.999, -82320.989592469), (233, 0, -1388883099.024651), (242, 0.999, -201598.18830262442),
        (272, 0, -2497501220.540637), (357, 0, -270040.8675716517), (494, 0, -19999999716.770725),
        (624, 0, -10476168657.507444), (687, 0.999, -10039.45334975673), (695, 0, -2777766436.833239),
        (861, 0, -7199.999400479616), (896, 0, -2142865536.734225), (1089, 0, -900.0004372090751),
        (1254, 0.24975, -8887981.15243975), (1302, 0, -107086.23513522011), (1416, 0.999, -31712.90850917375),
    ]

    /// On these models "unbounded" was wrong and had no warning. The primal method answers 1302 with its optimum by
    /// itself.
    @Test(arguments: optima, [Simplex.Method.dual, .primal])
    func theOptimumBehindTheRayIsTheAnswer(
        _ model: (seed: Int, share: Double, value: Double), _ method: Simplex.Method
    ) async throws {
        let lp = try #require(Finding.model(model.seed))
        for (presolve, flip) in [(true, false), (false, false), (true, true)] {
            let problem = UnprovenClaimTests.twin(of: lp, flip: flip)
            let answer = try await Simplex(method, presolve: presolve).solve(problem, context: SolveContext())
            #expect(answer.status == .optimal, "\(answer.status) \(answer.warnings)")
            let isKnown = model.seed == 1302 && method == .primal
            #expect(Self.ways(answer) == (isKnown ? [] : [.optimum(model.share)]), "\(answer.warnings)")
            let value = (flip ? -1 : 1) * (answer.objectiveValue ?? .nan)
            #expect(abs(value - model.value) <= 1e-9 * abs(model.value), "\(value)")
            #expect(WithinTheCheckTests.miss(answer.primal ?? [], lp) <= 1 && answer.primal?.count == lp.n)
            #expect(answer.primalRay == nil && answer.basis.basic.count == lp.m)
            let solved = model.share > 0 ? Simplex.withEveryBoundMovedOut(lp, by: model.share) : lp
            #expect(UnboundedPointTests.isOptimalWithNoTolerance(answer.basis, on: solved))
        }
    }

    /// Model 166 of the family of the finding: unbounded in exact arithmetic, by a ray that is not found.
    static let right = denseLP(
        c: [0.5, 1], rows: [[0.7, 1000], [0.21, 300], [1, -1]], rl: [1, 0.299999955, -inf], ru: [inf, 0.899999955, 3],
        xl: [-inf, -inf], xu: [inf, inf])

    /// The other models of the finding, and one that is unbounded, keep the claim, their point, their ray and
    /// their basis, and the answer says that the claim is not proved. The step changes nothing in such an answer
    /// when it is asked again.
    @Test(arguments: [
        147, 166, 318, 504, 559, 685, 739, 889, 895, 914, 918, 981, 1101, 1169, 1263, 1277, 1291, 1298, 1305,
    ])
    func aClaimThatIsNotProvedSaysSo(_ seed: Int) async throws {
        let lp = try #require(seed == 166 ? Self.right : Finding.model(seed))
        for method in [Simplex.Method.dual, .primal] {
            let strategy = Simplex(method)
            let answer = try await strategy.solve(lp, context: SolveContext())
            #expect(answer.status == .unbounded && Self.ways(answer) == [.left], "\(answer.status) \(answer.warnings)")
            let ray = try #require(answer.primalRay)
            #expect(WithinTheCheckTests.miss(answer.primal ?? [], lp) <= 1 && lp.wholeRay(near: ray) == nil)
            #expect(!strategy.hasRayWithNoTolerance(beside: ray, from: answer.basis, on: lp))
            let again = try await strategy.unboundedWithinTheCheck(
                answer, on: lp, context: SolveContext(), sink: EventSink(nil), started: Deadline.now, deadline: .none)
            #expect(Self.isSame(again, answer) && Self.ways(again) == [.left, .left], "\(again.warnings)")
        }
    }

    /// Two rows typed in tenths, 0.3x − 0.7y = 0.5 and a second one, over x, y ≥ 0 at the cost −x.
    static func tenths(_ second: [Double], upTo side: Double, cost: [Double] = [-1, 0]) -> CompiledLP {
        denseLP(c: cost, rows: [[0.3, -0.7], second], rl: [0.5, -inf], ru: [0.5, side], xl: [0, 0], xu: [inf, inf])
    }

    /// The vertex where y and the logical of row 2 are basic beside x at 0, which the direction (1, 3/7) leaves.
    static let atY = Basis(status: [.atLower, .basic, .fixed, .basic], basic: [1, 3])

    /// A right "unbounded" that no ray in whole numbers is near: 0.3·7 and 0.7·3 are not the same number once
    /// 0.3 and 0.7 are doubles. It has no warning, and the step hands it back word for word, its time included.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aRayTypedInDecimalsIsProvedWithNothingSolvedAgain(_ method: Simplex.Method) async throws {
        for lp in [Self.tenths([0.6, -1.4], upTo: 1), Self.tenths([0.2, -0.9], upTo: 0.4), Self.tenths([-0.1, -0.1], upTo: 3)] {
            for presolve in [true, false] {
                let strategy = Simplex(method, presolve: presolve)
                let answer = try await strategy.solve(lp, context: SolveContext())
                #expect(answer.status == .unbounded && Self.ways(answer).isEmpty, "\(answer.status) \(answer.warnings)")
                let ray = try #require(answer.primalRay)
                #expect(lp.wholeRay(near: ray) == nil && strategy.hasRayWithNoTolerance(beside: ray, from: answer.basis, on: lp))
                let same = try await strategy.unboundedWithinTheCheck(
                    answer, on: lp, context: SolveContext(), sink: EventSink(nil), started: 0, deadline: .none)
                #expect(Self.isSame(same, answer) && same.warnings == answer.warnings)
                #expect(same.iterations == answer.iterations && same.refactorizations == answer.refactorizations)
                #expect(same.seconds == answer.seconds)
            }
        }
    }

    /// The check of the ray tells a side that the direction moves to by 6e-17 a step from one that it is held
    /// from: both rows are 1.4y − 0.6x to the last place of an entry but one. What it cannot tell it does not
    /// call proved: a row whose entries are no multiple of those of the row that is held.
    @Test func aSideThatIsMetByTheLastPlaceOfAnEntryIsMet() {
        let simplex = Simplex()
        let ray = [1, 3.0 / 7]
        func isRay(_ lp: CompiledLP) -> Bool { simplex.hasRayWithNoTolerance(beside: ray, from: Self.atY, on: lp) }
        // Twice the row that is held, entry by entry.
        #expect(isRay(Self.tenths([0.6, -1.4], upTo: 1)))
        #expect(!isRay(Self.tenths([(0.6).nextUp, -1.4], upTo: 1)) && isRay(Self.tenths([(0.6).nextDown, -1.4], upTo: 1)))
        #expect(isRay(Self.tenths([0.6, (-1.4).nextDown], upTo: 1)) && !isRay(Self.tenths([0.6, (-1.4).nextUp], upTo: 1)))
        #expect(!isRay(Self.tenths([0.6, -1.3999999999], upTo: 1)) && isRay(Self.tenths([0.6, -1.4000000001], upTo: 1)))
        // The row has no side there, or none at all.
        #expect(isRay(Self.tenths([0.6, -1.3999999999], upTo: Self.inf)))
        // The cost falls, does not, or does by the rounding of its entries only.
        #expect(!isRay(Self.tenths([0.6, -1.4], upTo: 1, cost: [1, 0])))
        #expect(!isRay(Self.tenths([0.6, -1.4], upTo: 1, cost: [-0.3, 0.7])))
        #expect(isRay(Self.tenths([0.6, -1.4], upTo: 1, cost: [-0.3, 0.6999999999])))
    }

    /// What is outside the basis moves as it does along the ray, or not at all where that is the rounding of 0;
    /// and what moves to a bound that is there makes it no ray. A basis or a ray that is none proves nothing.
    @Test func whatIsOutsideTheBasisIsHeldOrHasNoBoundThere() {
        let simplex = Simplex()
        // z is outside the basis, from 0 to 1, and in row 2 only.
        func lp(upTo bound: Double) -> CompiledLP {
            denseLP(
                c: [-1, 0, 0], rows: [[0.3, -0.7, 0], [0.6, -1.4, 0.1]], rl: [0.5, -Self.inf], ru: [0.5, 1],
                xl: [0, 0, 0], xu: [Self.inf, Self.inf, bound])
        }
        let basis = Basis(status: [.atLower, .basic, .atLower, .fixed, .basic], basic: [1, 4])
        let ray = [1, 3.0 / 7]
        #expect(simplex.hasRayWithNoTolerance(beside: ray + [0], from: basis, on: lp(upTo: 1)))
        #expect(simplex.hasRayWithNoTolerance(beside: ray + [1e-10], from: basis, on: lp(upTo: 1)))
        #expect(!simplex.hasRayWithNoTolerance(beside: ray + [1e-6], from: basis, on: lp(upTo: 1)))
        // Without its bound z moves, and takes row 2 to its side.
        #expect(!simplex.hasRayWithNoTolerance(beside: ray + [1e-6], from: basis, on: lp(upTo: Self.inf)))
        // Row 1 is held by the basis whatever the ray does there, and the row outside it with a side is met.
        let two = Self.tenths([0.6, -1.4], upTo: 1)
        #expect(simplex.hasRayWithNoTolerance(beside: [1, 0.428571428571], from: Self.atY, on: two))
        #expect(!simplex.hasRayWithNoTolerance(beside: [1, 0.42], from: Self.atY, on: two))
        #expect(!simplex.hasRayWithNoTolerance(beside: [-1, -3.0 / 7], from: Self.atY, on: two))
        #expect(!simplex.hasRayWithNoTolerance(beside: [0, 0], from: Self.atY, on: two))
        for wrong in [[1], [1, 3.0 / 7, 0], [1, .nan], [.infinity, 1], []] {
            #expect(!simplex.hasRayWithNoTolerance(beside: wrong, from: Self.atY, on: two), "\(wrong)")
        }
        // Both columns are basic, and row 1 has no upper side and moves by 4e-11 of its terms, alone outside
        // the basis.
        let turned = denseLP(
            c: [-1, 0], rows: [[0.3, -0.7], [0.6, -1.4000000002]], rl: [0.5, 1], ru: [Self.inf, 1], xl: [0, 0],
            xu: [Self.inf, Self.inf])
        let atRow = Basis(status: [.basic, .basic, .atLower, .fixed], basic: [0, 1])
        #expect(simplex.hasRayWithNoTolerance(beside: [1, 0.6 / 1.4000000002], from: atRow, on: turned))
        // Without rows the bounds of the columns decide.
        let free = denseLP(c: [-1, -0.5], rows: [], rl: [], ru: [], xl: [0, 0], xu: [Self.inf, 3])
        let start = Basis(status: [.atLower, .atUpper], basic: [])
        #expect(simplex.hasRayWithNoTolerance(beside: [1, 0], from: start, on: free))
        #expect(!simplex.hasRayWithNoTolerance(beside: [0, 1], from: start, on: free))
        let singular = Basis(status: [.basic, .basic, .fixed, .atUpper], basic: [0, 1])
        #expect(!simplex.hasRayWithNoTolerance(beside: ray, from: singular, on: two))
        #expect(!simplex.hasRayWithNoTolerance(beside: ray, from: Basis(status: Self.atY.status, basic: [1]), on: two))
        #expect(!simplex.hasRayWithNoTolerance(beside: ray, from: Basis(status: [.atLower, .basic], basic: [1, 3]), on: two))
    }

    /// What the check does not find, though it is a ray: row 3 is the sum of two rows that are held, and of neither a
    /// multiple. Its sum is 0 and no solve shows that. Without a side there nothing is asked of it.
    @Test func aRowThatIsTheSumOfTwoThatAreHeldIsNotKnownToBeHeld() {
        for (side, isFound) in [(1, false), (Self.inf, true)] {
            let lp = denseLP(
                c: [-1, 0, 0], rows: [[0.3, -1, 0], [0, 1, -0.1], [0.3, 0, -0.1]], rl: [0, 0, -Self.inf], ru: [0, 0, side],
                xl: [0, 0, 0], xu: [Self.inf, Self.inf, Self.inf])
            let basis = Basis(status: [.atLower, .basic, .basic, .fixed, .fixed, .basic], basic: [1, 2, 5])
            #expect(Simplex().hasRayWithNoTolerance(beside: [1, 0.3, 3], from: basis, on: lp) == isFound, "\(side)")
        }
    }

    /// What the count is for (`a_small_entry_need_not_be_zero` in `verification/lean/BasisRay.lean`): an entry that no
    /// solve tells from 0 and that is not 0. Along the direction that row 1 holds, (1, 1 + e) with e = 2⁻⁵², row 2 falls by
    /// (1 + e)² − (1 + 2e) = 2⁻¹⁰⁴ a step, which is below the error of a solve in twice the working precision, towards a
    /// side that is there: it is no ray, and it is not called one. Row 2 is no multiple of row 1, by that 2⁻¹⁰⁴. Without
    /// a side on either hand nothing is asked of the row. (Added by the session: the proof run's mutant that does
    /// not ask the count passed every test of a direction that is no ray.)
    @Test func anEntryThatNoSolveTellsFromZeroIsNotTakenForZero() {
        let e = Double.ulpOfOne
        for (side, isFound) in [(-1, false), (-Self.inf, true)] {
            let lp = denseLP(
                c: [-1, 0], rows: [[1 + e, -1], [1 + 2 * e, -(1 + e)]], rl: [0, side], ru: [0, Self.inf], xl: [0, 0],
                xu: [Self.inf, Self.inf])
            let basis = Basis(status: [.atLower, .basic, .fixed, .basic], basic: [1, 3])
            #expect(Simplex().hasRayWithNoTolerance(beside: [1, 1 + e], from: basis, on: lp) == isFound, "\(side)")
        }
        #expect(!Simplex.isMultiple([1 + 2 * e, -(1 + e)], of: [1 + e, -1]))
    }

    /// `isMultiple` says yes where every entry is the same multiple, and only there: tenths are no multiples of
    /// each other once they are doubles, and a product beyond the doubles tells nothing.
    @Test func onlyAnExactMultipleIsOne() {
        #expect(Simplex.isMultiple([0.6, -1.4], of: [0.3, -0.7]) && Simplex.isMultiple([-0.3, 0.7], of: [0.6, -1.4]))
        #expect(!Simplex.isMultiple([0.9, -2.1], of: [0.3, -0.7]) && !Simplex.isMultiple([0.6, 1.4], of: [0.3, -0.7]))
        #expect(!Simplex.isMultiple([0.6, (-1.4).nextUp], of: [0.3, -0.7]))
        #expect(!Simplex.isMultiple([1e-200, 1e-200], of: [1e-200, 1e-200]))
        #expect(!Simplex.isMultiple([1e200, 1e200], of: [1e200, 1.5e200]) && !Simplex.isMultiple([], of: []))
    }

    /// A claim whose own ray is not proved, and that of a later run is: the answer keeps its status and its
    /// point. x is in both rows, which cancel along (7, 3) only up to 1e-10, and z is in none.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theRayOfALaterRunIsGivenWithTheFirstPoint(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [-1, 0, -0.1], rows: [[0.3, -0.7, 0], [0.6, -1.3999999999, 0]], rl: [0.5, -Self.inf], ru: [0.5, 1],
            xl: [0, 0, 0], xu: [Self.inf, Self.inf, Self.inf])
        let first = SimplexAnalysis(
            base: SolveRecord(status: .unbounded, primal: [5.0 / 3, 0, 0], seconds: 0, warnings: ["first"]), method: method,
            basis: Basis(status: [.basic, .atLower, .atLower, .fixed, .basic], basic: [0, 4]), iterations: 7,
            phase1Iterations: 5, refactorizations: 3, degeneracy: 0, primalRay: [1, 3.0 / 7, 0], dualRay: nil)
        #expect(WithinTheCheckTests.miss(first.primal ?? [], lp) <= 1)
        let sink = EventSink(nil)
        let answer = try await Simplex(method).unboundedWithinTheCheck(
            first, on: lp, context: SolveContext(), sink: sink, started: Deadline.now, deadline: .none)
        #expect(answer.status == .unbounded && Self.ways(answer) == [.laterRay], "\(answer.warnings)")
        #expect(answer.primal == first.primal && answer.basis == first.basis && answer.warnings.first == "first")
        #expect(answer.primalRay != first.primalRay && lp.wholeRay(near: answer.primalRay ?? []) != nil)
        #expect(answer.iterations > 7 && answer.refactorizations > 3)
        #expect(await sink.warnings == Array(answer.warnings.dropFirst()))
    }

    /// The step on an accepted point where it cannot run: under a deadline that has passed the claim stands and
    /// is not proved; on a problem that carries scale factors, and for a caller whose tolerance is as wide as
    /// the limit, the answer comes back word for word.
    @Test func theClaimStandsWhereTheStepCannotRun() async throws {
        let lp = try #require(Finding.model(233))
        let engine = try await Simplex(presolve: false).solve(lp, context: SolveContext())
        #expect(engine.status == .optimal)
        let first = SimplexAnalysis(
            base: SolveRecord(status: .unbounded, primal: engine.primal, seconds: 0, warnings: ["first"]), method: .dual,
            basis: engine.basis, iterations: 7, phase1Iterations: 5, refactorizations: 3, degeneracy: 0,
            primalRay: [2, 3], dualRay: nil)
        func step(_ strategy: Simplex, _ problem: CompiledLP, seconds: Double) async throws -> SimplexAnalysis {
            try await strategy.unboundedWithinTheCheck(
                first, on: problem, context: SolveContext(), sink: EventSink(nil), started: Deadline.now,
                deadline: Deadline.after(seconds: seconds))
        }
        let found = try await step(Simplex(), lp, seconds: 60)
        #expect(found.status == .optimal && Self.ways(found) == [.optimum(0)], "\(found.status) \(found.warnings)")
        let stopped = try await step(Simplex(), lp, seconds: 0)
        #expect(Self.isSame(stopped, first) && Self.ways(stopped) == [.left], "\(stopped.warnings)")
        #expect(stopped.warnings.last?.contains("the last run ended on a stop signal") ?? false, "\(stopped.warnings)")
        #expect(stopped.refactorizations <= 4)
        var wide = Tolerances()
        wide.primalFeasibility = 1e-6
        for same in [
            try await step(Simplex(), Scaler.scale(lp, mode: .geometricEquilibration), seconds: 60),
            try await step(Simplex(tolerances: wide), lp, seconds: 60),
        ] {
            #expect(Self.isSame(same, first) && same.warnings == ["first"] && same.iterations == 7)
        }
    }
}
