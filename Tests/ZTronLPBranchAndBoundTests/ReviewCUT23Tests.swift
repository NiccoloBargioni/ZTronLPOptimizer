// The review of group CUT-23 (clique cuts), the whole group (row CUT-23.6, 2026-12-22).
// Two suites: `ReviewCUT23FindingTests`, one bare failing test per finding of the review,
// red on the package as it stands; `ReviewCUT23ConfirmationTests`, green, for what the
// review checked and found sound that the group's own tests do not pin, and for the
// mutants of the group's code that its tests let pass. The models are seeded; nothing here
// reads a clock but the measurement that says so.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// MARK: - Helpers

enum ReviewCUT23 {
    /// The LP solver of the enumerations and of the root relaxations.
    static let simplex = Simplex(.dual, presolve: false)

    /// One model of the review's generator.
    struct Model {
        var lp: CompiledLP
        var data: String
        var mixed: Bool
    }

    /// A small model with clique structure among other rows, by the stream of `seed` alone.
    ///
    /// Columns: 5 to 9 binaries (4 to 6 in a mixed model), up to two general integers in
    /// 0…2, and in a mixed model (chance 0.35) one or two continuous columns in 0…1 or 0…2;
    /// the kinds are placed at shuffled indices. Rows, 3 to 9, each of one kind: set packing
    /// `Σ x ≤ 1`; set partitioning `Σ x = 1`; complemented literals `Σ_P x − Σ_N x ≤ 1 − |N|`
    /// (`x − y ≤ 0` among them); covers `Σ x ≥ 1` and `Σ_P x − Σ_N x ≥ |P| − 1`; a knapsack
    /// row with coefficients 2 to 6; a row with a general integer (`x + g ≤ 1`, which bound
    /// tightening makes a clique over binaries, `x + y + g ≤ 2`, `g − 2x ≤ 0`); a row with a
    /// continuous column (`x + y + s ≤ 1`, `x + y − s ≤ 1`, `x + s = 1`, `Σ x + s ≥ 1`).
    /// Costs −6 to 10 on binaries, −3 to 5 on the others, the sense at random.
    static func model(seed: UInt64) -> Model {
        var rng = SeededGenerator(seed: seed)
        let mixed = rng.chance(0.35)
        let nb = mixed ? rng.integer(in: 4...6) : rng.integer(in: 5...9)
        let ng = rng.chance(0.4) ? rng.integer(in: 1...(mixed ? 1 : 2)) : 0
        let nc = mixed ? rng.integer(in: 1...2) : 0
        let n = nb + ng + nc
        var place = Array(0..<n)
        place.shuffle(using: &rng)
        let binaries = Array(place[0..<nb])
        let generals = Array(place[nb..<(nb + ng)])
        let continuous = Array(place[(nb + ng)..<n])
        var xu = [Double](repeating: 1, count: n)
        for g in generals { xu[g] = 2 }
        for s in continuous { xu[s] = rng.chance(0.5) ? 1 : 2 }
        func some(_ k: Int) -> [Int] {
            var pool = binaries
            pool.shuffle(using: &rng)
            return Array(pool.prefix(Swift.min(k, pool.count)))
        }
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        var kinds: [String] = []
        func row(_ entries: [(Int, Double)], _ lower: Double, _ upper: Double, _ kind: String) {
            var r = [Double](repeating: 0, count: n)
            for (j, v) in entries { r[j] += v }
            rows.append(r)
            rl.append(lower)
            ru.append(upper)
            kinds.append(kind)
        }
        // The structure: an odd cycle of 5 or 7 literals with chords (chance 0.25 each), or a
        // K4 or K5, by pairwise rows over literals; a literal is complemented with chance 0.3,
        // and its row is written on the columns (`x − y ≤ 0` for {x, ȳ}).
        let complemented = binaries.map { _ in rng.chance(0.3) }
        func literalEntry(_ p: Int) -> (Int, Double) { (binaries[p], complemented[p] ? -1 : 1) }
        func edge(_ p: Int, _ q: Int) {
            let negatives = (complemented[p] ? 1 : 0) + (complemented[q] ? 1 : 0)
            row([literalEntry(p), literalEntry(q)], -.infinity, Double(1 - negatives), "edge")
        }
        if rng.chance(0.5) {
            let length = Swift.min(nb.isMultiple(of: 2) ? nb - 1 : nb, rng.chance(0.5) ? 5 : 7)
            for k in 0..<length { edge(k, (k + 1) % length) }
            for a in 0..<length {
                for b in (a + 2)..<Swift.max(a + 2, length) where !(a == 0 && b == length - 1) && rng.chance(0.25) { edge(a, b) }
            }
        } else {
            let size = Swift.min(nb, rng.chance(0.5) ? 4 : 5)
            for a in 0..<size {
                for b in (a + 1)..<size { edge(a, b) }
            }
        }
        for _ in 0..<rng.integer(in: 1...6) {
            var kind = rng.integer(in: 0...6)
            if kind == 5 && generals.isEmpty { kind = 0 }
            if kind == 6 && continuous.isEmpty { kind = 2 }
            switch kind {
            case 0:
                row(some(rng.integer(in: 2...4)).map { ($0, 1) }, -.infinity, 1, "pack")
            case 1:
                row(some(rng.integer(in: 2...3)).map { ($0, 1) }, 1, 1, "part")
            case 2:
                let s = some(rng.integer(in: 2...3))
                let negatives = rng.integer(in: 1...(s.count - 1))
                let entries = s.enumerated().map { ($0.element, $0.offset < negatives ? -1.0 : 1.0) }
                if rng.chance(0.7) {
                    row(entries, -.infinity, Double(1 - negatives), "compl<=")
                } else {
                    row(entries, Double(s.count - negatives - 1), .infinity, "compl>=")
                }
            case 3:
                row(some(rng.integer(in: 2...3)).map { ($0, 1) }, 1, .infinity, "cover")
            case 4:
                let s = some(rng.integer(in: 3...4))
                let a = s.map { _ in Double(rng.integer(in: 2...6)) }
                row(Array(zip(s, a)), -.infinity, (a.reduce(0, +) * 0.5).rounded(.down), "knap")
            case 5:
                let g = generals[rng.integer(in: 0...(generals.count - 1))]
                switch rng.integer(in: 0...2) {
                case 0: row(some(1).map { ($0, 1) } + [(g, 1)], -.infinity, 1, "x+g<=1")
                case 1: row(some(2).map { ($0, 1) } + [(g, 1)], -.infinity, 2, "x+y+g<=2")
                default: row(some(1).map { ($0, -2) } + [(g, 1)], -.infinity, 0, "g-2x<=0")
                }
            default:
                let s = continuous[rng.integer(in: 0...(continuous.count - 1))]
                switch rng.integer(in: 0...3) {
                case 0: row(some(2).map { ($0, 1) } + [(s, 1)], -.infinity, 1, "x+y+s<=1")
                case 1: row(some(2).map { ($0, 1) } + [(s, -1)], -.infinity, 1, "x+y-s<=1")
                case 2: row(some(1).map { ($0, 1) } + [(s, 1)], 1, 1, "x+s=1")
                default: row(some(2).map { ($0, 1) } + [(s, 1)], 1, .infinity, "x+y+s>=1")
                }
            }
        }
        // The costs favour each literal (weight 1 to 10, a few −2 to 0), so the relaxation
        // sits at a fractional point of the structure on most models.
        var cost = (0..<n).map { _ in Double(rng.integer(in: -3...5)) }
        for (p, j) in binaries.enumerated() {
            let w = rng.chance(0.85) ? Double(rng.integer(in: 1...10)) : Double(rng.integer(in: -2...0))
            cost[j] = complemented[p] ? -w : w
        }
        let maximize = rng.chance(0.5)
        if !maximize { cost = cost.map { -$0 } }
        let lp = denseMIP(
            c: cost, rows: rows, rl: rl, ru: ru, xl: [Double](repeating: 0, count: n), xu: xu,
            integer: (binaries + generals).sorted(), sense: maximize ? .maximize : .minimize)
        let data = "seed \(seed): n \(n), binaries \(binaries.sorted()), generals \(generals), continuous \(continuous), "
            + "rows \(kinds) \(rows) [\(rl), \(ru)], \(maximize ? "max" : "min") \(cost)"
        return Model(lp: lp, data: data, mixed: !continuous.isEmpty)
    }

