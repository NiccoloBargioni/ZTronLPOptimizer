// Review of group PRB-02 (the clique table: `CliqueTable`, `Presolve.cliqueTable`): findings
// kept as bare failing tests (`ReviewPRB02FindingTests`), and what the reviewer checked and
// found sound where the group's own tests do not pin it, with a test for each mutant of the
// group's code that the group's tests let pass (`ReviewPRB02ConfirmationTests`).

import Foundation
import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

/// The reviewer's models and checks, shared by the two suites.
enum ReviewPRB02Support {
    typealias Rules = Presolve.Options.Rules

    static func lit(_ column: Int32) -> Literal { Literal(column: column, complemented: false) }
    static func not(_ column: Int32) -> Literal { Literal(column: column, complemented: true) }

    /// How many seeds a sweep reads: `REVIEW_PRB02_SEEDS` when it is set (the reviewer's own
    /// long runs), else `standard`.
    static func seeds(_ standard: Int) -> Int {
        if let text = ProcessInfo.processInfo.environment["REVIEW_PRB02_SEEDS"], let count = Int(text) { return count }
        return standard
    }

    /// Rule sets a run of mode `.reduceMILP` can have, each with and without `.probing`: none,
    /// the fixed columns alone, v0.1, the rules that keep every point (PRB-01's review),
    /// `all`, `milp` (the search's `presolve: .reduce`), and `milp` without the dominated
    /// columns or without bound tightening.
    static let ruleSets: [(String, Rules)] = {
        let base: [(String, Rules)] = [
            ("none", []), ("fixed", [.fixedColumns]), ("v01", .v01), ("keeping", ReviewPRB01Support.keeping),
            ("all", .all), ("milp", .milp), ("milp-dominated", Rules.milp.subtracting(.dominatedColumns)),
            ("milp-M1", Rules.milp.subtracting(.boundTightening)),
        ]
        return base.flatMap { [($0.0, $0.1.subtracting(.probing)), ($0.0 + "+probing", $0.1.union(.probing))] }
    }()

    /// A rule set drawn from the seventeen bits.
    static func randomRules(_ rng: inout SeededGenerator) -> Rules {
        Rules(rawValue: UInt32(truncatingIfNeeded: rng.next()) & ((1 << 17) - 1))
    }

