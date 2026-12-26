// Clique cuts (specification v0.2 §6.11, group CUT-23): the literals in the order the
// separator takes them, the greedy clique, the cut of a clique, the separator and its place
// in the cut loop. What the cuts stand on is proved in `verification/lean/CliqueCuts.lean`
// (K1 to K5) and `verification/lean/CliqueTable.lean`. The expected numbers are worked in
// the comment of each test, but for those of `aSearchWithoutCliqueCutsIsWhatItWas`, which
// were read from the package as it was before the group.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

@Suite struct CliqueCutTests {
    // MARK: Helpers

    /// The literal of column `j`.
    static func plain(_ j: Int) -> Literal { Literal(column: Int32(j), complemented: false) }
    /// The complemented literal of column `j`.
    static func complement(_ j: Int) -> Literal { Literal(column: Int32(j), complemented: true) }

    /// K5 as ten rows `x_i + x_j ≤ 1` over five binaries, maximizing their sum (row CUT-23.4).
    static func k5() -> CompiledLP {
        var rows: [[Double]] = []
        for i in 0..<5 {
            for j in (i + 1)..<5 {
                var row = [Double](repeating: 0, count: 5)
                row[i] = 1
                row[j] = 1
                rows.append(row)
            }
        }
        return denseMIP(
            c: [1, 1, 1, 1, 1], rows: rows, rl: [Double](repeating: -.infinity, count: 10),
            ru: [Double](repeating: 1, count: 10), xl: [0, 0, 0, 0, 0], xu: [1, 1, 1, 1, 1], integer: [0, 1, 2, 3, 4],
            sense: .maximize)
    }