    /// The mixed-integer points of `lp` with the objective at each: for a pure-integer model
    /// every point of `IntegerEnumeration.feasiblePoints`; for a mixed one, for every integer
    /// assignment whose LP over the continuous columns has an optimum, the simplex's optimal
    /// point of that LP. `nil` when the box is not listed or an LP answers neither "optimal"
    /// nor "infeasible". The cuts of this file are on integer columns only, so a point per
    /// assignment is all a cut can be checked at.
    static func points(of lp: CompiledLP) async throws -> [[Double]]? {
        let isInteger = lp.integerMask()
        if isInteger.allSatisfy({ $0 }) { return IntegerEnumeration.feasiblePoints(of: lp, limit: 20_000) }
        let columns = (0..<lp.n).filter { isInteger[$0] }
        var lower: [Int] = []
        var count: [Int] = []
        var size = 1
        for j in columns {
            guard lp.xl[j].isFinite, lp.xu[j].isFinite else { return nil }
            let low = Int((lp.xl[j] - 1e-9).rounded(.up))
            let high = Int((lp.xu[j] + 1e-9).rounded(.down))
            lower.append(low)
            count.append(Swift.max(0, high - low + 1))
            size *= Swift.max(0, high - low + 1)
            if size > 2_000 { return nil }
        }
        let relaxation = lp.relaxed()
        var digit = [Int](repeating: 0, count: columns.count)
        var found: [[Double]] = []
        for _ in 0..<size {
            var xl = lp.xl
            var xu = lp.xu
            for (p, j) in columns.enumerated() {
                xl[j] = Double(lower[p] + digit[p])
                xu[j] = xl[j]
            }
            let answer = try await simplex.solve(relaxation.withColumnBounds(xl: xl, xu: xu))
            switch answer.status {
            case .infeasible: break
            case .optimal:
                guard let point = answer.primal, point.count == lp.n else { return nil }
                found.append(point)
            default: return nil
            }
            var p = columns.count - 1
            while p >= 0 && digit[p] == count[p] - 1 {
                digit[p] = 0
                p -= 1
            }
            if p >= 0 { digit[p] += 1 }
        }
        return found
    }

    /// The best objective over `points`, in the model's sense; `nil` for no point.
    static func best(of lp: CompiledLP, _ points: [[Double]]) -> Double? {
        var best: Double?
        for point in points {
            let v = lp.objective(at: point)
            if let b = best {
                if lp.sense == .maximize ? v > b : v < b { best = v }
            } else {
                best = v
            }
        }
        return best
    }