    /// A small mixed model for the table, seeded, beyond the group's: three to seven
    /// binaries, up to two general integer columns (in [0, 3], [0, 2] or [−1, 2]), up to two
    /// continuous columns; four to eight rows of the kinds: packing, partition (an equality),
    /// cover, implication, a ±1 row with a general or a continuous column in it, rows with a
    /// coefficient that is not ±1 (2x + y ≤ 2, x + y − 2z ≤ 0, x/2 + y/2 ≤ 1, an entry one unit
    /// above 1), a ±1 row whose side is within a rounding of the count (1e-17, 1e-12, 1e-7, the
    /// doubles next to it), loose rows, a general or continuous column tied to a binary, a
    /// knapsack, an equation with a continuous column. Now and then a row no binary point
    /// meets (the model is infeasible).
    static func model(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x0202)
        let nb = rng.integer(in: 3...7)
        let ng = rng.integer(in: 0...2)
        let nc = rng.integer(in: 0...2)
        let n = nb + ng + nc
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: 1, count: n)
        for j in nb..<(nb + ng) {
            switch rng.integer(in: 0...2) {
            case 0: xu[j] = 3
            case 1: xu[j] = 2
            default: xl[j] = -1; xu[j] = 2
            }
        }
        for j in (nb + ng)..<n {
            switch rng.integer(in: 0...3) {
            case 0: xu[j] = 1
            case 1: xu[j] = 4
            case 2: xl[j] = -2; xu[j] = 3
            default: xu[j] = 10
            }
        }
        for j in 0..<nb where rng.integer(in: 0...13) == 0 {
            if rng.chance(0.5) { xu[j] = 0 } else { xl[j] = 1 }
        }
        let binaries = Array(0..<nb)
        let others = Array(nb..<n)
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        func pick(_ count: Int, from pool: [Int]) -> [Int] {
            var source = pool
            var chosen: [Int] = []
            for _ in 0..<Swift.min(count, source.count) {
                chosen.append(source.remove(at: rng.integer(in: 0...(source.count - 1))))
            }
            return chosen
        }
        func add(_ entries: [(Int, Double)], _ lower: Double, _ upper: Double) {
            var row = [Double](repeating: 0, count: n)
            for (j, v) in entries { row[j] += v }
            rows.append(row)
            rl.append(lower)
            ru.append(upper)
        }
        /// Entries ±1 over `columns`, a −1 with probability one in four.
        func literals(_ columns: [Int]) -> (entries: [(Int, Double)], neg: Int, pos: Int) {
            var entries: [(Int, Double)] = []
            var neg = 0
            for j in columns {
                if rng.integer(in: 0...3) == 0 {
                    entries.append((j, -1))
                    neg += 1
                } else {
                    entries.append((j, 1))
                }
            }
            return (entries, neg, columns.count - neg)
        }
        let nearby: [Double] = [1e-17, -1e-17, 1e-12, -1e-12, 1e-7, -1e-7]
        let wanted = rng.integer(in: 4...8)
        while rows.count < wanted {
            switch rng.integer(in: 0...13) {
            case 0, 1:  // packing over literals
                let (e, neg, _) = literals(pick(rng.integer(in: 2...4), from: binaries))
                add(e, -.infinity, Double(1 - neg))
            case 2:  // partition: an equality
                let (e, neg, _) = literals(pick(rng.integer(in: 2...3), from: binaries))
                add(e, Double(1 - neg), Double(1 - neg))
            case 3:  // cover
                let (e, _, pos) = literals(pick(rng.integer(in: 2...3), from: binaries))
                add(e, Double(pos - 1), .infinity)
            case 4:  // implication
                let c = pick(2, from: binaries)
                add([(c[0], 1), (c[1], -1)], -.infinity, 0)
            case 5:  // a ±1 packing row with a general or continuous column in it
                guard !others.isEmpty else { continue }
                var (e, neg, _) = literals(pick(rng.integer(in: 1...2), from: binaries))
                let z = others[rng.integer(in: 0...(others.count - 1))]
                let sign: Double = rng.chance(0.5) ? 1 : -1
                e.append((z, sign))
                if sign < 0 { neg += 1 }
                add(e, -.infinity, Double(1 - neg))
            case 6:  // a coefficient that is not ±1
                let c = pick(3, from: binaries)
                guard c.count == 3 else { continue }
                switch rng.integer(in: 0...3) {
                case 0: add([(c[0], 2), (c[1], 1)], -.infinity, 2)
                case 1: add([(c[0], 1), (c[1], 1), (c[2], -2)], -.infinity, 0)
                case 2: add([(c[0], 0.5), (c[1], 0.5)], -.infinity, 1)
                default: add([(c[0], 1), (c[1], 1.0.nextUp)], -.infinity, 1)
                }
            case 7:  // a side within a rounding of the count
                let (e, neg, pos) = literals(pick(rng.integer(in: 2...3), from: binaries))
                let d = rng.chance(0.3) ? (rng.chance(0.5) ? Double(1 - neg).nextUp - Double(1 - neg) : 0) : nearby[rng.integer(in: 0...(nearby.count - 1))]
                if rng.chance(0.5) {
                    add(e, -.infinity, Double(1 - neg) + d)
                } else {
                    add(e, Double(pos - 1) + d, .infinity)
                }
            case 8:  // loose
                let (e, neg, _) = literals(pick(3, from: binaries))
                add(e, -.infinity, Double(2 - neg))
            case 9:  // a general or continuous column tied to a binary
                guard !others.isEmpty else { continue }
                let z = others[rng.integer(in: 0...(others.count - 1))]
                let x = pick(1, from: binaries)[0]
                if rng.chance(0.5) {
                    add([(z, 1), (x, -Double(rng.integer(in: 2...4)))], -.infinity, Double(rng.integer(in: 0...1)))
                } else {
                    add([(z, 1), (x, Double(rng.integer(in: 1...3)))], Double(rng.integer(in: 1...3)), .infinity)
                }
            case 10:  // a knapsack
                let c = pick(rng.integer(in: 2...4), from: binaries)
                add(c.map { ($0, Double(rng.integer(in: 1...4))) }, -.infinity, Double(rng.integer(in: 2...5)))
            case 11:  // an equation with a continuous or general column
                guard !others.isEmpty else { continue }
                let z = others[rng.integer(in: 0...(others.count - 1))]
                let c = pick(2, from: binaries)
                add([(c[0], 1), (c[1], -1), (z, 1)], 1, 1)
            case 12:  // a pair of binaries that excludes each other only through a general column
                guard ng > 0 else { continue }
                let g = nb + rng.integer(in: 0...(ng - 1))
                let c = pick(2, from: binaries)
                add([(c[0], 1), (g, -1)], -.infinity, 0)
                add([(c[1], 1), (g, 1)], -.infinity, xu[g])
            default:  // now and then no point
                if rng.integer(in: 0...4) == 0 {
                    let c = pick(2, from: binaries)
                    add(c.map { ($0, 1.0) }, 3, .infinity)
                } else {
                    let (e, neg, _) = literals(pick(2, from: binaries))
                    add(e, -.infinity, Double(1 - neg))
                }
            }
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: -3...3)) }
        let sense: ObjectiveSense = rng.chance(0.5) ? .minimize : .maximize
        return denseLP(
            rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, sense: sense,
            integer: (0..<(nb + ng)).map { Int32($0) })
    }

    /// The families the sweep reads, by seed.
    static func families(_ seed: UInt64) -> [(String, CompiledLP)] {
        [
            ("prb02 \(seed)", model(seed)),
            ("prb01 \(seed)", ReviewPRB01Support.model(seed)),
            ("prb01-noisy \(seed)", ReviewPRB01Support.noisyModel(seed)),
            ("binary \(seed)", CliqueTableTests.binaryModel(seed &+ 10_000)),
            ("enumeration \(seed)", CliqueTableTests.enumerationModel(seed &+ 10_000)),
        ]
    }

    /// What a sweep compared, and what failed.
    struct Audit {
        var runs = 0
        var infeasible = 0
        var enumerated = 0
        var refused = 0
        var byOrigin: [CliqueTable.Origin: Int] = [.row: 0, .probing: 0, .merged: 0]
        var adjacentPairs = 0
        var assignments = 0
        var checks = 0
        var failures: [String] = []

        var summary: String {
            "\(runs) runs, \(infeasible) infeasible, \(enumerated) enumerated, \(refused) not enumerable; cliques "
                + "\(byOrigin[.row] ?? 0) row, \(byOrigin[.probing] ?? 0) probing, \(byOrigin[.merged] ?? 0) merged; "
                + "\(adjacentPairs) adjacent pairs; \(assignments) feasible assignments; \(checks) checks; "
                + "\(failures.count) failed"
        }
    }

    /// One run of mode `.reduceMILP` of `lp` under `rules`, audited.
    ///
    /// - an infeasible run has the empty table;
    /// - every clique: at least two literals, sorted strictly in the order of literals, on
    ///   distinct columns, each column binary in the REDUCED problem (integer, bounds exactly 0
    ///   and 1), listed by `cliquesOf` of each of its literals; `.probing` has two literals,
    ///   `.merged` three or more, `.row` is a clique that `addRows(of: reduced)` gives;
    /// - no clique is contained in another; a second `mergeEdges()` changes nothing;
    /// - at every feasible assignment of the reduced problem (`ReviewPRB01Support.points`, the
    ///   continuous columns completed by an exact vertex oracle), every stored clique sums to at
    ///   most 1 and no two literals the table calls adjacent (over the binary columns, both
    ///   polarities) are both 1; `adjacent` is symmetric.
    static func audit(_ lp: CompiledLP, rules: Rules, name: String, into audit: inout Audit) {
        audit.runs += 1
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
        guard let table = pre.cliqueTable else {
            audit.failures.append("\(name): a run of mode .reduceMILP has no table")
            return
        }
        if case .infeasible = pre.outcome {
            audit.infeasible += 1
            if !table.cliques.isEmpty { audit.failures.append("\(name): an infeasible run has \(table.cliques.count) cliques") }
            return
        }
        let reduced = pre.reduced
        let mask = reduced.integerMask()
        func binary(_ j: Int) -> Bool { j >= 0 && j < reduced.n && mask[j] && reduced.xl[j] == 0 && reduced.xu[j] == 1 }
        var rowTable = CliqueTable()
        rowTable.addRows(of: reduced)
        let rowCliques = Set(rowTable.cliques)
        for (id, clique) in table.cliques.enumerated() {
            audit.checks += 1
            let origin = table.origins[id]
            audit.byOrigin[origin, default: 0] += 1
            if clique.count < 2 { audit.failures.append("\(name): clique \(id) \(clique) has fewer than two literals") }
            for k in clique.indices.dropFirst() where !CliqueTable.precedes(clique[k - 1], clique[k]) {
                audit.failures.append("\(name): clique \(id) \(clique) is not sorted strictly")
            }
            if Set(clique.map(\.column)).count != clique.count {
                audit.failures.append("\(name): clique \(id) \(clique) holds two literals of one column")
            }
            for literal in clique where !binary(Int(literal.column)) {
                audit.failures.append("\(name): clique \(id) \(clique): column \(literal.column) is not binary in the reduced problem")
            }
            for literal in clique where !table.cliquesOf(literal).contains(id) {
                audit.failures.append("\(name): clique \(id) is not listed for \(literal)")
            }
            switch origin {
            case .probing where clique.count != 2: audit.failures.append("\(name): probing clique \(id) \(clique)")
            case .merged where clique.count < 3: audit.failures.append("\(name): merged clique \(id) \(clique)")
            case .row where !rowCliques.contains(clique):
                audit.failures.append("\(name): clique \(id) \(clique) has the origin .row and no row of the reduced problem is it")
            default: break
            }
        }
        for (i, small) in table.cliques.enumerated() {
            for (j, large) in table.cliques.enumerated() where i != j && Set(large).isSuperset(of: small) {
                audit.failures.append("\(name): clique \(i) \(small) is contained in clique \(j) \(large)")
            }
        }
        var again = table
        again.mergeEdges()
        if again.cliques != table.cliques || again.origins != table.origins {
            audit.failures.append("\(name): a second mergeEdges() changes the table")
        }

        guard let points = ReviewPRB01Support.points(reduced) else {
            audit.refused += 1
            return
        }
        audit.enumerated += 1
        var position = [Int](repeating: -1, count: reduced.n)
        var p = 0
        for j in 0..<reduced.n where mask[j] {
            position[j] = p
            p += 1
        }
        var literals: [Literal] = []
        for j in 0..<reduced.n where binary(j) {
            literals.append(lit(Int32(j)))
            literals.append(not(Int32(j)))
        }
        var pairs: [(Literal, Literal)] = []
        for a in literals.indices {
            for b in literals.indices where b > a && table.adjacent(literals[a], literals[b]) {
                pairs.append((literals[a], literals[b]))
                if !table.adjacent(literals[b], literals[a]) {
                    audit.failures.append("\(name): adjacent(\(literals[a]), \(literals[b])) is not symmetric")
                }
            }
        }
        audit.adjacentPairs += pairs.count
        for (assignment, _) in points {
            audit.assignments += 1
            func value(_ l: Literal) -> Double {
                let v = assignment[position[Int(l.column)]]
                return l.complemented ? 1 - v : v
            }
            for (id, clique) in table.cliques.enumerated() {
                let sum = clique.reduce(0) { $0 + value($1) }
                if sum > 1 {
                    audit.failures.append("\(name): clique \(id) \(clique) (\(table.origins[id])) sums to \(sum) at the feasible assignment \(assignment)")
                }
            }
            for (a, b) in pairs where value(a) == 1 && value(b) == 1 {
                audit.failures.append("\(name): \(a) and \(b) are called adjacent and are both 1 at the feasible assignment \(assignment)")
            }
        }
    }

    /// Seconds of a duration.
    static func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) * 1e-18
    }
}

