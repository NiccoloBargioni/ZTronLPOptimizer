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

    // MARK: Presolve on and off

    /// What one comparison of a solve with presolve and a solve without it measured.
    struct Comparison {
        var largestDifference = 0.0
        var removedSomething = 0
        var secondSolves = 0
        var compared = 0
    }

    /// Whether the presolve of `lp` removes at least one row or column, or solves the model.
    static func presolveRemovesSomething(_ lp: CompiledLP) -> Bool {
        let pre = Presolve.run(lp)
        switch pre.outcome {
        case .reduced: return pre.reduced.m < lp.m || pre.reduced.n < lp.n
        default: return true
        }
    }

    /// Whether the answer says the model was solved again without presolve.
    static func isSecondSolve(_ analysis: SimplexAnalysis) -> Bool {
        analysis.warnings.contains { $0.contains("without presolve") }
    }

    /// Solves `lp` with and without presolve by `method` and records the relative difference of
    /// the two objectives, `|on - off| / max(1, |off|)`, in `comparison`. Both must be optimal
    /// and the difference at most `tolerance`.
    static func compare(
        _ lp: CompiledLP, _ method: Simplex.Method, tolerance: Double, label: String,
        into comparison: inout Comparison
    ) async throws {
        let on = try await Simplex(method).solve(lp)
        let off = try await Simplex(method, presolve: false).solve(lp)
        #expect(on.status == .optimal, "\(label): with presolve \(on.status)")
        #expect(off.status == .optimal, "\(label): without presolve \(off.status)")
        guard let a = on.objectiveValue, let b = off.objectiveValue else {
            Issue.record("\(label): an optimal answer without an objective")
            return
        }
        let difference = abs(a - b) / Swift.max(1, abs(b))
        #expect(abs(a - b) <= tolerance * Swift.max(1, abs(b)), "\(label): \(a) with presolve, \(b) without, relative difference \(difference)")
        comparison.compared += 1
        comparison.largestDifference = Swift.max(comparison.largestDifference, difference)
        if isSecondSolve(on) { comparison.secondSolves += 1 }
    }

    /// Runs `compare` over the family for `method`.
    static func compareFamily(_ method: Simplex.Method) async throws -> Comparison {
        var comparison = Comparison()
        for member in plantedFamily(count: familyCount).members {
            if presolveRemovesSomething(member.planted.lp) { comparison.removedSomething += 1 }
            try await compare(member.planted.lp, method, tolerance: 1e-9, label: "seed \(member.seed) \(method)", into: &comparison)
        }
        return comparison
    }

    /// PRE-19.2. On the family, `Simplex(.dual)` with and without presolve are both optimal
    /// and their objectives agree to 1e-9 relative to max(1, |objective without presolve|).
    /// Prints the largest relative difference, the number of instances on which the presolve
    /// removed at least one row or column (or solved the model), and the number of answers that
    /// carry a warning of a second solve without presolve; the last two are not asserted, they
    /// say what the test covers.
    @Test func presolveKeepsTheObjectiveDual() async throws {
        let c = try await Self.compareFamily(.dual)
        #expect(c.compared == Self.familyCount)
        print("PRE-19.2 dual: \(c.compared) instances, largest relative difference \(c.largestDifference), presolve removed something on \(c.removedSomething), second solves without presolve \(c.secondSolves)")
    }

    /// PRE-19.3. The same as `presolveKeepsTheObjectiveDual` for `Simplex(.primal)`: both
    /// optimal, objectives equal to 1e-9 relative to max(1, |objective without presolve|).
    /// Prints the same three numbers.
    @Test func presolveKeepsTheObjectivePrimal() async throws {
        let c = try await Self.compareFamily(.primal)
        #expect(c.compared == Self.familyCount)
        print("PRE-19.3 primal: \(c.compared) instances, largest relative difference \(c.largestDifference), presolve removed something on \(c.removedSomething), second solves without presolve \(c.secondSolves)")
    }

    // MARK: The zero-pivot basis

    /// What asking the zero-pivot oracle of a set of models measured.
    struct OracleCount {
        var asked = 0
        var secondSolves = 0
        var askedWithoutSecondSolve = 0
        var mostIterations = 0
    }

    /// The oracle: the basis of the solve of `lp` with presolve by `method` is the start of a
    /// solve without presolve, which must be optimal in 0 iterations. When the answer came from
    /// a second solve without presolve its basis is that run's and the oracle holds trivially;
    /// such answers are counted apart.
    static func askTheOracle(
        _ lp: CompiledLP, _ method: Simplex.Method, label: String, into count: inout OracleCount
    ) async throws {
        let on = try await Simplex(method).solve(lp)
        #expect(on.status == .optimal, "\(label): with presolve \(on.status)")
        var context = SolveContext()
        context.warmStart = .basis(on.basis)
        let restart = try await Simplex(method, presolve: false).solve(lp, context: context)
        #expect(restart.status == .optimal, "\(label): started from the postsolved basis \(restart.status)")
        #expect(restart.iterations == 0, "\(label): started from the postsolved basis, \(restart.iterations) iterations")
        count.asked += 1
        count.mostIterations = Swift.max(count.mostIterations, restart.iterations)
        if isSecondSolve(on) { count.secondSolves += 1 } else { count.askedWithoutSecondSolve += 1 }
    }

    /// PRE-19.4. On the family, for both methods: the basis of the answer with presolve, given
    /// as `WarmStart.basis` to `Simplex(method, presolve: false)`, gives status `.optimal` and
    /// 0 iterations. At least one answer per method did not come from a second solve without
    /// presolve, so the test cannot pass on second solves alone. Prints, per method, the
    /// number asked, the second solves and the most iterations seen.
    @Test func thePostsolvedBasisIsOptimalInZeroIterations() async throws {
        let family = Self.plantedFamily(count: Self.familyCount).members
        for method in [Simplex.Method.dual, .primal] {
            var count = OracleCount()
            for member in family {
                try await Self.askTheOracle(member.planted.lp, method, label: "seed \(member.seed) \(method)", into: &count)
            }
            #expect(count.asked == Self.familyCount)
            #expect(count.askedWithoutSecondSolve >= 1, "\(method): every answer came from a second solve")
            print("PRE-19.4 \(method): asked \(count.asked), second solves \(count.secondSolves), asked of answers without one \(count.askedWithoutSecondSolve), most iterations \(count.mostIterations)")
        }
    }

    // MARK: Netlib

    /// PRE-19.5. On the 13 netlib instances, for both methods: both solves optimal, objectives
    /// equal to 1e-9 relative to max(1, |objective without presolve|), and the zero-pivot
    /// oracle holds. Prints the largest difference, on how many solves the presolve removed
    /// something, and how many answers were second solves.
    @Test func netlibRoundTrips() async throws {
        #expect(NetlibFixtures.names.count == 13)
        var comparison = Comparison()
        var oracle = OracleCount()
        var removed = 0
        for name in NetlibFixtures.names {
            let lp = try NetlibFixtures.load(name)
            let removes = Self.presolveRemovesSomething(lp)
            for method in [Simplex.Method.dual, .primal] {
                if removes { removed += 1 }
                try await Self.compare(lp, method, tolerance: 1e-9, label: "\(name) \(method)", into: &comparison)
                try await Self.askTheOracle(lp, method, label: "\(name) \(method)", into: &oracle)
            }
        }
        #expect(comparison.compared == 2 * NetlibFixtures.names.count)
        #expect(oracle.asked == 2 * NetlibFixtures.names.count)
        print("PRE-19.5 netlib: \(comparison.compared) solves of \(NetlibFixtures.names.count) instances, largest relative difference \(comparison.largestDifference), presolve removed something on \(removed) of them, second solves \(comparison.secondSolves) (objective test) and \(oracle.secondSolves) (oracle), most iterations from the postsolved basis \(oracle.mostIterations)")
    }

    // MARK: Hilbert

    /// PRE-19.6. On the Hilbert instances of orders 3 to 6 in every `HilbertForm` (16 models),
    /// for both methods: both solves optimal and objectives equal to 1e-6 relative to
    /// max(1, |objective without presolve|). Prints the largest difference and on how many of
    /// the 16 models the presolve removed anything at all. Measured: the presolve removes
    /// nothing on any of the 16, so on these models both solves run the same model and the
    /// test says little about the presolve; it covers the solve itself and the zero
    /// difference is expected.
    @Test func hilbertRoundTrips() async throws {
        var comparison = Comparison()
        var removed = 0
        var models = 0
        for order in 3...6 {
            for form in HilbertForm.allCases {
                let lp = InstanceGenerator.hilbert(order: order, form: form).lp
                models += 1
                if Self.presolveRemovesSomething(lp) { removed += 1 }
                for method in [Simplex.Method.dual, .primal] {
                    try await Self.compare(lp, method, tolerance: 1e-6, label: "order \(order) \(form) \(method)", into: &comparison)
                }
            }
        }
        #expect(models == 16)
        #expect(comparison.compared == 32)
        print("PRE-19.6 hilbert: \(models) models, \(comparison.compared) comparisons, largest relative difference \(comparison.largestDifference), presolve removed something on \(removed) of \(models), second solves \(comparison.secondSolves)")
    }
}