    /// A set-packing model: `m` rows `Σ x ≤ 1` over two or three of `n` binaries each, costs
    /// 1 to 9, maximized. The stream of the seed alone decides it.
    static func packing(seed: UInt64, columns n: Int = 12, rows m: Int = 18) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        var rows: [[Double]] = []
        for _ in 0..<m {
            var row = [Double](repeating: 0, count: n)
            let size = rng.integer(in: 2...3)
            var placed = 0
            while placed < size {
                let j = rng.integer(in: 0...(n - 1))
                if row[j] == 0 {
                    row[j] = 1
                    placed += 1
                }
            }
            rows.append(row)
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: 1...9)) }
        return denseMIP(
            c: c, rows: rows, rl: [Double](repeating: -.infinity, count: m), ru: [Double](repeating: 1, count: m),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n), integer: Array(0..<n),
            sense: .maximize)
    }

    /// The models of `aSearchWithoutCliqueCutsIsWhatItWas`.
    static func models() -> [(name: String, lp: CompiledLP)] {
        [
            ("k5", k5()), ("packing1", packing(seed: 1, columns: 20, rows: 36)),
            ("knapsack3", InstanceGenerator.randomMILP(rows: 5, columns: 12, seed: 3)),
            ("mixed7", InstanceGenerator.randomMILP(rows: 4, columns: 10, seed: 7, integerFraction: 0.6, upper: 3)),
        ]
    }

    /// The settings of `aSearchWithoutCliqueCutsIsWhatItWas`: the other families off and on.
    static func settings() -> [(name: String, cuts: Cuts, presolve: MILPPresolve)] {
        [
            ("none", .none, .boundsOnly), ("default", .default, .boundsOnly),
            ("all3", Cuts(gomory: true, knapsackCover: true, mir: true), .boundsOnly),
            ("mir", Cuts(gomory: false, knapsackCover: false, mir: true), .boundsOnly),
            ("default-reduce", .default, .reduce),
        ]
    }

    /// What a search answered, as one line: the status, the nodes, the LP iterations, a hash
    /// of the bits of the point, and the cut summary without its seconds (the counts of the
    /// three families there were before the group, the two bounds as bits).
    static func fingerprint<A>(_ a: BranchAndBoundAnalysis<A>) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for v in a.primal ?? [] { hash = (hash ^ v.bitPattern) &* 0x100_0000_01b3 }
        let c = a.cuts
        let families: [CutFamily] = [.gomory, .knapsackCover, .mir]
        let bounds = [c.rootBoundBefore, c.rootBoundAfter].map { $0.map { String($0.bitPattern, radix: 16) } ?? "-" }
        return "\(a.status) n\(a.nodesProcessed) i\(a.lpIterations) x\(String(hash, radix: 16)) r\(c.rounds) "
            + "s\(families.map { c.separated[$0, default: 0] }) a\(families.map { c.applied[$0, default: 0] }) "
            + "k\(c.kept) b\(bounds) ci\(c.lpIterations) g\(c.gomoryRowsRefused.values.reduce(0, +))"
    }

    /// The fingerprints of the searches of `models()` under `settings()` on the package as
    /// it was before step CUT-23.1 (2026-12-22; a probe with these helpers, run twice).
    /// Read by key only.
    static let before: [String: String] = [
        "k5|none": #"optimal n2 i51 x2ec4fd9252be94f r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"#,
        "k5|default": #"optimal n1 i5 x2ec4fd9252be94f r4 s[32, 0, 0] a[4, 0, 0] k1 b["4004000000000000", "3ff000000101b2b9"] ci9 g2"#,
        "k5|all3": #"optimal n1 i5 x2ec4fd9252be94f r4 s[32, 0, 0] a[4, 0, 0] k1 b["4004000000000000", "3ff000000101b2b9"] ci9 g2"#,
        "k5|mir": #"optimal n2 i51 x2ec4fd9252be94f r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"#,
        "k5|default-reduce": #"optimal n1 i5 x2ec4fd9252be94f r4 s[32, 0, 0] a[4, 0, 0] k1 b["4004000000000000", "3ff000000101b2b9"] ci9 g2"#,
        "packing1|none": #"optimal n3 i111 x85a5fafd354b0935 r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"#,
        "packing1|default": #"optimal n1 i23 x85a5fafd354b0935 r3 s[64, 0, 0] a[6, 0, 0] k3 b["4042000000000000", "40410000001db500"] ci10 g0"#,
        "packing1|all3": #"optimal n1 i23 x85a5fafd354b0935 r3 s[64, 0, 0] a[6, 0, 0] k3 b["4042000000000000", "40410000001db500"] ci10 g0"#,
        "packing1|mir": #"optimal n3 i111 x85a5fafd354b0935 r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"#,
        "packing1|default-reduce": #"optimal n1 i23 x85a5fafd354b0935 r3 s[64, 0, 0] a[6, 0, 0] k3 b["4042000000000000", "40410000001db500"] ci10 g0"#,
        "knapsack3|none": #"optimal n83 i293 x51c7b0da1d106495 r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"#,
        "knapsack3|default": #"optimal n1 i7 x51c7b0da1d106495 r5 s[52, 17, 0] a[14, 15, 0] k10 b["405a5bceca28b6be", "4054c001aa2dcbb0"] ci39 g0"#,
        "knapsack3|all3": #"optimal n1 i7 x51c7b0da1d106495 r5 s[52, 17, 13] a[12, 15, 2] k9 b["405a5bceca28b6be", "4054c000b37c4ad6"] ci44 g0"#,
        "knapsack3|mir": #"optimal n2 i44 x51c7b0da1d106495 r5 s[0, 0, 12] a[0, 0, 11] k9 b["405a5bceca28b6be", "4055a00000967544"] ci13 g0"#,
        "knapsack3|default-reduce": #"optimal n1 i7 x51c7b0da1d106495 r5 s[52, 17, 0] a[14, 15, 0] k10 b["405a5bceca28b6be", "4054c001aa2dcbb0"] ci39 g0"#,
        "mixed7|none": #"optimal n7 i38 x8d8155ba552cf259 r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"#,
        "mixed7|default": #"optimal n6 i85 x36e287ba241cffab r10 s[35, 0, 0] a[12, 0, 0] k4 b["4075c84444444445", "4075674261cf638b"] ci18 g0"#,
        "mixed7|all3": #"optimal n4 i85 xcad0765a2b1d2d23 r10 s[30, 0, 13] a[12, 0, 8] k6 b["4075c84444444445", "4075311fb4a76c84"] ci31 g0"#,
        "mixed7|mir": #"optimal n4 i42 x9fdaa2971d3db7f2 r4 s[0, 0, 7] a[0, 0, 7] k6 b["4075c84444444445", "407548f263394bd1"] ci10 g0"#,
        "mixed7|default-reduce": #"optimal n6 i85 x36e287ba241cffab r10 s[35, 0, 0] a[12, 0, 0] k4 b["4075c84444444445", "4075674261cf638b"] ci18 g0"#,
    ]

    // MARK: - CUT-23.1: the family, the option and the order of the literals

    /// Row CUT-23.1. One clique over four columns at the values 0.5, 0.9, 0.04, 0.9: the two
    /// literals of value 0.9 come first, the lower column before the higher, then the one of
    /// value 0.5; 0.04 does not exceed 0.05 and is left out. `Cuts.default.clique` is false.
    @Test func literalsAreOrderedByValue() {
        var table = CliqueTable()
        table.add([0, 1, 2, 3].map(Self.plain), origin: .row)
        let ordered = CliqueCuts.orderedLiterals(table: table, x: [0.5, 0.9, 0.04, 0.9])
        #expect(ordered == [Self.plain(1), Self.plain(3), Self.plain(0)])
        #expect(!Cuts.default.clique)
    }

    /// A complemented literal has the value 1 − x_j; a literal that several cliques hold is
    /// listed once; equal values are taken by column, the plain literal of a column before
    /// its complement; a value of exactly 0.05 does not exceed 0.05.
    @Test func complementedLiteralsAreValuedAtOneLessTheColumn() {
        // x̄0 = 0.75, x1 = 0.625, x0 = 0.25, x̄1 = 0.375, x2 = 0.875.
        var table = CliqueTable()
        table.add([Self.complement(0), Self.plain(1)], origin: .row)
        table.add([Self.plain(0), Self.complement(1), Self.plain(2)], origin: .probing)
        table.add([Self.plain(1), Self.plain(2)], origin: .row)
        #expect(
            CliqueCuts.orderedLiterals(table: table, x: [0.25, 0.625, 0.875])
                == [Self.plain(2), Self.complement(0), Self.plain(1), Self.complement(1), Self.plain(0)])
        // Four literals of value 0.5.
        var ties = CliqueTable()
        ties.add([Self.complement(1), Self.complement(0)], origin: .row)
        ties.add([Self.plain(1), Self.plain(0)], origin: .row)
        #expect(
            CliqueCuts.orderedLiterals(table: ties, x: [0.5, 0.5])
                == [Self.plain(0), Self.complement(0), Self.plain(1), Self.complement(1)])
        // x0 = 0.05 is left out, x̄1 = 0.25 is not; x̄0 = 0.95 and x1 = 0.75 are in the table too.
        #expect(
            CliqueCuts.orderedLiterals(table: ties, x: [0.05, 0.75])
                == [Self.complement(0), Self.plain(1), Self.complement(1)])
        #expect(CliqueCuts.orderedLiterals(table: CliqueTable(), x: [0.5, 0.5]).isEmpty)
    }

    /// A literal of a column the point does not have is left out, and so is one whose value
    /// is not a number: neither is a literal to cut with, and nothing traps.
    @Test func aLiteralWithoutAValueIsLeftOut() {
        var table = CliqueTable()
        table.add([Self.plain(0), Self.plain(1), Self.complement(7)], origin: .row)
        #expect(CliqueCuts.orderedLiterals(table: table, x: [0.5, 0.75]) == [Self.plain(1), Self.plain(0)])
        #expect(CliqueCuts.orderedLiterals(table: table, x: [.nan, 0.75]) == [Self.plain(1)])
        #expect(CliqueCuts.orderedLiterals(table: table, x: []).isEmpty)
    }

    /// `.clique` is a family of its own, the last in the order of the families, switched by
    /// `Cuts.clique`, which is off by default (G11 decides) and off in `.none`. A clique cut
    /// has coefficients ±1 and a whole right-hand side, exact in doubles: `clean` does not
    /// relax it, as it does not relax a cover.
    @Test func cliqueIsAFamilyThatIsOffByDefault() {
        #expect(CutFamily.allCases == [.gomory, .knapsackCover, .mir, .clique])
        #expect(!Cuts.default.clique && !Cuts.default.isOn(.clique) && !Cuts().clique)
        #expect(!Cuts.none.clique && !Cuts.none.isOn(.clique) && !Cuts.none.anyFamilyOn)
        #expect(Cuts(clique: true).clique && Cuts(clique: true).isOn(.clique) && Cuts(clique: true) != .default)
        let alone = Cuts(gomory: false, knapsackCover: false, mir: false, clique: true)
        #expect(alone.anyFamilyOn && alone.normalized.clique && alone.normalized.isOn(.clique))
        #expect(!alone.isOn(.gomory) && !alone.isOn(.knapsackCover) && !alone.isOn(.mir))
        var options = Cuts.none
        options.clique = true
        #expect(options == alone && options != .none)
        // In the order of selection a clique cut comes after a MIR cut of the same efficacy.
        func cut(_ family: CutFamily) -> Cut { Cut(columns: [0, 1], coefficients: [1, 1], atMost: 1, family: family) }
        #expect(CutPool.precedes(cut(.mir), cut(.clique)) && !CutPool.precedes(cut(.clique), cut(.mir)))
        // x0 + x1 ≤ 1 at (1, 1): violated by 1, efficacy 1/√2, and the right-hand side stays −1.
        let lp = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [2], xl: [0, 0], xu: [1, 1], integer: [0, 1])
        let cleaned = cut(.clique).clean(against: lp, minEfficacy: 1e-5, at: [1, 1])
        #expect(cleaned?.lower == -1 && cleaned?.family == .clique && cleaned?.columns == [0, 1])
        #expect(abs((cleaned?.efficacy ?? .nan) - 1 / 2.0.squareRoot()) <= 1e-15)
    }

    /// `Cuts.default.clique` is false, and a search without clique cuts is what it was
    /// before the group, to the bit: on K5, a set-packing model, a knapsack model and a
    /// mixed model, with the other families off and on and under both presolves, a
    /// deterministic search gives the point, the nodes, the LP iterations and the cut
    /// summary it gave before step CUT-23.1, and its summary counts no clique cut.
    @Test func aSearchWithoutCliqueCutsIsWhatItWas() async throws {
        #expect(Self.before.count == Self.models().count * Self.settings().count)
        for model in Self.models() {
            for setting in Self.settings() {
                let key = "\(model.name)|\(setting.name)"
                #expect(!setting.cuts.clique && !setting.cuts.isOn(.clique), "\(key)")
                let search = BranchAndBound(
                    engine: Simplex(.dual), cuts: setting.cuts, presolve: setting.presolve, deterministic: true)
                let answer = try await search.solve(model.lp)
                #expect(Self.fingerprint(answer) == Self.before[key], "\(key): \(Self.fingerprint(answer))")
                #expect(answer.cuts.separated[.clique] == nil && answer.cuts.applied[.clique] == nil, "\(key)")
            }
        }
    }
}

