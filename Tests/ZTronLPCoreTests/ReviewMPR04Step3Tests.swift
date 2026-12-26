// Review of step MPR-04.3 (the basis postsolve of the doubleton equations): one failing test
// per finding, and what the reviewer checked and found right. No engine is involved: the
// optimal bases of the reduced problem are ALL its optimal bases, found by enumeration, and
// an expanded basis is judged by the vertex and the multipliers computed from it anew (what
// an engine started there would compute), not by the pair the postsolve hands back.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

// MARK: - The oracle

enum BasisOracle {
    /// `[A −I]` with the bounds and the costs of columns and logicals.
    struct Dense {
        let n: Int
        let m: Int
        /// Row by row, n + m wide.
        var a: [Double]
        let lower: [Double]
        let upper: [Double]
        let cost: [Double]

        init(_ lp: CompiledLP) {
            n = lp.n
            m = lp.m
            let width = lp.n + lp.m
            var a = [Double](repeating: 0, count: lp.m * width)
            for j in 0..<lp.n {
                for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                    a[Int(lp.a.rowIndex[p]) * width + j] += lp.a.values[p]
                }
            }
            for i in 0..<lp.m { a[i * width + lp.n + i] = -1 }
            self.a = a
            lower = lp.xl + lp.rl
            upper = lp.xu + lp.ru
            cost = lp.c + [Double](repeating: 0, count: lp.m)
        }
    }

    /// The inverse of the basis matrix of `columns` (basic position × row), `nil` for a
    /// singular one (no pivot above 1e-9 of the largest entry).
    static func inverse(_ d: Dense, _ columns: [Int]) -> [Double]? {
        let m = d.m
        guard columns.count == m else { return nil }
        if m == 0 { return [] }
        let width = d.n + d.m
        var b = [Double](repeating: 0, count: m * m)
        var e = [Double](repeating: 0, count: m * m)
        var largest = 0.0
        for i in 0..<m {
            for (k, j) in columns.enumerated() {
                b[i * m + k] = d.a[i * width + j]
                largest = max(largest, abs(b[i * m + k]))
            }
            e[i * m + i] = 1
        }
        for k in 0..<m {
            var pivot = k
            for i in k..<m where abs(b[i * m + k]) > abs(b[pivot * m + k]) { pivot = i }
            guard abs(b[pivot * m + k]) > 1e-9 * largest else { return nil }
            if pivot != k {
                for c in 0..<m {
                    b.swapAt(k * m + c, pivot * m + c)
                    e.swapAt(k * m + c, pivot * m + c)
                }
            }
            let scale = 1 / b[k * m + k]
            for c in 0..<m {
                b[k * m + c] *= scale
                e[k * m + c] *= scale
            }
            for i in 0..<m where i != k {
                let factor = b[i * m + k]
                if factor == 0 { continue }
                for c in 0..<m {
                    b[i * m + c] -= factor * b[k * m + c]
                    e[i * m + c] -= factor * e[k * m + c]
                }
            }
        }
        return e
    }

    /// The multipliers of a basis and the reduced costs they give (a logical's is its row's).
    static func duals(_ d: Dense, _ columns: [Int], _ inverse: [Double]) -> (y: [Double], reduced: [Double]) {
        let width = d.n + d.m
        var y = [Double](repeating: 0, count: d.m)
        for (k, j) in columns.enumerated() where d.cost[j] != 0 {
            for r in 0..<d.m { y[r] += d.cost[j] * inverse[k * d.m + r] }
        }
        var reduced = d.cost
        for r in 0..<d.m where y[r] != 0 {
            for j in 0..<width { reduced[j] -= d.a[r * width + j] * y[r] }
        }
        return (y, reduced)
    }

    /// The value a nonbasic status gives, `nil` where it names a bound that is infinite or a
    /// box that is not what it says.
    static func value(_ d: Dense, _ j: Int, _ status: BasisStatus) -> Double? {
        switch status {
        case .basic: return nil
        case .atLower: return d.lower[j].isFinite ? d.lower[j] : nil
        case .atUpper: return d.upper[j].isFinite ? d.upper[j] : nil
        case .fixed: return d.lower[j] == d.upper[j] ? d.lower[j] : nil
        case .free: return d.lower[j] == -inf && d.upper[j] == inf ? 0 : nil
        }
    }

    static func point(_ d: Dense, _ columns: [Int], _ inverse: [Double], _ status: [BasisStatus]) -> [Double]? {
        let width = d.n + d.m
        var z = [Double](repeating: 0, count: width)
        var rhs = [Double](repeating: 0, count: d.m)
        for j in 0..<width where status[j] != .basic {
            guard let v = value(d, j, status[j]) else { return nil }
            z[j] = v
            if v != 0 { for r in 0..<d.m { rhs[r] -= d.a[r * width + j] * v } }
        }
        for (k, j) in columns.enumerated() {
            var sum = 0.0
            for r in 0..<d.m { sum += inverse[k * d.m + r] * rhs[r] }
            z[j] = sum
        }
        return z
    }

    /// What a basis is, computed from its statuses alone.
    struct Verdict {
        var basics = 0
        var isBasis = false
        /// Every nonbasic status names a bound the column has.
        var namesBounds = false
        var primalMiss = Double.infinity
        var dualMiss = Double.infinity
        var z: [Double] = []
        var y: [Double] = []
        var reduced: [Double] = []
        func optimal(_ tolerance: Double = 1e-9) -> Bool {
            isBasis && namesBounds && primalMiss <= tolerance && dualMiss <= tolerance
        }
        func feasible(_ tolerance: Double = 1e-9) -> Bool { isBasis && namesBounds && primalMiss <= tolerance }
        var text: String {
            "basics \(basics), a basis \(isBasis), names bounds \(namesBounds), primal miss \(primalMiss), dual miss \(dualMiss)"
        }
    }

    static func judge(_ d: Dense, _ status: [BasisStatus]) -> Verdict {
        var verdict = Verdict()
        guard status.count == d.n + d.m else { return verdict }
        let columns = status.indices.filter { status[$0] == .basic }
        verdict.basics = columns.count
        guard let e = inverse(d, columns) else { return verdict }
        verdict.isBasis = true
        let (y, reduced) = duals(d, columns, e)
        verdict.y = y
        verdict.reduced = reduced
        var dual = 0.0
        for j in status.indices {
            switch status[j] {
            case .basic, .fixed: break
            case .atLower: dual = max(dual, -reduced[j])
            case .atUpper: dual = max(dual, reduced[j])
            case .free: dual = max(dual, abs(reduced[j]))
            }
        }
        verdict.dualMiss = dual
        guard let z = point(d, columns, e, status) else { return verdict }
        verdict.namesBounds = true
        verdict.z = z
        var primal = 0.0
        for j in columns { primal = max(primal, d.lower[j] - z[j], z[j] - d.upper[j]) }
        verdict.primalMiss = primal
        return verdict
    }

    /// All optimal bases of `d` (every set of basic columns with every choice of bounds), or
    /// with `costs: false` all feasible ones; at most `limit`, a sample by `rng` of the sets.
    static func bases(_ d: Dense, costs: Bool, limit: Int, rng: inout SeededGenerator) -> [[BasisStatus]] {
        let width = d.n + d.m
        var sets: [[Int]] = []
        func choose(_ from: Int, _ chosen: [Int]) {
            if chosen.count == d.m { sets.append(chosen); return }
            if width - from < d.m - chosen.count { return }
            for j in from..<width { choose(j + 1, chosen + [j]) }
        }
        choose(0, [])
        for k in stride(from: sets.count - 1, to: 0, by: -1) { sets.swapAt(k, rng.integer(in: 0...k)) }
        var found: [[BasisStatus]] = []
        for columns in sets {
            guard let e = inverse(d, columns) else { continue }
            let reduced = costs ? duals(d, columns, e).reduced : [Double](repeating: 0, count: width)
            var isBasic = [Bool](repeating: false, count: width)
            for j in columns { isBasic[j] = true }
            var partial: [[BasisStatus]] = [[]]
            for j in 0..<width {
                var options: [BasisStatus] = []
                if isBasic[j] {
                    options = [.basic]
                } else if d.lower[j] == d.upper[j] {
                    options = [.fixed]
                } else if d.lower[j] == -inf && d.upper[j] == inf {
                    if abs(reduced[j]) <= 1e-9 { options = [.free] }
                } else {
                    if d.lower[j].isFinite && reduced[j] >= -1e-9 { options.append(.atLower) }
                    if d.upper[j].isFinite && reduced[j] <= 1e-9 { options.append(.atUpper) }
                }
                if options.isEmpty { partial = []; break }
                if partial.count * options.count > 32 { options = [options[rng.integer(in: 0...(options.count - 1))]] }
                partial = partial.flatMap { head in options.map { head + [$0] } }
            }
            for status in partial {
                guard let z = point(d, columns, e, status) else { continue }
                if columns.allSatisfy({ z[$0] >= d.lower[$0] - 1e-10 && z[$0] <= d.upper[$0] + 1e-10 }) {
                    found.append(status)
                    if found.count >= limit { return found }
                }
            }
        }
        return found
    }

    static func basis(_ status: [BasisStatus]) -> Basis {
        Basis(status: status, basic: status.indices.filter { status[$0] == .basic }.map { Int32($0) })
    }

    // MARK: The instances

    /// Instance `seed`: 2 to 3 base columns, 1 to 3 doubleton equations each with a new
    /// column (its partner any column before it, so chains and stars), 1 or 2 other rows, in
    /// a random order. A known feasible point at a bound of most columns; whole bounds and
    /// entries, ratios a power of two (`exact`: the ends are then exact, ties and boxes of one
    /// value are common) or a quotient of tenths. Columns can be fixed, one-sided or free.
    ///
    /// With `dressed`, other rules get steps on the same rows and columns: an equation can be
    /// stored as two inequalities, one a multiple of the other (rule P7 merges them first),
    /// and a bound of a column can be a singleton row in place of a bound.
    static func instance(_ seed: UInt64, exact: Bool = true, dressed: Bool = false) -> CompiledLP {
        var rng = SeededGenerator(seed: 90_000 + seed)
        func pick<T>(_ values: [T]) -> T { values[rng.integer(in: 0...(values.count - 1))] }
        let base = rng.integer(in: 2...3)
        let equations = rng.integer(in: 1...3)
        let others = rng.integer(in: 1...2)
        let n = base + equations
        var x: [Double] = []
        for _ in 0..<base { x.append(Double(rng.integer(in: -3...3))) }
        var rows: [(entries: [Double], lower: Double, upper: Double)] = []
        for e in 0..<equations {
            let j = base + e
            let k = rng.integer(in: 0...(j - 1))
            let aj = (exact ? pick([1.0, 1, 2, 4]) : pick([0.1, 0.3, 0.7, 1.1, 3])) * pick([1.0, -1])
            let ak = (exact ? pick([1.0, 1, 2, 4]) : pick([0.1, 0.3, 0.9, 1.3, 7])) * pick([1.0, -1])
            let value = exact ? Double(rng.integer(in: -3...3)) : Double(rng.integer(in: -30...30)) / 10
            x.append(value)
            var entries = [Double](repeating: 0, count: n)
            entries[j] = aj
            entries[k] = ak
            let b = aj * value + ak * x[k]
            rows.append((entries, b, b))
        }
        for _ in 0..<others {
            var entries = [Double](repeating: 0, count: n)
            for j in 0..<n where rng.chance(0.6) { entries[j] = Double(pick([1, 1, 2, -1, -1, -2, 3])) }
            var activity = 0.0
            for j in 0..<n { activity += entries[j] * x[j] }
            let below = pick([0.0, 0, 1, 2, inf])
            let above = below == inf ? pick([0.0, 0, 1, 2]) : pick([0.0, 1, 2, inf, inf])
            rows.append((entries, activity - below, activity + above))
        }
        for k in stride(from: rows.count - 1, to: 0, by: -1) { rows.swapAt(k, rng.integer(in: 0...k)) }
        var xl: [Double] = []
        var xu: [Double] = []
        for j in 0..<n {
            if rng.chance(0.08) {
                xl.append(-inf)
                xu.append(inf)
            } else if rng.chance(0.06) {
                xl.append(x[j])
                xu.append(x[j])
            } else {
                let below = pick([0.0, 0, 1, 2, 5, inf])
                xl.append(x[j] - below)
                xu.append(x[j] + (below == 0 ? pick([1.0, 2, 5, inf]) : pick([0.0, 0, 1, 2, 5, inf])))
            }
        }
        let c = (0..<n).map { _ in Double(pick([0, 0, 1, 2, -1, -2, 3, -3])) }
        if dressed {
            var more: [(entries: [Double], lower: Double, upper: Double)] = []
            for i in rows.indices where rows[i].lower == rows[i].upper && rng.chance(0.4) {
                let factor = pick([2.0, -2, 0.5, -1])
                let b = rows[i].lower
                more.append((rows[i].entries.map { $0 * factor }, factor > 0 ? b * factor : -inf, factor > 0 ? inf : b * factor))
                rows[i].lower = -inf
            }
            for j in 0..<n where xl[j] < xu[j] && rng.chance(0.5) {
                var entries = [Double](repeating: 0, count: n)
                let factor = pick([1.0, 2, -1, -2])
                entries[j] = factor
                let toLower = xl[j].isFinite && (xu[j] == inf || rng.chance(0.5))
                if toLower {
                    more.append((entries, factor > 0 ? xl[j] * factor : -inf, factor > 0 ? inf : xl[j] * factor))
                    xl[j] = rng.chance(0.5) ? -inf : xl[j] - 1
                } else if xu[j].isFinite {
                    more.append((entries, factor > 0 ? -inf : xu[j] * factor, factor > 0 ? xu[j] * factor : inf))
                    xu[j] = rng.chance(0.5) ? inf : xu[j] + 1
                }
            }
            rows += more
            for k in stride(from: rows.count - 1, to: 0, by: -1) { rows.swapAt(k, rng.integer(in: 0...k)) }
        }
        return denseLP(rows: rows.map(\.entries), rl: rows.map(\.lower), ru: rows.map(\.upper), c: c, xl: xl, xu: xu)
    }

    /// What a run over instances saw.
    struct Tally {
        var instances = 0
        var solvedByPresolve = 0
        var bases = 0
        var degenerate = 0
        var dualDegenerate = 0
        var steps = 0
        var cascades = 0
        var longCascades = 0
        var oneValue = 0
        var narrow = 0
        var branches: [String: Int] = [:]
        /// The steps of other rules in the runs with a doubleton step, by name.
        var otherSteps: [String: Int] = [:]
        var worstPrimal = 0.0
        var worstDual = 0.0
        var worstY = 0.0
        var worstX = 0.0
        var defects: [String] = []
        var withoutDualsNotOptimal = 0
        var withoutDualsAsked = 0
        var withoutDualsDiffers = 0
        var withoutDualsOffOutsideTheFixedCase = 0
        mutating func defect(_ text: String) { if defects.count < 8 { defects.append(text) } else { defects[7] = "and more" } }
    }

    /// The depth of the longest chain: the kept column of one step removed by a later one.
    static func depth(_ steps: [(row: Int, removed: Int, kept: Int, record: Presolve.DoubletonRecord)]) -> Int {
        var longest = 0
        for (index, step) in steps.enumerated() {
            var length = 1
            var kept = step.kept
            for later in steps[(index + 1)...] where later.removed == kept {
                length += 1
                kept = later.kept
            }
            longest = max(longest, length)
        }
        return longest
    }

    /// Every optimal basis (up to `limit`) of the reduced problem of `lp` under `rules`,
    /// expanded with duals and point (and with duals alone where `statusForms`), judged on
    /// `lp`; and, where `statusForms`, expanded without duals.
    static func ask(
        _ lp: CompiledLP, rules: Presolve.Options.Rules, limit: Int, label: String, statusForms: Bool,
        rng: inout SeededGenerator, into tally: inout Tally
    ) {
        guard let (pre, all) = PresolveTests.doubletonRun(lp, rules: rules) else {
            tally.defect("\(label): a feasible problem was declared infeasible")
            return
        }
        if pre.unboundedColumn != nil { return }
        let steps = PresolveTests.doubletonSteps(all)
        if steps.isEmpty { return }
        let given = Dense(lp)
        let reduced = Dense(pre.reduced)
        let optimal = bases(reduced, costs: true, limit: limit, rng: &rng)
        if optimal.isEmpty { return }
        tally.instances += 1
        if pre.reduced.n == 0 { tally.solvedByPresolve += 1 }
        tally.steps += steps.count
        for step in all {
            let name = String("\(step)".prefix { $0 != "(" })
            if name != "doubleton" { tally.otherSteps[name, default: 0] += 1 }
        }
        let chain = depth(steps)
        if chain >= 2 { tally.cascades += 1 }
        if chain >= 3 { tally.longCascades += 1 }
        let fixedCase = steps.contains { $0.record.keptLowerAfter == $0.record.keptUpperAfter }
        for step in steps {
            let low = step.record.keptLowerAfter
            let high = step.record.keptUpperAfter
            if low == high { tally.oneValue += 1 } else if high - low <= 1e-9 { tally.narrow += 1 }
        }
        for status in optimal {
            tally.bases += 1
            let own = judge(reduced, status)
            let basics = status.indices.filter { status[$0] == .basic }
            if basics.contains(where: { abs(own.z[$0] - reduced.lower[$0]) <= 1e-9 || abs(own.z[$0] - reduced.upper[$0]) <= 1e-9 }) { tally.degenerate += 1 }
            if status.indices.contains(where: { status[$0] != .basic && status[$0] != .fixed && abs(own.reduced[$0]) <= 1e-9 }) { tally.dualDegenerate += 1 }
            let point = Array(own.z.prefix(reduced.n))
            var forms = [("duals and point", pre.expandBasis(basis(status), duals: own.y, primal: point))]
            if statusForms { forms.append(("duals", pre.expandBasis(basis(status), duals: own.y))) }
            for (form, expanded) in forms {
                let verdict = judge(given, expanded.status)
                let listed = Set(expanded.basic.map { Int($0) }) == Set(expanded.status.indices.filter { expanded.status[$0] == .basic })
                if verdict.basics != lp.m || !listed || !verdict.optimal() {
                    tally.defect("\(label), \(form), \(status) -> \(expanded.status): \(verdict.text), listed \(listed)")
                    continue
                }
                tally.worstPrimal = max(tally.worstPrimal, verdict.primalMiss)
                tally.worstDual = max(tally.worstDual, verdict.dualMiss)
                let y = pre.expandDual(own.y)
                for i in 0..<lp.m { tally.worstY = max(tally.worstY, abs(y[i] - verdict.y[i])) }
                let x = pre.expandPrimal(point)
                for j in 0..<lp.n { tally.worstX = max(tally.worstX, abs(x[j] - verdict.z[j])) }
                for step in steps where expanded.status[lp.n + step.row] != .fixed && rules == [.doubletonEquations] {
                    tally.defect("\(label), \(form): the logical of row \(step.row) is \(expanded.status[lp.n + step.row])")
                }
            }
            let expanded = forms[0].1.status
            for step in steps { tally.branches["x_j \(expanded[step.removed]), x_k \(expanded[step.kept])", default: 0] += 1 }
            guard statusForms else { continue }
            let without = pre.expandBasis(basis(status))
            let verdict = judge(given, without.status)
            tally.withoutDualsAsked += 1
            if verdict.basics != lp.m || !verdict.feasible() {
                tally.defect("\(label), without duals, \(status) -> \(without.status): \(verdict.text)")
            }
            if !verdict.optimal() {
                tally.withoutDualsNotOptimal += 1
                if !fixedCase { tally.withoutDualsOffOutsideTheFixedCase += 1 }
            }
            if without.status != expanded { tally.withoutDualsDiffers += 1 }
        }
    }
}