// MARK: - Findings, kept red

@Suite struct ReviewPRB02FindingTests {
    /// A table whose cliques share their HIGHEST literal should cost about what a table of as
    /// many cliques costs that share none. It does not, and this is not the author's finding
    /// (`CliqueTableFindingTests`, the shared LOWEST literal): here every clique has its own
    /// lowest literal, whose id list is short, and the repair the author names (look in the
    /// shortest id list, start the containment test there) changes nothing. The cost is the
    /// merge walk itself: `isContainedInAnother` and `adjacent` step through the long id list
    /// of the shared literal one id at a time up to the ids of the short one, O(position) per
    /// clique, so the containment pass of `mergeEdges()` and the growth of its edges are
    /// quadratic in the number of cliques of the shared literal.
    ///
    /// The shape is the one of a facility location model with the customers' columns before
    /// the facilities': `x_ij − y_j ≤ 0` gives {x_ij, ȳ_j} (or probing gives it as an edge
    /// from a capacity row), and each x_ij is in a second clique (its assignment row). Here:
    /// for k below `count`, {x_k, w_k} (`.row`) and {x_k, h̄} with one hub h in the highest
    /// column, as rows (the containment walk) or as probing edges (the growth walk too),
    /// against the same with a hub of its own per k.
    ///
    /// Measured by the reviewer in a debug build (2026-12-22, `review.log`), `mergeEdges()`
    /// with the hub cliques as rows / as edges, against the same count apart: 4,000 cliques
    /// 0.32 s / 0.77 s against 0.033 s / 0.066 s; 8,000: 1.2 s / 2.2 s against 0.068 s /
    /// 0.088 s; 16,000: 9.3 s / 18.8 s against 0.23 s / 0.38 s (40 and 50 times). The test
    /// asks for at most 20 times the cost of the cliques that share nothing, as the author's
    /// does.
    /// Not a wrong answer: time, in every run of mode `.reduceMILP`, after the last `stop`
    /// question of `Presolve.run`.
    @Test func manyCliquesSharingTheirHighestLiteralCostAboutWhatAsManyApartCost() {
        // 16,000 by default; `REVIEW_PRB02_HUB` sets another count (the reviewer's scaling runs).
        let count = Int32(ProcessInfo.processInfo.environment["REVIEW_PRB02_HUB"].flatMap { Int($0) } ?? 16_000)
        let clock = ContinuousClock()
        func table(sharedHub: Bool, edges: Bool) -> CliqueTable {
            var table = CliqueTable()
            for k in 0..<count {
                let x = ReviewPRB02Support.lit(2 * k)
                table.add([x, ReviewPRB02Support.lit(2 * k + 1)], origin: .row)
                let hub = ReviewPRB02Support.not(sharedHub ? 3 * count : 2 * count + k)
                table.add([x, hub], origin: edges ? .probing : .row)
            }
            return table
        }
        for edges in [false, true] {
            var shared = table(sharedHub: true, edges: edges)
            let sharedTime = ReviewPRB02Support.seconds(clock.measure { shared.mergeEdges() })
            #expect(shared.cliques.count == 2 * Int(count))
            var apartTime = Double.infinity
            for _ in 0..<3 {
                var apart = table(sharedHub: false, edges: edges)
                apartTime = min(apartTime, ReviewPRB02Support.seconds(clock.measure { apart.mergeEdges() }))
                #expect(apart.cliques.count == 2 * Int(count))
            }
            print("PRB-02 review, shared highest literal (\(edges ? "edges" : "rows")): \(count) hub cliques, mergeEdges \(sharedTime) s against \(apartTime) s apart (\(sharedTime / apartTime) times)")
            #expect(
                sharedTime < 20 * apartTime,
                "mergeEdges with the hub cliques as \(edges ? "probing edges" : "rows"): \(sharedTime) s against \(apartTime) s")
        }
    }
}

