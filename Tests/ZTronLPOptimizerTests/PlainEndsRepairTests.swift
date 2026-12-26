// The repair of the finding `theDefaultSearchHasNoValueThatNoPointHas` (2026-12-24): the ends
// of continuous columns that the default presolve hands to the LP engine (specification v0.2
// §7.8, §13.17 item 100; `verification/lean/PlainEnds.lean`). The finding's own test is in
// `ReviewMPR03GroupRepairTests.swift` and is not changed. Every test here is on what a solve
// answers; the judging of the review's family of 122,400 models, answer by answer against the
// exact optimum of the numbers as typed and as stored, is in
// `verification/implementation/handoff/run-2026-12-23/rep-plain/`.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPOptimizer
import ZTronLPSimplex
import ZTronLPTestSupport

enum PlainEndsRepair {
    typealias Repair = ReviewMPR03GroupRepair
    static let inf = Double.infinity

    struct Pinned: Sendable {
        var lp: CompiledLP
        /// The optimum of the numbers as the model stores them, to within `allowance`.
        var optimum = 0.0
        /// Four units in the last place of the costly column's value, times its cost; four in the
        /// last place of the optimum; and 1e-9 of what the other columns cost.
        var allowance = 0.0
        var text = ""
    }

    /// A costly continuous column pinned by an equation of whole numbers, the model of the
    /// finding with a closed form.
    ///
    /// `w·z + a·y = w·k + a·v`, where the model leaves the whole column z the one value k. So y has
    /// one value, `(side − w·k) / a` in the numbers as stored: v = 0 on three models of seven,
    /// where the side is the whole number w·k and the value is exact, and 1, −2, 0.5 or 3
    /// elsewhere. The entry a is a decimal that no double holds, and the rule that reads the row
    /// takes what z adds to the row rounded outward, so the end it finds for y is out by one unit
    /// in the last place of w·k over a: 3.55e-13 behind 12 and an entry of 0.005. (The run keeps
    /// the least and the greatest value of a row as sums of two doubles; what is left of one
    /// without the term of y is w·k to 1e-31 where the box of y has decimals, and a number that
    /// is surely not above w·k is then the double below it.) y costs 7e11 to 3e14, with either
    /// sign. On a third of the models
    /// y costs nothing and `p·t − q·y = 0` pins a second column, t, which has the cost: the end of
    /// t is read from the end of y.
    ///
    /// The sizes are such that every end is known to a hundredth of the tolerance over the largest
    /// entry of its column, which is what the rule asks before it gives an end to the engine as
    /// computed: w·k is at most 42, a at least 0.003 and q at most 30. An end known less well is
    /// held moved out by what it is known to (behind a = −0.0007, w·k = 90 and q = 100 that is
    /// 1e-10, and at a cost of 3e12 on t the value was 5e-11 of itself off, inside the gap of the
    /// search): that is the rule for coarse ends (`CancellingEnds.lean`), and not this repair.
    ///
    /// How the model leaves z one value decides what the rule sees (`pin`): its bounds (0); two
    /// rows of its own after the equation (1); two rows that it shares with u, `z + u ≥ k + 1.5`
    /// under u ≤ 1.5 and `z − u ≤ k − 1`, after the equation (2), so that both ends of y are found
    /// in one reading of the equation; or the same two rows with the equation between them, the
    /// lower one first (3) or the upper one (4), so that one end of y is found in the first pass
    /// and the other in the second, as on seed 34218 of the review's family.
    static func pinned(_ seed: UInt64) -> Pinned {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0x91E)
        let k = Double(g.integer(in: 1...6))
        let a = Repair.pick(&g, [0.005, -0.005, 0.003, 0.3, -0.07, 0.015])
        let w = Repair.pick(&g, [1, -2, 3, 5, -7, 4])
        let v = Repair.pick(&g, [0, 0, 0, 1, -2, 0.5, 3])
        let cost = Repair.pick(&g, [3e12, -3e12, 3e13, 3e14, -3e14, 7e11])
        let costs = (z: Repair.pick(&g, [1, -3, 2]), u: Repair.pick(&g, [1.5, 0.25]))
        let pin = g.integer(in: 0...4)
        let chain = g.chance(1.0 / 3)
        let p = Repair.pick(&g, [10, 4, 0.5]), q = Repair.pick(&g, [30, 7, 3, 0.3])
        let side = w * k + a * v
        // The two operations of the rule, on the numbers as stored.
        let y = (side - w * k) / a
        let t = (q * y) / p

