import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Group TRE-03 (specification v0.2 §8.9): the rows of the nodes a search closes by their
/// bound, `d·x ≤ U − ρ`, and the ageing of the pool. The suite is nested in `DualProofTests`
/// so that the filter `DualProofTests` of the rows names these tests, as `DualProofCutoffTests`
/// does. The claims are in `verification/lean/DualProofs.lean` (R6 to R8) and
/// `verification/lean/RowTolerance.lean`.
extension DualProofTests {
    @Suite("Dual proofs from the cutoff")
    struct DualProofCutoffTests {
        static let inf = Double.infinity
        static let tau = Tolerances.default.primalFeasibility
        static let roundoff = IncumbentRule.roundoff

        typealias Row = (entries: [(Int, Double)], lower: Double, upper: Double)

        /// `NodePropagationTests.problem` with a constant in the objective.
        static func problem(
            c: [Double], c0: Double = 0, xl: [Double], xu: [Double], integers: [Int32] = [], rows: [Row]
        ) -> CompiledLP {
            let triplets = rows.enumerated().flatMap { i, row in row.entries.map { (row: i, col: $0.0, value: $0.1) } }
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, c0: c0, xl: xl, xu: xu,
                rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: integers)
        }

        /// c − Aᵀy on the structural columns of `lp`, a plain sum.
        static func reducedCosts(of lp: CompiledLP, y: [Double]) -> [Double] {
            (0..<lp.n).map { j in
                var d = lp.c[j]
                for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { d -= lp.a.values[p] * y[Int(lp.a.rowIndex[p])] }
                return d
            }
        }

        /// A cutoff row read at `cutoff`, as a row that does not read one.
        static func read(_ row: DualProofRow, at cutoff: Double) -> DualProofRow {
            let form = row.atLeastForm(cutoff: cutoff)
            return DualProofRow(
                columns: form.columns, coefficients: form.coefficients, constant: form.constant, usesCutoff: false,
                lastActive: 0)
        }

        /// A small LP with points that satisfy its rows: 2 to 6 columns in boxes, 1 to 5 rows
        /// whose sides are the least and the largest activity over the points (one side or
        /// both), costs of both signs and a multiplier for each row on a side the row has.
        struct Sample {
            var lp: CompiledLP
            var y: [Double]
            var points: [[Double]]
        }

        static func sample(_ rng: inout SeededGenerator, constant: Double, points count: Int = 200) -> Sample {
            let (n, m) = (rng.integer(in: 2...6), rng.integer(in: 1...5))
            let xl = (0..<n).map { _ in Double(rng.integer(in: -5...0)) }
            let xu = xl.map { $0 + Double(rng.integer(in: 1...10)) }
            let points = (0..<count).map { _ in (0..<n).map { rng.uniform(in: xl[$0]...xu[$0]) } }
            var rows: [Row] = []
            var y: [Double] = []
            for _ in 0..<m {
                var a = (0..<n).map { _ in rng.chance(0.7) ? Double(rng.integer(in: -90...90)) / 10 : 0 }
                if a.allSatisfy({ $0 == 0 }) { a[0] = 1 }
                var (least, most) = (inf, -inf)
                for x in points {
                    var activity = 0.0
                    for j in 0..<n { activity += a[j] * x[j] }
                    (least, most) = (min(least, activity), max(most, activity))
                }
                let side = rng.integer(in: 0...2)
                rows.append(
                    ((0..<n).filter { a[$0] != 0 }.map { ($0, a[$0]) }, side == 1 ? -inf : least, side == 0 ? inf : most))
                let size = rng.chance(0.2) ? 0 : rng.uniform(in: 0.1...3)
                y.append(side == 0 ? size : side == 1 ? -size : (rng.chance(0.5) ? size : -size))
            }
            let c = (0..<n).map { _ in rng.chance(0.8) ? Double(rng.integer(in: -50...50)) / 10 : 0 }
            return Sample(lp: problem(c: c, c0: constant, xl: xl, xu: xu, rows: rows), y: y, points: points)
        }

        // MARK: - TRE-03.1: the row of a node closed by its bound

        /// Row TRE-03.1. 50 small LPs, half of them with a constant in the objective, random
        /// multipliers y and d = c − Aᵀy: the row has the coefficients d and the constant
        /// ρ = c0 + Σ (y⁺·rl − y⁻·ru), reads the cutoff, and `c·x + c0 ≥ ρ + d·x − 1e-9` at each
        /// of 200 points that satisfy the rows (`R6_weak_duality`, `R6_objective_constant`). No
        /// sign of d is asked for and nothing is optimal.
        @Test func theCutoffRowFollowsWeakDuality() {
            var rng = SeededGenerator(seed: 3_001)
            var (rows, checked) = (0, 0)
            for index in 0..<50 {
                let s = Self.sample(&rng, constant: index % 2 == 0 ? 0 : Double(rng.integer(in: -200...200)) / 10)
                let d = Self.reducedCosts(of: s.lp, y: s.y)
                guard let row = DualProofRow.fromCutoff(y: s.y, reducedCosts: d, lp: s.lp) else {
                    Issue.record("LP \(index): no row")
                    continue
                }
                rows += 1
                #expect(row.usesCutoff && row.lastActive == 0, "LP \(index)")
                var dense = [Double](repeating: 0, count: s.lp.n)
                for t in row.columns.indices { dense[Int(row.columns[t])] = row.coefficients[t] }
                #expect(zip(dense, d).allSatisfy { abs($0 - $1) <= 1e-12 * (1 + abs($1)) }, "LP \(index): \(dense), d = \(d)")
                var rho = s.lp.c0
                for i in 0..<s.lp.m where s.y[i] != 0 { rho += s.y[i] * (s.y[i] > 0 ? s.lp.rl[i] : s.lp.ru[i]) }
                #expect(abs(row.constant - rho) <= 1e-9, "LP \(index): \(row.constant), ρ = \(rho)")
                var worst = -Self.inf
                for x in s.points {
                    worst = max(worst, row.constant + row.activity(at: x) - s.lp.internalObjective(at: x))
                    checked += 1
                }
                #expect(worst <= 1e-9, "LP \(index): c·x ≥ ρ + d·x is missed by \(worst)")
            }
            #expect(rows == 50 && checked == 10_000, "\(rows) rows, \(checked) points")
        }

        /// The reduced costs handed in are not read: d is rebuilt from the costs and the matrix
        /// and the multipliers (`R6e_reported_reduced_costs_cut_a_point`, `R6e_reported_repaired`).
        /// min x + z with x + z ≥ 1 and y = 1: d = 0 and ρ = 1, the row 0 ≤ U − 1. An engine
        /// with its costs perturbed to (1.5, 0.5) reports d = (0.5, −0.5), and the row of those
        /// numbers, 0.5x − 0.5z ≤ U − 1, fails at (1, 0), of value 1, read at U = 1.
        @Test func theReportedReducedCostsAreNotRead() {
            let lp = Self.problem(c: [1, 1], xl: [0, 0], xu: [1, 1], rows: [([(0, 1), (1, 1)], 1, Self.inf)])
            let reported = DualProofRow.fromCutoff(y: [1], reducedCosts: [0.5, -0.5], lp: lp)
            let rebuilt = DualProofRow.fromCutoff(y: [1], reducedCosts: [0, 0], lp: lp)
            #expect(reported != nil && reported == rebuilt)
            #expect(reported?.columns == [] && reported?.coefficients == [] && reported?.constant == 1)
            #expect(reported?.usesCutoff == true)
            if let reported {
                let read = Self.read(reported, at: 1)
                #expect(read.activity(at: [1, 0]) >= read.constant, "\(read)")
            }
            // The premise: the row of the reported numbers is missed there by 0.5.
            let wrong = Self.read(
                DualProofRow(columns: [0, 1], coefficients: [0.5, -0.5], constant: 1, usesCutoff: true, lastActive: 0), at: 1)
            #expect(wrong.constant - wrong.activity(at: [1, 0]) >= 0.5)
        }

