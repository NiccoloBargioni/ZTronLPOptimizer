import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// The row of a node closed by its bound is not lost to the rounding of its multipliers: the
/// repair of what the reviews of the steps TRE-03.1 and TRE-03.3 found (healthy rows refused for
/// a −1e-17 on a missing bound, and a flat allowance that takes the strength of a row). What
/// the repair stands on is proved in `verification/lean/CutoffRowRounding.lean` (K1 to K5); a
/// test names the claim it is about.
@Suite struct CutoffRowRoundingTests {
    typealias Cutoff = DualProofTests.DualProofCutoffTests
    typealias Review = ReviewTRE03Step3
    static let inf = Double.infinity
    static let tau = Tolerances.default.primalFeasibility

    // MARK: - How many rows, and by which part

    /// The row of the multipliers `y` with every term it has, as it was before the repair, but
    /// for its allowance, which is 0 here.
    static func unrepaired(_ y: [Double], _ lp: CompiledLP) -> DualProofRow {
        var used = y
        var rho = CompensatedSum()
        rho.add(lp.c0)
        for i in y.indices where y[i] != 0 {
            let side = y[i] > 0 ? lp.rl[i] : lp.ru[i]
            if side.isFinite { rho.addProduct(y[i], side) } else { used[i] = 0 }
        }
        var columns: [Int32] = []
        var coefficients: [Double] = []
        for j in 0..<lp.n {
            var sum = CompensatedSum()
            sum.add(lp.c[j])
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                sum.addProduct(-lp.a.values[p], used[Int(lp.a.rowIndex[p])])
            }
            if sum.value != 0 {
                columns.append(Int32(j))
                coefficients.append(sum.value)
            }
        }
        return DualProofRow(
            columns: columns, coefficients: coefficients, constant: rho.value, usesCutoff: true, lastActive: 0)
    }

    struct Parts {
        /// Rows that prove their node but for terms of rounding on a missing bound.
        var healthy = 0
        /// Of these, refused as they were built before the repair.
        var refusedBefore = 0
        /// Of `refusedBefore`, kept: each such term paid for at a bound the rows imply.
        var byRows = 0
        /// Kept: at least one of them paid for at the bound the cutoff implies.
        var byCutoff = 0
        var left = 0
        var why: [String] = []
    }

    static func take(_ closing: Review.Closing, _ lp: CompiledLP, _ name: String, into parts: inout Parts) {
        let was = unrepaired(closing.y, lp)
        let bare = Review.withoutRounding(was, y: closing.y, lp: lp, everywhere: false)
        guard Review.passes(bare, lp, closing) else { return }
        parts.healthy += 1
        if Review.passes(was, lp, closing) { return }
        parts.refusedBefore += 1
        // The terms that are gone, and those that no bound the rows imply pays for.
        let implied = lp.impliedColumnBounds
        var unpaid: [String] = []
        for (column, d) in zip(was.columns, was.coefficients) where !bare.columns.contains(column) {
            let j = Int(column)
            let bound = d > 0 ? implied?.lower[j] ?? -inf : implied?.upper[j] ?? inf
            if abs(bound) > BranchAndBoundConstants.dualProofCancelledReach { unpaid.append("column \(j) of cost \(lp.c[j])") }
        }
        guard let row = DualProofRow.fromCutoff(y: closing.y, reducedCosts: [], lp: lp), Review.passes(row, lp, closing) else {
            parts.left += 1
            parts.why.append("\(name): \(unpaid.joined(separator: ", "))")
            return
        }
        if unpaid.isEmpty { parts.byRows += 1 } else { parts.byCutoff += 1 }
    }

    /// The two measurements of the reviews on mixed models with five continuous columns in
    /// [0, ∞): the children of the roots with a cutoff a thousandth below their value (step 1),
    /// and the nodes of whole searches that ended at the cutoff (step 3). A healthy row is one
    /// that proves its node but for terms of rounding on a missing bound. Fewer than two in a
    /// hundred are lost; before the repair more than half were (`K1_implied`, `K2_drop_one`).
    @Test func healthyRowsAreNotLostToTheRoundingOfTheirMultipliers() async throws {
        var (roots, searches) = (Parts(), Parts())
        for seed in 1...100 {
            let lp = ReviewStep6.mixed(seed, unbounded: true)
            let engine = Simplex(.dual)
            var worker = engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let root = try await engine.solveRoot(&worker, gate: &gate)
            guard case .optimal(_, let x, _) = root.outcome else { continue }
            for column in lp.integerColumns {
                let v = x[Int(column)]
                let (down, up) = ((v - 1e-6).rounded(.down), (v + 1e-6).rounded(.up))
                for (lower, upper) in [(0.0, down), (up, 3.0)] where lower <= upper {
                    let changes = [BoundChange(column: column, lower: lower, upper: upper)]
                    let node = try await engine.solveNode(
                        &worker, changes: changes, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                    guard case .optimal(let value, _, _) = node.outcome, let pair = engine.lastDuals(worker) else { continue }
                    Self.take(
                        Review.Closing(changes: changes, cutoff: value - 1e-3 * (1 + abs(value)), y: pair.y), lp, "seed \(seed)",
                        into: &roots)
                }
            }
            let recorder = Review.Recorder()
            guard (try? await Review.searched(lp, engine: recorder, options: SearchOptions(dualProofs: true))) != nil else { continue }
            for closing in recorder.log.closings { Self.take(closing, lp, "seed \(seed)", into: &searches) }
        }
        for (name, parts) in [("children of the roots", roots), ("nodes of searches", searches)] {
            print("REPAIR-A|\(name): healthy \(parts.healthy), refused before \(parts.refusedBefore), of these kept now: "
                + "at bounds the rows imply \(parts.byRows), at the cutoff's \(parts.byCutoff); left \(parts.left) \(parts.why)")
            #expect(parts.refusedBefore * 2 > parts.healthy, "the premise: \(name), \(parts)")
            #expect(parts.byRows > 0 && parts.byCutoff > 0, "\(name): \(parts)")
            #expect(parts.left * 50 < parts.healthy, "\(name): \(parts.left) of \(parts.healthy) healthy rows are refused")
        }
    }

    // MARK: - What leaves and what does not

    /// min w + 2x with 5w + 7x ≥ 12, x whole in [0, 3], 0 ≤ w ≤ `most`.
    static func covering(_ most: Double) -> CompiledLP {
        Cutoff.problem(c: [1, 2], xl: [0, 0], xu: [most, 3], integers: [1], rows: [([(0, 5), (1, 7)], 12, inf)])
    }

    /// The measure. The multiplier 1/5 leaves −5.6e-17 of w, an eighth of a unit of its terms 1
    /// and 1: that is rounding, and the row is x's alone. One that is off by 10⁻¹² leaves
    /// −1e-12, 2,250 units: it says that y is no dual solution, it is not taken out, and
    /// without a bound on w the row is refused as before. With one it is a term like any other.
    @Test func aTermAboveTheRoundingOfItsSumIsStillRefused() async throws {
        let open = Self.covering(Self.inf)
        let rounding = DualProofRow.fromCutoff(y: [0.2], reducedCosts: [], lp: open)
        #expect(Self.unrepaired([0.2], open).columns == [0, 1], "the premise: w is left with its rounding")
        #expect(rounding?.columns == [1], "\(String(describing: rounding))")
        #expect(rounding?.cleaned(globalLower: open.xl, globalUpper: open.xu, n: 2) != nil)

        let node = [BoundChange(column: 1, lower: 1, upper: 3)]
        for off in [1e-12, 1e-6] {
            let more = DualProofRow.fromCutoff(y: [0.2 * (1 + off)], reducedCosts: [], lp: open)
            #expect(more?.columns == [0, 1] && (more?.coefficients.first ?? 0) < 0, "\(off): \(String(describing: more))")
            let rows = try await Review.kept(open, y: [0.2 * (1 + off)], changes: node, cutoff: 2.6)
            #expect(rows.isEmpty, "\(off): \(rows)")
        }
        let boxed = try await Review.kept(Self.covering(1_000), y: [0.2 * (1 + 1e-6)], changes: node, cutoff: 2.6)
        #expect(boxed.count == 1 && boxed.first?.columns == [0, 1], "\(boxed)")
    }

    /// What is left refused. t costs nothing and has no upper bound: 3t + x ≥ 1 and
    /// −0.3t + z ≥ −5 with the multipliers 0.1 and 1 leave −2.8e-17·t. A cutoff says nothing of a
    /// column without a cost (`K2_cost_zero_gets_nothing`), and with z unbounded the rows do
    /// not bound t either: the row is refused. With z ≤ 10 the rows give t ≤ 50 and it is kept
    /// (`K1_implied`), at a constant that owes the cutoff nothing.
    @Test func aColumnWithoutACostNeedsABoundTheRowsImply() {
        func problem(_ most: Double) -> CompiledLP {
            Cutoff.problem(
                c: [0, 1, 1], xl: [0, 0, 0], xu: [Self.inf, most, 3], integers: [2],
                rows: [([(0, 3), (2, 1)], 1, Self.inf), ([(0, -0.3), (1, 1)], -5, Self.inf)])
        }
        let y = [0.1, 1.0]
        let open = problem(Self.inf)
        #expect(open.impliedColumnBounds?.upper[0] == Self.inf, "the premise: the rows do not bound t")
        let refused = DualProofRow.fromCutoff(y: y, reducedCosts: [], lp: open)
        #expect(refused?.columns.first == 0, "\(String(describing: refused))")
        #expect(refused?.cleaned(globalLower: open.xl, globalUpper: open.xu, n: 3) == nil)

        let bounded = problem(10)
        let row = DualProofRow.fromCutoff(y: y, reducedCosts: [], lp: bounded)
        #expect(row?.columns == [2] && row?.cutoffShare == 0, "\(String(describing: row))")
        #expect(row?.cleaned(globalLower: bounded.xl, globalUpper: bounded.xu, n: 3) != nil)
    }

    /// A cost that leans on a missing side leaves no bound from the cutoff for any column
    /// (`K2_needs_every_least_value`): the first problem with a column v of cost −1 that nothing
    /// bounds above. The term of w stays and the row is refused.
    @Test func oneCostWithoutALeastValueLeavesTheCutoffNoBound() {
        func problem(_ most: Double) -> CompiledLP {
            Cutoff.problem(
                c: [1, 2, -1], xl: [0, 0, 0], xu: [Self.inf, 3, most], integers: [1], rows: [([(0, 5), (1, 7)], 12, Self.inf)])
        }
        let none = DualProofRow.fromCutoff(y: [0.2], reducedCosts: [], lp: problem(Self.inf))
        #expect(none?.columns == [0, 1, 2] && none?.cutoffShare == 0, "\(String(describing: none))")
        let some = DualProofRow.fromCutoff(y: [0.2], reducedCosts: [], lp: problem(4))
        #expect(some?.columns == [1, 2] && (some?.cutoffShare ?? 0) > 0, "\(String(describing: some))")
    }

    // MARK: - What is paid

    /// The payment is a share of the cutoff the row is read at, not of the one it was made at
    /// (`K4_a_payment_of_an_older_cutoff_cuts_a_point`): (1 + Θ)·U − ρ with Θ = 2⁻³⁰, at numbers
    /// whose sums are exact, rounded downward and by no more than a few units. `cleaned` passes
    /// Θ on and `excludes` reads it.
    @Test func theShareIsTakenOfTheCutoffOfTheMoment() {
        var row = DualProofRow(columns: [0], coefficients: [1], constant: 3, usesCutoff: true, lastActive: 0)
        row.cutoffShare = 1.0 / 1_073_741_824
        let readings: [(cutoff: Double, exact: Double)] = [
            (1_048_576, 3 - 1_048_576 - 1.0 / 1_024), (-1_048_576, 3 + 1_048_576 + 1.0 / 1_024), (0, 3),
        ]
        for (cutoff, exact) in readings {
            let constant = row.atLeastForm(cutoff: cutoff).constant
            #expect(constant <= exact && constant >= exact - 1e-9, "at \(cutoff): \(constant), exact \(exact)")
        }
        #expect(row.atLeastForm(cutoff: .infinity).constant == -Self.inf)
        #expect(row.cleaned(globalLower: [0], globalUpper: [2_000_000], n: 1)?.cutoffShare == row.cutoffShare)
        // x ≤ (1 + 2⁻³⁰)·2²⁰ − 3 = 1048573 + 2⁻¹⁰.
        let edge = 1_048_573 + 1.0 / 1_024
        #expect(!row.excludes(lower: [edge], upper: [edge], cutoff: 1_048_576))
        #expect(row.excludes(lower: [edge.nextUp], upper: [edge.nextUp], cutoff: 1_048_576))
        #expect(row != DualProofRow(columns: [0], coefficients: [1], constant: 3, usesCutoff: true, lastActive: 0))
    }

    /// 2,000 continuous columns in [0, ∞) that cancel, each worth 100: the node z = 0 of value
    /// 1,000 lies a thousandth above the cutoff 999, and its row is kept and closes it. At 1e6
    /// for each column the row lost 1.8 of its 1,000. A row is not made stronger than it is: at a
    /// cutoff above the node's value it leaves the node open.
    @Test func aNodeAThousandthAboveItsCutoffIsClosedByItsRow() async throws {
        let count = 2_000
        var entries: [(Int, Double)] = [(0, 5)]
        for j in 1...count { entries.append((j, 1)) }
        let lp = Cutoff.problem(
            c: [200] + [Double](repeating: 100, count: count), xl: [Double](repeating: 0, count: count + 1),
            xu: [10] + [Double](repeating: Self.inf, count: count), integers: [0], rows: [(entries, 10, Self.inf)])
        let raw = try #require(DualProofRow.fromCutoff(y: [100], reducedCosts: [], lp: lp))
        let row = try #require(raw.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n))
        print("REPAIR-A|2,000 columns that cancel: constant \(row.constant), share \(row.cutoffShare)")
        #expect(row.columns == [0] && row.constant > 999.99 && row.constant <= 1_000, "\(row)")
        #expect(row.cutoffShare > 0 && row.cutoffShare < 1e-10, "\(row.cutoffShare)")
        let node = [BoundChange(column: 0, lower: 0, upper: 0)]
        #expect(try await Review.kept(lp, y: [100], changes: node, cutoff: 999).count == 1)
        #expect(try await Review.kept(lp, y: [100], changes: node, cutoff: 1_000.01).isEmpty)
    }

    /// A chain z1 − z2 ≥ r, …, z5 − z6 ≥ r with the multipliers 1 to 5 and the cost 1 on z1 to z5:
    /// each of these cancels, and 5·z6 ≤ U − ρ is left. At z = 10⁹ the rule admits a miss of
    /// 4.4e-3 in each row, 0.067 of ρ together. No bound of any column is there: the cutoff's
    /// bound on them pays for it (`K4_read_at_any_cutoff`), 10⁶ for each column would not, and
    /// the point, worth U, would be lost.
    @Test func aPointFarOutInColumnsThatOnlyTheCutoffBoundsIsKept() {
        let large = 1e9
        let miss = (Self.tau + IncumbentRule.roundoff * 2 * large) * (1 - 1e-6)
        let lp = Cutoff.problem(
            c: [1, 1, 1, 1, 1, 0], xl: [Double](repeating: 0, count: 6), xu: [Double](repeating: Self.inf, count: 6),
            rows: (0..<5).map { ([($0, 1), ($0 + 1, -1)], miss, Self.inf) })
        let point = [Double](repeating: large, count: 6)
        #expect(IncumbentRule.admits(point, on: lp, feasibility: Self.tau), "the premise: the rule admits the point")
        let value = lp.internalObjective(at: point)
        guard let row = DualProofRow.fromCutoff(y: [1, 2, 3, 4, 5], reducedCosts: [], lp: lp)?
            .cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 6)
        else {
            Issue.record("no row")
            return
        }
        #expect(row.columns == [5] && row.coefficients == [5], "\(row)")
        for cutoff in [value, 1.5 * value, 1e3 * value] {
            #expect(ReviewTRE03Step1.keeps(row, at: cutoff, point, on: lp), "at \(cutoff): \(row)")
        }
        var bare = row
        bare.cutoffShare = 0
        #expect(!ReviewTRE03Step1.keeps(bare, at: value, point, on: lp), "the premise: without the share the point is lost")
    }

    /// A bound that is there and says nothing does not take the strength of the row. v costs −1
    /// and may be 10¹² where w is 10⁹: over the bounds the objective can be −10¹², the cutoff
    /// bounds the ten columns that cancel at 10¹⁰, and paid for there the row would fall by 18 of
    /// its 995. It falls by no more than `dualProofCancelledReach` costs, as it did.
    @Test func aCostWithAVeryWideRangeDoesNotTakeTheStrengthOfTheRow() {
        let count = 10
        let (v, w) = (count + 1, count + 2)
        var entries: [(Int, Double)] = [(0, 5)]
        for j in 1...count { entries.append((j, 1)) }
        let costs: [Double] = [200] + [Double](repeating: 100, count: count) + [-1, 2_000]
        let most: [Double] = [10] + [Double](repeating: Self.inf, count: count) + [2e12, 1e9]
        let lp = Cutoff.problem(
            c: costs, xl: [Double](repeating: 0, count: count + 3), xu: most, integers: [0],
            rows: [(entries, 10, Self.inf), ([(v, 1), (w, -1_000)], -Self.inf, 5)])
        let row = DualProofRow.fromCutoff(y: [100, -1], reducedCosts: [], lp: lp)?
            .cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
        #expect(row?.columns == [0, Int32(w)], "\(String(describing: row))")
        #expect((row?.constant ?? 0) > 994.9, "ρ = 995 fell to \(row?.constant ?? .nan)")
    }

    // MARK: - What did not change

    /// FNV-1a over the bits of every number of a row.
    static func mix(_ hash: inout UInt64, _ row: DualProofRow?) {
        var words: [UInt64] = row == nil ? [1] : []
        if let row {
            for c in row.columns { words.append(UInt64(UInt32(bitPattern: c))) }
            for a in row.coefficients { words.append(a.bitPattern) }
            words.append(row.constant.bitPattern)
            words.append(row.allowance.bitPattern)
        }
        for word in words { hash = (hash ^ word) &* 0x100_0000_01b3 }
    }

    /// A problem whose columns have both bounds has the rows it had, to the bit: 400 LPs, half of
    /// them with columns that cancel up to rounding as basic ones do, each row as it is built
    /// and as it is cleaned. The number was read from the code before the repair.
    @Test func rowsOfProblemsWithBoundsAreTheOnesTheyWere() {
        var rng = SeededGenerator(seed: 3_101)
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        var (rows, rounding) = (0, 0)
        for index in 0..<400 {
            let sample = Cutoff.sample(&rng, constant: Double(index % 3), points: 8)
            var lp = sample.lp
            if index % 2 == 0 {
                let zero = lp.withObjective([Double](repeating: 0, count: lp.n))
                let p = Cutoff.reducedCosts(of: zero, y: sample.y).map { -$0 }
                var costs = lp.c
                for j in costs.indices where rng.chance(0.6) { costs[j] = p[j] }
                lp = lp.withObjective(costs, constant: lp.c0)
            }
            let raw = DualProofRow.fromCutoff(y: sample.y, reducedCosts: [], lp: lp)
            let row = raw?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
            if let raw, let row {
                rows += 1
                if row.columns.count < raw.columns.count { rounding += 1 }
                #expect(row.cutoffShare == 0)
            }
            Self.mix(&hash, raw)
            Self.mix(&hash, row)
        }
        #expect(hash == 6_539_910_419_606_816_452 && rows == 396 && rounding == 137, "\(hash), \(rows) rows, \(rounding) with rounding")
    }

    /// The twin of `ReviewTRE03Step1FindingTests.theShareOfALongObjectivePassesTwoRoundoffsWhereTheCommentSays`
    /// at the numbers the comment of `fromCutoff` has now: the objective's share (n + 1)·2⁻⁵³ passes
    /// 2·`roundoff` at 4·10⁴ columns, and twice the share, which the code charges, at 2·10⁴.
    @Test func theShareOfALongObjectivePassesTwoRoundoffsAtFortyThousandColumns() {
        func share(_ n: Int) -> Double { Double(n + 1) * Double.ulpOfOne / 2 }
        let most = 2 * BranchAndBoundConstants.roundoff
        #expect(share(39_900) < most && share(40_100) > most)
        #expect(2 * share(19_900) < most && 2 * share(20_100) > most)
    }

    /// The twin of `ReviewTRE03Step1FindingTests.whatActivitySaysOfARowIsTrueOfACutoffRow` with what
    /// the comments say now: a row that reads the cutoff holds where its activity is at most
    /// U − constant, here x ≤ 10 − 3, a box it excludes is found by the least activity, and the
    /// largest one says nothing of it.
    @Test func aRowThatReadsTheCutoffHoldsWhereItsActivityIsAtMostWhatIsLeftOfIt() {
        let row = DualProofRow(columns: [0], coefficients: [1], constant: 3, usesCutoff: true, lastActive: 0)
        for x in [-1.0, 1, 7, 7.5, 9] {
            let form = Cutoff.read(row, at: 10)
            let holds = form.activity(at: [x]) >= form.constant
            #expect(holds == (x <= 7), "at \(x)")
            #expect((row.activity(at: [x]) <= 10 - row.constant) == holds, "at \(x)")
            #expect(row.excludes(lower: [x], upper: [x], cutoff: 10) == !holds, "at \(x)")
        }
        #expect(row.largestActivity(lower: [0], upper: [1]) < row.constant && !row.excludes(lower: [0], upper: [1], cutoff: 10))
    }

    // MARK: - The answers

    /// The optimum of `ReviewStep6.mixed(seed, unbounded: true)` for the seeds 1 to 100 by HiGHS
    /// 1.16 at a gap of 0.
    static let optima: [Double] = [
        4.74814065185, 16.1, 23.8376541035, 12.5244835153, 28.0122807498, 24.9997802916, 25.7658394116, 18.1407669002,
        11.2364514685, 28.1435351759, 3.64905598335, 14.7486639149, 37.0303599306, 22.2149915523, 46.2982965087, 28.2049455882,
        43.9165574052, 11.2545200557, 12.7714779036, 24.5521892474, 19.9874207503, 27.0438020341, 15.8006177606, 2.28542984249,
        9.41253651879, 18.3620962199, 7.72772881841, 6.83668434957, 12.4088667076, 50.2712097227, 25.8591260628, 2.06420526666,
        15.6870915574, 12.5770459695, 10.6810448179, 16.9088860416, 12.6146888707, 4.85217718994, 13.0595060736, 24.2570418275,
        6.65545977741, 17.9876515772, 11.7531222178, 16.6930838856, 26.3450189585, 11.406290972, 13.7224410543, 28.790629113,
        19.6403073754, 4.85396040512, 18.8118534499, 11.207340959, 32.2287557533, 35.4260764865, 28.4858639336, 8.48993716306,
        15.2148181483, 4.51276320191, 25.7289982628, 30.085443615, 4.62865318665, 5.50539319842, 11.3864667914, 12.7961888652,
        29.1431746262, 26.9531195382, 15.8489434641, 9.3781612823, 5.99813414719, 20.9527240522, 20.332505652, 19.0755299623,
        18.3605444036, 21.9932262684, 26.2225833198, 13.013607798, 18.6693946618, 13.5545508978, 8.88435021367, 49.5155628306,
        22.4772026962, 12.5006106013, 38.4936506593, 49.155317704, 22.3022288021, 23.4296809978, 20.8822731742, 19.5036135336,
        17.0327493259, 17.1132084979, 10.7485658846, 13.1890073639, 11.2674486968, 3.73879056728, 6.33315829331, 4.74834738675,
        2.32484217183, 23.2641018615, 19.4734056451, 41.145751282,
    ]

    /// The searches that keep these rows end with the optimum, and claim no bound above it: the
    /// 100 mixed models with columns in [0, ∞) at a gap of 1e-9, with `dualProofs` alone and
    /// beside `nodePropagation`, against HiGHS.
    @Test func searchesThatKeepTheRowsReachTheOptimaOfHiGHS() async throws {
        for options in DualProofTests.withProofs {
            var (rows, closed) = (0, 0)
            for (k, optimum) in Self.optima.enumerated() {
                let lp = ReviewStep6.mixed(k + 1, unbounded: true)
                let summary = try await ReviewTRE03Step4.searched(
                    lp, options: options, gap: Gap(relative: 1e-9, absolute: 1e-9))
                rows += summary.cutoffProofsAdded
                closed += summary.nodesClosedByCutoffProofs
                let room = 1e-6 * (1 + abs(optimum))
                #expect(abs(summary.incumbent.objective - optimum) <= room, "seed \(k + 1): \(summary.incumbent.objective), HiGHS \(optimum)")
                #expect(summary.provenBound <= optimum + room, "seed \(k + 1): bound \(summary.provenBound), HiGHS \(optimum)")
            }
            let setting = options.nodePropagation ? "both" : "dualProofs alone"
            print("REPAIR-A|\(setting): 100 searches, \(rows) rows that read the cutoff, \(closed) nodes closed with one")
            #expect(rows > 0 && closed > 0, "\(setting): \(rows), \(closed)")
        }
    }

    // MARK: - No point is lost

    /// `K4_stored_row` where the payment decides: 3,000 problems with large terms and rows whose
    /// activity at the point is 0, so that ρ is only what the point misses the rows by, all but a
    /// millionth of what the rule allows. No column has an upper bound, every one but the last
    /// cancels up to rounding, and the values go to 3·10¹⁰, four decades beyond
    /// `dualProofCancelledReach`. Read at the point's own value and at larger ones, on the box
    /// that is the point, the row keeps it. Without its share of the cutoff it loses many.
    @Test func pointsAreKeptWhereOnlyTheCutoffBoundsTheColumns() {
        var rng = SeededGenerator(seed: 3_102)
        var (seen, shares, lost, lostWithout) = (0, 0, 0, 0)
        for _ in 0..<3_000 {
            var size = 1.0
            for _ in 0..<rng.integer(in: 0...10) { size *= 10 }
            let (n, m) = (rng.integer(in: 3...7), rng.integer(in: 2...6))
            let unit = [1, 1, 0.5, 100, 1.0 / 1_024][rng.integer(in: 0...4)]
            var (y, v, a) = ([Double](), [Double](), [[Double]]())
            for _ in 0..<(n - 1) { v.append(Double(rng.integer(in: 1...3))) }
            for _ in 0..<m {
                y.append([0.1, 0.5, 1, 3][rng.integer(in: 0...3)] * Double(rng.integer(in: 1...6)))
                a.append((0..<(n - 1)).map { _ in rng.chance(0.6) ? unit * Double(rng.integer(in: -9...9)) : 0 })
            }
            // Σ a_ij·y_i > 0 in every column but the last, which takes each activity to 0.
            for j in 0..<(n - 1) {
                var p = 0.0
                for i in 0..<m { p += a[i][j] * y[i] }
                if p < 0 { for i in 0..<m { a[i][j] = -a[i][j] } }
            }
            for i in 0..<m {
                var activity = 0.0
                for j in 0..<(n - 1) { activity += a[i][j] * v[j] }
                a[i].append(-activity)
            }
            v.append(1)
            let x = v.map { size * $0 }
            var costs: [Double] = []
            for j in 0..<n {
                var (p, whole) = (0.0, 0.0)
                for i in 0..<m {
                    p += a[i][j] * y[i]
                    whole += abs(a[i][j] * y[i])
                }
                costs.append(p > 1e-2 * whole ? p : max(whole, unit) / 20)
            }
            var rows: [Cutoff.Row] = []
            for i in 0..<m {
                var (magnitude, largest) = (0.0, 0.0)
                for j in 0..<n {
                    magnitude += abs(a[i][j] * x[j])
                    largest = max(largest, abs(a[i][j]))
                }
                let miss = (Self.tau * (largest > 0 ? min(1, largest) : 1) + IncumbentRule.roundoff * magnitude) * (1 - 1e-6)
                rows.append(((0..<n).filter { a[i][$0] != 0 }.map { ($0, a[i][$0]) }, miss, Self.inf))
            }
            let lp = Cutoff.problem(
                c: costs, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: Self.inf, count: n),
                integers: (0..<Int32(n)).filter { _ in rng.chance(0.5) }, rows: rows)
            guard IncumbentRule.admits(x, on: lp, feasibility: Self.tau),
                let row = DualProofRow.fromCutoff(y: y, reducedCosts: [], lp: lp)?
                    .cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: n)
            else { continue }
            seen += 1
            if row.cutoffShare > 0 { shares += 1 }
            let value = lp.internalObjective(at: x)
            let own = ReviewTRE03Step1.boxed(lp, x, x)
            for cutoff in [value, value * (1 + rng.uniform(in: 0...1)), value + 1e3 * size]
            where !ReviewTRE03Step1.keeps(row, at: cutoff, x, on: own) { lost += 1 }
            var bare = row
            bare.cutoffShare = 0
            if !ReviewTRE03Step1.keeps(bare, at: value, x, on: own) { lostWithout += 1 }
        }
        print("REPAIR-A|points under large terms: seen \(seen), with a share \(shares), lost \(lost), without the share \(lostWithout)")
        #expect(seen >= 2_900 && shares >= 2_900, "the premise: \(seen), \(shares)")
        #expect(lost == 0, "\(lost) of \(seen)")
        #expect(lostWithout >= 100, "\(lostWithout) lost without the share")
    }
}
