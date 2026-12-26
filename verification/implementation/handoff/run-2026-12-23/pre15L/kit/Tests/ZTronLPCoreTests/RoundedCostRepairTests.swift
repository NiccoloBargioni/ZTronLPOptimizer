// The repair of finding C of the closing review of group PRE-15 (rule P6, free column singletons;
// `PresolveReviewFindingTests.noColumnOfAPlantedProblemIsRecordedAsImprovingForever`),
// 2026-12-24, with Opus 5.6.
//
// A cost that is meant to be paid back by the equations of the free columns is off 0 by what was
// rounded in its numbers before the presolve read them. No column is recorded as improving forever
// for what those roundings can be, and every column is that improves by more. On either side of the
// threshold there is a test here; what names the new parts themselves is in
// `RepairPRE15UnitTests.swift`, so that this file compiles against the sources of before.

import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct RoundedCostRepairTests {
    /// With the rules of v0.1 rule 4 finds the column (an empty one), with all of them rule P4.
    static let ruleSets = [Presolve.Options.Rules.v01.union(.freeColumnSingletons), Presolve.Options.Rules.all]

    /// `min Σ γ_i·t_i + c·x` over `a_i·t_i + w_i·x = b_i`, t_i free, x ≥ 0, with c the sum of the
    /// terms `γ_i·w_i/a_i`: the equations pay x back in full, and every point is an optimum.
    struct PaidBack {
        var rows: [[Double]]
        var b: [Double]
        /// The costs of the t_i, then the cost of x.
        var c: [Double]
        /// The sum of the sizes of the terms.
        var size: Double

        /// The problem with x cheaper by `fall`.
        func problem(fall: Double = 0) -> CompiledLP {
            let p = rows.count
            var costs = c
            costs[p] -= fall
            return denseLP(
                rows: rows, rl: b, ru: b, c: costs, xl: [Double](repeating: -.infinity, count: p) + [0],
                xu: [Double](repeating: .infinity, count: p + 1))
        }
    }

    /// Instance `seed`: 1 to 6 equations. The numbers are decimals of three digits, whole numbers,
    /// or doubles with all their digits, by seed; the cost is summed in a random order from terms
    /// that are computed as `(γ·w)/a`, `γ·(w/a)` or `(γ/a)·w`, or, for the decimals, is the double
    /// next to the sum of the exact terms. The terms go over six orders of size.
    static func paidBack(_ seed: UInt64) -> PaidBack {
        var rng = SeededGenerator(seed: 15_300 + seed)
        let p = rng.integer(in: 1...6)
        let kind = Int(seed % 3)
        let way = Int(seed / 3 % 4)
        var rows: [[Double]] = []
        var gammas: [Double] = []
        var terms: [Double] = []
        // 400,000 times the sum of the exact terms, for the decimals.
        var exact = 0
        for i in 0..<p {
            var row = [Double](repeating: 0, count: p + 1)
            let scale = [1, 1000][rng.integer(in: 0...1)]
            let sign = rng.chance(0.5) ? 1 : -1
            let (g, h, n) = (sign * scale * rng.integer(in: 1...9999), rng.integer(in: 1...999), [1, 2, 4, 5, 8][rng.integer(in: 0...4)])
            let gamma: Double
            switch kind {
            case 0:
                (gamma, row[p], row[i]) = (Double(g) / 1000, Double(h) / 100, Double(n) / 10)
                exact += g * h * (40 / n)
            case 1: (gamma, row[p], row[i]) = (Double(g), Double(h), Double(2 * n + 1))
            default:
                gamma = Double(g) * rng.uniform(in: 0.5...1)
                row[p] = Double(h) * rng.uniform(in: 0.5...1)
                row[i] = Double(n) * rng.uniform(in: 0.5...1)
            }
            gammas.append(gamma)
            switch way {
            case 0: terms.append(gamma * row[p] / row[i])
            case 1: terms.append(gamma * (row[p] / row[i]))
            default: terms.append((gamma / row[i]) * row[p])
            }
            rows.append(row)
        }
        var cost = terms.shuffled(using: &rng).reduce(0, +)
        if kind == 0, way == 3 { cost = Double(exact) / 400_000 }
        let b = (0..<p).map { _ in Double(rng.integer(in: -20...20)) }
        return PaidBack(rows: rows, b: b, c: gammas + [cost], size: terms.reduce(0) { $0 + Swift.abs($1) })
    }

    /// Instance `seed` of a family of whole numbers whose terms cancel: `g/101 + h/103 − N + 3 + 5`,
    /// with N the whole number next to the sum of the first two. What is left of terms of a million
    /// is below 9 and ends in 17 zeros or more, as a number that was not rounded does; the first
    /// addition was all the same. N stands between the first two among the rows, so that the
    /// presolve, which takes the terms off in that order, rounds nothing where the sum did, and a
    /// small term comes last, so that no threshold of that update hides what is left.
    static func cancelled(_ seed: UInt64) -> PaidBack {
        var rng = SeededGenerator(seed: 25_300 + seed)
        let sign = rng.chance(0.5) ? 1.0 : -1
        let (g, h) = (sign * Double(rng.integer(in: 1...100_000_000)), sign * Double(rng.integer(in: 1...100_000_000)))
        let sum = g / 101 + h / 103
        let n = sum.rounded()
        return PaidBack(
            rows: [
                [1, 0, 0, 0, 0, 1], [0, 101, 0, 0, 0, 1], [0, 0, 1, 0, 0, 1], [0, 0, 0, 103, 0, 1], [0, 0, 0, 0, 1, 1],
            ], b: [1, 2, 3, 4, 5], c: [5, g, -n, h, 3, sum - n + 3 + 5], size: 2 * Swift.abs(sum) + 8)
    }

    static func instance(_ seed: UInt64, termsCancel: Bool) -> PaidBack { termsCancel ? cancelled(seed) : paidBack(seed) }

    static func run(_ lp: CompiledLP, _ rules: Presolve.Options.Rules) -> PresolveWorkspace? {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: rules))
        return workspace.runPasses(stop: { false }) == nil ? workspace : nil
    }

    /// Finding C on 2,400 seeded problems: a cost that is meant to be 0 is no reason to record a
    /// column as improving forever, in whatever order it was summed and whatever cancels in it, and
    /// the column leaves the problem. Before the repair 334 of the 1,200 of the first family had such
    /// a record and 317 of the 1,200 of the second, under either set of rules.
    @Test(arguments: [false, true])
    func aCostThatIsMeantToBeZeroImprovesNothing(_ termsCancel: Bool) throws {
        for rules in Self.ruleSets {
            var records = 0
            for seed in UInt64(0)..<1200 {
                let lp = Self.instance(seed, termsCancel: termsCancel).problem()
                let workspace = try #require(Self.run(lp, rules), "seed \(seed)")
                #expect(workspace.statistics.fired(.freeColumnSingletons) == lp.m, "seed \(seed)")
                #expect(!workspace.columnActive.contains(true), "seed \(seed)")
                if workspace.unboundedColumn != nil { records += 1 }
            }
            print("ROUNDEDCOSTS of 1200 problems, terms that cancel \(termsCancel): \(records) record a column that improves forever")
            #expect(records == 0, "\(records) records")
        }
    }

    /// Healthy input: the same problems with the cost lower by 2e-14 of the sum of its terms' sizes,
    /// well beyond what their roundings can be. x improves forever, and every one is recorded, with
    /// a cost below 0.
    @Test(arguments: [false, true])
    func aFallBeyondTheRoundingsIsRecorded(_ termsCancel: Bool) throws {
        for rules in Self.ruleSets {
            var records = 0
            for seed in UInt64(0)..<1200 {
                let paid = Self.instance(seed, termsCancel: termsCancel)
                let lp = paid.problem(fall: 2e-14 * paid.size)
                let workspace = try #require(Self.run(lp, rules), "seed \(seed)")
                if workspace.unboundedColumn == lp.n - 1, workspace.c[lp.n - 1] < 0 { records += 1 }
            }
            #expect(records == 1200, "\(records)")
        }
    }

    /// Finding C where the numbers are spread over 4, 6 and 8 decades: the 1,995 planted problems of
    /// `WithinTheCheckTests.theWidePlantedModelsKeepTheirOptima` (simplex target), each with an
    /// optimum. Before the repair the default presolve recorded a column of 46 of them as improving
    /// forever, and each of those was solved twice. 41,671 columns leave now where 41,633 left,
    /// the 38 more on those 46 problems, and on none do fewer leave. (To write every cost within the
    /// roundings of its numbers as 0 where rule P6 computes it takes out 103 more, and the simplex
    /// does not end on what is left of the problem 672.)
    @Test func noColumnOfTheWidePlantedProblemsIsRecordedAsImprovingForever() {
        var records: [Int] = []
        var columns = 0
        var recordsInsideRange: [Int] = []
        var columnsInsideRange = 0
        for k in 0..<3334 where (k / 5) % 5 >= 2 {
            let pre = Presolve.run(Self.wide(k))
            if pre.unboundedColumn != nil { records.append(k) }
            columns += pre.removedColumns
            let insideRange = Presolve.run(Self.wide(k), options: Presolve.Options(nearDuplicateColumns: .acceptedInsideRange))
            if insideRange.unboundedColumn != nil { recordsInsideRange.append(k) }
            columnsInsideRange += insideRange.removedColumns
        }
        print("ROUNDEDCOSTS of the 1995 wide planted problems \(records.count) record a column; \(columns) columns leave "
            + "(\(columnsInsideRange) behind the reading .acceptedInsideRange, \(recordsInsideRange.count) records)")
        #expect(records.isEmpty, "\(records)")
        // 41,669 on the state the repair was made on. The repairs of 2026-12-24 that went in before
        // it take two columns more, with it (41,671) and without (41,633).
        // Read again on 2026-12-25 (§13.17 item 106), 41,671 until then: rule P8 leaves a near
        // multiple of a column, and near costs with it, to the engine by default, and 235 columns
        // fewer leave. Behind the reading of before the number is the old one, and no column is
        // recorded there either.
        #expect(columns == 41_436, "\(columns)")
        #expect(columnsInsideRange == 41_671 && recordsInsideRange.isEmpty, "\(columnsInsideRange), \(recordsInsideRange)")
    }

    /// `ReviewDEF01Group.healthy(_:)` of the simplex target's tests.
    private static func wide(_ s: Int) -> CompiledLP {
        var options = ConstructedOptions()
        options.degenerate = s % 5 == 1
        options.freeColumns = s % 5 == 2
        options.rangeRows = s % 5 == 3
        options.maximize = s % 5 == 4
        options.scaleSpread = [0, 2, 4, 6, 8][(s / 5) % 5]
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + s % 9, columns: 20 + s % 13, seed: 50_000 + UInt64(s), options: options)
        let rows = InstanceGenerator.planted(base, rows: 6, seed: 60_000 + UInt64(s), kinds: PlantedRowKind.allCases)
        return InstanceGenerator.planted(rows, columns: 14, seed: 70_000 + UInt64(s), kinds: PlantedColumnKind.everyKind).lp
    }

    /// Healthy input, the nearest to the threshold: one equation of whole numbers that give their
    /// term exactly in each order of computing it, and a cost one unit in its last place below
    /// that term. Half a unit is what the rounding of that one number can be, so x improves
    /// forever whatever was meant, and each of 1,200 is recorded. (Where w/a is not whole,
    /// `γ·(w/a)` is that same unit off in 87 of 1,200, and the cost is taken for a 0 that was
    /// computed so.)
    @Test func aCostOneUnitBelowWhatWholeNumbersGiveIsRecorded() throws {
        var rng = SeededGenerator(seed: 35_300)
        var records = 0
        for _ in 0..<1200 {
            let a = Double(rng.integer(in: 1...99))
            let q = Double(rng.integer(in: 1...4096)) * (rng.chance(0.5) ? 1 : -1)
            let w = a * Double(rng.integer(in: 1...1024))
            let lp = denseLP(rows: [[a, w]], rl: [1], ru: [1], c: [a * q, (q * w).nextDown], xl: [-inf, 0], xu: [inf, inf])
            for rules in Self.ruleSets {
                let workspace = try #require(Self.run(lp, rules))
                if workspace.unboundedColumn == 1, workspace.c[1] < 0 { records += 1 }
            }
        }
        #expect(records == 2400, "\(records)")
    }

    /// Healthy input: numbers that were not rounded are taken at their word. Whole numbers whose
    /// terms divide, up to 4e15 in size, with a cost one lower than the terms: the fall of 1 is
    /// 2.5e-16 of the terms, and is recorded.
    @Test func amongWholeNumbersAFallOfOneIsRecorded() throws {
        for (gamma, w, a) in [(4e15, 1.0, 1.0), (1e15, 6.0, 2.0), (3.0, 7.0, 1.0), (-5.0, 12.0, 4.0), (0.375, 0.5, 0.25)] {
            let lp = denseLP(
                rows: [[a, w]], rl: [1], ru: [1], c: [gamma, gamma * w / a - 1], xl: [-inf, 0], xu: [inf, inf])
            for rules in Self.ruleSets {
                let workspace = try #require(Self.run(lp, rules))
                #expect(workspace.unboundedColumn == 1 && workspace.c[1] == -1, "\(gamma)·\(w)/\(a): \(workspace.c[1])")
            }
        }
    }

    /// Healthy input: real problems. The default presolve takes as many rows and columns out of the
    /// netlib fixtures as before the repair, rule P8 as many pairs, and none has a column recorded
    /// as improving forever. (The pass's test, from its file `NearMultipleRepairTests.swift`, whose
    /// other tests are of the repair of finding B, which is not in the package: §13.17 item 104.)
    @Test func theNetlibFixturesLoseTheRowsAndColumnsTheyLost() throws {
        let expected: [(name: String, rows: Int, columns: Int, pairs: Int)] = [
            ("afiro", 2, 0, 0), ("sc50a", 1, 0, 0), ("sc50b", 2, 0, 0), ("sc105", 1, 0, 0), ("kb2", 0, 5, 0),
            ("adlittle", 3, 3, 0), ("blend", 5, 5, 0), ("share2b", 3, 0, 0), ("stocfor1", 23, 15, 0), ("scagr7", 36, 11, 1),
            ("beaconfd", 91, 124, 5), ("israel", 11, 1, 0), ("degen2", 1, 0, 0),
        ]
        #expect(Set(expected.map(\.name)) == Set(NetlibFixtures.names))
        for entry in expected {
            let pre = Presolve.run(try NetlibFixtures.load(entry.name))
            #expect(
                pre.removedRows == entry.rows && pre.removedColumns == entry.columns
                    && pre.statistics.fired(.duplicateColumns) == entry.pairs && pre.unboundedColumn == nil,
                "\(entry.name): \(pre.removedRows) rows, \(pre.removedColumns) columns, \(pre.statistics.fired(.duplicateColumns)) pairs")
        }
    }
}