        /// A multiplier that leans on a side its row has not is left out, of d and of ρ alike,
        /// whatever its size (`R6e_missing_bound`; any y gives a valid row, `R6_weak_duality`).
        /// min x + 2z + 4 with x + z ≥ 1 and x − z ≤ 3. A `y` that has not one entry for each
        /// row, or one that is no number, gives no row.
        @Test func aMultiplierOnASideItsRowHasNotIsLeftOut() {
            let lp = Self.problem(
                c: [1, 2], c0: 4, xl: [0, 0], xu: [5, 5],
                rows: [([(0, 1), (1, 1)], 1, Self.inf), ([(0, 1), (1, -1)], -Self.inf, 3)])
            // 0.5 leans on the lower side of x − z ≤ 3: as if it were 0. d = (0, 1), ρ = 4 + 1.
            let row = DualProofRow.fromCutoff(y: [1, 0.5], reducedCosts: [], lp: lp)
            #expect(row != nil && row == DualProofRow.fromCutoff(y: [1, 0], reducedCosts: [], lp: lp))
            #expect(row?.columns == [1] && row?.coefficients == [1] && row?.constant == 5, "\(String(describing: row))")
            // On the side the row has it is read: d = (1 − 0.5, 2 − 1.5), ρ = 4 + 1 − 1.5.
            let both = DualProofRow.fromCutoff(y: [1, -0.5], reducedCosts: [], lp: lp)
            #expect(
                both?.columns == [0, 1] && both?.coefficients == [0.5, 0.5] && both?.constant == 3.5,
                "\(String(describing: both))")
            // A large one too, and the row still holds at the points of the rows.
            let large = DualProofRow.fromCutoff(y: [1, 1e6], reducedCosts: [], lp: lp)
            #expect(large != nil && large == row)
            for x in [[1.0, 0], [0, 1], [3, 0], [5, 5], [0.5, 0.5]] {
                if let row { #expect(row.constant + row.activity(at: x) <= lp.internalObjective(at: x), "\(x)") }
                if let both { #expect(both.constant + both.activity(at: x) <= lp.internalObjective(at: x), "\(x)") }
            }
            #expect(DualProofRow.fromCutoff(y: [1], reducedCosts: [], lp: lp) == nil)
            #expect(DualProofRow.fromCutoff(y: [1, 0, 0], reducedCosts: [], lp: lp) == nil)
            #expect(DualProofRow.fromCutoff(y: [.nan, 0], reducedCosts: [], lp: lp) == nil)
            #expect(DualProofRow.fromCutoff(y: [1, -.infinity], reducedCosts: [], lp: lp) == nil)
        }

        /// Row TRE-03.1: `atLeastForm(cutoff:)` is (−d, ρ − U), the row `d·x ≤ U − ρ` as the
        /// propagation reads rows (`R6d_at_least_form`, `R6d_same_test`). The constant is
        /// rounded downward. A row that does not read the cutoff is returned as it is.
        @Test func theAtLeastFormReadsTheCutoff() {
            let row = DualProofRow(columns: [0, 2], coefficients: [2, -1], constant: 3, usesCutoff: true, lastActive: 7)
            let form = row.atLeastForm(cutoff: 10)
            #expect(form.columns == [0, 2] && form.coefficients == [-2, 1])
            #expect(form.constant <= -7 && form.constant >= -7 - 1e-12, "\(form.constant)")
            // 2x − z ≤ 10 − 3 at (3, 0, −1) holds with equality, and fails at (4, 0, 0).
            #expect(Self.read(row, at: 10).activity(at: [3, 0, -1]) >= form.constant)
            #expect(Self.read(row, at: 10).activity(at: [4, 0, 0]) < form.constant)
            // A lower cutoff is a stronger row.
            #expect(row.atLeastForm(cutoff: 8).constant > form.constant)
            #expect(row.atLeastForm(cutoff: .infinity).constant == -Self.inf)
            let ray = DualProofTests.row([2, -1], atLeast: 3)
            let same = ray.atLeastForm(cutoff: 10)
            #expect(same.columns == ray.columns && same.coefficients == ray.coefficients && same.constant == 3)
        }

        /// A small term of a cutoff row leaves at the end that keeps the row valid, which is
        /// the other end than for a row `≥` (`R7_cleaned_point`): from 1e6·x + 1e-7·z ≤ U − ρ
        /// the term of z is dropped at its **least** value, 1e-7·(−1e9) = −100 for z in
        /// [−1e9, 0], and ρ falls by 100. At the upper end ρ would stay and the row would cut
        /// (1e-4, −1e9), of value 0, at U = 0. With z in [0, 1e9] the least value is 0.
        @Test func aCutoffRowIsCleanedAtTheEndThatKeepsItValid() {
            let row = DualProofRow(columns: [0, 1], coefficients: [1e6, 1e-7], constant: 0, usesCutoff: true, lastActive: 4)
            let cleaned = row.cleaned(globalLower: [0, -1e9], globalUpper: [1, 0], n: 2)
            #expect(cleaned?.columns == [0] && cleaned?.coefficients == [1e6], "\(String(describing: cleaned))")
            #expect(cleaned?.usesCutoff == true && cleaned?.lastActive == 4)
            #expect((cleaned?.constant ?? .nan) <= -100 && (cleaned?.constant ?? .nan) >= -100.001, "\(cleaned?.constant ?? .nan)")
            if let cleaned {
                let read = Self.read(cleaned, at: 0)
                #expect(read.activity(at: [1e-4, -1e9]) >= read.constant, "\(read)")
            }
            let other = row.cleaned(globalLower: [0, 0], globalUpper: [1, 1e9], n: 2)
            #expect(other?.columns == [0] && other?.coefficients == [1e6])
            #expect((other?.constant ?? .nan) <= 0 && (other?.constant ?? .nan) >= -1e-6, "\(other?.constant ?? .nan)")
            // Without the bound the term is dropped at there is no row.
            #expect(row.cleaned(globalLower: [0, -Self.inf], globalUpper: [1, 0], n: 2) == nil)
            #expect(row.cleaned(globalLower: [0, 0], globalUpper: [1, Self.inf], n: 2) != nil)
        }

        /// The cleaned row of any multipliers holds, at its own bounds, wherever the rows do:
        /// `ρ′ + d′·x ≤ c·x + c0` at the 200 points of 50 LPs, so the row read at any cutoff
        /// keeps every point with a value of at most that cutoff (`R6a_row_at_any_cutoff`,
        /// `R7a_later_cutoff`, `R7b_relaxations`).
        @Test func theCleanedCutoffRowHoldsBelowAnyCutoff() {
            var rng = SeededGenerator(seed: 3_002)
            var (rows, worst) = (0, -Self.inf)
            for index in 0..<50 {
                let s = Self.sample(&rng, constant: Double(index % 3))
                guard let raw = DualProofRow.fromCutoff(y: s.y, reducedCosts: [], lp: s.lp),
                    let row = raw.cleaned(globalLower: s.lp.xl, globalUpper: s.lp.xu, n: s.lp.n)
                else { continue }
                rows += 1
                #expect(row.usesCutoff && row.allowance == 0 && row.constant < raw.constant, "LP \(index)")
                for x in s.points {
                    let value = s.lp.internalObjective(at: x)
                    worst = max(worst, row.constant + row.activity(at: x) - value)
                    // Read at the point's own value, the row holds there.
                    let read = Self.read(row, at: value)
                    #expect(read.activity(at: x) >= read.constant - 1e-9, "LP \(index)")
                }
            }
            #expect(rows >= 40, "\(rows) rows of 50")
            #expect(worst <= 0, "missed by \(worst)")
        }

        /// The allowance covers the objective row `c·x + c0 ≤ U` beside the rows
        /// (`T1_sum_of_rows`, `T8_stored_row`). By hand: min x + z + 5 with x + z ≥ 1 over
        /// continuous columns in [0, 10] and y = 0.5, so d = (0.5, 0.5) and ρ = 5.5. The row is
        /// given 0.5·τ; the objective's constant 2·roundoff·5; and each column, whose terms 1
        /// (the cost) and 0.5 (the row's) leave 0.5, has 1 that cancelled: 2·roundoff·10 each.
        /// With whole columns the row x + z ≥ 1 cannot be missed, and what is left is the
        /// objective's: the cancelled part of each cost, 0.5, and the constant.
        @Test func theAllowanceCoversTheObjectiveRow() {
            let rows: [Row] = [([(0, 1), (1, 1)], 1, Self.inf)]
            let lp = Self.problem(c: [1, 1], c0: 5, xl: [0, 0], xu: [10, 10], rows: rows)
            let row = DualProofRow.fromCutoff(y: [0.5], reducedCosts: [], lp: lp)
            #expect(row?.columns == [0, 1] && row?.coefficients == [0.5, 0.5] && row?.constant == 5.5)
            let expected = 0.5 * Self.tau + 2 * Self.roundoff * 5 + 2 * (2 * Self.roundoff * 10)
            #expect(abs((row?.allowance ?? .nan) - expected) <= 1e-15, "\(row?.allowance ?? .nan), expected \(expected)")
            let cleaned = row?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 2)
            #expect(cleaned?.allowance == 0)
            #expect(
                abs((cleaned?.constant ?? .nan) - DualProofTests.relaxed(5.5 - expected)) <= 1e-14,
                "\(cleaned?.constant ?? .nan)")
            // It follows the tolerance it is asked for.
            let tight = DualProofRow.fromCutoff(y: [0.5], reducedCosts: [], lp: lp, feasibility: 1e-9)
            #expect(abs((tight?.allowance ?? .nan) - (expected - 0.5 * Self.tau + 0.5e-9)) <= 1e-15)