    /// The literals of the columns that are binary in `lp`.
    static func binaryLiterals(of lp: CompiledLP) -> [Literal] {
        let isInteger = lp.integerMask()
        return (0..<lp.n).filter { isInteger[$0] && lp.xl[$0] == 0 && lp.xu[$0] == 1 }.flatMap {
            [Literal(column: Int32($0), complemented: false), Literal(column: Int32($0), complemented: true)]
        }
    }

    /// The value of `literal` at `point`, read as 0 or 1.
    static func isOne(_ literal: Literal, at point: [Double]) -> Bool {
        let value = point[Int(literal.column)]
        return literal.complemented ? abs(value) <= 1e-9 : abs(value - 1) <= 1e-9
    }

    /// The strongest valid table a probing could give, made by enumeration: the cliques of
    /// the rows of `lp` (`addRows`), every pair of literals on two binary columns that are
    /// never 1 together at a point of `points` as an edge of origin `.probing`, then
    /// `mergeEdges()` (cliques of origin `.row`, `.probing` and `.merged`); then, for each
    /// literal that is 0 at every point and each binary column `x` beside it, the clique
    /// {x, x̄, literal}, which holds where the literal is 0 (`cut_with_both`). Valid for
    /// `lp` as far as `points` are all its points.
    static func enumeratedTable(of lp: CompiledLP, points: [[Double]]) -> CliqueTable {
        var table = CliqueTable()
        table.addRows(of: lp)
        let literals = binaryLiterals(of: lp)
        var edges: [(Literal, Literal)] = []
        for (p, a) in literals.enumerated() {
            for b in literals[(p + 1)...] where a.column != b.column {
                if !points.contains(where: { isOne(a, at: $0) && isOne(b, at: $0) }) { edges.append((a, b)) }
            }
        }
        table.add(edges: edges)
        table.mergeEdges()
        let zero = literals.filter { l in points.allSatisfy { !isOne(l, at: $0) } }
        for l in zero {
            for x in literals where !x.complemented && x.column != l.column {
                table.add([x, Literal(column: x.column, complemented: true), l], origin: .merged)
            }
        }
        return table
    }

    /// The root of a search as `BranchAndBound.search` makes it: the presolve of `presolve`
    /// with the search's rules (`.reduce`: mode `.reduceMILP` under `Rules.milp`; `.boundsOnly`
    /// under `Rules.all`), the reduced problem, its relaxation by the dual simplex, and the
    /// cut loop on it with the table the search hands in (`pre.cliqueTable` under `.reduce`,
    /// none otherwise) or `table` where one is given; every cut kept. `nil` where the search
    /// would not reach its loop (an infeasible presolve, a recorded unbounded column, no
    /// integer column, a relaxation that is not optimal).
    static func root(
        _ lp: CompiledLP, presolve: MILPPresolve, options: Cuts, table: CliqueTable? = nil
    ) async throws -> (pre: Presolve, lp: CompiledLP, x: [Double], loop: CutLoopResult)? {
        let pre =
            presolve == .reduce
            ? Presolve.run(lp, tolerances: Tolerances(), mode: .reduceMILP, options: .init(rules: .milp))
            : Presolve.run(lp, tolerances: Tolerances(), mode: .boundsOnly, options: .init(rules: .all))
        if case .infeasible = pre.outcome { return nil }
        guard pre.unboundedColumn == nil else { return nil }
        let reduced = pre.reduced
        guard reduced.hasIntegerColumns else { return nil }
        let relaxation = try await simplex.solve(reduced)
        guard relaxation.status == .optimal, let x = relaxation.primal, let value = relaxation.objectiveValue else {
            return nil
        }
        var context = SolveContext()
        context.threads = 1
        var gate = WorkGate(deadline: .none)
        let flip: Double = reduced.sense == .maximize ? -1 : 1
        let loop = try await CutLoop.runCutLoop(
            lp: reduced, x: x, basis: relaxation.basis, objective: flip * value, options: options,
            tolerances: Tolerances(), context: context, keepingSlackCuts: true, gate: &gate,
            cliques: table ?? (presolve == .reduce && options.clique ? pre.cliqueTable : nil))
        return (pre, reduced, x, loop)
    }

    /// The table of the rows of `lp`.
    static func rowTable(of lp: CompiledLP) -> CliqueTable {
        var table = CliqueTable()
        table.addRows(of: lp)
        return table
    }

    /// The largest violation of `cut` over `points`; −∞ for none.
    static func worst(_ cut: Cut, _ points: [[Double]]) -> Double {
        points.map { cut.violation(at: $0) }.max() ?? -.infinity
    }

    /// The four families together, and clique cuts alone.
    static let onlyClique = Cuts(gomory: false, knapsackCover: false, mir: false, clique: true)
    static let allFour = Cuts(gomory: true, knapsackCover: true, mir: true, clique: true)

    /// The number of models of the enumeration test: `REVIEW_CUT23_MODELS` in the
    /// environment, else 160 in debug and 3,000 in release.
    static var modelCount: Int {
        if let text = ProcessInfo.processInfo.environment["REVIEW_CUT23_MODELS"], let count = Int(text) { return count }
        #if DEBUG
            return 160
        #else
            return 3_000
        #endif
    }

    /// A source file of the package, as text.
    static func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }
}

// MARK: - Confirmations

