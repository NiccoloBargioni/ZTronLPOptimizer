// PRE-19: the presolve seen from outside, through the simplex. The answer with presolve and
// the answer without it must agree, and the basis the presolve's postsolve hands back must
// start a solve without presolve that has nothing left to do.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct PresolveRoundTripTests {
    /// The number of instances of the family: 60 in a debug build, 300 in a release build.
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

    /// PRE-19.1. The family has `familyCount` instances, every one lists at least one plant of
    /// each row kind and each column kind, and the seeds are distinct and increasing. Prints
    /// the count and the seeds passed over.
    @Test func theFamilyIsPlanted() {
        let family = Self.plantedFamily(count: Self.familyCount)
        #expect(family.members.count == Self.familyCount)
        #expect(Set(family.members.map(\.seed)).count == family.members.count, "the seeds are not distinct")
        #expect(family.members.map(\.seed) == family.members.map(\.seed).sorted())
        for member in family.members {
            let rowKinds = Set(member.planted.plantedRows.map(\.kind))
            let columnKinds = Set(member.planted.plantedColumns.map(\.kind))
            #expect(rowKinds.isSuperset(of: PlantedRowKind.allCases), "seed \(member.seed): row kinds \(rowKinds)")
            #expect(columnKinds.isSuperset(of: PlantedColumnKind.everyKind), "seed \(member.seed): column kinds \(columnKinds)")
        }
        print("PRE-19.1 family: \(family.members.count) instances, seeds \(family.members.first?.seed ?? 0) to \(family.members.last?.seed ?? 0), passed over \(family.passedOver.count): \(family.passedOver)")
    }
}