// MARK: - The findings

@Suite struct ReviewMPR04Step3FindingTests {
    /// Finding 1. An expanded basis goes back to the basis it came from, as `reduceBasis` says
    /// of every other rule: here, on `x0 + x1 = 4` with x0 in [0, 2] and x1 on the lower end 2
    /// that the upper bound of x0 made, x1 comes back basic beside the basic column there was:
    /// 2 basic columns for the 1 row of the reduced problem.
    @Test func anExpandedBasisOfATransferredEndReducesToTheBasisItCameFrom() {
        let (_, pre) = PresolveTests.fixedCase(cost: 1, box1: (0, 5))
        let own = Basis(status: [.atLower, .atLower, .basic], basic: [2])
        let back = pre.reduceBasis(pre.expandBasis(own, duals: [0], primal: [2, 0]))
        #expect(back.status == own.status, "\(back.status)")
        #expect(back.basic.count == pre.reduced.m, "\(back.basic.count) basic columns for \(pre.reduced.m) rows")
    }

    /// Finding 1, counted: on 500 instances with one optimal basis each, the basis that comes
    /// back through `expandBasis` and `reduceBasis` has the basic columns of the reduced
    /// problem. (Red: 210 have one or two too many, the 210 with a transferred end.)
    @Test func everyExpandedBasisReducesToTheRightNumberOfBasicColumns() {
        var rng = SeededGenerator(seed: 5)
        var instances = 0
        var wrongCount = 0
        var different = 0
        var transferred = 0
        for seed in 0..<UInt64(900) where instances < 500 {
            let lp = BasisOracle.instance(seed)
            guard let (pre, all) = PresolveTests.doubletonRun(lp, rules: [.doubletonEquations]) else { continue }
            let steps = PresolveTests.doubletonSteps(all)
            let reduced = BasisOracle.Dense(pre.reduced)
            guard !steps.isEmpty, let status = BasisOracle.bases(reduced, costs: true, limit: 1, rng: &rng).first else { continue }
            instances += 1
            let expanded = pre.expandBasis(BasisOracle.basis(status), duals: BasisOracle.judge(reduced, status).y)
            let back = pre.reduceBasis(expanded)
            if back.basic.count != pre.reduced.m { wrongCount += 1 }
            if back.status != status { different += 1 }
            if steps.contains(where: { expanded.status[$0.removed] != .basic }) { transferred += 1 }
        }
        #expect(wrongCount == 0, "\(wrongCount) of \(instances) with a wrong count, \(different) with other statuses, \(transferred) with a transferred end")
    }