@Suite struct ReviewCUT23ConfirmationTests {
    /// Judge-first points 1 and 2. On seeded models of the review's generator (set packing,
    /// set partitioning, complemented literals, covers, knapsack rows, general integers and
    /// continuous columns beside the binaries; `ReviewCUT23.model`), under `presolve:
    /// .boundsOnly` and `.reduce`, with clique cuts alone and with the four families:
    /// (a) the search's own root path, rebuilt step for step (`ReviewCUT23.root`: the
    /// presolve, the reduced problem, the table the search hands in, the loop), gives clique
    /// cuts that hold at every mixed-integer point of the problem the loop runs on; so do
    /// the cuts of `CliqueCuts.cliqueCuts` at the root's point with that table;
    /// (b) a table made by enumeration (`enumeratedTable`: the rows' cliques, every valid
    /// edge as probing, merged cliques, cliques with x and x̄) gives valid cuts in the
    /// separator and in the loop with the families on;
    /// (c) under `.reduce` the presolve's table is in the reduced problem's columns, on
    /// columns binary there, and its adjacency is that of the reduced problem's rows;
    /// (d) the search ends `.optimal` at the optimum of the enumeration of the model as
    /// given (or `.infeasible` where it has no point).
    @Test func everyCliqueCutHoldsOnTheSearchsOwnPathAndTheSearchIsRight() async throws {
        let count = ReviewCUT23.modelCount
        var (models, mixed, reducedSmaller, rootsRun, tablesChecked) = (0, 0, 0, 0, 0)
        var (cutsChecked, pointChecks, enumeratedCuts, searches, infeasible) = (0, 0, 0, 0, 0)
        var failures: [String] = []
        var foreign: [String] = []
        for index in 0..<count {
            let model = ReviewCUT23.model(seed: 0x2023_C17E &+ UInt64(index))
            let (lp, data) = (model.lp, model.data)
            guard let points = try await ReviewCUT23.points(of: lp) else { continue }
            models += 1
            if model.mixed { mixed += 1 }
            let presolve: MILPPresolve = index % 2 == 0 ? .boundsOnly : .reduce
            let options = (index / 2) % 2 == 0 ? ReviewCUT23.onlyClique : ReviewCUT23.allFour
            let label = "\(data); \(presolve), \(options == ReviewCUT23.onlyClique ? "clique" : "four")"

            if let root = try await ReviewCUT23.root(lp, presolve: presolve, options: options) {
                rootsRun += 1
                guard let reducedPoints = try await ReviewCUT23.points(of: root.lp) else { continue }
                if root.lp.n < lp.n { reducedSmaller += 1 }
                // (c) the presolve's table, in the reduced problem's columns.
                if presolve == .reduce {
                    let table = try #require(root.pre.cliqueTable, "no table under .reduce; \(label)")
                    tablesChecked += 1
                    let isInteger = root.lp.integerMask()
                    for literal in table.cliques.joined() {
                        let j = Int(literal.column)
                        #expect(
                            j < root.lp.n && isInteger[j] && root.lp.xl[j] == 0 && root.lp.xu[j] == 1,
                            "literal \(literal) of the presolve's table; \(label)")
                    }
                    let rows = ReviewCUT23.rowTable(of: root.lp)
                    let literals = ReviewCUT23.binaryLiterals(of: root.lp)
                    for (p, a) in literals.enumerated() {
                        for b in literals[(p + 1)...] where a.column != b.column {
                            #expect(table.adjacent(a, b) == rows.adjacent(a, b), "\(a), \(b); \(label)")
                        }
                    }
                }
                // (a) the cuts of the search's own loop, and of the separator at its point.
                let table = root.pre.cliqueTable ?? ReviewCUT23.rowTable(of: root.lp)
                let direct = CliqueCuts.cliqueCuts(lp: root.lp, x: root.x, table: table, limit: 100)
                for cut in root.loop.cuts.filter({ $0.family == .clique }) + direct {
                    cutsChecked += 1
                    pointChecks += reducedPoints.count
                    let worst = ReviewCUT23.worst(cut, reducedPoints)
                    if worst > 1e-7 {
                        failures.append("cut \(cut.columns) \(cut.coefficients) ≥ \(cut.lower) violated by \(worst); \(label)")
                    }
                }
                // (b) the table by enumeration, with probing and merged cliques.
                let full = ReviewCUT23.enumeratedTable(of: root.lp, points: reducedPoints)
                let fromFull = CliqueCuts.cliqueCuts(lp: root.lp, x: root.x, table: full, limit: 100)
                let fullLoop = try await ReviewCUT23.root(lp, presolve: presolve, options: options, table: full)
                for cut in fromFull + (fullLoop?.loop.cuts.filter { $0.family == .clique } ?? []) {
                    enumeratedCuts += 1
                    pointChecks += reducedPoints.count
                    let worst = ReviewCUT23.worst(cut, reducedPoints)
                    if worst > 1e-7 {
                        failures.append("enumerated table: cut \(cut.columns) \(cut.coefficients) ≥ \(cut.lower) violated by \(worst); \(label)")
                    }
                }
            }

            // (d) the search.
            let best = ReviewCUT23.best(of: lp, points)
            if best == nil { infeasible += 1 }
            let answer = try await BranchAndBound(
                engine: Simplex(.dual), cuts: options, presolve: presolve, deterministic: true
            ).solve(lp)
            searches += 1
            let right: Bool
            if let best {
                right = answer.status == .optimal
                    && abs((answer.objectiveValue ?? .nan) - best) <= 1e-6 * (1 + abs(best))
            } else {
                right = answer.status == .infeasible
            }
            if !right {
                // Whose is it: the same search without clique cuts.
                var without = options
                without.clique = false
                let control = try await BranchAndBound(
                    engine: Simplex(.dual), cuts: without, presolve: presolve, deterministic: true
                ).solve(lp)
                let controlRight =
                    best.map {
                        control.status == .optimal && abs((control.objectiveValue ?? .nan) - $0) <= 1e-6 * (1 + abs($0))
                    } ?? (control.status == .infeasible)
                let line = "search \(answer.status) \(answer.objectiveValue ?? .nan), enumeration \(best ?? .nan); \(label)"
                if controlRight { failures.append(line) } else { foreign.append(line + " (also without clique)") }
            }
        }
        print(
            "ReviewCUT23 enumeration: models \(models) of \(count) (mixed \(mixed), infeasible \(infeasible)), roots \(rootsRun), "
                + "reduced smaller \(reducedSmaller), presolve tables checked \(tablesChecked), clique cuts of the search's path "
                + "\(cutsChecked), of enumerated tables \(enumeratedCuts), point checks \(pointChecks), searches \(searches), "
                + "clique failures \(failures.count), failures also without clique \(foreign.count)")
        for line in failures.prefix(10) { print("ReviewCUT23 failure: \(line)") }
        for line in foreign.prefix(10) { print("ReviewCUT23 not clique: \(line)") }
        #expect(failures.isEmpty, "\(failures.count) failures; first: \(failures.first ?? "")")
        #expect(models * 10 >= count * 9 && cutsChecked > 0 && enumeratedCuts > 0 && reducedSmaller > 0)
    }
}