// MARK: - Confirmations, green

@Suite struct ReviewPRB02ConfirmationTests {
    typealias Support = ReviewPRB02Support

    /// Judge-first point 1: the table of every run of mode `.reduceMILP` is sound on models
    /// beyond the group's (`ReviewPRB02Support.model`: mixed, general columns in [0, 3], equality
    /// rows, coefficients that are not ±1, sides within a rounding of the count, infeasible
    /// models; PRB-01's review models and their noisy variants; the group's two generators on
    /// other seeds), under every rule set of `ruleSets` and two random sets of the seventeen
    /// bits: see `ReviewPRB02Support.audit` for what is checked. 12 seeds per family by
    /// default (a run of the whole table set on 60 models); the reviewer's long run sets
    /// `REVIEW_PRB02_SEEDS` (review.log: 1000 seeds, 90,000 runs, 0 failed). The default run
    /// meets no row that the mutant reading entries by their sign alone gets wrong; 100 seeds
    /// do (1034 failures); the group's step-3 tests kill that mutant.
    @Test func theTableIsSoundOnMixedModelsUnderEveryRuleSet() {
        var audit = Support.Audit()
        let seeds = Support.seeds(12)
        for seed in 0..<UInt64(seeds) {
            var rng = SeededGenerator(seed: seed &+ 0x5EED)
            let random = [Support.randomRules(&rng), Support.randomRules(&rng)]
            for (family, lp) in Support.families(seed) {
                for (label, rules) in Support.ruleSets {
                    Support.audit(lp, rules: rules, name: "\(family), \(label)", into: &audit)
                }
                for rules in random {
                    Support.audit(lp, rules: rules, name: "\(family), rules \(rules.rawValue)", into: &audit)
                }
            }
        }
        print("PRB-02 review sweep, \(seeds) seeds per family: \(audit.summary)")
        for line in audit.failures.prefix(40) { Issue.record(Comment(rawValue: line)) }
        #expect(audit.failures.isEmpty)
        #expect(audit.enumerated > audit.runs / 2, "enumerated \(audit.enumerated) of \(audit.runs)")
        #expect((audit.byOrigin[.probing] ?? 0) > 0 && (audit.byOrigin[.merged] ?? 0) > 0 && audit.infeasible > 0)
    }