        // Columns z, u, y and, with the chain, t.
        let n = chain ? 4 : 3
        func row(_ cells: [(Int, Double)]) -> [Double] {
            var values = [Double](repeating: 0, count: n)
            for (j, value) in cells { values[j] = value }
            return values
        }
        typealias Row = (cells: [Double], lower: Double, upper: Double)
        let equation: Row = (row([(0, w), (2, a)]), side, side)
        // z + u ≥ k + 1.5 under u ≤ 1.5: z ≥ k. z − u ≤ k − 1: z ≤ k + 0.5, so z ≤ k; and u is 1.5.
        let lowerRow: Row = (row([(0, 1), (1, 1)]), k + 1.5, inf)
        let upperRow: Row = (row([(0, 1), (1, -1)]), -inf, k - 1)
        // The box of y: decimals of a few units around its value. Their products with a have 106
        // places below 2^-7, which the sum that the run keeps for the row cannot hold beside w·k.
        let below = 1.3 + 0.1717 * Double(g.integer(in: 0...9)), above = 2.1 + 0.2323 * Double(g.integer(in: 0...9))
        var bounds = (lower: [k - 2, 1, v - below], upper: [k + 2, 1.5, v + above])
        var u = 1.5
        var list: [Row]
        switch pin {
        case 0:
            (bounds.lower[0], bounds.upper[0]) = (k, k)
            list = [equation]
            u = 1
        case 1:
            list = [equation, (row([(0, 1)]), k - 0.5, inf), (row([(0, 1)]), -inf, k + 0.25)]
            u = 1
        case 2: list = [equation, lowerRow, upperRow]
        case 3: list = [lowerRow, equation, upperRow]
        default: list = [upperRow, equation, lowerRow]
        }
        if chain { list.append((row([(3, p), (2, -q)]), 0, 0)) }
        let rows = list.map(\.cells), rl = list.map(\.lower), ru = list.map(\.upper)
        var c = [costs.z, costs.u, chain ? 0 : cost]
        if chain {
            c.append(cost)
            bounds.lower.append(-10_000)
            bounds.upper.append(10_000)
        }
        let value = chain ? t : y
        let rest = costs.z * k + costs.u * u
        let optimum = rest + cost * value
        return Pinned(
            lp: Repair.model(rows, rl, ru, c: c, bounds.lower, bounds.upper, integer: [0]), optimum: optimum,
            allowance: abs(cost) * 4 * value.ulp + 4 * optimum.ulp + 1e-9 * Swift.max(1, abs(rest)),
            text: "(a \(a), w \(w), k \(k), v \(v), cost \(cost), pin \(pin), chain \(chain ? "\(p), \(q)" : "none"))")
    }

    /// The default search, one thread, exact gap, deterministic: its status and its value.
    static func search(
        _ lp: CompiledLP, primal: Bool, options: SearchOptions = .none
    ) async throws -> (status: SolveStatus, objective: Double) {
        let answer = try await BranchAndBound(
            engine: primal ? Simplex(.primal) : Simplex(.dual), search: options, gap: Gap(relative: 1e-9, absolute: 1e-9),
            deterministic: true
        ).solve(lp, context: ReviewMPR03Group.context())
        return (answer.status, answer.objectiveValue ?? .nan)
    }
}

@Suite("The ends that the default presolve hands to the engine")
struct PlainEndsRepairTests {
    typealias Support = ReviewMPR03Group

    /// The finding as a family with a closed form: the default search answers the value that the
    /// numbers of the model give the pinned column, times its cost, and not that value moved
    /// outward. Even seeds through the dual simplex, odd ones through the primal. (Before the
    /// repair 180 of the 240 were off, at worst by 79 times the optimum: 81 of the 95 with the
    /// value 0, and 62 of the 83 with the second column.)
    @Test func aCostlyColumnPinnedByAnEquationHasTheValueItsNumbersGive() async throws {
        var off = 0
        var worst = 0.0
        for seed in 0..<UInt64(240) {
            let model = PlainEndsRepair.pinned(seed)
            let answer = try await PlainEndsRepair.search(model.lp, primal: seed % 2 == 1)
            #expect(answer.status == .optimal, "seed \(seed): \(answer.status) \(model.text)")
            let objective = answer.objective
            let distance = abs(objective - model.optimum)
            if !(distance <= model.allowance) {
                off += 1
                worst = Swift.max(worst, distance / Swift.max(1, abs(model.optimum)))
            }
            #expect(distance <= model.allowance, "seed \(seed): \(objective) for \(model.optimum) \(model.text)")
        }
        print("pinned columns: \(off) of 240 off, at worst by \(worst) of the optimum")
    }