extension ReviewCUT23ConfirmationTests {
    /// Judge-first point 2 and the author's open choice 6, and the mutant "the table built
    /// at every round, from the round's LP": the loop reads the table it built before its
    /// first round, from the problem handed in, and no clique off a cut row of its own. On
    /// `x0 + x2 ≤ 1`, `x1 + x2 ≤ 1`, `3x0 + 3x1 ≤ 4`, maximizing `x0 + x1 + x2`, the
    /// relaxation is (⅔, ⅔, ⅓), 5/3; the rows' cliques are the two pairs, both rows, so the
    /// first round has no clique cut and one cover, `x0 + x1 ≤ 1`; the LP with it has the
    /// optimum 1.5 at the half point. The cover's row makes x0 and x1 adjacent, and a table
    /// read off the LP with that row would cut the triangle `x0 + x1 + x2 ≤ 1` there (a
    /// direct call of `separate` without a table does: it is documented so); the loop does
    /// not, and ends at 1.5.
    @Test func theLoopReadsNoCliqueOffItsOwnCutRows() async throws {
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[1, 0, 1], [0, 1, 1], [3, 3, 0]], rl: [-.infinity, -.infinity, -.infinity],
            ru: [1, 1, 4], xl: [0, 0, 0], xu: [1, 1, 1], integer: [0, 1, 2], sense: .maximize)
        let relaxation = try await ReviewCUT23.simplex.solve(lp)
        let x = try #require(relaxation.primal)
        #expect(zip(x, [2.0 / 3, 2.0 / 3, 1.0 / 3]).allSatisfy { abs($0 - $1) <= 1e-9 }, "\(x)")
        var context = SolveContext()
        context.threads = 1
        var gate = WorkGate(deadline: .none)
        let options = Cuts(gomory: false, knapsackCover: true, mir: false, clique: true)
        let loop = try await CutLoop.runCutLoop(
            lp: lp, x: x, basis: relaxation.basis, objective: -(relaxation.objectiveValue ?? .nan), options: options,
            tolerances: Tolerances(), context: context, keepingSlackCuts: true, gate: &gate)
        #expect(loop.summary.applied == [.knapsackCover: 1], "\(loop.summary.applied)")
        #expect(loop.cuts.map(\.columns) == [[0, 1]] && loop.cuts.first?.coefficients == [-1, -1] && loop.cuts.first?.lower == -1)
        #expect(abs(loop.bound + 1.5) <= 1e-9 && loop.x.allSatisfy { abs($0 - 0.5) <= 1e-9 }, "\(loop.bound), \(loop.x)")
        let direct = CutLoop.separate(
            lp: loop.lp, x: loop.x, basis: loop.basis, propagated: nil, options: ReviewCUT23.onlyClique,
            tolerances: Tolerances())
        #expect(direct.cuts.map(\.columns) == [[0, 1, 2]], "\(direct.cuts.map(\.columns))")
    }

    /// Judge-first point 5: with `clique` off the clique code reads nothing. On 30 models of
    /// the review's generator with the other three families on, under both presolves, the
    /// root loop of the search's path (`ReviewCUT23.root`) handed a table that is false (one
    /// clique of every literal, so every pair adjacent) gives the result it gives with none,
    /// bit for bit: cuts, point, bound, summary. A search with `clique` off counts no clique
    /// cut. The control: the same false table with `clique` on gives a cut that cuts off a
    /// point of the model, so a table read by mistake would be seen.
    @Test func withCliqueOffNoTableIsRead() async throws {
        let three = Cuts(gomory: true, knapsackCover: true, mir: true)
        var (compared, caught) = (0, 0)
        for index in 0..<30 {
            let lp = ReviewCUT23.model(seed: 0x5EED_2305 &+ UInt64(index)).lp
            for presolve in [MILPPresolve.boundsOnly, .reduce] {
                guard let plain = try await ReviewCUT23.root(lp, presolve: presolve, options: three) else { continue }
                var falseTable = CliqueTable()
                falseTable.add(ReviewCUT23.binaryLiterals(of: plain.lp), origin: .probing)
                let given = try #require(try await ReviewCUT23.root(lp, presolve: presolve, options: three, table: falseTable))
                let (a, b) = (plain.loop, given.loop)
                #expect(a.cuts.map(\.columns) == b.cuts.map(\.columns) && a.cuts.map(\.coefficients) == b.cuts.map(\.coefficients))
                #expect(a.cuts.map(\.lower.bitPattern) == b.cuts.map(\.lower.bitPattern) && a.cuts.map(\.family) == b.cuts.map(\.family))
                #expect(a.x.map(\.bitPattern) == b.x.map(\.bitPattern) && a.bound.bitPattern == b.bound.bitPattern)
                #expect(a.summary.withoutTime == b.summary.withoutTime && a.summary.separated[.clique] == nil)
                compared += 1
                if caught == 0, let points = try await ReviewCUT23.points(of: plain.lp) {
                    let wrong = CliqueCuts.cliqueCuts(lp: plain.lp, x: plain.x, table: falseTable, limit: 100)
                    if wrong.contains(where: { ReviewCUT23.worst($0, points) > 0.5 }) { caught += 1 }
                }
            }
            let answer = try await BranchAndBound(engine: Simplex(.dual), cuts: three, presolve: .reduce, deterministic: true)
                .solve(lp)
            #expect(answer.cuts.separated[.clique] == nil && answer.cuts.applied[.clique] == nil)
        }
        #expect(compared >= 40 && caught == 1, "\(compared) loops compared, control caught \(caught)")
    }

    /// Judge-first point 7: twenty deterministic searches with the four families on are
    /// identical, under `.boundsOnly` and under `.reduce` (where the table is the
    /// presolve's), on eight models of the review's generator that have an optimum; the
    /// group's own test runs `.boundsOnly` with clique cuts alone. Clique cuts are applied on
    /// some of them.
    @Test func twentyRunsAreIdenticalUnderBothPresolvesWithEveryFamily() async throws {
        var (models, withClique) = (0, 0)
        var seed: UInt64 = 0xD7E7_2307
        while models < 8 {
            seed &+= 1
            let lp = ReviewCUT23.model(seed: seed).lp
            for presolve in [MILPPresolve.boundsOnly, .reduce] {
                func run() async throws -> CliqueCutTests.Answer {
                    CliqueCutTests.Answer(
                        try await BranchAndBound(
                            engine: Simplex(.dual), cuts: ReviewCUT23.allFour, presolve: presolve, deterministic: true
                        ).solve(lp))
                }
                let first = try await run()
                guard first.status == "optimal" else { continue }
                if presolve == .reduce { models += 1 }
                if (first.summary.applied[.clique] ?? 0) > 0 { withClique += 1 }
                for index in 1..<20 {
                    let again = try await run()
                    #expect(again == first, "run \(index), seed \(seed), \(presolve)")
                }
            }
        }
        #expect(withClique >= 2, "clique cuts applied in \(withClique) searches")
    }

    /// Judge-first point 6: no table is built where none can be read. On a star of 3,000
    /// binaries (`x0 + x_j ≤ 1`, where the table of the rows is the costly shape of PRB-02),
    /// at a point where no literal exceeds the floor: a loop with the covers alone costs less
    /// than a third of building that table (timed alone, the faster of two builds); with
    /// clique cuts on as well the loop costs a fifth of the table more than that (it builds
    /// it: the control); a loop whose deadline has passed costs less than a fifth of it.
    @Test func noTableIsBuiltWithTheFamilyOffOrAfterTheDeadline() async throws {
        let n = 3_000
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 1..<n {
            entries.append((j - 1, 0, 1))
            entries.append((j - 1, j, 1))
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: n - 1, cols: n, entries), c: [Double](repeating: -1, count: n),
            sense: .maximize, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            rl: [Double](repeating: -.infinity, count: n - 1), ru: [Double](repeating: 1, count: n - 1),
            integerColumns: (0..<n).map { Int32($0) })
        let clock = ContinuousClock()
        func seconds(_ d: Duration) -> Double { Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18 }
        let x = [Double](repeating: 0.04, count: n)
        var context = SolveContext()
        context.threads = 1
        func loop(_ options: Cuts, deadline: Deadline) async throws -> (seconds: Double, rounds: Int) {
            var gate = WorkGate(deadline: deadline)
            let start = clock.now
            let result = try await CutLoop.runCutLoop(
                lp: lp, x: x, basis: Basis.allLogical(for: lp), objective: 0, options: options, tolerances: Tolerances(),
                context: context, keepingSlackCuts: true, gate: &gate)
            return (seconds(clock.now - start), result.summary.rounds)
        }
        let off = try await loop(Cuts(gomory: false, knapsackCover: true, mir: false), deadline: .none)
        let on = try await loop(Cuts(gomory: false, knapsackCover: true, mir: false, clique: true), deadline: .none)
        let late = try await loop(ReviewCUT23.onlyClique, deadline: .after(seconds: 0))
        // The table alone, the faster of two builds (other tests run beside this one).
        let table = Swift.min(
            seconds(clock.measure { _ = CutLoop.rowCliques(of: lp) }), seconds(clock.measure { _ = CutLoop.rowCliques(of: lp) }))
        print("ReviewCUT23 table: build \(table) s; loop with clique off \(off.seconds) s, on \(on.seconds) s, after the deadline \(late.seconds) s")
        #expect(off.rounds == 0 && on.rounds == 0 && late.rounds == 0)
        #expect(off.seconds < table / 3 && off.seconds + table / 5 < on.seconds, "off \(off.seconds), on \(on.seconds), table \(table)")
        #expect(late.seconds < table / 5, "late \(late.seconds), table \(table)")
    }

    /// The mutant "the violation test with `≥`" of `CliqueCuts.cliqueCuts` cannot be told
    /// from the code: where every literal of a clique exceeds the floor 0.05, the violation
    /// `lower − a·x` that `Cut.violation(at:)` computes is a whole multiple of 2⁻⁵⁷ (each
    /// term of magnitude at least 2⁻⁵ is one; the right-hand side is a whole number; a sum
    /// or difference of such that is below 2⁻⁵ is exact), and 1e-6 is not one. On 20,000
    /// cliques of two to five literals at random points, half of them moved to within a few
    /// units in the last place of the threshold, the violation is never 1e-6 and always a
    /// multiple of 2⁻⁵⁷: the attempt at a test that kills the mutant, which shows why none can.
    @Test func aCliqueCutsViolationIsNeverExactlyItsThreshold() {
        let grid = 0x1p57
        #expect((CliqueCuts.minViolation * grid).rounded() != CliqueCuts.minViolation * grid)
        var rng = SeededGenerator(seed: 0x2306_0001)
        var (near, tried) = (0, 0)
        for list in 0..<20_000 {
            var columns = Array(0..<6)
            columns.shuffle(using: &rng)
            let clique = columns.prefix(rng.integer(in: 2...5)).map {
                Literal(column: Int32($0), complemented: rng.chance(0.4))
            }
            let cut = CliqueCuts.cliqueCut(clique)
            var x = (0..<6).map { _ in rng.uniform(in: 0...1) }
            if list.isMultiple(of: 2), let last = clique.last {
                // Put the last literal where the violation is 1e-6, give or take a few ulps.
                let j = Int(last.column)
                x[j] = 0
                let rest = cut.violation(at: x)
                let coefficient = last.complemented ? 1.0 : -1.0
                let target = (rest - CliqueCuts.minViolation) / coefficient
                x[j] = target + Double(rng.integer(in: -4...4)) * target.ulp
            }
            let values = clique.map { $0.complemented ? 1 - x[Int($0.column)] : x[Int($0.column)] }
            guard values.allSatisfy({ $0 > CliqueCuts.literalFloor }), x.allSatisfy({ (-1e-9)...(1 + 1e-9) ~= $0 }) else {
                continue
            }
            tried += 1
            let v = cut.violation(at: x)
            if abs(v - CliqueCuts.minViolation) <= 1e-12 { near += 1 }
            #expect(v != CliqueCuts.minViolation && (v * grid).rounded() == v * grid, "list \(list): \(v), \(x)")
        }
        #expect(tried >= 10_000 && near >= 1_000, "\(tried) tried, \(near) within 1e-12 of the threshold")
    }

    /// Judge-first point 4, open choices 1 and 2: the round's cleaning (`Cut.clean`) never
    /// changes a clique cut; it returns it as it is, with its efficacy set, or drops it, and
    /// only for more than max(100, n/2) terms or an efficacy below `minEfficacy`. On 2,000
    /// cliques of 2 to 160 literals on problems of 4 to 400 binaries (a tenth of them fixed
    /// at 0 or 1), at random points and efficacies.
    @Test func theCleaningKeepsOrDropsACliqueCutAndNeverChangesIt() {
        var rng = SeededGenerator(seed: 0x2307_0002)
        var (kept, longDropped, weakDropped) = (0, 0, 0)
        for list in 0..<2_000 {
            let n = rng.integer(in: 4...400)
            var columns = Array(0..<n)
            columns.shuffle(using: &rng)
            let clique = columns.prefix(rng.integer(in: 2...Swift.min(n, 160))).map {
                Literal(column: Int32($0), complemented: rng.chance(0.3))
            }
            let cut = CliqueCuts.cliqueCut(clique)
            var xl = [Double](repeating: 0, count: n)
            var xu = [Double](repeating: 1, count: n)
            for j in 0..<n where rng.chance(0.1) {
                let v = rng.chance(0.5) ? 0.0 : 1.0
                (xl[j], xu[j]) = (v, v)
            }
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: n, [(0, 0, 1)]), c: [Double](repeating: 0, count: n),
                sense: .minimize, xl: xl, xu: xu, rl: [-.infinity], ru: [.infinity], integerColumns: (0..<n).map { Int32($0) })
            let x = (0..<n).map { j in xl[j] == xu[j] ? xl[j] : rng.uniform(in: 0...1) }
            let minEfficacy = rng.chance(0.5) ? 1e-5 : rng.uniform(in: 0...0.6)
            var measured = cut
            measured.setEfficacy(at: x)
            let cleaned = cut.clean(against: lp, minEfficacy: minEfficacy, at: x)
            let tooLong = cut.columns.count > Swift.max(100, n / 2)
            if let cleaned {
                kept += 1
                #expect(!tooLong && measured.efficacy >= minEfficacy, "list \(list)")
                #expect(cleaned.columns == cut.columns && cleaned.coefficients == cut.coefficients, "list \(list)")
                #expect(cleaned.lower.bitPattern == cut.lower.bitPattern && cleaned.family == .clique, "list \(list)")
                #expect(cleaned.efficacy == measured.efficacy, "list \(list)")
            } else if tooLong {
                longDropped += 1
            } else {
                weakDropped += 1
                #expect(!(measured.efficacy >= minEfficacy), "list \(list): dropped at efficacy \(measured.efficacy)")
            }
        }
        #expect(kept >= 200 && longDropped >= 20 && weakDropped >= 20, "\(kept) kept, \(longDropped) too long, \(weakDropped) weak")
    }

    /// Judge-first point 6, a measurement of the author's known finding (no new finding):
    /// what a stop costs. `separate` with one family on, on the author's set-packing model of
    /// 600 binaries at the point 0.4, under a gate whose deadline is 20 ms away: the covers
    /// and MIR look at the gate and return soon after it; the clique separator takes no gate
    /// and runs its square to the end. The numbers are printed; the test asserts only that
    /// the clique family overruns the stop by more than four times the others.
    @Test func aStopWaitsForTheCliqueSeparatorAndNotForTheOthers() {
        let n = 600
        let lp = CliqueCutFindingTests.packing(columns: n, seed: 1)
        let x = [Double](repeating: 0.4, count: n)
        let clock = ContinuousClock()
        func overrun(_ options: Cuts) -> (seconds: Double, cuts: Int) {
            var gate = WorkGate(deadline: .after(seconds: 0.02))
            let start = clock.now
            let found = CutLoop.separate(
                lp: lp, x: x, basis: Basis.allLogical(for: lp), propagated: nil, options: options,
                tolerances: Tolerances(), gate: &gate)
            let d = clock.now - start
            return (Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18 - 0.02, found.cuts.count)
        }
        let clique = overrun(ReviewCUT23.onlyClique)
        let mir = overrun(Cuts(gomory: false, knapsackCover: false, mir: true))
        let cover = overrun(Cuts(gomory: false, knapsackCover: true, mir: false))
        print("ReviewCUT23 stop: past a 20 ms deadline, clique \(clique.seconds) s (\(clique.cuts) cuts), mir \(mir.seconds) s, cover \(cover.seconds) s")
        #expect(clique.seconds > 4 * Swift.max(mir.seconds, cover.seconds, 0.001), "\(clique), \(mir), \(cover)")
    }
}