// MARK: - CUT-23.2: the greedy clique

extension CliqueCutTests {
    /// The table of a graph on plain literals: one clique of two, of origin `.probing`, an edge.
    static func graph(_ edges: [(Int, Int)]) -> CliqueTable {
        var table = CliqueTable()
        for (a, b) in edges { table.add([plain(a), plain(b)], origin: .probing) }
        return table
    }

    /// Row CUT-23.2. On K4 less the edge {2, 3}, seeded at a vertex of degree 3, the clique
    /// has 3 members: from 0 over the order 0, 1, 2, 3 it takes 1 and 2, and 3 is not
    /// adjacent to 2; from 1 over 3, 2, 1, 0 it takes 3 and 0, and 2 is not adjacent to 3.
    /// On 100 random tables (cliques of two to four literals over eight columns, some with a
    /// literal and its complement; the order a shuffle of all sixteen literals with three
    /// repeated) the result starts with the seed, every pair of it is adjacent, no two
    /// members are on one column, every member but the seed is of the order, and no literal
    /// of the order on another column is adjacent to every member: the clique is maximal
    /// among what it was offered.
    @Test func theGreedyCliqueIsAClique() {
        let k4 = Self.graph([(0, 1), (0, 2), (0, 3), (1, 2), (1, 3)])
        #expect(
            CliqueCuts.growClique(from: Self.plain(0), among: [0, 1, 2, 3].map(Self.plain), table: k4)
                == [0, 1, 2].map(Self.plain))
        #expect(
            CliqueCuts.growClique(from: Self.plain(1), among: [3, 2, 1, 0].map(Self.plain), table: k4)
                == [1, 3, 0].map(Self.plain))

        var grown = 0
        var largest = 0
        for seed in 0..<100 {
            var rng = SeededGenerator(seed: UInt64(seed))
            func literal() -> Literal { Literal(column: Int32(rng.integer(in: 0...7)), complemented: rng.chance(0.5)) }
            var table = CliqueTable()
            for _ in 0..<rng.integer(in: 6...14) {
                table.add((0..<rng.integer(in: 2...4)).map { _ in literal() }, origin: rng.chance(0.5) ? .row : .probing)
            }
            var ordered = (0..<8).flatMap { [Self.plain($0), Self.complement($0)] }
            ordered += [ordered[rng.integer(in: 0...15)], ordered[rng.integer(in: 0...15)], ordered[rng.integer(in: 0...15)]]
            ordered.shuffle(using: &rng)
            let start = table.cliques.isEmpty ? literal() : table.cliques[rng.integer(in: 0...(table.cliques.count - 1))][0]
            let clique = CliqueCuts.growClique(from: start, among: ordered, table: table)
            #expect(clique.first == start, "table \(seed)")
            for (p, a) in clique.enumerated() {
                for b in clique[(p + 1)...] {
                    #expect(table.adjacent(a, b) && a.column != b.column, "table \(seed): \(a), \(b)")
                }
            }
            #expect(clique.dropFirst().allSatisfy(ordered.contains), "table \(seed)")
            for candidate in ordered where !clique.contains(where: { $0.column == candidate.column }) {
                #expect(!clique.allSatisfy { table.adjacent(candidate, $0) }, "table \(seed): \(candidate) left out")
            }
            if clique.count >= 2 { grown += 1 }
            largest = max(largest, clique.count)
        }
        print("theGreedyCliqueIsAClique: \(grown) of 100 cliques grew, the largest has \(largest) members")
        #expect(grown >= 50 && largest >= 3, "\(grown), \(largest)")
    }

    /// The members come in the order they were offered, after the seed. A literal of a
    /// column the clique holds is passed over: the seed where the order repeats it, and the
    /// complement of a member, which the table calls adjacent to it (`cut_with_both` of
    /// `CliqueCuts.lean`: a clique with both is a fixing of the others, not a sum cut). A
    /// seed that nothing offered is adjacent to stays alone.
    @Test func theCliqueKeepsTheOrderOfferedAndHoldsAColumnOnce() {
        var triangle = CliqueTable()
        triangle.add([0, 1, 2].map(Self.plain), origin: .row)
        let (x0, x1, x2) = (Self.plain(0), Self.plain(1), Self.plain(2))
        #expect(CliqueCuts.growClique(from: x1, among: [x2, x1, x0], table: triangle) == [x1, x2, x0])
        #expect(CliqueCuts.growClique(from: x0, among: [x0, x0, x1, x1], table: triangle) == [x0, x1])
        #expect(
            CliqueCuts.growClique(from: x0, among: [Self.complement(0), x1, Self.complement(1), x2], table: triangle)
                == [x0, x1, x2])
        #expect(CliqueCuts.growClique(from: x0, among: [], table: triangle) == [x0])
        #expect(CliqueCuts.growClique(from: Self.plain(5), among: [x0, Self.complement(5), x1], table: triangle) == [Self.plain(5)])
        // A table clique that holds x0 and x̄0 with x1: grown from x1, the clique takes the
        // first of the two that is offered and passes the other over.
        var both = CliqueTable()
        both.add([x0, Self.complement(0), x1], origin: .probing)
        #expect(CliqueCuts.growClique(from: x1, among: [Self.complement(0), x0], table: both) == [x1, Self.complement(0)])
        #expect(CliqueCuts.growClique(from: x1, among: [x0, Self.complement(0)], table: both) == [x1, x0])
    }
}