    /// The same models through `Automatic()`, which searches integer models with a portfolio.
    /// (Before the repair 45 of the 60 were off.)
    @Test func theFacadeAnswersThePinnedColumnsTheSame() async throws {
        for seed in 0..<UInt64(60) {
            let model = PlainEndsRepair.pinned(seed)
            let answer = try await Automatic().solve(model.lp, context: Support.context())
            #expect(answer.status == .optimal, "seed \(seed): \(answer.status) \(model.text)")
            let objective = answer.objectiveValue ?? .nan
            #expect(abs(objective - model.optimum) <= model.allowance, "seed \(seed): \(objective) for \(model.optimum) \(model.text)")
        }
    }

    /// The same models with the propagation of the nodes on (`SearchOptions.nodePropagation`, off
    /// by default): a test attempt for the same defect behind that option, which found none of
    /// its own. The root is presolved in the same way with the option on, so the 180 of 240 that
    /// were off before the repair were off here too, and none is now.
    @Test func withThePropagationOfTheNodesThePinnedColumnsHaveTheirValue() async throws {
        var off = 0
        for seed in 0..<UInt64(240) {
            let model = PlainEndsRepair.pinned(seed)
            let answer = try await PlainEndsRepair.search(
                model.lp, primal: seed % 2 == 1, options: SearchOptions(nodePropagation: true))
            #expect(answer.status == .optimal, "seed \(seed): \(answer.status) \(model.text)")
            if !(abs(answer.objective - model.optimum) <= model.allowance) { off += 1 }
            #expect(
                abs(answer.objective - model.optimum) <= model.allowance,
                "seed \(seed): \(answer.objective) for \(model.optimum) \(model.text)")
        }
        print("pinned columns, propagation of the nodes on: \(off) of 240 off")
    }

    /// Models of the review's family that the default search answered with a value that no point
    /// has, and answers exactly now: the value is the exact optimum of the numbers as typed and
    /// of the doubles as stored (a simplex over fractions on both), which HiGHS 1.16.1 finds too.
    /// Before: 6.4983 for 6.5, −403.69 for 2.334, 25009.94 for 25001.41, 0.5274 for 0.6107,
    /// −35.96 for −2.65, 3.7899 for 3.7982, 1.7375 for 2.5333, −15.52 for −9.3, −7.81 for −3.27.
    @Test(
        arguments: [
            (15_726, 6.5), (37_050, 2.3341666666666665), (57_102, 25001.411666666667), (75_642, 0.6107142857142858),
            (87_534, -2.65), (89_886, 3.7982142857142858), (101_682, 2.533333333333333), (47_958, -9.3),
            (69_954, -3.2666666666666666),
        ] as [(UInt64, Double)])
    func theFamilysCostlyColumnsHaveTheirOptimum(_ seed: UInt64, _ optimum: Double) async {
        for primal in [false, true] {
            let answer = await Support.search(Support.model(seed), presolve: .boundsOnly, primal: primal)
            #expect(answer.status == "optimal", "\(answer.text)")
            #expect(abs(answer.objective - optimum) <= 1e-9 * Swift.max(1, abs(optimum)), "primal \(primal): \(answer.text)")
            #expect(answer.miss <= 1, "\(answer.text)")
        }
    }

    /// The end of the next column is read from the end that the engine gets, not from the working
    /// bound (seed 12306 of the review's family). `−0.3·x0 − 4·x1 − 0.3·x2 = −8.3` leaves x2 the
    /// value 0 once x0 = 1 and x1 = 2 are known; its working upper end is 5.9e-15, one unit in
    /// the last place of 8.3 over 0.3. `10·x3 − 30·x2 = 0` gives x3 three times that, and x3
    /// costs −3e12: with the end of x3 read from the working bound of x2 the search answered
    /// "optimal" −5.0533, and −5.0 is the optimum of the numbers as typed, which HiGHS finds with
    /// its presolve. (The doubles as stored have −5.0216: 8.3 and 0.3 are not what a double
    /// holds, and x2 may be 2.4e-15 there. A value between the two is no defect; −5.0533 is
    /// below both.)
    @Test func theEndOfTheNextColumnIsReadFromTheEndThatIsHandedOn() async {
        for primal in [false, true] {
            let answer = await Support.search(Support.model(12_306), presolve: .boundsOnly, primal: primal)
            #expect(answer.status == "optimal", "\(answer.text)")
            #expect(answer.objective <= -5.0 + 1e-9 && answer.objective >= -5.0216493489801906 - 1e-9, "primal \(primal): \(answer.text)")
            #expect(answer.miss <= 1, "\(answer.text)")
        }
    }

    /// Two ends that pass each other are handed on as one value between them (seeds 2094 and
    /// 12776 of the review's family: the two of its 40,800 models of kinds 4, 6, 8 and 9 on which
    /// it happens). Row by row the run leaves x5 the lower end 0.3000000000000002 and the upper
    /// end 0.29999999999999466 (0.3000000000004638 and 0.29999999999961113 on the second): only
    /// the rounding of the run lies between them, and a box with crossed ends has no point. The
    /// engine gets their midpoint as both bounds (`handOnPlainEnds()`;
    /// `the_midpoint_is_near_every_point` in `verification/lean/PlainEnds.lean`), and the search
    /// answers what it answers on the model as given, without the rules of the root presolve.
    /// (With the column left at its working ends, 0.2999999999999891 and 0.30000000000000576 on
    /// the first, the first expectation fails; with the crossed ends handed on as they are, both.)
    @Test(
        arguments: [(2_094, 0.3000000000000002, 0.29999999999999466), (12_776, 0.3000000000004638, 0.29999999999961113)]
            as [(UInt64, Double, Double)])
    func endsThatPassEachOtherAreHandedOnAsOneValue(_ seed: UInt64, _ lower: Double, _ upper: Double) async throws {
        let model = Support.model(seed)
        let gap = Gap(relative: 1e-9, absolute: 1e-9)
        let search = BranchAndBound(engine: Simplex(.dual), gap: gap, deterministic: true)
        let tolerances = search.engine.searchTolerances
        let pre = search.rootPresolve(
            model.lp.withSidesAsRead(feasibility: tolerances.primalFeasibility), tolerances: tolerances)
        let one = 0.5 * (lower + upper)
        #expect(lower > upper && pre.reduced.xl[5] == one && pre.reduced.xu[5] == one, "\(pre.reduced.xl[5]) \(pre.reduced.xu[5])")
        let answer = await Support.search(model, presolve: .boundsOnly)
        let plain = try await BranchAndBound(engine: Simplex(.dual), gap: gap, deterministic: true, presolveRules: [])
            .solve(model.lp, context: Support.context())
        #expect(answer.status == "optimal" && plain.status == .optimal, "\(answer.text) \(plain.status)")
        let reference = plain.objectiveValue ?? .nan
        #expect(abs(answer.objective - reference) <= 1e-9 * Swift.max(1, abs(reference)), "\(answer.text) \(reference)")
    }

    /// Two models of the review's family on which the default search stopped with a point and no
    /// proof ("feasible") and ends with the proof now, at the exact optimum.
    @Test(arguments: [(29_680, -3.333710875), (106_807, -749992.6875)] as [(UInt64, Double)])
    func aSearchThatHadNoProofHasOne(_ seed: UInt64, _ optimum: Double) async {
        let answer = await Support.search(Support.model(seed), presolve: .boundsOnly)
        #expect(answer.status == "optimal", "\(answer.text)")
        #expect(abs(answer.objective - optimum) <= 1e-9 * Swift.max(1, abs(optimum)), "\(answer.text)")
    }

    /// A status that the repair changed, kept with its reason (a decision of the session of
    /// 2026-12-24, §13.17 item 100). Seed 36741 of the review's family has bounds that contradict
    /// each other within the tolerance: x4 ≥ 0.3000003333333333 beside `−0.03·x4 + 100·x3 = 199.991`
    /// and x3 ≤ 2. No point holds its numbers, as typed or as stored (a simplex over fractions),
    /// and HiGHS 1.16.1 says "infeasible" with its presolve (and "optimal" 19.9500005 without).
    /// The default search answered "feasible" 19.9500005002, a point without a proof that misses
    /// by 0.04 of what the checker allows; it answers "infeasible" now, as it did before the
    /// repair with rule P2 switched off. Either answer is within the tolerances; "infeasible" is
    /// the one that is true of the numbers.
    @Test func aModelWhoseNumbersHaveNoPointIsCalledInfeasible() async {
        let answer = await Support.search(Support.model(36_741), presolve: .boundsOnly)
        #expect(answer.status == "infeasible", "\(answer.text)")
    }

    /// A value that the repair changed, kept with its reason. Seed 62572 of the review's family
    /// is a chain of ten rows `−100·x(k+1) + x(k) = 0.5` from the whole column x1 down to x13, and
    /// the lower bound of x10, −0.005050505050465, admits x1 = 4 by 5e-19, less than one unit in
    /// its last place (8.7e-19). The numbers as typed have the optimum 13.507575757375506, at
    /// x1 = 4; the doubles as stored have 15.507575757325505, at x1 = 5, because the stored bound
    /// is above the decimal (a simplex over fractions on both). The default search answered the
    /// first and answers the second now, as HiGHS 1.16.1 does with its presolve (it answers the
    /// first without). Each is the exact optimum of one reading of the model, and a search is
    /// given the doubles.
    @Test func aBoundThatDecidesInItsLastPlaceHasOneOfItsTwoOptima() async {
        let answer = await Support.search(Support.model(62_572), presolve: .boundsOnly)
        #expect(answer.status == "optimal", "\(answer.text)")
        let typed = 13.507575757375506, stored = 15.507575757325505
        #expect(abs(answer.objective - typed) <= 1e-9 || abs(answer.objective - stored) <= 1e-9, "\(answer.text)")
        #expect(answer.miss <= 1, "\(answer.text)")
    }

    /// What the default search still answers below the exact optimum, after the repair, is the
    /// value of a point that the checker of §13.4 accepts, with room: models that were built to
    /// have such a point (kind 4 of the review's family: a point within the tolerance with a
    /// better value), and two others where a cost of 1e6 and more stands behind a miss of 1e-12.
    /// That is what a tolerance means, and no defect of the ends: HiGHS 1.16.1 answers the same
    /// value on 80824 (with its presolve and without), on 26968 and on 71668 (without).
    /// The exact optima: 24.190828880884396, −2.0122676767716667, 2.1224650800645906,
    /// −48.500150037875, −0.3090270815295815, −3.692550455, −9.5, 3.4875.
    @Test(
        arguments: [
            (15_208, 24.190828880884396), (26_968, -2.0122676767716667), (45_160, 2.1224650800645906),
            (71_668, -48.500150037875), (80_824, -0.3090270815295815), (93_436, -3.692550455), (11_197, -9.5),
            (45_620, 3.4875),
        ] as [(UInt64, Double)])
    func aValueBelowTheOptimumIsThatOfAPointWithinTheTolerance(_ seed: UInt64, _ optimum: Double) async {
        let answer = await Support.search(Support.model(seed), presolve: .boundsOnly)
        #expect(answer.status == "optimal", "\(answer.text)")
        #expect(answer.objective <= optimum + 1e-9 * Swift.max(1, abs(optimum)), "\(answer.text)")
        #expect(answer.miss <= 0.2, "\(answer.text)")
    }
}