// MARK: - Findings

@Suite struct ReviewCUT23FindingTests {
    /// The doc comment of `separate`, `lp`…`gate:`, flattened: the lines between the
    /// comment's first line and the declaration, without `///`, spaces collapsed.
    static func comment(in text: String, from first: String, to declaration: String) -> String? {
        guard let start = text.range(of: first), let end = text.range(of: declaration, range: start.upperBound..<text.endIndex) else {
            return nil
        }
        return text[start.lowerBound..<end.lowerBound]
            .replacingOccurrences(of: "///", with: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Finding 1 (medium, a false sentence; the author names it inside finding 1 of
    /// `report-23.md`, with no test of its own). `Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`,
    /// the comment of `separate(…gate:cliques:)`: "a stop that the gate reports ends the
    /// separation of the family that is running, with the cuts found so far". Since CUT-23.5
    /// the fourth family, `CliqueCuts.cliqueCuts`, takes no gate: a stop that comes while it
    /// runs ends nothing; the call runs to its end (`aStopWaitsForTheCliqueSeparatorAndNotForTheOthers`
    /// measures 0.1 to 0.5 s past a 20 ms deadline at 400 to 800 binaries in debug, the
    /// covers and MIR 0.01 s or less). What should hold: the comment says that the clique
    /// family is run to its end, or the family takes the gate. Fails while the sentence
    /// stands without a word on the clique family.
    @Test func theCommentOfSeparateSaysAStopEndsTheFamilyThatIsRunning() throws {
        let text = try ReviewCUT23.source("Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift")
        let flat = try #require(
            Self.comment(in: text, from: "/// `separate` under a gate", to: "static func separate("))
        let stale = flat.contains("a stop that the gate reports ends the separation of the family that is running")
        #expect(!stale || flat.contains("clique"), "the comment: \(flat)")
    }

    /// Finding 2 (medium, a false sentence). `Sources/ZTronLPBranchAndBound/Cuts/Cuts.swift`,
    /// the comment of `Cuts.clique`: "With it off no clique table is built or read". Under
    /// `presolve: .reduce` the search's presolve (`rootPresolve`, mode `.reduceMILP`) builds
    /// the clique table of the reduced problem in every run (`PresolveWorkspace.assemble`,
    /// row PRB-02.5), whatever `cuts.clique` is; only the cut loop's own table and the
    /// reading are behind the switch. On K5 the presolve of a search with every family off
    /// hands back a table of ten cliques. The cost is PRB-02's (`addRows` on the reduced
    /// problem: 914 ms on a star of 4,000 binaries in the author's debug measurement), paid
    /// by every `.reduce` search, not by this group's code; the sentence is this group's.
    /// What should hold: the comment says that the presolve of `.reduce` builds its table
    /// all the same (or the presolve builds it only when asked). Fails while the sentence
    /// stands without a word on the presolve.
    @Test func theCommentOfCutsCliqueSaysNoTableIsBuiltWithTheFamilyOff() throws {
        let k5 = CliqueCutTests.k5()
        let pre = Presolve.run(k5, tolerances: Tolerances(), mode: .reduceMILP, options: .init(rules: .milp))
        #expect(pre.cliqueTable?.cliques.count == 10, "\(String(describing: pre.cliqueTable?.cliques.count))")
        let text = try ReviewCUT23.source("Sources/ZTronLPBranchAndBound/Cuts/Cuts.swift")
        let flat = try #require(
            Self.comment(in: text, from: "/// Separate clique cuts (§6.11).", to: "public var clique: Bool"))
        let stale = flat.contains("With it off no clique table is built or read")
        #expect(!stale || flat.contains("presolve"), "the comment: \(flat)")
    }
}
