// "Unbounded" on the 1,500 models of nearly parallel rows, and on the models beyond them on which its point was
// refused, through both simplex methods, with presolve and without: where the checker of specification v0.2 §13.4
// refuses the point, the answer is one that is proved, or it says that it is not
// (`Simplex.unboundedWithinTheCheck`; the seeded tests of the repair of
// `anUnboundedAnswerHasAPointThatTheCheckerAccepts`). What the step does and does not do is in
// `UnboundedPointTests` of the simplex's target, and what it leaves wrong in `UnboundedNotProvedFindingTests`. The
// interior point method takes the same step (`UnboundedPointInteriorTests` of its target).

import Testing
@testable import ZTronLPCore
import ZTronLPInteriorPoint
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct UnboundedPointFamiliesTests {
    /// The models from 1,500 to 21,499 of the family with an "unbounded" at a refused point in one of the four
    /// configurations below, before the repair. These are unbounded over the points that the checker accepts,
    /// by a ray in whole numbers near that of the answer.
    static let unbounded: [UInt64] = [10141, 10245, 11339, 16289, 16789, 17293, 17846, 19893]

    /// Of the same models, those with an optimum behind a ray that proves nothing: that optimum in exact
    /// arithmetic, with every bound moved out by the share that the warning of the answer names. As given 2851, 13064
    /// and 18960 have it, and the others have no point. The vertex of 7470 has entries of 4e10: of the shares that are
    /// tried, its rounding leaves it within the limit at half of the most only.
    static let behindTheRay: [UInt64: Double] = [
        2851: -15.277775767519323, 3455: -6986.472923283573, 4286: -4736.264199734232, 6680: -15560.475357241598,
        6898: -10018877.658435453, 7470: -40019997973.70594, 12782: -4127.625349349874, 13064: -3586431.2750412314,
        14343: -14312932.499200353, 18960: 3703.3721108627983,
    ]

    /// Of the same models, those without a point that the checker accepts, in exact arithmetic (the nearest is at
    /// 1.05, 2.98 and 1.09 of the limit), and for which the step finds the proof.
    static let withoutAPoint: [UInt64] = [3502, 3767, 9719]

    /// Of the same models, those on which nothing is proved, and the answer keeps its refused point and says so.
    /// 2947, 7216, 8621, 9205, 9557, 17161, 19489 and 21180 are unbounded over the accepted points, by a ray that
    /// is not found in whole numbers. The checker accepts no point of 18944 and 20661. The other ten have an
    /// optimum there, with entries of 1e9 to 1e15, which misses the limit once it is rounded to doubles.
    static let left: [UInt64] = [
        2238, 2947, 7038, 7216, 7830, 8621, 9205, 9417, 9557, 9804, 10431, 13004, 14089, 17161, 18944,
        19489, 20661, 20726, 20888, 21180,
    ]

    /// How many warnings of the step say each of five things: the answer has another point and a ray in whole
    /// numbers, it is the optimum of a run with the costs, it has the point and the ray of such a run, the
    /// checker accepts no point, nothing is proved.
    static func ways(_ answer: some AnalysisDecorator) -> [Int] {
        let said = answer.warnings.filter { $0.hasPrefix("the point of \"unbounded\" misses") }
        let ends = [
            "times that, and a ray that holds with no tolerance", "and its ray, which holds with no tolerance",
            "it accepts no point", "the answer is as it was, and is not proved",
        ]
        var counts = ends.map { end in said.filter { $0.hasSuffix(end) }.count }
        counts.insert(said.filter { $0.contains("and the answer is the optimum of that run") }.count, at: 1)
        return counts
    }

    /// The share by which the warning of an optimum behind the ray says that every bound was moved out.
    static func share(_ answer: SimplexAnalysis) -> Double {
        let words = answer.warnings.first { $0.hasPrefix("the point of \"unbounded\" misses") }?.split(separator: " ") ?? []
        let start = words.indices.first { words[$0...].starts(with: ["bound", "moved", "out", "by"]) }
        return start.map { Double(words[$0 + 4]) ?? .nan } ?? 0
    }

    /// Whether `answer` is optimal at `optimum` and at a point that the checker accepts on `lp`, from a basis that
    /// holds with no tolerance with every bound moved out by the share that its warning names.
    static func isProvedOptimal(_ answer: SimplexAnalysis, _ optimum: Double, on lp: CompiledLP) -> Bool {
        let share = share(answer)
        let solved = share > 0 ? Simplex.withEveryBoundMovedOut(lp, by: share) : lp
        return answer.status == .optimal && WithinTheCheckFamiliesTests.miss(answer.primal ?? [], lp) <= 1
            && abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-9 * abs(optimum) && share < 1
            && answer.primalRay == nil
            && [ScalingMode.none, .geometricEquilibration].contains { mode in
                // Where the basis cannot be factored in one way the check says no there; a yes is a proof in either.
                Simplex(scaling: mode).holdsWithNoTolerance(
                    answer.basis, on: Scaler.scale(solved, mode: mode), isOptimal: true)
            }
    }

    /// On the 1,500 models no "unbounded" comes with a point that the checker refuses, and each has a ray that
    /// passes the check of a ray. The step ran on 330 and 756 only, whose points missed a row by 1.09 and by
    /// 5.95 times the limit. 330 is unbounded by a ray in whole numbers, and 756 is optimal.
    @Test(arguments: [Simplex.Method.dual, .primal], [true, false])
    func noUnboundedAnswerHasAPointThatTheCheckerRefuses(_ method: Simplex.Method, _ presolve: Bool) async throws {
        var count = 0, again: [UInt64] = []
        for seed in UInt64(0)..<1500 {
            let lp = ReviewPRE14GroupFamilies.lp(seed)
            let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
            if Self.ways(answer) != [0, 0, 0, 0, 0] {
                again.append(seed)
                #expect(Self.ways(answer) == (seed == 330 ? [1, 0, 0, 0, 0] : [0, 1, 0, 0, 0]), "\(answer.warnings)")
                if seed == 330 {
                    let ray = answer.primalRay ?? []
                    #expect(answer.status == .unbounded && lp.wholeRay(near: ray) == ray, "\(answer.status) \(ray)")
                } else {
                    #expect(Self.isProvedOptimal(answer, -916.224987031267, on: lp), "\(answer.status)")
                }
            }
            guard answer.status == .unbounded else { continue }
            count += 1
            let miss = WithinTheCheckFamiliesTests.miss(answer.primal ?? [], lp)
            #expect(miss <= 1 && answer.primal?.count == lp.n, "seed \(seed): \(miss)")
            #expect(lp.provingRay(from: answer.primalRay ?? [], tolerance: 1e-7) != nil, "seed \(seed)")
        }
        // 93 and 92 before the repair: 756 was one of them. And 92 and 91 before the ray had to hold where the checker
        // accepts the point: 15 and 14 have an optimum (`UnboundedByAToleranceRayFamiliesTests.optimal`).
        #expect(count == 77, "\(count)")
        #expect(again == [330, 756], "\(again)")
    }

    /// The models beyond them: what is proved is answered, and the rest is as it was, its refused point included. How
    /// often the step ran, and how it ended, is pinned.
    @Test(arguments: [Simplex.Method.dual, .primal], [true, false])
    func theFurtherModelsHaveAProvedAnswerOrSayThatTheyHaveNone(
        _ method: Simplex.Method, _ presolve: Bool
    ) async throws {
        var ways = [0, 0, 0, 0, 0]
        for seed in Self.unbounded + Self.behindTheRay.keys.sorted() + Self.withoutAPoint + Self.left {
            let lp = ReviewPRE14GroupFamilies.lp(seed)
            let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
            let said = Self.ways(answer)
            ways = zip(ways, said).map { $0 + $1 }
            let miss = answer.primal.map { WithinTheCheckFamiliesTests.miss($0, lp) } ?? .infinity
            let ray = answer.primalRay ?? []
            let what = "seed \(seed): \(answer.status), \(miss) \(ray) \(answer.warnings)"
            if said == [0, 0, 0, 0, 0] {
                // The first answer was no "unbounded" at a refused point in this configuration.
                #expect(answer.status != .unbounded || miss <= 1, "\(what)")
            } else if Self.unbounded.contains(seed) {
                #expect(answer.status == .unbounded && said == [1, 0, 0, 0, 0], "\(what)")
                #expect(miss <= 1 && lp.wholeRay(near: ray) == ray, "\(what)")
            } else if let optimum = Self.behindTheRay[seed] {
                #expect(said == [0, 1, 0, 0, 0] && Self.isProvedOptimal(answer, optimum, on: lp), "\(what)")
            } else if Self.withoutAPoint.contains(seed) {
                #expect(answer.status == .infeasible && said == [0, 0, 0, 1, 0], "\(what)")
                // A certificate of another length would stop the process in the step's own check of it.
                guard let proof = answer.dualRay, proof.count == lp.m else {
                    Issue.record("seed \(seed): no certificate")
                    continue
                }
                #expect(lp.farkasCheck(proof).certifies, "\(what)")
                #expect(Simplex.proofThatNonePasses(proof, on: lp, exactZeros: true) == proof, "\(what)")
            } else {
                #expect(answer.status == .unbounded && said == [0, 0, 0, 0, 1], "\(what)")
                #expect(miss > 1 && lp.wholeRay(near: ray) == nil, "\(what)")
            }
        }
        let expected =
            method == .dual
            ? (presolve ? [7, 9, 0, 3, 16] : [8, 9, 0, 3, 17]) : (presolve ? [7, 9, 0, 3, 15] : [8, 9, 0, 3, 17])
        #expect(ways == expected, "\(ways)")
    }

    /// The same of the interior point method. It ran the step on 1254, and without presolve on 330 and 1205 too, whose points
    /// missed a row by 60, 3.27 and 2.14 times the limit: 330 is unbounded at a point that the checker accepts, and the
    /// other two have the optimum of exact arithmetic. What it does where the checker accepts the point is in
    /// `UnboundedByAToleranceRayFamiliesTests`.
    @Test(arguments: [true, false])
    func noUnboundedAnswerOfTheInteriorPointHasAPointThatTheCheckerRefuses(_ presolve: Bool) async throws {
        let optima: [UInt64: Double] = [1205: 14997.855901715966, 1254: -8887981.15243975]
        var count = 0, again: [UInt64] = []
        for seed in UInt64(0)..<1500 {
            let lp = ReviewPRE14GroupFamilies.lp(seed)
            let answer = try await InteriorPoint(presolve: presolve).solve(lp, context: SolveContext())
            let said = Self.ways(answer)
            if said != [0, 0, 0, 0, 0] {
                again.append(seed)
                let miss = WithinTheCheckFamiliesTests.miss(answer.primal ?? [], lp)
                #expect(said == (seed == 330 ? [1, 0, 0, 0, 0] : [0, 1, 0, 0, 0]) && miss <= 1, "\(answer.warnings)")
                if let optimum = optima[seed] {
                    let value = answer.objectiveValue ?? .nan
                    #expect(answer.status == .optimal && abs(value - optimum) <= 1e-9 * abs(optimum), "seed \(seed): \(value)")
                } else {
                    let ray = answer.crossover?.primalRay ?? []
                    #expect(answer.status == .unbounded && lp.wholeRay(near: ray) == ray, "seed \(seed): \(ray)")
                }
            }
            guard answer.status == .unbounded else { continue }
            count += 1
            let miss = WithinTheCheckFamiliesTests.miss(answer.primal ?? [], lp)
            #expect(miss <= 1 && answer.primal?.count == lp.n, "seed \(seed): \(miss)")
        }
        // 79 and 83 before the step, and 78 and 81 before it asked for a ray that holds at an accepted point too.
        #expect(count == 73, "\(count)")
        #expect(again == (presolve ? [1254] : [330, 1205, 1254]), "\(again)")
    }

    /// Of the 10,000 models after those the interior point's point was refused on these, without presolve. Two are unbounded
    /// by a ray in whole numbers, three have no point that the checker accepts, and on nine nothing is proved: they keep the
    /// refused point and their ray. In exact arithmetic 7245, 8621, 9087, 9707 and 9786 are unbounded and the other four
    /// have an optimum over the points that the checker accepts.
    @Test func theInteriorPointKeepsWhatIsNotProvedToo() async throws {
        let unbounded: [UInt64] = [3103, 9205], none: [UInt64] = [3502, 3767, 9719]
        for seed in unbounded + none + [2238, 2996, 7245, 8621, 9087, 9417, 9707, 9786, 9804] {
            let lp = ReviewPRE14GroupFamilies.lp(seed)
            let answer = try await InteriorPoint(presolve: false).solve(lp, context: SolveContext())
            let miss = WithinTheCheckFamiliesTests.miss(answer.primal ?? [], lp)
            let ray = answer.crossover?.primalRay ?? []
            let what = "seed \(seed): \(answer.status), \(miss) \(ray) \(answer.warnings)"
            if unbounded.contains(seed) {
                #expect(answer.status == .unbounded && Self.ways(answer) == [1, 0, 0, 0, 0], "\(what)")
                #expect(miss <= 1 && lp.wholeRay(near: ray) == ray, "\(what)")
            } else if none.contains(seed) {
                #expect(answer.status == .infeasible && Self.ways(answer) == [0, 0, 0, 1, 0], "\(what)")
                let proof = answer.crossover?.dualRay ?? []
                #expect(proof.count == lp.m && lp.farkasCheck(proof).certifies, "\(what)")
            } else {
                #expect(answer.status == .unbounded && Self.ways(answer) == [0, 0, 0, 0, 1], "\(what)")
                #expect(miss > 1 && ray.count == lp.n && lp.wholeRay(near: ray) == nil, "\(what)")
            }
        }
    }
}
