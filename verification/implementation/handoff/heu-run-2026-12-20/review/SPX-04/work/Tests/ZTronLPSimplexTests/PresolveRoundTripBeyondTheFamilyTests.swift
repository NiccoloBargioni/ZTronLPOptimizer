// Review of PRE-19: the round trip beyond the family's seeds. Seeds 300 to 419 of the recipe
// (whether or not they list every kind), and instances planted with one kind only (a row kind beside `.redundant`, which every base
// can carry), for both
// methods: presolve on and off agree to 1e-9 relative and the postsolved basis is optimal in
// 0 iterations.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct PresolveRoundTripBeyondTheFamilyTests {
    static func oneKind(_ seed: UInt64, row: PlantedRowKind?, column: PlantedColumnKind?) -> PlantedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
        if let row { return InstanceGenerator.planted(base, rows: 3, seed: seed, kinds: row == .redundant ? [row] : [row, .redundant]) }
        return InstanceGenerator.planted(base, columns: 6, seed: seed &+ 500, kinds: [column!])
    }

    static func check(_ lp: CompiledLP, _ label: String, _ worst: inout Double, _ mostIterations: inout Int) async throws {
        for method in [Simplex.Method.dual, .primal] {
            let on = try await Simplex(method).solve(lp)
            let off = try await Simplex(method, presolve: false).solve(lp)
            #expect(on.status == .optimal && off.status == .optimal, "\(label) \(method): \(on.status) \(off.status)")
            if let a = on.objectiveValue, let b = off.objectiveValue {
                let d = abs(a - b) / Swift.max(1, abs(b))
                worst = Swift.max(worst, d)
                #expect(d <= 1e-9, "\(label) \(method): \(a) on, \(b) off, \(d)")
            }
            var context = SolveContext()
            context.warmStart = .basis(on.basis)
            let restart = try await Simplex(method, presolve: false).solve(lp, context: context)
            mostIterations = Swift.max(mostIterations, restart.iterations)
            #expect(restart.status == .optimal && restart.iterations == 0, "\(label) \(method): \(restart.status), \(restart.iterations) iterations")
        }
    }

    @Test func higherSeedsOfTheRecipe() async throws {
        var worst = 0.0, most = 0
        for seed in UInt64(300)..<420 {
            try await Self.check(PresolveRoundTripTests.everyPlantInstance(seed).lp, "seed \(seed)", &worst, &most)
        }
        print("PRE-19 review, seeds 300..<420: largest relative difference \(worst), most iterations \(most)")
    }

    @Test func oneKindAtATime() async throws {
        var worst = 0.0, most = 0, count = 0
        for seed in UInt64(0)..<15 {
            for kind in PlantedRowKind.allCases {
                try await Self.check(Self.oneKind(seed, row: kind, column: nil).lp, "seed \(seed) row \(kind)", &worst, &most)
                count += 1
            }
            for kind in PlantedColumnKind.everyKind {
                try await Self.check(Self.oneKind(seed, row: nil, column: kind).lp, "seed \(seed) column \(kind)", &worst, &most)
                count += 1
            }
        }
        print("PRE-19 review, one kind at a time: \(count) instances, largest relative difference \(worst), most iterations \(most)")
    }
}