    /// Judge-first point 4 and the row's "at most `mergeLimit` = 32 tried": a literal of a
    /// column the clique holds is passed over and does not count (the author's choice 4, in
    /// the doc comment of `mergeEdges()`). One edge (a, g), with 31 lower literals each in a
    /// row clique with a alone, and b in the row cliques {a, b} and {g, b}: the held g comes
    /// before b, which is the 32nd literal tried and joins. With 32 lower literals b is the
    /// 33rd and the edge stays. Kills the mutant that counts g as a try.
    @Test func aLiteralOfAHeldColumnIsPassedOverWithoutCountingAsATry() {
        let (a, g, b) = (Support.lit(40), Support.lit(41), Support.lit(42))
        func table(fillers: Int32) -> CliqueTable {
            var table = CliqueTable()
            for k in 0..<fillers { table.add([Support.lit(k), a], origin: .row) }
            table.add([a, b], origin: .row)
            table.add([g, b], origin: .row)
            table.add([a, g], origin: .probing)
            table.mergeEdges()
            return table
        }
        let found = table(fillers: 31)
        #expect(found.cliques.last == [a, g, b])
        #expect(found.origins.last == .merged)
        #expect(found.cliques.count == 32)
        let missed = table(fillers: 32)
        #expect(!missed.cliques.contains([a, g, b]))
        #expect(missed.cliques.contains([a, g]) && missed.cliques.contains([a, b]) && missed.cliques.contains([g, b]))
    }