// MARK: - CUT-23.3: the cut of a clique

extension CliqueCutTests {
    /// Row CUT-23.3. A cut is stored as `Σ a_j·x_j ≥ lower`, the negation of the `≤` form:
    /// {x, ȳ} is `x − y ≤ 0`, stored `−x + y ≥ 0`; {x, y, z} is `x + y + z ≤ 1`, stored
    /// `−x − y − z ≥ −1`; {x̄, ȳ} is `−x − y ≤ −1`, stored `x + y ≥ 1`
    /// (`ex_cut_x_ybar`, `ex_cut_xyz`, `ex_cut_xbar_ybar` of `CliqueCuts.lean`).
    @Test func complementedLiteralsMoveToTheRightHandSide() {
        let (x, y, z) = (0, 1, 2)
        let first = CliqueCuts.cliqueCut([Self.plain(x), Self.complement(y)])
        #expect(first.columns == [0, 1] && first.coefficients == [-1, 1] && first.lower == 0)
        let second = CliqueCuts.cliqueCut([Self.plain(x), Self.plain(y), Self.plain(z)])
        #expect(second.columns == [0, 1, 2] && second.coefficients == [-1, -1, -1] && second.lower == -1)
        let third = CliqueCuts.cliqueCut([Self.complement(x), Self.complement(y)])
        #expect(third.columns == [0, 1] && third.coefficients == [1, 1] && third.lower == 1)
        for cut in [first, second, third] {
            #expect(cut.family == .clique && cut.efficacy == 0 && cut.isWellFormed)
        }
        // The order of the literals is not the cut's: its columns ascend.
        let swapped = CliqueCuts.cliqueCut([Self.complement(z), Self.plain(x)])
        #expect(swapped.columns == [0, 2] && swapped.coefficients == [-1, 1] && swapped.lower == 0)
    }

