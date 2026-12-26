import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What the two suites of the review of step TRE-03.1 share (`DualProofRow.fromCutoff`,
/// `atLeastForm(cutoff:)`, `cleaned` for a row that reads the cutoff).
enum ReviewTRE03Step1 {
    typealias Cutoff = DualProofTests.DualProofCutoffTests
    static let inf = Double.infinity
    static let tau = Tolerances.default.primalFeasibility

    /// `lp` with the bounds `xl`, `xu`.
    static func boxed(_ lp: CompiledLP, _ xl: [Double], _ xu: [Double]) -> CompiledLP {
        CompiledLP(
            a: lp.a, c: lp.c, c0: lp.c0, sense: lp.sense, xl: xl, xu: xu, rl: lp.rl, ru: lp.ru,
            integerColumns: lp.integerColumns)
    }

    /// Whether the cleaned row, read at `cutoff`, leaves the box of `lp` open around `x`.
    static func keeps(_ row: DualProofRow, at cutoff: Double, _ x: [Double], on lp: CompiledLP) -> Bool {
        let read = Cutoff.read(row, at: cutoff)
        return DualProofRepairTests.keeps(read, read.constant, x, on: lp)
    }

    /// What became of the rows of the nodes of one family that lie above a cutoff.
    struct Tally {
        var healthy = 0
        var refused = 0
        var models = 0
        var modelsWithout = 0
        var largestNoise = 0.0
        /// Of `refused`: kept when cleaned at the bounds the rows imply (`impliedColumnBounds`).
        var rescued = 0
        var worst = -Double.infinity
    }

    /// The children of the root of `ReviewStep6.mixed` (each integer column below and above its
    /// root value), solved by the dual simplex, with a cutoff a thousandth below the node's
    /// value. A row is **healthy** when, without the terms of at most 1e-12 of its largest
    /// coefficient that stand on a missing bound, it has no point in the node's box at that
    /// cutoff. `refused` counts the healthy ones `cleaned` gives `nil` for. `worst`: by how much the row
    /// without those terms, ρ + d′·x ≤ c·x + c0, is missed over the whole LP relaxation.
    static func tally(unbounded: Bool, seeds: ClosedRange<Int>) async throws -> Tally {
        let engine = Simplex(.dual)
        var tally = Tally()
        for seed in seeds {
            let lp = ReviewStep6.mixed(seed, unbounded: unbounded)
            var worker = engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let root = try await engine.solveRoot(&worker, gate: &gate)
            guard case .optimal(_, let x, _) = root.outcome else { continue }
            var (healthy, refused) = (0, 0)
            for column in lp.integerColumns {
                let v = x[Int(column)]
                let (down, up) = ((v - 1e-6).rounded(.down), (v + 1e-6).rounded(.up))
                for (lower, upper) in [(0, down), (up, 3.0)] where lower <= upper {
                    let changes = [BoundChange(column: column, lower: lower, upper: upper)]
                    let node = try await engine.solveNode(
                        &worker, changes: changes, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                    guard case .optimal(let value, _, _) = node.outcome, let pair = engine.lastDuals(worker),
                        let raw = DualProofRow.fromCutoff(y: pair.y, reducedCosts: pair.reducedCosts, lp: lp)
                    else { continue }
                    let cutoff = value - 1e-3 * (1 + abs(value))
                    let box = lp.applying(changes)
                    let largest = raw.coefficients.reduce(0) { max($0, abs($1)) }
                    var (least, noise, stripped) = (0.0, 0.0, lp.c)
                    for (j, a) in zip(raw.columns, raw.coefficients) {
                        let bound = a > 0 ? box.xl[Int(j)] : box.xu[Int(j)]
                        if !bound.isFinite, abs(a) <= 1e-12 * largest {
                            noise = max(noise, abs(a) / largest)
                        } else {
                            least += a * bound
                            stripped[Int(j)] -= a
                        }
                    }
                    guard least > cutoff - raw.constant else { continue }
                    healthy += 1
                    if raw.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n) != nil { continue }
                    refused += 1
                    if let implied = lp.impliedColumnBounds,
                        let other = raw.cleaned(globalLower: implied.lower, globalUpper: implied.upper, n: lp.n),
                        zip(other.columns, other.coefficients).reduce(0.0, {
                            $0 + $1.1 * ($1.1 > 0 ? box.xl[Int($1.0)] : box.xu[Int($1.0)])
                        }) > cutoff - other.constant
                    {
                        tally.rescued += 1
                    }
                    tally.largestNoise = max(tally.largestNoise, noise)
                    let whole = try await engine.solve(lp.withObjective(stripped).relaxed(), context: SolveContext())
                    if let p = whole.primal {
                        let least = zip(stripped, p).reduce(lp.c0) { $0 + $1.0 * $1.1 }
                        tally.worst = max(tally.worst, raw.constant - least)
                    }
                }
            }
            tally.healthy += healthy
            tally.refused += refused
            if healthy > 0 { tally.models += 1 }
            if healthy > 0 && healthy == refused { tally.modelsWithout += 1 }
        }
        return tally
    }

    /// x0 whole with the cost 1 and `count` binaries z with the cost e, 0.49 units in the last
    /// place of `large`, and the row Σ e·z ≥ (all of them) with the multiplier 1: d = (1, 0, …),
    /// ρ = Σ e, the row x0 ≤ U − Σe. At x0 = `large`, z = 1, which satisfies the row, each
    /// e is lost in the plain sum of the objective, and the computed value is `large`.
    static func manySmallCosts(large: Double, count: Int) -> (lp: CompiledLP, point: [Double]) {
        let e = 0.49 * large.ulp
        let lp = Cutoff.problem(
            c: [1] + [Double](repeating: e, count: count), xl: [Double](repeating: 0, count: count + 1),
            xu: [2 * large] + [Double](repeating: 1, count: count), integers: (0...Int32(count)).map { $0 },
            rows: [((1...count).map { ($0, e) }, Double(count) * e * (1 - 1e-9), inf)])
        return (lp, [large] + [Double](repeating: 1, count: count))
    }
}

/// Findings of the review of step TRE-03.1, each a test of what should hold. All fail.
@Suite struct ReviewTRE03Step1FindingTests {
    typealias R = ReviewTRE03Step1

    /// A continuous column without an upper bound that is basic in the node's LP has d_j = 0
    /// up to the rounding of y. Where that rounding is negative, −1e-17·x_j has no least value:
    /// `cleaned` refuses the whole row. In a row of the cutoff every basic column cancels, so
    /// this is the usual case of a mixed model and not a rare one.
    /// What should hold (the owner's rule: weaken by the measured error, do not refuse): a row
    /// that proves its node but for such a term is kept.
    @Test func aRowThatProvesItsNodeIsNotLostToRoundingOnAColumnWithoutABound() async throws {
        let t = try await R.tally(unbounded: true, seeds: 1...100)
        print("STEP1|F1 unbounded: healthy \(t.healthy) refused \(t.refused), models \(t.models), of them with no row \(t.modelsWithout), "
            + "largest noise \(t.largestNoise) of the largest coefficient, without it missed over the LP by \(t.worst)")
        print("STEP1|F1 of the refused, kept and closing their node when cleaned at the implied bounds: \(t.rescued)")
        // What it does to whole searches: the same models with and without a bound on the continuous
        // columns, `dualProofs` alone, and whether presolve leaves columns without a bound.
        for unbounded in [false, true] {
            var (models, nodes, rows, open) = (0, 0, 0, 0)
            for seed in 1...60 {
                let lp = ReviewStep6.mixed(seed, unbounded: unbounded)
                let options = SearchOptions(dualProofs: true)
                guard let searched = try? await R.Cutoff.searchedWithLog(lp, options: options, objectiveStep: 0) else { continue }
                models += 1
                nodes += searched.summary.nodesProcessed
                rows += searched.log.count
                let (_, found) = try await ReviewStep6.run(lp, cuts: .none, options: options)
                if let found, found.searched.xu.contains(R.inf) { open += 1 }
            }
            print("STEP1|F1 searches, unbounded \(unbounded): \(models) models, \(nodes) nodes, \(rows) cutoff rows; "
                + "\(open) models searched by BranchAndBound with a column without an upper bound")
        }
        #expect(t.refused == 0, "\(t.refused) of \(t.healthy) healthy rows refused; \(t.modelsWithout) of \(t.models) models left without a row")
    }

    /// `allowance` charges a column that cancels in d at 1e6 where it has no bound. In a row of the
    /// cutoff that is each basic column: 2,000 continuous columns in [0, ∞) with the cost 100,
    /// Σx + 5z ≥ 10, z whole with the cost 200. The multiplier 100 gives −300z ≤ U − 1000, and
    /// the node z = 0, worth 1,000, is above the cutoff 999. The constant falls by 1.8 and the
    /// cleaned row closes nothing. A point worth at most U has Σ 100·x_j ≤ U here, so the
    /// honest charge is about 1e-8.
    /// What should hold: a row that proves its node by 1e-3 of its value still does when cleaned.
    @Test func theAllowanceOfUnboundedBasicColumnsLeavesAHealthyRowItsStrength() {
        let count = 2_000
        let lp = R.Cutoff.problem(
            c: [200] + [Double](repeating: 100, count: count), xl: [Double](repeating: 0, count: count + 1),
            xu: [10] + [Double](repeating: R.inf, count: count), integers: [0],
            rows: [([(0, 5)] + (1...count).map { ($0, 1) }, 10, R.inf)])
        let raw = DualProofRow.fromCutoff(y: [100], reducedCosts: [], lp: lp)
        let row = raw?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
        // On the box z = 0 the least of −300z is 0: closed when 0 > U − ρ.
        print("STEP1|F2 constant \(raw?.constant ?? .nan), allowance \(raw?.allowance ?? .nan), cleaned \(row?.constant ?? .nan)")
        #expect((row?.constant ?? 0) > 999, "ρ = \(raw?.constant ?? .nan) fell to \(row?.constant ?? .nan), the cutoff is 999")
    }

    /// The comment of `fromCutoff` promises every admitted point worth at most the cutoff, and
    /// limits that to values of 1e6 only "in a column whose terms cancel in d". The share for the
    /// rounding of a long objective is capped there for every column. Here 80,001 columns and
    /// x0 = 2³⁰ with d = c = 1, nothing cancels in it: the point satisfies the row and the bounds
    /// exactly, its computed value is 2³⁰, and the row read there closes the point's own box.
    /// What should hold: the point is kept.
    @Test func aLongObjectiveIsPaidForInAColumnThatDoesNotCancel() {
        let (lp, point) = R.manySmallCosts(large: 1_073_741_824, count: 80_000)
        #expect(IncumbentRule.admits(point, on: lp, feasibility: 0), "the premise: feasible without a tolerance")
        let raw = DualProofRow.fromCutoff(y: [1], reducedCosts: [], lp: lp)
        let row = raw?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
        #expect(raw?.columns == [0] && raw?.coefficients == [1], "the premise: x0 alone, and nothing of it cancels")
        let kept = row.map { R.keeps($0, at: lp.internalObjective(at: point), point, on: R.boxed(lp, point, point)) }
        #expect(kept == true, "allowance \(raw?.allowance ?? .nan)")
    }

    /// The limit the repair of §13.17 item 79 (a) left open for rows of rays, in a row of the
    /// cutoff, where a column that cancels is the rule: min z1 − z2 with z1 − z2 − 0.002x ≥ −0.001
    /// and the multiplier 1 gives 0.002x ≤ U + 0.001. The point z1 = z2 = 1e8, x = 0.7 misses
    /// the row by 4e-4, the rule allows 4.4e-4, its value is 0.
    /// What should hold: read at U = 0 the row keeps the point.
    @Test func aColumnThatCancelsInTheCutoffRowIsPaidForWhateverItsValues() {
        let large = 1e8
        let lp = R.Cutoff.problem(
            c: [0, 1, -1], xl: [0, 0, 0], xu: [1, large, large], integers: [1, 2],
            rows: [([(0, -0.002), (1, 1), (2, -1)], -0.001, R.inf)])
        let point = [0.7, large, large]
        #expect(IncumbentRule.admits(point, on: lp, feasibility: R.tau), "the premise: the rule admits the point")
        let row = DualProofRow.fromCutoff(y: [1], reducedCosts: [], lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 3)
        #expect(row.map { R.keeps($0, at: lp.internalObjective(at: point), point, on: lp) } == true, "\(String(describing: row))")
    }

    /// The comment of `fromCutoff`: the objective is missed by at most (n + 1)·2⁻⁵³ of its size,
    /// and "with more than 2·10⁴ columns that share is above 2·`roundoff`". It is above it from
    /// 4·10⁴ on; 2·10⁴ is where the code, which charges twice the share, begins to add.
    @Test func theShareOfALongObjectivePassesTwoRoundoffsWhereTheCommentSays() {
        let share = Double(20_001 + 1) * Double.ulpOfOne / 2
        #expect(share > 2 * IncumbentRule.roundoff, "\(share) against \(2 * IncumbentRule.roundoff)")
    }

    /// The comments of `activity(at:)` ("the row holds at `x` when this is at least `constant`")
    /// and of `largestActivity` ("a box on which it is below `constant` holds no point of the
    /// row") are of a row `≥`. For the row x ≤ U − 3 of this step both are false: at U = 10 it
    /// holds at x = 1.
    @Test func whatActivitySaysOfARowIsTrueOfACutoffRow() {
        let row = DualProofRow(columns: [0], coefficients: [1], constant: 3, usesCutoff: true, lastActive: 0)
        let form = R.Cutoff.read(row, at: 10)
        let holds = form.activity(at: [1]) >= form.constant
        #expect(holds, "the premise")
        #expect((row.activity(at: [1]) >= row.constant) == holds)
        #expect((row.largestActivity(lower: [0], upper: [1]) < row.constant) == !holds)
    }
}

/// What the review of step TRE-03.1 checked and found right.
@Suite struct ReviewTRE03Step1ConfirmationTests {
    typealias R = ReviewTRE03Step1

    /// Weak duality against an enumeration. Pure integer models with equations, one-sided and
    /// (made here) ranged rows, costs over nine decades, an objective constant, both senses;
    /// multipliers of either sign over some decades, many of them on a side their row has not.
    /// The cleaned row, read at a point's own value and at a later point's higher one, keeps
    /// the point in the whole box and in a random box around it, and ρ + d·x ≤ c·x + c0.
    @Test func theRowOfAnyMultipliersKeepsEveryPointAtItsOwnValue() {
        var rng = SeededGenerator(seed: 31_001)
        var (rows, checked, moved, missing, refused) = (0, 0, 0, 0, 0)
        for seed in 1...40 {
            let base = seed % 2 == 0 ? DualProofTests.model(seed) : DualProofTests.packing(seed)
            guard let points = IntegerEnumeration.feasiblePoints(of: base), !points.isEmpty else { continue }
            var (rl, ru) = (base.rl, base.ru)
            for i in 0..<base.m where rng.chance(0.3) {
                let activities = points.map { base.rowActivity($0)[i] }
                (rl[i], ru[i]) = (activities.min() ?? 0, activities.max() ?? 0)
            }
            let scale = [1, 1e3, 1e6, 1e-3][rng.integer(in: 0...3)]
            let lp = CompiledLP(
                a: base.a, c: base.c.map { $0 * scale * (rng.chance(0.2) ? 1e-3 : 1) },
                c0: rng.chance(0.5) ? 0 : scale * Double(rng.integer(in: -500...500)), sense: seed % 3 == 0 ? .maximize : .minimize,
                xl: base.xl, xu: base.xu, rl: rl, ru: ru, integerColumns: base.integerColumns)
            for _ in 0..<6 {
                let y = (0..<lp.m).map { i -> Double in
                    var size = scale * rng.uniform(in: 0.1...3)
                    for _ in 0..<rng.integer(in: 0...6) { size *= rng.chance(0.5) ? 0.1 : 1 }
                    let v = rng.chance(0.5) ? size : -size
                    if !(v > 0 ? rl[i] : ru[i]).isFinite { missing += 1 }
                    return v
                }
                guard let raw = DualProofRow.fromCutoff(y: y, reducedCosts: [], lp: lp) else {
                    Issue.record("model \(seed): no row")
                    continue
                }
                guard let row = raw.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n) else { refused += 1; continue }
                rows += 1
                for _ in 0..<12 {
                    let x = points[rng.integer(in: 0...(points.count - 1))]
                    let value = lp.internalObjective(at: x)
                    #expect(row.constant + row.activity(at: x) <= value + 1e-9 * scale, "model \(seed)")
                    let lower = (0..<lp.n).map { rng.chance(0.5) ? x[$0] : lp.xl[$0] }
                    let upper = (0..<lp.n).map { rng.chance(0.5) ? x[$0] : lp.xu[$0] }
                    for cutoff in [value, value + scale * rng.uniform(in: 0...5)] {
                        for box in [lp, R.boxed(lp, lower, upper)] {
                            checked += 1
                            #expect(R.keeps(row, at: cutoff, x, on: box), "model \(seed): \(x), value \(value), cutoff \(cutoff)")
                        }
                    }
                    // The row is not idle: strictly below the point's value the point's own box may close.
                    if !R.keeps(row, at: value - 1e3 * scale, x, on: R.boxed(lp, x, x)) { moved += 1 }
                }
            }
        }
        print("STEP1|C1 rows \(rows), refused \(refused), checked \(checked), closed far below \(moved), multipliers on a missing side \(missing)")
        #expect(rows >= 150 && checked >= 7_000 && moved >= 300 && missing >= 200)
    }

    /// The tolerance's edge with a share of its own for each column, basic ones (d_j = 0 up to
    /// rounding) among them, which the step's own family does not have.
    @Test func pointsAtTheEdgeAreKeptWhereSomeColumnsCancelWholly() {
        var rng = SeededGenerator(seed: 31_002)
        var (seen, lost, noise) = (0, 0, 0)
        for index in 0..<3_000 {
            var size = 1.0
            for _ in 0..<rng.integer(in: 0...6) { size *= 10 }
            let edge = DualProofRepairTests.edge(&rng, size: size, cancels: index % 2 == 0)
            let p = R.Cutoff.reducedCosts(of: edge.lp, y: edge.y).map { -$0 }
            let c = p.map { $0 * [1, 1, 0.5, 0, -1, -30][rng.integer(in: 0...5)] }
            let lp = CompiledLP(
                a: edge.lp.a, c: c, c0: rng.chance(0.5) ? 0 : size * rng.uniform(in: -1...1), xl: edge.lp.xl, xu: edge.lp.xu,
                rl: edge.lp.rl, ru: edge.lp.ru, integerColumns: edge.lp.integerColumns)
            guard IncumbentRule.admits(edge.x, on: lp, feasibility: R.tau),
                let raw = DualProofRow.fromCutoff(y: edge.y, reducedCosts: [], lp: lp),
                let row = raw.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
            else { continue }
            seen += 1
            if row.columns.count < raw.columns.count { noise += 1 }
            if !R.keeps(row, at: lp.internalObjective(at: edge.x), edge.x, on: lp) { lost += 1 }
        }
        print("STEP1|C2 edge: seen \(seen), lost \(lost), with a dropped term \(noise)")
        #expect(seen >= 2_000 && lost == 0 && noise >= 50)
    }

    /// The family of the first finding with an upper bound of 4 on the continuous columns: no
    /// healthy row is refused. The missing bound is what costs the rows there.
    @Test func withBoundsOnTheContinuousColumnsNoHealthyRowIsRefused() async throws {
        let t = try await R.tally(unbounded: false, seeds: 1...100)
        print("STEP1|C3 bounded: healthy \(t.healthy) refused \(t.refused), models \(t.models)")
        #expect(t.healthy >= 200 && t.refused == 0, "\(t)")
    }

    /// ρ − U is never above the exact difference. (The step's own test has 3 − 10, which is exact
    /// and passes without the rounding.)
    @Test func theConstantOfTheAtLeastFormIsRoundedDownward() {
        var rng = SeededGenerator(seed: 31_003)
        for _ in 0..<2_000 {
            let (rho, cutoff) = (rng.uniform(in: -1...1), 1e6 * rng.uniform(in: -1...1))
            let row = DualProofRow(columns: [0], coefficients: [1], constant: rho, usesCutoff: true, lastActive: 0)
            var left = CompensatedSum()
            for term in [rho, -cutoff, -row.atLeastForm(cutoff: cutoff).constant] { left.add(term) }
            #expect(left.value >= 0, "ρ \(rho), U \(cutoff)")
        }
    }

    /// The share of a long objective is needed and paid for, for values up to 1e6: the model of
    /// the third finding with x0 = 2¹⁹. (The step's own tests have six columns at most, where
    /// the share is 0.)
    @Test func aLongObjectiveIsPaidForUpToTheReach() {
        let (lp, point) = R.manySmallCosts(large: 524_288, count: 80_000)
        #expect(IncumbentRule.admits(point, on: lp, feasibility: 0))
        let row = DualProofRow.fromCutoff(y: [1], reducedCosts: [], lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
        #expect(row.map { R.keeps($0, at: lp.internalObjective(at: point), point, on: R.boxed(lp, point, point)) } == true)
    }

    /// A multiplier that is not finite gives no row on a side the row has not either.
    @Test func anInfiniteMultiplierOnAMissingSideGivesNoRow() {
        let lp = R.Cutoff.problem(
            c: [1, 2], xl: [0, 0], xu: [5, 5], rows: [([(0, 1), (1, 1)], 1, R.inf), ([(0, 1), (1, -1)], -R.inf, 3)])
        #expect(DualProofRow.fromCutoff(y: [1, .infinity], reducedCosts: [], lp: lp) == nil)
    }

    /// A row without a term (every column basic) is not kept, and nothing is lost: it says
    /// U ≥ ρ, and ρ is a bound of the root's LP already. A problem without a row gives the
    /// objective itself; a free column with d ≠ 0 is a term like any other.
    @Test func theBordersOfTheForm() {
        let lp = R.Cutoff.problem(c: [1, 1], xl: [0, 0], xu: [1, 1], rows: [([(0, 1), (1, 1)], 1, R.inf)])
        let empty = DualProofRow.fromCutoff(y: [1], reducedCosts: [], lp: lp)
        #expect(empty?.columns == [] && empty?.constant == 1)
        #expect(empty?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 2) == nil)
        let free = R.Cutoff.problem(c: [1, 2], c0: 3, xl: [-R.inf, 0], xu: [R.inf, 4], rows: [])
        let row = DualProofRow.fromCutoff(y: [], reducedCosts: [], lp: free)
        #expect(row?.columns == [0, 1] && row?.coefficients == [1, 2] && row?.constant == 3)
        let kept = row?.cleaned(globalLower: free.xl, globalUpper: free.xu, n: 2)
        #expect(kept != nil)
        // −x − 2z ≥ 3 − 10 with z ≥ 0: x ≤ 7, up to the relaxation; z gets nothing.
        var propagator = LinearPropagator(free)
        if let form = kept?.atLeastForm(cutoff: 10) {
            let open = propagator.tightenExtra(columns: form.columns, coefficients: form.coefficients, atLeast: form.constant)
            #expect(open && propagator.upper[0] >= 7 && propagator.upper[0] <= 7.00001 && propagator.upper[1] == 4)
        }
    }

    /// By hand: an equation and a ranged row take the side the sign of the multiplier asks for,
    /// in d and in ρ alike.
    @Test func anEquationAndARangeTakeTheSideOfTheSign() {
        let lp = R.Cutoff.problem(
            c: [1, 1], xl: [0, 0], xu: [9, 9], rows: [([(0, 1), (1, 2)], 4, 4), ([(0, 1), (1, -1)], -2, 5)])
        let up = DualProofRow.fromCutoff(y: [0.5, 0.25], reducedCosts: [], lp: lp)
        #expect(up?.coefficients == [0.25, 0.25] && up?.constant == 1.5, "\(String(describing: up))")
        let down = DualProofRow.fromCutoff(y: [-0.5, -0.25], reducedCosts: [], lp: lp)
        #expect(down?.coefficients == [1.75, 1.75] && down?.constant == -3.25, "\(String(describing: down))")
    }
}