    /// Finding 2. The basis expansion with duals takes time in proportion to the problem: a
    /// column in N equations, each with an integer column of its own (`x_i + y = 5`, all
    /// removed by `Rules.milp` in one pass), four times the N, at most eight times the time.
    /// (Red: about sixteen times; every step sums the whole column of y.)
    @Test func theTimeOfTheBasisExpansionGrowsWithTheProblem() {
        func seconds(_ count: Int) -> Double {
            var entries: [(row: Int, col: Int, value: Double)] = []
            for i in 0..<count {
                entries.append((i, i, 1))
                entries.append((i, count, 1))
            }
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: count, cols: count + 1, entries), c: (0...count).map { Double($0 % 7) - 3 }, c0: 0,
                sense: .minimize, xl: [Double](repeating: 0, count: count + 1), xu: [Double](repeating: 9, count: count + 1),
                rl: [Double](repeating: 5, count: count), ru: [Double](repeating: 5, count: count),
                integerColumns: (0...count).map { Int32($0) }, names: nil)
            guard let (pre, steps) = PresolveTests.doubletonRun(lp, rules: .milp) else { return .nan }
            #expect(PresolveTests.doubletonSteps(steps).count == count)
            let basis = Basis.allLogical(for: pre.reduced)
            let y = [Double](repeating: 0, count: pre.reduced.m)
            var least = Double.infinity
            for _ in 0..<5 {
                let spent = ContinuousClock().measure { _ = pre.expandBasis(basis, duals: y) }
                least = min(least, Double(spent.components.seconds) + Double(spent.components.attoseconds) / 1e18)
            }
            return least
        }
        let small = seconds(400)
        let large = seconds(1_600)
        #expect(large <= 8 * small, "\(small) s for 400 equations, \(large) s for 1600: \(large / small) times")
    }

    /// Finding 3. The doc comment of `expandBasis(_:)`: "every nonbasic column of the pair on
    /// the value `expandPrimal` gives it". Not where the kept column is integer and its end
    /// was rounded: `x0 + 2·x1 = 5`, x0 in [0, 2], x1 integer: x1 ≥ 1.5 becomes 2, the point
    /// has x0 = 1, and the basis calls x0 nonbasic at 2.
    @Test func aNonbasicColumnOfThePairIsOnTheValueExpandPrimalGivesIt() {
        let lp = denseLP(
            rows: [[1, 2, 0], [1, 1, 1]], rl: [5, -inf], ru: [5, 100], c: [0, 1, 1], xl: [0, 0, 0], xu: [2, 9, 9], integer: [1])
        let (pre, _) = PresolveTests.doubletonAlone(lp)
        let expanded = pre.expandBasis(BasisOracle.basis([.fixed, .atLower, .basic]), duals: [0], primal: [2, 0])
        let x = pre.expandPrimal([2, 0])
        let value = BasisOracle.value(BasisOracle.Dense(lp), 0, expanded.status[0])
        #expect(value == nil || value == x[0], "x0 is \(expanded.status[0]), bound \(value ?? .nan), and has the value \(x[0])")
    }

    /// Finding 4. The doc comment of `expandBasis(_:duals:)`: a kept column on a transferred
    /// end with a reduced cost of the wrong sign by δ "comes back basic with that δ". That is
    /// the pair `expandDual` gives. The multipliers of the basis itself, which an engine
    /// started there computes, put `δ / |q|` on the removed column: here δ = 5e-8, inside the
    /// dual tolerance 1e-7, and q = 0.01 give 5e-6, outside it.
    @Test func aReducedCostWithinTheToleranceStaysWithinItInTheExpandedBasis() {
        let delta = 5e-8
        let lp = denseLP(
            rows: [[1, 0.01, 0], [1, 0.01, 1]], rl: [1.01, -inf], ru: [1.01, 100], c: [0, -delta, 1], xl: [0, 0, 0], xu: [1, 3, 9])
        let (pre, _) = PresolveTests.doubletonAlone(lp)
        let status: [BasisStatus] = [.atLower, .atLower, .basic]
        let own = BasisOracle.judge(BasisOracle.Dense(pre.reduced), status)
        let verdict = BasisOracle.judge(
            BasisOracle.Dense(lp), pre.expandBasis(BasisOracle.basis(status), duals: own.y).status)
        #expect(verdict.dualMiss <= 1e-7, "\(own.dualMiss) in the reduced basis, \(verdict.dualMiss) in the expanded one")
    }
}