    /// A literal that shares two cliques with the edge's lowest member is tried once: 16
    /// lower literals, each in the row cliques {ℓ, a} and {ℓ, a, ℓ'} (ℓ' above b), then the
    /// held g and b as above: b is the 17th try and joins. Kills the mutant of `neighbours`
    /// that keeps a literal once per shared clique (b would be the 33rd).
    @Test func aLiteralInTwoCliquesOfTheLowestMemberIsTriedOnce() {
        let (a, g, b) = (Support.lit(40), Support.lit(41), Support.lit(42))
        var table = CliqueTable()
        for k in Int32(0)..<16 {
            table.add([Support.lit(k), a], origin: .row)
            table.add([Support.lit(k), a, Support.lit(100 + k)], origin: .row)
        }
        table.add([a, b], origin: .row)
        table.add([g, b], origin: .row)
        table.add([a, g], origin: .probing)
        table.mergeEdges()
        #expect(table.cliques.contains([a, g, b]))
        #expect(table.cliques.count == 17)
    }

    /// Judge-first point 2: an edge with a literal on a column that is in the reduced problem
    /// and not binary there is dropped, whichever way it is not binary: fixed at 1 (the column
    /// stays: no rule removes it), fixed at 0, a general column in [0, 3], a continuous column
    /// in [0, 1]. The edges are handed to the workspace directly, so that each check of
    /// `cliqueTable(of:columnOrigin:)` is seen by itself. Kills the mutants that drop the test
    /// of the lower bound, of the upper bound, or of integrality.
    @Test func anEdgeOnAColumnThatIsNotBinaryInTheReducedProblemIsDropped() {
        // Columns: x, y fixed at 1, z fixed at 0, g in [0, 3], c continuous in [0, 1], v.
        let lp = denseLP(
            rows: [[1, 1, 1, 1, 1, 1]], rl: [-inf], ru: [10], c: [0, 0, 0, 0, 0, 0],
            xl: [0, 1, 0, 0, 0, 0], xu: [1, 1, 0, 3, 1, 1], integer: [0, 1, 2, 3, 5])
        for (index, other) in [Support.not(1), Support.lit(2), Support.lit(3), Support.lit(4)].enumerated() {
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: []))
            workspace.probingEdges = [(Support.lit(0), other), (Support.lit(0), Support.lit(5))]
            let pre = workspace.assemble(withCliqueTable: true)
            #expect(pre.columnOrigin == [0, 1, 2, 3, 4, 5], "case \(index)")
            #expect(pre.cliqueTable?.cliques == [[Support.lit(0), Support.lit(5)]], "case \(index): \(other)")
        }
    }

    /// Judge-first point 4: the pairs the merged table calls adjacent do not depend on
    /// whether the rows or the edges came first, on 80 seeded tables; the cliques do, as the
    /// doc comment of `mergeEdges()` says (the first origin of a pair stays, and only an edge
    /// grows): three rows {x, y}, {y, z}, {x, z} and the edge (x, y) give the three row
    /// cliques when the rows come first (what `Presolve` does: probing finds every row of two
    /// again as an edge, and the row keeps it) and the one clique {x, y, z} when the edge does.
    @Test func adjacencyDoesNotDependOnWhetherRowsOrEdgesCameFirst() {
        var differ = 0
        for seed in 0..<UInt64(80) {
            var rng = SeededGenerator(seed: seed &* 31 &+ 0x0204)
            let columns = Int32(rng.integer(in: 4...8))
            var all: [Literal] = []
            for column in 0..<columns { all += [Support.lit(column), Support.not(column)] }
            func draw(_ size: Int) -> [Literal] {
                var chosen: [Literal] = []
                while chosen.count < size {
                    let l = all[rng.integer(in: 0...(all.count - 1))]
                    if !chosen.contains(where: { $0.column == l.column }) { chosen.append(l) }
                }
                return chosen
            }
            let rows = (0..<rng.integer(in: 1...5)).map { _ in draw(rng.integer(in: 2...4)) }
            var edges = (0..<rng.integer(in: 2...12)).map { _ -> (Literal, Literal) in
                let pair = draw(2)
                return (pair[0], pair[1])
            }
            // Some edges repeat a pair of a row.
            for row in rows where row.count == 2 && rng.chance(0.6) { edges.append((row[0], row[1])) }
            var rowsFirst = CliqueTable()
            for row in rows { rowsFirst.add(row, origin: .row) }
            rowsFirst.add(edges: edges)
            var edgesFirst = CliqueTable()
            edgesFirst.add(edges: edges)
            for row in rows { edgesFirst.add(row, origin: .row) }
            rowsFirst.mergeEdges()
            edgesFirst.mergeEdges()
            if Set(rowsFirst.cliques) != Set(edgesFirst.cliques) { differ += 1 }
            for a in all {
                for b in all {
                    #expect(rowsFirst.adjacent(a, b) == edgesFirst.adjacent(a, b), "seed \(seed): \(a), \(b)")
                }
            }
        }
        #expect(differ > 0)

        let (x, y, z) = (Support.lit(0), Support.lit(1), Support.lit(2))
        var rowsFirst = CliqueTable()
        for row in [[x, y], [y, z], [x, z]] { rowsFirst.add(row, origin: .row) }
        rowsFirst.add(edges: [(x, y)])
        rowsFirst.mergeEdges()
        #expect(rowsFirst.cliques == [[x, y], [y, z], [x, z]])
        #expect(rowsFirst.origins == [.row, .row, .row])
        var edgeFirst = CliqueTable()
        edgeFirst.add(edges: [(x, y)])
        for row in [[x, y], [y, z], [x, z]] { edgeFirst.add(row, origin: .row) }
        edgeFirst.mergeEdges()
        #expect(edgeFirst.cliques == [[x, y, z]])
        #expect(edgeFirst.origins == [.merged])
    }

    /// Judge-first point 3, choice 6, as the separator of CUT-23 will read it: after a merge
    /// a clique of origin `.row` is still exactly a clique a row gives (the audit checks it
    /// on every run), and a row clique that a merged clique contains is gone, so a clique
    /// inside it is no longer "contained in a clique of origin `.row`". Such a clique is
    /// never violated where the row holds (its literals are not negative in the relaxation),
    /// so a separator that does not skip it adds nothing invalid: the merged clique holds
    /// every pair of the row clique. Pinned: the row clique {x, y} inside the merged {x, y, z}
    /// is gone, and {x, y, z} is not `.row`.
    @Test func aRowCliqueInsideAMergedCliqueLosesItsOrigin() {
        let (x, y, z) = (Support.lit(0), Support.lit(1), Support.lit(2))
        var table = CliqueTable()
        table.add([x, y], origin: .row)
        table.add(edges: [(x, z), (y, z)])
        table.mergeEdges()
        #expect(table.cliques == [[x, y, z]])
        #expect(table.origins == [.merged])
        #expect(table.adjacent(x, y) && table.adjacent(x, z) && table.adjacent(y, z))
    }

    /// Judge-first point 3, choice 2: a clique a caller adds with x and x̄ is stored, and
    /// `mergeEdges()` never makes one; when such a clique is an edge {x, x̄}, a literal
    /// adjacent to both x and x̄ joins it, and the grown clique says what is true: that
    /// literal is 0 (`clique_with_both`). Adjacency is unchanged.
    @Test func anEdgeOfALiteralAndItsComplementGrowsOnlyByALiteralThatIsZero() {
        let (x, notX, y) = (Support.lit(0), Support.not(0), Support.lit(1))
        var table = CliqueTable()
        table.add([x, y], origin: .row)
        table.add([notX, y], origin: .row)
        table.add(edges: [(x, notX)])
        #expect(table.cliques.count == 3)
        table.mergeEdges()
        #expect(table.cliques == [[x, notX, y]])
        #expect(table.origins == [.merged])
    }
}
