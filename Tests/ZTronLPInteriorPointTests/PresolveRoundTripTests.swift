// PRE-20: the presolve seen from outside, through the interior point. The answer of the
// interior point with presolve, expanded by the postsolve, must agree with the simplex and
// with the interior point without presolve.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct InteriorPointPresolveRoundTripTests {
    /// The number of instances of the family: 60 in a debug build, 300 in a release build.
    /// This family and its builder (`Member`, `everyPlantInstance`, `listsEveryKind`,
    /// `plantedFamily`) are copied from the simplex target's `PresolveRoundTripTests`, which
    /// shares no code with this target; they must stay the same as there: a change there is a
    /// change here.
    static let familyCount: Int = {
        #if DEBUG
        return 60
        #else
        return 300
        #endif
    }()

    /// One instance of the family with the seed it was built from.
    struct Member: Sendable {
        let seed: UInt64
        let planted: PlantedInstance
    }

    /// Instance `seed` as `EveryPlantAtOnceEngineTests.everyPlantInstance(seed)` builds it: a
    /// base of 8 to 16 rows and 20 to 32 columns whose options follow `seed % 5`, six planted
    /// rows of every row kind and fourteen planted columns of every column kind. The two
    /// recipes must stay the same: a change there is a change here.
    static func everyPlantInstance(_ seed: UInt64) -> PlantedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
        let rows = InstanceGenerator.planted(base, rows: 6, seed: seed, kinds: PlantedRowKind.allCases)
        return InstanceGenerator.planted(rows, columns: 14, seed: seed &+ 500, kinds: PlantedColumnKind.everyKind)
    }

    /// Whether the instance lists at least one plant of every row kind and every column kind.
    static func listsEveryKind(_ planted: PlantedInstance) -> Bool {
        let rowKinds = Set(planted.plantedRows.map(\.kind))
        let columnKinds = Set(planted.plantedColumns.map(\.kind))
        return Set(PlantedRowKind.allCases).isSubset(of: rowKinds)
            && Set(PlantedColumnKind.everyKind).isSubset(of: columnKinds)
    }

    /// The first `count` instances, taking seeds from 0 upward, that list a plant of every row
    /// kind and every column kind. Some bases cannot carry a kind, so those seeds are passed
    /// over; they are returned beside the family.
    static func plantedFamily(count: Int) -> (members: [Member], passedOver: [UInt64]) {
        var members: [Member] = []
        var passedOver: [UInt64] = []
        var seed: UInt64 = 0
        while members.count < count {
            let planted = everyPlantInstance(seed)
            if listsEveryKind(planted) {
                members.append(Member(seed: seed, planted: planted))
            } else {
                passedOver.append(seed)
            }
            seed += 1
        }
        return (members, passedOver)
    }

    /// Whether the answer says the model was solved again without presolve.
    static func isSecondSolve(_ analysis: InteriorPointAnalysis) -> Bool {
        analysis.warnings.contains { $0.contains("without presolve") }
    }

    /// Whether the answer says the iteration did not converge.
    static func didNotConverge(_ analysis: InteriorPointAnalysis) -> Bool {
        analysis.warnings.contains { $0.contains("did not converge") }
    }

    /// PRE-20.1. `InteriorPoint()` (presolve on) solves every instance of the family and the
    /// status of every answer is `.optimal`. Prints the number of instances, how many answers
    /// carry a warning containing "did not converge" and how many one containing "without
    /// presolve" (a second solve); those two counts are not asserted, they say what the test
    /// covers. Measured before writing it, in a debug build on 300 instances: all optimal,
    /// no "did not converge", 12 second solves.
    @Test func theInteriorPointSolvesThePlantedFamily() async throws {
        let family = Self.plantedFamily(count: Self.familyCount).members
        #expect(family.count == Self.familyCount)
        var optimal = 0
        var notConverged = 0
        var secondSolves = 0
        for member in family {
            let answer = try await InteriorPoint().solve(member.planted.lp)
            #expect(answer.status == .optimal, "seed \(member.seed): \(answer.status), warnings \(answer.warnings)")
            if answer.status == .optimal { optimal += 1 }
            if Self.didNotConverge(answer) { notConverged += 1 }
            if Self.isSecondSolve(answer) { secondSolves += 1 }
        }
        print("PRE-20.1 interior point: \(family.count) instances, optimal \(optimal), did not converge warnings \(notConverged), second solves without presolve \(secondSolves)")
    }

    // MARK: The simplex

    /// PRE-20.2. On the family, `InteriorPoint()` and `Simplex(.dual)` are both optimal and
    /// their objectives agree to 1e-7 relative to max(1, |simplex objective|). Prints the
    /// largest relative difference. Measured before writing it, in a debug build on 300
    /// instances: at most 2.8e-14.
    @Test func interiorPointAndSimplexAgreeOnTheObjective() async throws {
        let family = Self.plantedFamily(count: Self.familyCount).members
        var largest = 0.0
        var compared = 0
        for member in family {
            let lp = member.planted.lp
            let ip = try await InteriorPoint().solve(lp)
            let simplex = try await Simplex(.dual).solve(lp)
            #expect(ip.status == .optimal, "seed \(member.seed): interior point \(ip.status)")
            #expect(simplex.status == .optimal, "seed \(member.seed): simplex \(simplex.status)")
            guard let a = ip.objectiveValue, let b = simplex.objectiveValue else {
                Issue.record("seed \(member.seed): an optimal answer without an objective")
                continue
            }
            let scale = Swift.max(1, abs(b))
            #expect(abs(a - b) <= 1e-7 * scale, "seed \(member.seed): interior point \(a), simplex \(b), relative difference \(abs(a - b) / scale)")
            largest = Swift.max(largest, abs(a - b) / scale)
            compared += 1
        }
        #expect(compared == Self.familyCount)
        print("PRE-20.2 objective: \(compared) instances, largest relative difference \(largest)")
    }

    // MARK: Unique optima

    /// Whether the presolve of `lp` removes at least one row or column, or solves the model.
    static func presolveRemovesSomething(_ lp: CompiledLP) -> Bool {
        let pre = Presolve.run(lp)
        switch pre.outcome {
        case .reduced: return pre.reduced.m < lp.m || pre.reduced.n < lp.n
        default: return true
        }
    }

    /// The column kinds of the unique-optimum instances: every kind except
    /// `.duplicateProportional`, whose copy can trade value with its source.
    static let uniqueColumnKinds: [PlantedColumnKind] =
        PlantedColumnKind.everyKind.filter { $0 != .duplicateProportional }

    /// Instance `seed` of the unique-optimum recipe: a tall, dense base of 30 to 38 rows and 14
    /// to 20 columns, strictly complementary (not degenerate), with free columns when
    /// `seed % 4 == 1`, range rows when `seed % 4 == 2` and a maximization when `seed % 4 == 3`;
    /// on it six planted rows of every row kind and twelve planted columns of every kind but
    /// `.duplicateProportional`.
    static func uniqueOptimumInstance(_ seed: UInt64) -> PlantedInstance {
        var options = ConstructedOptions()
        options.density = 0.5
        options.degenerate = false
        options.freeColumns = seed % 4 == 1
        options.rangeRows = seed % 4 == 2
        options.maximize = seed % 4 == 3
        let base = InstanceGenerator.constructedOptimum(
            rows: 30 + Int(seed % 9), columns: 14 + Int(seed % 7), seed: 9_000 + seed, options: options)
        let rows = InstanceGenerator.planted(base, rows: 6, seed: seed, kinds: PlantedRowKind.allCases)
        return InstanceGenerator.planted(rows, columns: 12, seed: seed &+ 500, kinds: uniqueColumnKinds)
    }

    /// The largest `abs(x[j] - y[j])`; infinite when the lengths differ.
    static func largestDistance(_ x: [Double], _ y: [Double]) -> Double {
        guard x.count == y.count else { return .infinity }
        return zip(x, y).map { abs($0 - $1) }.max() ?? 0
    }

    /// PRE-20.3. On `familyCount` instances of `uniqueOptimumInstance`, `InteriorPoint()` and
    /// `Simplex(.dual)` are both optimal, their primal values agree to 1e-6 in every column,
    /// and each engine's point is within 1e-6 of the known point of the instance, which shows
    /// the optimum is the unique one. These are not the family's instances: on the family the
    /// two engines return different primal values on 194 of 300 instances (they agree on only
    /// 106, measured), because the optimum is not unique there. Two reasons: the generator
    /// builds a strictly complementary pair when `degenerate` is off, but the optimal point is
    /// unique only when the active rows determine the columns strictly between their bounds,
    /// and the family's bases are wide (8 to 16 rows, 20 to 32 columns), with more such
    /// columns than active rows; and a planted `duplicateProportional` column can trade value
    /// with its source when the source is strictly between its bounds. The recipe relies on
    /// the base being tall and dense (30 to 38 rows, 14 to 20 columns, density 0.5), so the
    /// active rows determine the columns strictly inside, and leaves that kind out. Prints the
    /// two largest differences from the known point, the largest difference between the
    /// engines, and on how many instances the presolve removed a row or a column (measured on
    /// 300: all of them, both engines within 6.4e-14 of the known point).
    @Test func interiorPointAndSimplexAgreeOnUniqueOptima() async throws {
        var largestBetween = 0.0
        var largestInterior = 0.0
        var largestSimplex = 0.0
        var removed = 0
        var compared = 0
        for seed in 0..<UInt64(Self.familyCount) {
            let planted = Self.uniqueOptimumInstance(seed)
            let lp = planted.lp
            if Self.presolveRemovesSomething(lp) { removed += 1 }
            let ip = try await InteriorPoint().solve(lp)
            let simplex = try await Simplex(.dual).solve(lp)
            #expect(ip.status == .optimal, "seed \(seed): interior point \(ip.status)")
            #expect(simplex.status == .optimal, "seed \(seed): simplex \(simplex.status)")
            guard let x = ip.primal, let y = simplex.primal else {
                Issue.record("seed \(seed): an optimal answer without a primal point")
                continue
            }
            let between = Self.largestDistance(x, y)
            let fromKnownInterior = Self.largestDistance(x, planted.primal)
            let fromKnownSimplex = Self.largestDistance(y, planted.primal)
            #expect(between <= 1e-6, "seed \(seed): the engines differ by \(between)")
            #expect(fromKnownInterior <= 1e-6, "seed \(seed): the interior point is \(fromKnownInterior) from the known point")
            #expect(fromKnownSimplex <= 1e-6, "seed \(seed): the simplex is \(fromKnownSimplex) from the known point")
            largestBetween = Swift.max(largestBetween, between)
            largestInterior = Swift.max(largestInterior, fromKnownInterior)
            largestSimplex = Swift.max(largestSimplex, fromKnownSimplex)
            compared += 1
        }
        #expect(compared == Self.familyCount)
        print("PRE-20.3 unique optima: \(compared) instances, largest difference between the engines \(largestBetween), from the known point: interior point \(largestInterior), simplex \(largestSimplex), presolve removed something on \(removed)")
    }

    // MARK: Presolve on and off

    /// PRE-20.4. On the family, `InteriorPoint()` and `InteriorPoint(presolve: false)` are both
    /// optimal, their objectives agree to 1e-7 relative to max(1, |objective without
    /// presolve|), and the point of the solve with presolve violates the model as given by at
    /// most 1e-6 (the larger of the bound and the row violation). Prints the largest relative
    /// difference, the largest violation, on how many instances the presolve removed
    /// something, and how many answers were second solves without presolve. Measured before
    /// writing it, in a debug build on 300 instances: differences at most 1.7e-14 and
    /// violations at most 2.3e-13.
    @Test func presolveKeepsTheInteriorPointAnswer() async throws {
        let family = Self.plantedFamily(count: Self.familyCount).members
        var largestDifference = 0.0
        var largestViolation = 0.0
        var removed = 0
        var secondSolves = 0
        var compared = 0
        for member in family {
            let lp = member.planted.lp
            if Self.presolveRemovesSomething(lp) { removed += 1 }
            let on = try await InteriorPoint().solve(lp)
            let off = try await InteriorPoint(presolve: false).solve(lp)
            #expect(on.status == .optimal, "seed \(member.seed): with presolve \(on.status)")
            #expect(off.status == .optimal, "seed \(member.seed): without presolve \(off.status)")
            if Self.isSecondSolve(on) { secondSolves += 1 }
            guard let a = on.objectiveValue, let b = off.objectiveValue, let x = on.primal else {
                Issue.record("seed \(member.seed): an optimal answer without an objective or a point")
                continue
            }
            let scale = Swift.max(1, abs(b))
            #expect(abs(a - b) <= 1e-7 * scale, "seed \(member.seed): \(a) with presolve, \(b) without, relative difference \(abs(a - b) / scale)")
            let violation = lp.maxViolation(at: x)
            let worst = Swift.max(violation.bounds, violation.rows)
            #expect(worst <= 1e-6, "seed \(member.seed): the expanded point violates the model by \(worst) (bounds \(violation.bounds), rows \(violation.rows))")
            largestDifference = Swift.max(largestDifference, abs(a - b) / scale)
            largestViolation = Swift.max(largestViolation, worst)
            compared += 1
        }
        #expect(compared == Self.familyCount)
        print("PRE-20.4 presolve on and off: \(compared) instances, largest relative difference \(largestDifference), largest violation \(largestViolation), presolve removed something on \(removed), second solves without presolve \(secondSolves)")
    }
}