// MARK: - What was found right

@Suite struct ReviewMPR04Step3ConfirmationTests {
    static let sets: [(String, Presolve.Options.Rules, Bool)] = [
        ("the rule alone", [.doubletonEquations], true),
        ("v0.1 and the rule", Presolve.Options.Rules.v01.union(.doubletonEquations), false),
        ("the default rules and the rule", Presolve.Options.Rules.all.subtracting([.boundTightening, .integerRows]).union(.doubletonEquations), false),
    ]

    /// Up to 12 optimal bases of each reduced problem, under three rule sets.
    @Test(arguments: [true, false]) func everyOptimalReducedBasisExpandsToAnOptimalBasis(exact: Bool) {
        var rng = SeededGenerator(seed: exact ? 1 : 2)
        for (k, (name, rules, statusForms)) in Self.sets.enumerated() {
            var tally = BasisOracle.Tally()
            for seed in 0..<UInt64(exact ? (k == 0 ? 2_600 : 1_200) : 700) {
                BasisOracle.ask(
                    BasisOracle.instance(seed, exact: exact), rules: rules, limit: 12, label: "\(name), seed \(seed)",
                    statusForms: statusForms, rng: &rng, into: &tally)
            }
            #expect(tally.defects.isEmpty, "\(name): \(tally.defects)")
            #expect(tally.worstY <= 1e-9 && tally.worstX <= 1e-9, "\(name): \(tally.worstY) \(tally.worstX)")
            #expect(tally.instances >= 100, "\(name): \(tally.instances)")
            if statusForms { #expect(tally.withoutDualsOffOutsideTheFixedCase == 0, "\(tally.withoutDualsOffOutsideTheFixedCase)") }
            print("REVIEW exact \(exact), \(name): \(tally)")
        }
    }

    /// The same with equations stored as two inequalities and bounds stored as singleton rows.
    @Test func aDoubletonAmongTheStepsOfOtherRulesExpandsToAnOptimalBasis() {
        var rng = SeededGenerator(seed: 3)
        for (name, rules, _) in Self.sets.dropFirst() {
            var tally = BasisOracle.Tally()
            for seed in 0..<UInt64(1_200) {
                BasisOracle.ask(
                    BasisOracle.instance(5_000 + seed, dressed: true), rules: rules, limit: 12, label: "\(name), seed \(seed)",
                    statusForms: false, rng: &rng, into: &tally)
            }
            #expect(tally.defects.isEmpty, "\(name): \(tally.defects)")
            #expect(tally.worstY <= 1e-9 && tally.worstX <= 1e-9, "\(name): \(tally.worstY) \(tally.worstX)")
            #expect(tally.instances >= 100, "\(name): \(tally.instances)")
            print("REVIEW dressed, \(name): \(tally)")
        }
    }

    /// The basis walk moves the dual of the equation as `expandDual` does, and a step undone
    /// after it reads the moved dual. The group's 436 tests stay green without the move (and
    /// without telling the waiting steps of it); this instance, which presolve solves alone,
    /// then gets a basis that misses dual feasibility by 4.5, with either line gone.
    @Test func aStepUndoneAfterADoubletonReadsTheDualThatMoved() {
        let lp = BasisOracle.instance(143)
        let rules = Presolve.Options.Rules.v01.union(.doubletonEquations)
        guard let (pre, all) = PresolveTests.doubletonRun(lp, rules: rules) else {
            Issue.record("a feasible problem was declared infeasible")
            return
        }
        #expect(pre.reduced.n == 0 && pre.reduced.m == 0 && PresolveTests.doubletonSteps(all).count >= 2)
        let expanded = pre.expandBasis(Basis(status: [], basic: []), duals: [], primal: [])
        let verdict = BasisOracle.judge(BasisOracle.Dense(lp), expanded.status)
        #expect(verdict.basics == lp.m && verdict.optimal(), "\(expanded.status): \(verdict.text)")
        print("REVIEW instance 143: \(BasisOracle.Dense(lp)) steps \(all.map { "\($0)".prefix(60) })")
    }

    /// Without duals: every feasible basis of the reduced problem (a sample of 6 on each of
    /// 2,000 instances, optimal or not) comes back feasible, the fixed case included.
    @Test func withoutDualsEveryFeasibleReducedBasisExpandsToAFeasibleOne() {
        var rng = SeededGenerator(seed: 4)
        var asked = 0
        var inTheFixedCase = 0
        var defects: [String] = []
        for seed in 0..<UInt64(2_000) {
            let lp = BasisOracle.instance(20_000 + seed, exact: seed % 4 != 0)
            guard let (pre, all) = PresolveTests.doubletonRun(lp, rules: [.doubletonEquations]) else {
                defects.append("seed \(seed): infeasible")
                continue
            }
            let steps = PresolveTests.doubletonSteps(all)
            if steps.isEmpty { continue }
            let fixedCase = steps.contains { $0.record.keptLowerAfter == $0.record.keptUpperAfter }
            let given = BasisOracle.Dense(lp)
            for status in BasisOracle.bases(BasisOracle.Dense(pre.reduced), costs: false, limit: 6, rng: &rng) {
                asked += 1
                if fixedCase { inTheFixedCase += 1 }
                let verdict = BasisOracle.judge(given, pre.expandBasis(BasisOracle.basis(status)).status)
                if verdict.basics != lp.m || !verdict.feasible() { defects.append("seed \(seed), \(status): \(verdict.text)") }
            }
        }
        #expect(defects.isEmpty, "\(defects.count): \(defects.prefix(4))")
        #expect(asked >= 5_000 && inTheFixedCase >= 500, "\(asked) \(inTheFixedCase)")
        print("REVIEW without duals: \(asked) feasible bases, \(inTheFixedCase) of problems with a fixed case")
    }
}