            let whole = Self.problem(c: [1, 1], c0: 5, xl: [0, 0], xu: [10, 10], integers: [0, 1], rows: rows)
            let exact = DualProofRow.fromCutoff(y: [0.5], reducedCosts: [], lp: whole)
            let objective = 2 * Self.roundoff * 5 + 2 * (0.5 * 2 * Self.roundoff * 10)
            #expect(abs((exact?.allowance ?? .nan) - objective) <= 1e-15, "\(exact?.allowance ?? .nan), expected \(objective)")
        }

        /// The defect the allowance is there for. min 3x + 3z + 5 with x + z ≥ 1 and y = 2: the
        /// row is x + z ≤ U − 7. The point (0.5 − 9.9e-8, 0.5) misses x + z ≥ 1 by less than τ,
        /// the rule admits it, and its value is U = 8 − 2.97e-7: the row is missed by 1.98e-7
        /// there, twice the tolerance, where the propagation gives a row one. The box is one the
        /// point lies outside of by 9.9e-8 in each column, within the columns' own room. Read
        /// without its allowance the row closes that box: it would cut off the best point there
        /// is. With the allowance, 2·τ for the row, the point is kept.
        @Test func aPointAtTheEdgeOfARowIsKeptAtItsOwnValue() {
            let rows: [Row] = [([(0, 1), (1, 1)], 1, Self.inf)]
            let lp = Self.problem(c: [3, 3], c0: 5, xl: [0, 0], xu: [10, 10], rows: rows)
            let x = [0.5 - 9.9e-8, 0.5]
            #expect(IncumbentRule.admits(x, on: lp, feasibility: Self.tau))
            let cutoff = lp.internalObjective(at: x)
            let box = Self.problem(c: [3, 3], c0: 5, xl: [0.5, 0.5 + 9.9e-8], xu: [10, 10], rows: rows)
            guard let raw = DualProofRow.fromCutoff(y: [2], reducedCosts: [], lp: lp) else {
                Issue.record("no row")
                return
            }
            #expect(raw.columns == [0, 1] && raw.coefficients == [1, 1] && raw.constant == 7)
            let row = raw.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 2)
            #expect(row != nil)
            if let row {
                let read = Self.read(row, at: cutoff)
                #expect(DualProofRepairTests.keeps(read, read.constant, x, on: box))
            }
            // The premise: without the allowance the point is lost.
            var bare = raw
            bare.allowance = 0
            if let row = bare.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 2) {
                let read = Self.read(row, at: cutoff)
                #expect(!DualProofRepairTests.keeps(read, read.constant, x, on: box))
            }
        }

        /// The same over 3,000 problems with a point at the edge of what the rule admits
        /// (`DualProofRepairTests.edge`: every row missed by all but a millionth of the rule's
        /// own number, every continuous column outside its bound by all but a millionth of its
        /// room), costs that cancel a part of each column of Aᵀy or add to it, and the cutoff
        /// at the point's own value, as the search computes it: the cleaned row, read at that
        /// cutoff, keeps the point. Read without its allowance it loses many of them.
        @Test func theCutoffRowKeepsEveryPointTheRuleAdmits() {
            var rng = SeededGenerator(seed: 79_301)
            var (seen, lost, lostWithout) = (0, 0, 0)
            for index in 0..<3_000 {
                let cancels = index % 2 == 0
                var size = 1.0
                for _ in 0..<rng.integer(in: 0...(cancels ? 6 : 10)) { size *= 10 }
                let edge = DualProofRepairTests.edge(&rng, size: size, cancels: cancels)
                // −d = Aᵀy − c keeps the sign of Aᵀy, which is how the point was placed.
                let share = [0, 0.5, 0.9, -1, -0.25][rng.integer(in: 0...4)]
                let p = Self.reducedCosts(of: edge.lp, y: edge.y).map { -$0 }
                let lp = CompiledLP(
                    a: edge.lp.a, c: p.map { share * $0 }, c0: rng.chance(0.5) ? 0 : size * rng.uniform(in: -1...1),
                    xl: edge.lp.xl, xu: edge.lp.xu, rl: edge.lp.rl, ru: edge.lp.ru, integerColumns: edge.lp.integerColumns)
                guard IncumbentRule.admits(edge.x, on: lp, feasibility: Self.tau) else { continue }
                let cutoff = lp.internalObjective(at: edge.x)
                guard let raw = DualProofRow.fromCutoff(y: edge.y, reducedCosts: [], lp: lp),
                    let row = raw.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
                else { continue }
                seen += 1
                let read = Self.read(row, at: cutoff)
                if !DualProofRepairTests.keeps(read, read.constant, edge.x, on: lp) { lost += 1 }
                var bare = raw
                bare.allowance = 0
                if let other = bare.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n) {
                    let read = Self.read(other, at: cutoff)
                    if !DualProofRepairTests.keeps(read, read.constant, edge.x, on: lp) { lostWithout += 1 }
                }
            }
            print("TRE-03.1|edge: \(seen) of 3000 seen, \(lost) lost, \(lostWithout) lost without the allowance")
            #expect(seen >= 2_000, "the premise: \(seen) of 3,000 points at the edge are admitted and have a row")
            #expect(lost == 0, "\(lost) of \(seen) points lost")
            #expect(lostWithout >= 100, "\(lostWithout) lost without the allowance")
        }

        // MARK: - TRE-03.2: the engine's duals after a node LP

        /// The least value of `Σ coefficients·x` of `row` over the box `lower ≤ x ≤ upper`.
        static func leastActivity(of row: DualProofRow, lower: [Double], upper: [Double]) -> Double {
            var total = 0.0
            for t in row.columns.indices {
                let a = row.coefficients[t]
                total += a * (a > 0 ? lower[Int(row.columns[t])] : upper[Int(row.columns[t])])
            }
            return total
        }

        /// Row TRE-03.2. On the knapsack and on ten models of the packing family every child of
        /// the root (one column fixed at 0 or at 1) is solved with a cutoff a millionth above
        /// the root's objective. After each node that ends `.cutoff` the dual simplex reports a
        /// pair that satisfies d = c − Aᵀy to 1e-9 on the node's problem, with the multipliers
        /// in the convention of the rows' sides: the row built from y alone proves the cutoff
        /// on the node's box, ρ + min d·x ≥ U − 1e-6. After an optimal node the same identity
        /// holds; after an infeasible one and before the first run there is no pair. An engine
        /// that does not say otherwise reports none.
        @Test func theSimplexReportsItsDualsAfterACutoff() async throws {
            let engine = Simplex(.dual)
            var (cutoffs, optima, infeasible) = (0, 0, 0)
            for (name, lp) in [("knapsack", NodePropagationTests.knapsack())]
                + (1...10).map({ ("packing \($0)", DualProofTests.packing($0)) })
            {
                var worker = engine.makeWorker(lp: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                #expect(engine.lastDuals(worker) == nil, "\(name): a pair before the first run")
                let root = try await engine.solveRoot(&worker, gate: &gate)
                guard case .optimal(let objective, _, _) = root.outcome else {
                    Issue.record("\(name): the root is not optimal")
                    continue
                }
                let cutoff = objective + 1e-6
                for j in 0..<lp.n {
                    for value in [0.0, 1.0] {
                        let changes = [DualProofTests.fix(Int32(j), value)]
                        let result = try await engine.solveNode(
                            &worker, changes: changes, parent: root.state, cutoff: cutoff, iterationLimit: 1_000,
                            gate: &gate)
                        let pair = engine.lastDuals(worker)
                        switch result.outcome {
                        case .cutoff: cutoffs += 1
                        case .optimal: optima += 1
                        default:
                            infeasible += 1
                            #expect(pair == nil, "\(name), x\(j) = \(value): a pair after \(result.outcome)")
                            continue
                        }
                        guard let pair else {
                            Issue.record("\(name), x\(j) = \(value): no pair after \(result.outcome)")
                            continue
                        }
                        #expect(pair.y.count == lp.m && pair.reducedCosts.count >= lp.n, "\(name)")
                        guard pair.y.count == lp.m, pair.reducedCosts.count >= lp.n else { continue }
                        let d = Self.reducedCosts(of: lp, y: pair.y)
                        let worst = (0..<lp.n).reduce(0.0) { max($0, abs(d[$1] - pair.reducedCosts[$1])) }
                        #expect(worst <= 1e-9, "\(name), x\(j) = \(value): d and c − Aᵀy differ by \(worst)")
                        guard case .cutoff = result.outcome else { continue }
                        let node = lp.applying(changes)
                        guard let row = DualProofRow.fromCutoff(y: pair.y, reducedCosts: pair.reducedCosts, lp: lp) else {
                            Issue.record("\(name), x\(j) = \(value): no row")
                            continue
                        }
                        let proven = row.constant + Self.leastActivity(of: row, lower: node.xl, upper: node.xu)
                        #expect(proven >= cutoff - 1e-6, "\(name), x\(j) = \(value): the pair proves \(proven), cutoff \(cutoff)")
                    }
                }
            }
            print("TRE-03.2|\(cutoffs) nodes cut off, \(optima) optimal, \(infeasible) with another end")
            #expect(cutoffs >= 20, "the premise: \(cutoffs) nodes ended at the cutoff")

            // After an infeasible node LP there is none: the node x = 1 of `cycle`.
            do {
                let lp = DualProofTests.cycle()
                var worker = engine.makeWorker(lp: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                let root = try await engine.solveRoot(&worker, gate: &gate)
                #expect(engine.lastDuals(worker) != nil, "cycle: no pair after the root")
                let result = try await engine.solveNode(
                    &worker, changes: DualProofTests.up, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                guard case .infeasible = result.outcome else {
                    Issue.record("the premise: \(result.outcome)")
                    return
                }
                #expect(engine.lastDuals(worker) == nil, "cycle: a pair after an infeasible node")
            }

            // An engine that leaves the default in place: no pair, after a node cut off too.
            let stub = NodePropagationTests.RecordingEngine()
            let lp = NodePropagationTests.knapsack()
            var worker = stub.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let root = try await stub.solveRoot(&worker, gate: &gate)
            let result = try await stub.solveNode(
                &worker, changes: [DualProofTests.fix(0, 0), DualProofTests.fix(1, 0)], parent: root.state, cutoff: -32,
                iterationLimit: 1_000, gate: &gate)
            guard case .cutoff = result.outcome else {
                Issue.record("the premise: \(result.outcome)")
                return
            }
            #expect(stub.lastDuals(worker) == nil)
            #expect(stub.inner.lastDuals(worker) != nil)
        }

        /// The twin of the test above that tells the pair of a node from the root's. Its cutoff
        /// lies 1e-6 above the root's value and it lets a pair prove 1e-6 less, so the root's own
        /// multipliers pass at every node (`ReviewTRE03Step2FindingTests`, finding 3). Here a pair
        /// may prove 1e-9 less than the cutoff: that of the node does, at every node cut off, and
        /// the root's does not at some.
        @Test func thePairAfterACutoffIsTheNodesAndNotTheRoots() async throws {
            let engine = Simplex(.dual)
            var (cutoffs, ofTheRoot) = (0, 0)
            for (name, lp) in [("knapsack", NodePropagationTests.knapsack())]
                + (1...10).map({ ("packing \($0)", DualProofTests.packing($0)) })
            {
                var worker = engine.makeWorker(lp: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                let root = try await engine.solveRoot(&worker, gate: &gate)
                guard case .optimal(let objective, _, _) = root.outcome, let first = engine.lastDuals(worker) else {
                    Issue.record("\(name): the root is not optimal")
                    continue
                }
                let cutoff = objective + 1e-6
                for (j, value) in (0..<lp.n).flatMap({ [($0, 0.0), ($0, 1.0)] }) {
                    let changes = [DualProofTests.fix(Int32(j), value)]
                    let result = try await engine.solveNode(
                        &worker, changes: changes, parent: root.state, cutoff: cutoff, iterationLimit: 1_000, gate: &gate)
                    guard case .cutoff = result.outcome, let own = engine.lastDuals(worker) else { continue }
                    cutoffs += 1
                    let node = lp.applying(changes)
                    func proven(_ y: [Double]) -> Double {
                        guard let row = DualProofRow.fromCutoff(y: y, reducedCosts: [], lp: lp) else { return -Self.inf }
                        return row.constant + Self.leastActivity(of: row, lower: node.xl, upper: node.xu)
                    }
                    #expect(proven(own.y) >= cutoff - 1e-9, "\(name), x\(j) = \(value): \(proven(own.y)), cutoff \(cutoff)")
                    if proven(first.y) >= cutoff - 1e-9 { ofTheRoot += 1 }
                }
            }
            print("TRE-03.2|\(cutoffs) nodes cut off, the root's pair proves the cutoff at \(ofTheRoot)")
            #expect(cutoffs >= 20 && ofTheRoot < cutoffs, "\(ofTheRoot) of \(cutoffs)")
        }

        /// `InteriorPoint` solves its nodes with a dual simplex engine and hands out what that
        /// engine has, the ray and the pair: its searches keep rows of both kinds, and end with
        /// the optimum of the enumeration.
        @Test func searchesOnTheInteriorPointKeepRowsOfBothKinds() async throws {
            var (rays, cutoffs) = (0, 0)
            for (name, lp) in (1...10).map({ ("packing \($0)", DualProofTests.packing($0)) })
                + (1...6).map({ ("cycles \($0)", DualProofTests.cycles($0)) })
            {
                let optimum = IntegerEnumeration.optimum(of: lp)?.objective ?? Self.inf
                for options in DualProofTests.withProofs {
                    let summary = try await DualProofTests.searched(lp, engine: InteriorPoint(), options: options).summary
                    let found = summary.incumbent.objective
                    #expect(DualProofTests.ended(summary), "\(name): \(summary.closeReason)")
                    #expect(found == optimum || abs(found - optimum) <= 1e-9, "\(name): \(found), enumeration \(optimum)")
                    cutoffs += summary.cutoffProofsAdded
                    rays += summary.proofsAdded - summary.cutoffProofsAdded
                }
            }
            print("TRE-03.2|interior point, 32 searches: \(rays) rows of rays, \(cutoffs) that read the cutoff")
            #expect(rays > 0 && cutoffs > 0, "\(rays), \(cutoffs)")
        }

        // MARK: - TRE-03.3: a node closed by its bound feeds the pool

        /// The dual simplex as node engine without the cutoff: every node LP is solved to its
        /// end, so a node above the cutoff ends `.optimal`, and the engine reports no duals of
        /// its own (the default of `lastDuals`).
        struct NoCutoffEngine: NodeLPStrategy {
            typealias State = Basis
            typealias Worker = SimplexEngine

            let inner = Simplex(.dual)

            func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
                try await inner.solve(problem, context: context)
            }

            func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
                inner.makeWorker(lp: lp, context: context)
            }

            func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
                try await inner.solveRoot(&w, gate: &gate)
            }

            func solveNode(
                _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
                gate: inout WorkGate
            ) async throws -> NodeLPResult<Basis> {
                try await inner.solveNode(
                    &w, changes: changes, parent: parent, cutoff: nil, iterationLimit: iterationLimit, gate: &gate)
            }

            func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
                inner.rootAnalysis(result, worker: worker)
            }
        }

        /// The knapsack with its optimum, −31, as the incumbent, and one node processed by a
        /// worker: the node's expansion, the tree's pool and summary, and the cutoff.
        static func afterOneNode<Engine: NodeLPStrategy>(
            _ changes: [BoundChange], id: Int, engine: Engine, options: SearchOptions
        ) async throws -> (expansion: Expansion<Engine.State>, pool: DualProofPool, summary: TreeSummary, cutoff: Double) {
            let lp = NodePropagationTests.knapsack()
            let rig = try await NodePropagationTests.rig(lp, engine: engine, options: options)
            _ = await rig.tree.offerIncumbent(
                objective: -31, x: NodePropagationTests.knapsackOptimum, node: 0, source: "test", reportedObjective: -31)
            var worker = engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let node = Node<Engine.State>(
                id: id, changes: changes, bound: -inf, depth: 1, estimate: 0, parentState: nil, branch: nil, attempt: 0)
            let expansion = try await rig.search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
            return (expansion, await rig.tree.proofs(ifNewerThan: -1) ?? DualProofPool(), await rig.tree.summary(),
                rig.search.currentCutoff())
        }

        /// What one node closed by its bound is expected to leave: one row that reads the
        /// cutoff, found at node 7, which at the cutoff has no point in the node's box.
        static func expectOneCutoffRow(
            _ name: String, _ pool: DualProofPool, _ summary: TreeSummary, cutoff: Double, node: CompiledLP
        ) {
            #expect(pool.rows.count == 1 && pool.rows.first?.usesCutoff == true, "\(name): \(pool.rows)")
            #expect(pool.rows.first?.lastActive == 7, "\(name)")
            #expect(summary.proofsAdded == 1 && summary.cutoffProofsAdded == 1, "\(name): \(summary.proofsAdded), \(summary.cutoffProofsAdded)")
            #expect(cutoff < -31 && cutoff > -31.01, "\(name): \(cutoff)")
            guard let row = pool.rows.first else { return }
            #expect(row.allowance == 0, "\(name): not cleaned")
            #expect(row.excludes(lower: node.xl, upper: node.xu, cutoff: cutoff), "\(name): \(row)")
            // On the box of the whole problem it excludes nothing: it is no row that closes the root.
            let lp = NodePropagationTests.knapsack()
            #expect(!row.excludes(lower: lp.xl, upper: lp.xu, cutoff: cutoff), "\(name)")
            // It holds at the optimum read at the optimum's value, and at any cutoff above.
            let read = Self.read(row, at: -31)
            #expect(read.activity(at: NodePropagationTests.knapsackOptimum) >= read.constant, "\(name): \(row)")
        }

        /// Row TRE-03.3. The node of the knapsack without its first three large items has the
        /// LP value −24, above the cutoff of the incumbent −31. With `dualProofs` it leaves one
        /// row in the pool: from the engine's duals when its LP stops at the cutoff (`.cutoff`),
        /// and from the reduced costs of the result when the LP is solved to its end
        /// (`.optimal` at or above the cutoff; an engine without the cutoff and without duals
        /// of its own). Without the option, alone or beside `nodePropagation`, nothing is kept.
        /// In whole searches with an early incumbent `proofsAdded` includes such rows.
        @Test func aNodeAboveTheCutoffFeedsThePool() async throws {
            let changes = [DualProofTests.fix(0, 0), DualProofTests.fix(1, 0), DualProofTests.fix(2, 0)]
            let node = NodePropagationTests.knapsack().applying(changes)
            for options in DualProofTests.withProofs {
                let name = options.nodePropagation ? "both" : "dualProofs alone"
                let cut = try await Self.afterOneNode(changes, id: 7, engine: Simplex(.dual), options: options)
                #expect(cut.expansion.children.isEmpty, "\(name)")
                Self.expectOneCutoffRow("\(name), .cutoff", cut.pool, cut.summary, cutoff: cut.cutoff, node: node)
                let solved = try await Self.afterOneNode(changes, id: 7, engine: NoCutoffEngine(), options: options)
                #expect(solved.expansion.children.isEmpty, "\(name)")
                Self.expectOneCutoffRow("\(name), .optimal", solved.pool, solved.summary, cutoff: solved.cutoff, node: node)
            }
            for options in [SearchOptions.none, SearchOptions(nodePropagation: true)] {
                let off = try await Self.afterOneNode(changes, id: 7, engine: Simplex(.dual), options: options)
                #expect(off.pool.rows.isEmpty && off.pool.version == 0 && off.summary.proofsAdded == 0)
                #expect(off.summary.cutoffProofsAdded == 0)
            }

            // Whole searches: the knapsack and ten packing models, with `dualProofs` alone.
            var (withCutoff, all) = (0, 0)
            for (name, lp) in [("knapsack", NodePropagationTests.knapsack())]
                + (1...10).map({ ("packing \($0)", DualProofTests.packing($0)) })
            {
                let searched = try await DualProofTests.searched(lp, engine: Simplex(.dual), options: SearchOptions(dualProofs: true))
                #expect(DualProofTests.ended(searched.summary), "\(name): \(searched.summary.closeReason)")
                let optimum = name == "knapsack" ? -31 : IntegerEnumeration.optimum(of: lp)?.objective ?? .nan
                #expect(abs(searched.summary.incumbent.objective - optimum) <= 1e-9, "\(name): \(searched.summary.incumbent.objective), \(optimum)")
                let reading = searched.pool.rows.filter(\.usesCutoff).count
                #expect(reading == searched.summary.cutoffProofsAdded, "\(name): \(reading) in the pool, \(searched.summary.cutoffProofsAdded) counted")
                #expect(searched.summary.proofsAdded >= searched.summary.cutoffProofsAdded, "\(name)")
                withCutoff += searched.summary.cutoffProofsAdded
                all += searched.summary.proofsAdded
            }
            print("TRE-03.3|11 searches: \(all) rows added, \(withCutoff) of them read the cutoff")
            #expect(withCutoff > 0, "\(withCutoff) of \(all) rows read the cutoff")
        }

        /// Row TRE-03.3, "a row that would not have closed its own node is not added"
        /// (`R6c_kept_rule`, `R4g_cleaned_row_may_not_close`). min 2x + z with x + z ≥ 1.5 over
        /// whole columns in [0, 3] and y = 1: the row is x ≤ U − 1.5. At the node x ≥ 1 it has
        /// no point when U < 2.5. It is kept at U = 2 and not at U = 3; not at U = 2.5 − 1e-12
        /// either, where the row has no point and the cleaned row, 2.5e-9 weaker, has one; and
        /// not without a cutoff or without multipliers.
        @Test func aRowThatWouldNotCloseItsNodeIsNotAdded() async throws {
            let lp = NodePropagationTests.problem(
                c: [2, 1], xl: [0, 0], xu: [3, 3], integers: [0, 1], rows: [([(0, 1), (1, 1)], 1.5, Self.inf)])
            let node = [BoundChange(column: 0, lower: 1, upper: 3)]
            for (cutoff, kept) in [(3.0, false), (2.5 - 1e-12, false), (Self.inf, false), (2.0, true)] {
                let rig = try await NodePropagationTests.rig(lp, options: SearchOptions(dualProofs: true))
                await rig.search.keepCutoffProof(y: [1], reducedCosts: [1, 0], node: 3, changes: node, cutoff: cutoff)
                let pool = await rig.tree.proofs(ifNewerThan: -1) ?? DualProofPool()
                #expect(pool.rows.count == (kept ? 1 : 0), "cutoff \(cutoff): \(pool.rows)")
                guard kept, let row = pool.rows.first else { continue }
                #expect(row.usesCutoff && row.lastActive == 3 && row.columns == [0] && row.coefficients == [1], "\(row)")
                #expect(row.constant < 1.5 && row.constant > 1.5 - 1e-8, "\(row.constant)")
            }
            let rig = try await NodePropagationTests.rig(lp, options: SearchOptions(dualProofs: true))
            await rig.search.keepCutoffProof(y: nil, reducedCosts: [1, 0], node: 3, changes: node, cutoff: 2)
            await rig.search.keepCutoffProof(y: [1, 1], reducedCosts: [1, 0], node: 3, changes: node, cutoff: 2)
            #expect(await rig.tree.proofs(ifNewerThan: 0) == nil)
            #expect(await rig.tree.summary().proofsAdded == 0)
        }

        /// A row that reads the cutoff is not the row of its multiples: x ≤ U − 1 times two is
        /// 2x ≤ 2U − 2, and 2x ≤ U − 2 is another row. The pool takes both, and refuses the
        /// same row twice. For rows that do not read the cutoff a multiple is the same row, as
        /// before.
        @Test func aCutoffRowTimesTwoIsAnotherRow() {
            let row = DualProofRow(columns: [0], coefficients: [1], constant: 1, usesCutoff: true, lastActive: 0)
            let twice = DualProofRow(columns: [0], coefficients: [2], constant: 2, usesCutoff: true, lastActive: 0)
            #expect(!DualProofPool.equal(row, twice))
            #expect(DualProofPool.equal(row, row) && DualProofPool.equal(twice, twice))
            var near = row
            near.constant = 1 + 1e-12
            #expect(DualProofPool.equal(row, near))
            var pool = DualProofPool()
            #expect(pool.add(row, node: 1) && pool.add(twice, node: 2) && !pool.add(near, node: 3))
            #expect(pool.rows.count == 2)
            #expect(DualProofPool.equal(DualProofTests.row([1], atLeast: 1), DualProofTests.row([2], atLeast: 2)))
        }

        // MARK: - TRE-03.4: a cutoff row is read at the cutoff of the moment

        /// min x + z over whole columns in [0, 10], with a row that binds nothing.
        static func twoColumns() -> CompiledLP {
            NodePropagationTests.problem(
                c: [1, 1], xl: [0, 0], xu: [10, 10], integers: [0, 1], rows: [([(0, 1), (1, 1)], 0, inf)])
        }

        /// The row of the multipliers 0 on `twoColumns`: x + z ≤ U.
        static let objectiveRow = DualProofRow(
            columns: [0, 1], coefficients: [1, 1], constant: 0, usesCutoff: true, lastActive: 0)

        /// The node x ≥ 6, z ≥ 5, on which x + z is 11 or more.
        static let eleven = [BoundChange(column: 0, lower: 6, upper: 10), BoundChange(column: 1, lower: 5, upper: 10)]

        /// Row TRE-03.4. One row, x + z ≤ U, and one node, on which x + z ≥ 11. Without an
        /// incumbent the row is skipped: nothing is read, tightened or marked. With the
        /// incumbent 12.0013 the cutoff is 12.0001: the node stays open, and with
        /// `nodePropagation` its bounds are handed back tightened to x ≤ 7 and z ≤ 6, which is
        /// when the node has the cutoff to hand over (`R4e_tighten`). With the incumbent 10.001
        /// the cutoff is below 10 and the same row closes the node before any LP; the node
        /// hands over that cutoff and not +∞ (`R4e_close`), the row is marked as of use, and the
        /// tree counts the node. A node the row has points in stays open.
        @Test func theCutoffRowTightensWithTheIncumbent() async throws {
            for options in DualProofTests.withProofs {
                let name = options.nodePropagation ? "both" : "dualProofs alone"
                let rig = try await NodePropagationTests.rig(Self.twoColumns(), options: options)
                #expect(await rig.tree.addProof(Self.objectiveRow, node: 0))
                var scratch = WorkerScratch()

                #expect(rig.search.currentCutoff() == Self.inf, "\(name)")
                var open = await rig.search.propagateNode(Self.eleven, node: 3, scratch: &scratch)
                #expect(open != nil && open?.integer.isEmpty == true && open?.continuous.isEmpty == true, "\(name)")
                #expect(await rig.tree.proofs(ifNewerThan: -1)?.rows.first?.lastActive == 0, "\(name): marked without a cutoff")
                #expect(scratch.proofCutoff == Self.inf, "\(name)")

                _ = await rig.tree.offerIncumbent(
                    objective: 12.0013, x: [6, 6.0013], node: 0, source: "test", reportedObjective: 12.0013)
                let twelve = rig.search.currentCutoff()
                #expect(twelve > 12 && twelve < 12.001, "\(name): \(twelve)")
                open = await rig.search.propagateNode(Self.eleven, node: 4, scratch: &scratch)
                #expect(open != nil, "\(name): closed at the cutoff \(twelve)")
                #expect(await rig.tree.proofs(ifNewerThan: -1)?.rows.first?.lastActive == 4, "\(name): the row moved bounds at node 4")
                if options.nodePropagation {
                    #expect(
                        open?.integer == [BoundChange(column: 0, lower: 6, upper: 7), BoundChange(column: 1, lower: 5, upper: 6)],
                        "\(name): \(String(describing: open))")
                    #expect(scratch.proofCutoff == twelve, "\(name): \(scratch.proofCutoff)")
                } else {
                    // Nothing is handed back, so there is nothing to hand over.
                    #expect(open?.integer.isEmpty == true && scratch.proofCutoff == Self.inf, "\(name)")
                }

                _ = await rig.tree.offerIncumbent(
                    objective: 10.001, x: [5, 5.001], node: 0, source: "test", reportedObjective: 10.001)
                let ten = rig.search.currentCutoff()
                #expect(ten > 9.99 && ten < 10, "\(name): \(ten)")
                scratch.proofCutoff = Self.inf
                let closed = await rig.search.propagateNode(Self.eleven, node: 5, scratch: &scratch)
                #expect(closed == nil, "\(name): open at the cutoff \(ten)")
                #expect(scratch.proofCutoff == ten, "\(name): \(scratch.proofCutoff)")
                #expect(await rig.tree.proofs(ifNewerThan: -1)?.rows.first?.lastActive == 5, "\(name)")
                let inside = [BoundChange(column: 0, lower: 2, upper: 10), BoundChange(column: 1, lower: 3, upper: 10)]
                #expect(await rig.search.propagateNode(inside, node: 6, scratch: &scratch) != nil, "\(name)")

                // The same through a worker: no LP, and the cutoff handed over.
                var worker = rig.search.engine.makeWorker(lp: rig.lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                let expansion = try await rig.search.process(
                    NodePropagationTests.node(Self.eleven, id: 8), worker: &worker, gate: &gate, scratch: &scratch)
                #expect(expansion.closedByPropagation && expansion.children.isEmpty && expansion.iterations == 0, "\(name)")
                #expect(expansion.pruned == ten, "\(name): \(expansion.pruned)")
                #expect(worker.hotStarts + worker.coldStarts == 0, "\(name): an LP was started")
                let summary = await rig.tree.summary()
                #expect(summary.nodesClosedByCutoffProofs == 2, "\(name): \(summary.nodesClosedByCutoffProofs)")
            }

            // Under an objective step a part closed at the cutoff holds no better whole value, and hands over nothing.
            let rig = try await NodePropagationTests.rig(
                Self.twoColumns(), options: SearchOptions(dualProofs: true), objectiveStep: 1)
            #expect(await rig.tree.addProof(Self.objectiveRow, node: 0))
            _ = await rig.tree.offerIncumbent(objective: 10, x: [5, 5], node: 0, source: "test", reportedObjective: 10)
            #expect(rig.search.currentCutoff() > 9 && rig.search.currentCutoff() < 9.001)
            var worker = rig.search.engine.makeWorker(lp: rig.lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let expansion = try await rig.search.process(
                NodePropagationTests.node(Self.eleven, id: 8), worker: &worker, gate: &gate, scratch: &scratch)
            #expect(expansion.closedByPropagation && expansion.pruned == Self.inf, "\(expansion.pruned)")
        }

        /// Whole searches in which the pool's cutoff rows are read at the nodes: the knapsack,
        /// ten models of the packing family and six of the family `model`, with `dualProofs`
        /// alone and beside `nodePropagation`. Each ends with the optimum of the enumeration.
        @Test func searchesThatReadCutoffRowsReachTheOptimum() async throws {
            for options in DualProofTests.withProofs {
                let name = options.nodePropagation ? "both" : "dualProofs alone"
                var (added, closed, nodes) = (0, 0, 0)
                for (model, lp) in [("knapsack", NodePropagationTests.knapsack())]
                    + (1...10).map({ ("packing \($0)", DualProofTests.packing($0)) })
                    + (1...6).map({ ("model \($0)", DualProofTests.model($0)) })
                {
                    let searched = try await DualProofTests.searched(lp, engine: Simplex(.dual), options: options)
                    #expect(DualProofTests.ended(searched.summary), "\(name), \(model): \(searched.summary.closeReason)")
                    let optimum = model == "knapsack" ? -31 : IntegerEnumeration.optimum(of: lp)?.objective ?? .nan
                    #expect(
                        abs(searched.summary.incumbent.objective - optimum) <= 1e-9,
                        "\(name), \(model): \(searched.summary.incumbent.objective), enumeration \(optimum)")
                    added += searched.summary.cutoffProofsAdded
                    closed += searched.summary.nodesClosedByCutoffProofs
                    nodes += searched.summary.nodesProcessed
                }
                print("TRE-03.4|\(name): 17 searches, \(nodes) nodes, \(added) cutoff rows, \(closed) nodes closed with one")
            }
        }

        // MARK: - TRE-03.5: ageing, and the order of the rows in a deterministic search

        /// A row x_j ≥ 1 that does not read the cutoff, on column `column`.
        static func unit(_ column: Int32) -> DualProofRow {
            DualProofRow(columns: [column], coefficients: [1], constant: 1, usesCutoff: false, lastActive: 0)
        }

        static func tree(deterministic: Bool) -> SearchTree<Basis> {
            SearchTree<Basis>(
                columns: 8, selection: .bestBound, deterministic: deterministic, gap: Gap(), nodeLimit: nil,
                memoryBudget: .max, objectiveStep: 0, started: Deadline.now, lower: [Double](repeating: 0, count: 8),
                upper: [Double](repeating: 10, count: 8))
        }

        static let draft = NodeDraft<Basis>(changes: [], bound: -inf, depth: 1, estimate: 0)
        static let root = Node<Basis>(
            id: 0, changes: [], bound: -inf, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)

        /// Row TRE-03.5. `age(now:)` removes the rows with `now − lastActive ≥ idleLimit` (500)
        /// and no other: a row found at node 10 stays at node 509 and leaves at node 510, a row
        /// that was of use at node 400 stays. The rows that stay keep their order and their
        /// ids; the version rises once for an ageing that removed a row and not otherwise, and
        /// a row taken afterwards has an id no row had.
        @Test func idleRowsLeaveThePool() {
            var pool = DualProofPool()
            #expect(pool.add(Self.unit(0), node: 10) && pool.add(Self.unit(1), node: 20) && pool.add(Self.unit(2), node: 30))
            let ids = pool.ids
            pool.markActive(ids: [ids[1]], node: 400)
            pool.age(now: 509)
            #expect(pool.rows.count == 3 && pool.version == 3 && pool.ids == ids)
            pool.age(now: 510)
            #expect(pool.rows.map(\.columns) == [[1], [2]] && pool.rows.map(\.lastActive) == [400, 30], "\(pool.rows)")
            #expect(pool.ids == [ids[1], ids[2]] && pool.version == 4)
            pool.age(now: 529)
            #expect(pool.rows.count == 2 && pool.version == 4)
            pool.age(now: 530)
            #expect(pool.rows.map(\.columns) == [[1]] && pool.ids == [ids[1]] && pool.version == 5, "\(pool.rows)")
            // The active row stays as long as it is of use, and a mark still finds it by its id.
            pool.markActive(ids: [ids[1]], node: 880)
            pool.age(now: 1_300)
            #expect(pool.rows.map(\.lastActive) == [880])
            let taken = pool.add(Self.unit(0), node: 1_301)
            #expect(taken)
            #expect(pool.ids == [ids[1], 6] && pool.version == 6, "\(pool.ids)")
            pool.age(now: 2_000)
            #expect(pool.rows.isEmpty && pool.ids.isEmpty && pool.version == 7)
            pool.age(now: 3_000)
            #expect(pool.version == 7)
        }

        /// Row TRE-03.5: the tree ages its pool at every 100th node it hands out, with that
        /// node's id. A chain of 650 nodes, node k the k-th handed out. The row found at node
        /// 50 is idle for 500 nodes from node 550 on: it is still in the pool at node 599 and
        /// gone at node 600. The row that is of use at every node stays.
        @Test func theTreeAgesItsPoolAtEveryHundredthNode() async {
            for deterministic in [true, false] {
                let tree = Self.tree(deterministic: deterministic)
                #expect(await tree.addProof(Self.unit(0), node: 50))
                #expect(await tree.addProof(Self.unit(1), node: 0))
                let busy = await tree.proofs(ifNewerThan: -1)?.ids.last ?? -1
                var node = await tree.begin(root: Self.root, children: [Self.draft], iterations: 0)
                for count in 1...650 {
                    if node == nil { node = await tree.next() }
                    guard let current = node else {
                        Issue.record("no node \(count)")
                        break
                    }
                    #expect(current.id == count, "\(current.id) is node \(count)")
                    await tree.markProofsActive(ids: [busy], node: current.id)
                    let pool = await tree.proofs(ifNewerThan: -1)
                    if count == 599 { #expect(pool?.rows.count == 2 && pool?.version == 2, "deterministic \(deterministic), node 599: \(String(describing: pool?.rows))") }
                    if count == 600 || count == 650 {
                        #expect(pool?.rows.map(\.columns) == [[1]] && pool?.version == 3, "deterministic \(deterministic), node \(count): \(String(describing: pool?.rows))")
                    }
                    node = await tree.finish(current, children: [Self.draft], iterations: 0)
                }
            }
        }

        /// Row TRE-03.5, "in deterministic mode `addProof` is applied in node order, when
        /// nodes finish". A row offered for a node the tree has handed out waits: the pool, its
        /// version and the counter are as they were until that node is finished, and then the
        /// node's rows enter in the order they were offered. With two nodes out, the rows of
        /// the node that finishes first enter first, whichever was offered first. A row for a
        /// node that is not out (the root, a test) enters at once; the rows of a node that is
        /// handed back unfinished are dropped. A tree that is not deterministic takes every
        /// row at once.
        @Test func inADeterministicSearchARowEntersThePoolWhenItsNodeFinishes() async {
            let tree = Self.tree(deterministic: true)
            var first = await tree.begin(root: Self.root, children: [Self.draft], iterations: 0)
            if first == nil { first = await tree.next() }
            guard let one = first else {
                Issue.record("no node")
                return
            }
            #expect(await tree.addProof(Self.unit(0), node: one.id))
            #expect(await tree.proofs(ifNewerThan: 0) == nil, "the row of a node that is out is in the pool")
            #expect(await tree.summary().proofsAdded == 0)
            #expect(await tree.addProof(Self.unit(1), node: 77))
            #expect(await tree.proofs(ifNewerThan: -1)?.rows.map(\.columns) == [[1]])
            var second = await tree.finish(one, children: [Self.draft, Self.draft], iterations: 0)
            #expect(await tree.proofs(ifNewerThan: -1)?.rows.map(\.columns) == [[1], [0]])
            #expect(await tree.proofs(ifNewerThan: -1)?.rows.map(\.lastActive) == [77, one.id])
            #expect(await tree.summary().proofsAdded == 2)

            if second == nil { second = await tree.next() }
            guard let two = second, let three = await tree.next() else {
                Issue.record("no two nodes out")
                return
            }
            #expect(await tree.addProof(Self.unit(2), node: three.id))
            #expect(await tree.addProof(Self.unit(3), node: two.id))
            #expect(await tree.addProof(Self.unit(4), node: two.id))
            #expect(await tree.proofs(ifNewerThan: -1)?.rows.count == 2)
            _ = await tree.finish(two, children: [], iterations: 0)
            #expect(await tree.proofs(ifNewerThan: -1)?.rows.map(\.columns) == [[1], [0], [3], [4]])
            await tree.abandon(three)
            #expect(await tree.proofs(ifNewerThan: -1)?.rows.map(\.columns) == [[1], [0], [3], [4]])
            #expect(await tree.summary().proofsAdded == 4)
            // The node comes back and is finished: its row of the first time is not there.
            if let again = await tree.next() {
                #expect(again.id == three.id)
                _ = await tree.finish(again, children: [], iterations: 0)
                #expect(await tree.proofs(ifNewerThan: -1)?.rows.count == 4)
            }

            let free = Self.tree(deterministic: false)
            var out = await free.begin(root: Self.root, children: [Self.draft], iterations: 0)
            if out == nil { out = await free.next() }
            guard let node = out else {
                Issue.record("no node")
                return
            }
            #expect(await free.addProof(Self.unit(0), node: node.id))
            #expect(await free.proofs(ifNewerThan: -1)?.rows.map(\.columns) == [[0]])
        }

        /// One search of `lp` on the rig, as the numbers that have to agree.
        static func run(_ lp: CompiledLP, _ options: SearchOptions) async throws -> String {
            let searched = try await DualProofTests.searched(lp, engine: Simplex(.dual), options: options)
            let s = searched.summary
            return "\(s.closeReason) \(s.incumbent.objective.bitPattern) \(s.provenBound.bitPattern) \(s.nodesProcessed) "
                + "\(s.lpIterations) \(s.nodesClosedByPropagation) \(s.proofsAdded) \(s.cutoffProofsAdded) "
                + "\(searched.pool.ids) \(searched.pool.rows.map(\.lastActive))"
        }

        /// The marks of a node wait with its rows. In a deterministic tree a mark changes nothing
        /// before its node is finished; then it comes before the node's own rows, and one of a
        /// node that is handed back is dropped. A tree that is not deterministic marks at once.
        @Test func theMarksOfANodeThatIsOutWaitForItsEnd() async {
            for deterministic in [true, false] {
                let tree = Self.tree(deterministic: deterministic)
                #expect(await tree.addProof(Self.unit(0), node: 0))
                let ids = await tree.proofPool.ids
                var out = await tree.begin(root: Self.root, children: [Self.draft, Self.draft], iterations: 0)
                if out == nil { out = await tree.next() }
                guard let first = out, let second = await tree.next() else {
                    Issue.record("no two nodes out")
                    return
                }
                func marks() async -> [Int] { await tree.proofPool.rows.map(\.lastActive) }
                await tree.markProofsActive(ids: ids, node: first.id)
                #expect(await tree.addProof(Self.unit(1), node: first.id))
                #expect(await marks() == (deterministic ? [0] : [first.id, first.id]), "deterministic \(deterministic)")
                _ = await tree.finish(first, children: [], iterations: 0)
                #expect(await marks() == [first.id, first.id], "deterministic \(deterministic)")
                #expect(await tree.proofPool.uses == [2, 2], "two nodes were handed out")
                await tree.markProofsActive(ids: ids, node: second.id)
                await tree.abandon(second)
                #expect(await marks() == [deterministic ? first.id : second.id, first.id], "deterministic \(deterministic)")
            }
        }

        /// A full pool lets the row go that is idle longest in nodes handed out, whatever their
        /// ids are. Node 2 is handed out first and all rows but the last are of use at it; the last
        /// one is of use at node 1, which comes after it. The next row takes the place of a row
        /// idle since node 2.
        @Test func aFullPoolLetsTheRowGoThatIsIdleLongestInNodesHandedOut() async {
            let capacity = BranchAndBoundConstants.dualProofPoolCapacity
            func row(_ k: Int) -> DualProofRow {
                DualProofRow(columns: [0, 1], coefficients: [1, Double(k)], constant: 1, usesCutoff: false, lastActive: 0)
            }
            let tree = Self.tree(deterministic: false)
            for k in 1...capacity { await tree.addProof(row(k), node: 0) }
            let ids = await tree.proofPool.ids
            #expect(ids.count == capacity)
            let children = [5.0, 0].map { NodeDraft<Basis>(changes: [], bound: $0, depth: 1, estimate: 0) }
            _ = await tree.begin(root: Self.root, children: children, iterations: 0)
            guard let early = await tree.next() else { return }
            await tree.markProofsActive(ids: Array(ids.dropLast()), node: early.id)
            guard let late = await tree.next() else { return }
            await tree.markProofsActive(ids: Array(ids.suffix(1)), node: late.id)
            #expect(early.id == 2 && late.id == 1, "the premise: \(early.id), \(late.id)")
            #expect(await tree.addProof(row(capacity + 1), node: late.id))
            let held = await tree.proofPool.rows.map { $0.coefficients[1] }
            #expect(held.last == Double(capacity), "the row of use at the last node left")
            #expect(held.first == Double(capacity + 1) && held.count == capacity)
        }

        /// The models of the next test, each with the settings and the number of its runs: six
        /// small ones, and one whose search hands out so many nodes that rows leave its pool. That
        /// one runs with both options at once, which gives it the most rows, and twice.
        static let repeated: [(String, CompiledLP, [SearchOptions], Int)] = {
            let all = DualProofTests.withProofs
            var models: [(String, CompiledLP, [SearchOptions], Int)] = [("knapsack", NodePropagationTests.knapsack(), all, 20)]
            for seed in [3, 7] { models.append(("packing \(seed)", DualProofTests.packing(seed), all, 20)) }
            for seed in [2, 5] { models.append(("model \(seed)", DualProofTests.model(seed), all, 20)) }
            models.append(("cycles 4", DualProofTests.cycles(4), all, 20))
            let both = SearchOptions(nodePropagation: true, dualProofs: true)
            models.append(("22 binaries", ReviewTRE03Step5.knapsacks(2, n: 22, m: 8), [both], 2))
            return models
        }()

        /// Row TRE-03.5. Twenty deterministic runs with both options, two of the longest model,
        /// agree on the status, the objective, the nodes and `proofsAdded` (and on the bound, the
        /// LP iterations, the rows' ids and marks), on the rig and through `BranchAndBound`; a run
        /// with two threads reaches the same optimum. Seven models, among them ones whose pools
        /// hold rows of both kinds, and one whose pool is aged
        /// (`theModelsOfTheDeterminismTestReachAnAgeing`).
        @Test func deterministicRunsWithDualProofsAreIdentical() async throws {
            typealias R = ReviewTRE02Step7
            var added = 0
            for (name, lp, settings, runs) in Self.repeated {
                for options in settings {
                    let setting = options.nodePropagation ? "both" : "dualProofs alone"
                    let reference = try await Self.run(lp, options)
                    let solved = try await R.solve(lp, options)
                    let line = "\(solved.status) \(String(describing: solved.objectiveValue?.bitPattern)) \(solved.nodesProcessed) \(solved.lpIterations)"
                    var differing = 0
                    for _ in 1..<runs {
                        if try await Self.run(lp, options) != reference { differing += 1 }
                        let again = try await R.solve(lp, options)
                        if "\(again.status) \(String(describing: again.objectiveValue?.bitPattern)) \(again.nodesProcessed) \(again.lpIterations)" != line {
                            differing += 1
                        }
                    }
                    #expect(differing == 0, "\(name), \(setting): \(differing) runs differ from \(reference) | \(line)")
                    let searched = try await DualProofTests.searched(lp, engine: Simplex(.dual), options: options)
                    added += searched.summary.proofsAdded
                    let threaded = try await R.solve(lp, options, deterministic: false, threads: 2)
                    #expect("\(threaded.status)" == "\(solved.status)", "\(name), \(setting): \(threaded.status)")
                    #expect(
                        abs((threaded.objectiveValue ?? .nan) - (solved.objectiveValue ?? .nan)) <= 1e-9,
                        "\(name), \(setting): two threads \(String(describing: threaded.objectiveValue)), one \(String(describing: solved.objectiveValue))")
                }
            }
            #expect(added > 0, "the premise: \(added) rows in the pools")
        }

        /// A deterministic search of `lp` with one worker, node by node. `left`: for each row that
        /// left the pool, how many nodes had been handed out since it was last of use; `stayed`:
        /// the most of them for a row that was still there. A use is seen by the row's mark once
        /// its node is finished.
        static func stepped(
            _ lp: CompiledLP, _ options: SearchOptions
        ) async throws -> (summary: TreeSummary, left: [Int], stayed: Int) {
            let rig = try await ReviewTRE03Step4.rig(lp, options: options, gap: Gap())
            guard case .optimal(let objective, let x, let d) = rig.root.outcome else { throw NodePropagationTests.RootNotOptimal() }
            let bound = rig.root.dualBound.map { min(objective, $0) } ?? objective
            let root = Node<Basis>(
                id: 0, changes: [], bound: bound, depth: 0, estimate: objective, parentState: nil, branch: nil, attempt: 0)
            var worker = rig.search.engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let first = try await rig.search.expand(
                node: root, changes: [], objective: objective, bound: bound, x: Array(x.prefix(lp.n)),
                reducedCosts: Array(d.prefix(lp.n)), state: rig.root.state, worker: &worker, gate: &gate, scratch: &scratch)
            var next = await rig.tree.begin(root: root, children: first.children, iterations: first.iterations, pruned: first.pruned)
            var handed = 0
            var left: [Int] = []
            var stayed = 0
            var lastUse: [Int: Int] = [:]
            while true {
                if next == nil { next = await rig.tree.next() }
                guard let node = next else { break }
                handed += 1
                let held = await rig.tree.proofPool.ids
                for (id, use) in lastUse where !held.contains(id) {
                    left.append(handed - use)
                    lastUse[id] = nil
                }
                for use in lastUse.values { stayed = max(stayed, handed - use) }
                let expansion = try await rig.search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
                next = await rig.tree.finish(
                    node, children: expansion.children, iterations: expansion.iterations, pruned: expansion.pruned,
                    closedByPropagation: expansion.closedByPropagation)
                let pool = await rig.tree.proofPool
                for (id, row) in zip(pool.ids, pool.rows) where row.lastActive == node.id { lastUse[id] = handed }
            }
            return (await rig.tree.summary(), left, stayed)
        }

        /// The determinism test says something of a search whose pool is aged: the longest of its
        /// searches hands out more nodes than an idle row stays, and rows leave. Each of them
        /// had been of no use for 500 nodes, and none that stayed had been for 600.
        /// (`ReviewTRE03Step5FindingTests.theDeterminismTestOfTheStepReachesAnAgeing` keeps the list
        /// as it was, six models whose searches end before the pool is aged once.)
        @Test func theModelsOfTheDeterminismTestReachAnAgeing() async throws {
            let idle = BranchAndBoundConstants.dualProofIdleLimit
            let most = idle + BranchAndBoundConstants.dualProofAgeingInterval
            var (longest, stayed) = (0, 0)
            var left: [Int] = []
            for (_, lp, settings, _) in Self.repeated {
                for options in settings {
                    let search = try await Self.stepped(lp, options)
                    longest = max(longest, search.summary.nodesProcessed)
                    stayed = max(stayed, search.stayed)
                    left += search.left
                }
            }
            print("TRE-03.5|the longest search has \(longest) nodes; rows left after \(left.sorted()) idle nodes, the longest stay is \(stayed)")
            #expect(longest >= most && !left.isEmpty, "\(longest) nodes, \(left.count) rows left")
            #expect(left.allSatisfy { $0 >= idle } && stayed < most, "left after \(left.sorted()), stayed \(stayed)")
        }

        // MARK: - TRE-03.6: the rows hold at every better point

        /// `DualProofTests.searched` with the tree's test hook on: the summary and every row
        /// that reads the cutoff as the pool took it, with the cutoff that closed its node.
        static func searchedWithLog(
            _ lp: CompiledLP, options: SearchOptions, objectiveStep: Double
        ) async throws -> (summary: TreeSummary, log: [(row: DualProofRow, cutoff: Double)]) {
            let engine = Simplex(.dual)
            let rig = try await NodePropagationTests.rig(lp, engine: engine, options: options, objectiveStep: objectiveStep)
            await rig.tree.recordCutoffProofs()
            guard case .optimal(let objective, let x, let d) = rig.root.outcome else {
                throw NodePropagationTests.RootNotOptimal()
            }
            let bound = rig.root.dualBound.map { min(objective, $0) } ?? objective
            let root = Node<Basis>(
                id: 0, changes: [], bound: bound, depth: 0, estimate: objective, parentState: nil, branch: nil, attempt: 0)
            var worker = engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let expansion = try await rig.search.expand(
                node: root, changes: [], objective: objective, bound: bound, x: Array(x.prefix(lp.n)),
                reducedCosts: Array(d.prefix(lp.n)), state: rig.root.state, worker: &worker, gate: &gate,
                scratch: &scratch)
            let first = await rig.tree.begin(
                root: root, children: expansion.children, iterations: expansion.iterations, pruned: expansion.pruned)
            await rig.search.workerLoop(&worker, first: first)
            return (await rig.tree.summary(), await rig.tree.cutoffProofLog ?? [])
        }

        /// By how much `row`, read at `cutoff`, is missed at the point of `points` with a
        /// value of at most `cutoff` that misses it most; −∞ when there is no such point.
        static func worstMiss(of row: DualProofRow, at cutoff: Double, on lp: CompiledLP, points: [[Double]]) -> Double {
            let read = Self.read(row, at: cutoff)
            var worst = -inf
            for point in points where lp.internalObjective(at: point) <= cutoff {
                worst = max(worst, read.constant - read.activity(at: point))
            }
            return worst
        }

        /// Row TRE-03.6. 100 small pure-integer models (25 in a debug build), the families of
        /// row TRE-02.8 with other seeds, each searched with `dualProofs` alone and with both
        /// options, half of the models under an objective step of 1 (their costs are whole)
        /// and half under the gap's slack. The tree's test hook records every row that reads
        /// the cutoff as the pool takes it, with the cutoff that closed its node. Each recorded
        /// row, read at its recorded cutoff, holds to 1e-7 at every enumerated feasible point
        /// whose objective is at most that cutoff.
        ///
        /// More than the row asks, and what makes the check bite after the last incumbent,
        /// when no point is left below the cutoff: ρ + d·x ≤ c·x + c0, to 1e-7, at **every**
        /// feasible point, which is the row read at each point's own value
        /// (`R6a_row_at_any_cutoff`). And the search's optimum is the enumeration's. The check
        /// sees a row that cuts the best point.
        @Test func cutoffRowsHoldAtEveryBetterPoint() async throws {
            #if DEBUG
            let count = 25
            #else
            let count = 100
            #endif
            for options in DualProofTests.withProofs {
                let name = options.nodePropagation ? "both" : "dualProofs alone"
                var (rows, modelsWithRows, closed, below, worst, worstAnywhere) = (0, 0, 0, 0, -Self.inf, -Self.inf)
                for seed in 201...(200 + count) {
                    let lp = seed % 5 == 0 ? DualProofTests.model(seed) : seed % 5 <= 2 ? DualProofTests.cycles(seed) : DualProofTests.packing(seed)
                    guard let feasible = IntegerEnumeration.feasiblePoints(of: lp), !feasible.isEmpty else {
                        Issue.record("model \(seed): no list of feasible points")
                        continue
                    }
                    let searched = try await Self.searchedWithLog(lp, options: options, objectiveStep: seed % 2 == 0 ? 1 : 0)
                    #expect(DualProofTests.ended(searched.summary), "\(name), model \(seed): \(searched.summary.closeReason)")
                    let best = feasible.min { lp.internalObjective(at: $0) < lp.internalObjective(at: $1) } ?? feasible[0]
                    let optimum = lp.internalObjective(at: best)
                    #expect(
                        abs(searched.summary.incumbent.objective - optimum) <= 1e-9,
                        "\(name), model \(seed): \(searched.summary.incumbent.objective), enumeration \(optimum)")
                    #expect(searched.log.count == searched.summary.cutoffProofsAdded, "\(name), model \(seed)")
                    for (row, cutoff) in searched.log {
                        #expect(row.usesCutoff && cutoff < Self.inf, "\(name), model \(seed)")
                        let miss = Self.worstMiss(of: row, at: cutoff, on: lp, points: feasible)
                        if miss > -Self.inf { below += 1 }
                        worst = max(worst, miss)
                        #expect(miss <= 1e-7, "\(name), model \(seed): missed by \(miss) at the cutoff \(cutoff): \(row)")
                        let anywhere = feasible.reduce(-Self.inf) {
                            max($0, row.constant + row.activity(at: $1) - lp.internalObjective(at: $1))
                        }
                        worstAnywhere = max(worstAnywhere, anywhere)
                        #expect(anywhere <= 1e-7, "\(name), model \(seed): ρ + d·x passes the value of a point by \(anywhere): \(row)")
                    }
                    rows += searched.log.count
                    if !searched.log.isEmpty { modelsWithRows += 1 }
                    closed += searched.summary.nodesClosedByCutoffProofs

                    // The check has teeth: the objective row with a constant too high by one,
                    // c·x ≤ U − (c0 + 1), read at the value of the best point, is missed there by 1.
                    let cutting = DualProofRow(
                        columns: (0..<Int32(lp.n)).filter { lp.c[Int($0)] != 0 }, coefficients: lp.c.filter { $0 != 0 },
                        constant: lp.c0 + 1, usesCutoff: true, lastActive: 0)
                    #expect(Self.worstMiss(of: cutting, at: optimum, on: lp, points: feasible) >= 1 - 1e-9, "model \(seed)")
                }
                print("TRE-03.6|\(name): \(count) models, \(rows) cutoff rows on \(modelsWithRows) models, \(below) of them with a point "
                    + "at or below their cutoff, \(closed) nodes closed with one, worst miss at the cutoff \(worst), anywhere \(worstAnywhere)")
                #expect(rows > 0, "\(name): the hook recorded no row")
            }
        }

        // MARK: - What the option changes in a search that had it without effect

        /// The three models of `ReviewTRE01Step1.theFlagsWithoutCodeChangeNothingBesidePropagation`,
        /// on which `dualProofs` beside `nodePropagation` changed nothing until this group:
        /// with it the status is the same and the objective too, to 1e-9; the nodes are what
        /// moves.
        @Test func theSearchesOfTheFlagsTestKeepTheirAnswerWithDualProofs() async throws {
            var moved = 0
            for seed in [3, 11, 21] {
                let lp = InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: UInt64(seed), upper: 2)
                var context = SolveContext()
                context.threads = 1
                let one = try await BranchAndBound(search: SearchOptions(nodePropagation: true), deterministic: true)
                    .solve(lp, context: context)
                let both = try await BranchAndBound(
                    search: SearchOptions(nodePropagation: true, dualProofs: true), deterministic: true
                ).solve(lp, context: context)
                #expect("\(one.status)" == "\(both.status)", "seed \(seed): \(both.status), without \(one.status)")
                let (a, b) = (one.objectiveValue ?? .nan, both.objectiveValue ?? .nan)
                #expect(abs(a - b) <= 1e-9 * max(1, abs(a)), "seed \(seed): \(b), without \(a)")
                if one.nodesProcessed != both.nodesProcessed || one.lpIterations != both.lpIterations { moved += 1 }
                print(
                    "TRE-03|flags test, seed \(seed): \(one.status) \(a), nodes \(one.nodesProcessed) and with dualProofs \(both.nodesProcessed), "
                        + "LP iterations \(one.lpIterations) and \(both.lpIterations), closed before their LP \(one.nodesClosedByPropagation) and \(both.nodesClosedByPropagation)")
            }
            #expect(moved > 0, "the option moved no search")
        }
    }
}