    /// `lsum_eq_cut`: at any point the cut is missed by the sum of its literals less 1. On
    /// 200 random lists of one to five literals on different columns and every 0/1 point of
    /// six columns, `violation(at:)` is exactly the number of literals that are 1, less 1: so
    /// the cut holds exactly where at most one literal is 1 (`clique_iff_cut`).
    @Test func theCutIsTheSumOfTheLiteralsLessOne() {
        var rng = SeededGenerator(seed: 23)
        for list in 0..<200 {
            var columns = Array(0..<6)
            columns.shuffle(using: &rng)
            let clique = columns.prefix(rng.integer(in: 1...5)).map {
                Literal(column: Int32($0), complemented: rng.chance(0.5))
            }
            let cut = CliqueCuts.cliqueCut(clique)
            for mask in 0..<64 {
                let point = (0..<6).map { Double((mask >> $0) & 1) }
                let ones = clique.filter { (point[Int($0.column)] == 1) != $0.complemented }.count
                #expect(cut.violation(at: point) == Double(ones - 1), "list \(list), point \(mask)")
            }
        }
    }

    /// A list that holds a literal and its complement (`growClique` makes none; a table can
    /// hold one): the two terms cancel and the cut says that the others are 0, here
    /// `z ≤ 0`, which is what such a clique says (`cut_with_both`).
    @Test func aLiteralAndItsComplementLeaveAFixingOfTheOthers() {
        let cut = CliqueCuts.cliqueCut([Self.plain(0), Self.complement(0), Self.plain(2)])
        #expect(cut.columns == [2] && cut.coefficients == [-1] && cut.lower == 0 && cut.family == .clique)
    }
}