/// What the repair met and left: bare failing tests.
@Suite("The ends that the default presolve hands to the engine, open findings")
struct PlainEndsRepairFindingTests {
    typealias Support = ReviewMPR03Group

    /// High by the letter, behind the option `presolve: .reduce`; there before this repair and
    /// not changed by it. The reducing presolve fixes a column on a working bound that stands
    /// moved outward, or leaves the engine such a bound, and a cost of 3e12 to 3e14 makes a
    /// value that no point has of the distance: −7.81 for −3.27 (69954), −15.52 for −9.3 (47958),
    /// −2.5345 for −2.525 (62202), −75392.59 for −74994.69 (69414), 1.93992 for 1.94191 (7758),
    /// −11.6716 for −11.6625 (39270), 1.93064 for 1.93125 (73350). Each point misses by less than
    /// 1e-9 of what the checker allows. The default search has the optimum on all seven since the
    /// repair of 2026-12-24 (`theFamilysCostlyColumnsHaveTheirOptimum`), and handing the noted
    /// ends on in mode `.reduceMILP` as well made 11 of the 16 known ones exact in a measurement
    /// of the same day (`rep-plain/` of the run's handoff folder).
    @Test(
        arguments: [
            (69_954, -3.2666666666666666), (47_958, -9.3), (62_202, -2.525), (69_414, -74994.69), (7_758, 1.941911764705883),
            (39_270, -11.6625), (73_350, 1.93125),
        ] as [(UInt64, Double)])
    func aReducedSearchHasNoValueThatNoPointHas(_ seed: UInt64, _ optimum: Double) async {
        let answer = await Support.search(Support.model(seed), presolve: .reduce)
        #expect(abs(answer.objective - optimum) <= 1e-4 * Swift.max(1, abs(optimum)), "\(answer.text)")
    }
}
