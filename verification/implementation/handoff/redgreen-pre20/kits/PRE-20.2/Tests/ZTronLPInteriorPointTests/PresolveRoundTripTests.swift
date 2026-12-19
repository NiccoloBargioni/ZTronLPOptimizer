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
}
