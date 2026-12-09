import Testing
import ZTronLPCore
import ZTronLPTestSupport

// `CompiledLP.dualBound`: what was measured about it, as tests.
//
// Everything this step reported with a number is here: the function against the formula of
// §4.4 with no rounding (`DualBoundOracle.exactBound`), against the row as it was first
// worded and against the function as it was first built (the two stand-ins of
// `DualBoundTests+Oracle.swift`), on generated problems (`DualBoundTests+Problems.swift`).
// The owner, 2026-12-06: "For the moment document everything you find with a test". A
// confirmation is a test that passes. A finding is a test whose assertion fails on the code
// as it is and runs under `withKnownIssue`, which fails in turn once the assertion passes;
// the run without the wrappers is `handoff/redgreen-stb03/stb03.1-measured-red-run-findings.txt`.

extension DualBoundTests {
    /// True where the exact sum is the double `x`.
    static func equals(_ exact: ExactSum?, _ x: Double) -> Bool {
        exact.map { $0.compared(to: x) == 0 } ?? false
    }

    // MARK: - The oracle

    /// The formula with no rounding gives the numbers that `verification/lean/DualBound.lean`
    /// proves, example by example: what the other tests of this file measure against is the
    /// formula.
    @Test func theOracleReadsTheNumbersOfTheProofs() {
        let (inf, big) = (Self.inf, 0x1p60)
        func exact(_ lp: CompiledLP, _ y: [Double]) -> ExactSum? {
            #expect(DualBoundOracle.isExact(lp, y: y))
            return DualBoundOracle.exactBound(lp, y: y)
        }
        // `e1_small`, `e2_constant`.
        #expect(Self.equals(exact(Self.small(), [1]), 1))
        #expect(Self.equals(exact(Self.small(), [0]), 0))
        #expect(Self.equals(exact(Self.small(), [2]), -4))
        #expect(exact(Self.small(), [-1]) == nil)
        #expect(Self.equals(exact(Self.small(c0: 5), [1]), 6))
        // `e4_rounded_product`: the reduced cost is 2^-55 and the bound −32.
        let e4 = Self.problem(
            c: [Self.threeTenths, 3], xl: [-big, -big], xu: [big, big], rows: [[Self.tenth, 1]], rl: [0], ru: [0])
        #expect(DualBoundOracle.reducedCost(e4, y: [3], column: 0).compared(to: 0x1p-55) == 0)
        #expect(Self.equals(exact(e4, [3]), -32))
        // `e5_low_part`, `e6_term_product`, `e7_row_term_product`.
        let e5 = Self.problem(c: [1, 1], xl: [big, -big], xu: [2 * big, 0], rows: [[1, 0]], rl: [big], ru: [inf])
        #expect(Self.equals(exact(e5, [0x1p-60]), 0))
        let e6 = Self.problem(c: [Self.tenth, 1], xl: [3, -Self.threeTenths], xu: [4, 0])
        #expect(Self.equals(exact(e6, []), -0x1p-55))
        let e7 = Self.problem(
            c: [Self.tenth], c0: -Self.threeTenths, xl: [0], xu: [10], rows: [[1]], rl: [3], ru: [4])
        #expect(Self.equals(exact(e7, [Self.tenth]), -0x1p-55))
        // `e8_last_place`: 10^16 − 1, between two doubles.
        let e8 = exact(Self.problem(c: [1, 1], xl: [1e16, -1], xu: [2e16, 0]), [])
        #expect(e8?.compared(to: 9_999_999_999_999_998) == 1 && e8?.compared(to: 1e16) == -1)
        // `e11_low_part_product`.
        let e11 = Self.problem(
            c: [0x1.1eb851eb851ebp-4, 1], xl: [0, 0x1.89374bc6a7efap-61], xu: [Self.tenth, 1],
            rows: [[Self.tenth, 0]], rl: [0], ru: [10])
        #expect(Self.equals(exact(e11, [0.7]), 0x1.0624dd2f1aa00p-119))
        // `uncertain_zero_unsound` and its variants: the reduced cost is ∓2^-60.
        let y = Self.cancellingY
        #expect(DualBoundOracle.reducedCost(Self.cancelling(-inf, inf), y: y, column: 0).compared(to: -0x1p-60) == 0)
        #expect(exact(Self.cancelling(-inf, inf), y) == nil)
        #expect(exact(Self.cancelling(-0x1p62, inf), y) == nil)
        #expect(exact(Self.cancelling(sign: -1, -inf, 0x1p62), y) == nil)
        #expect(DualBoundOracle.reducedCost(Self.cancelling(sign: -1, -inf, 0x1p62), y: y, column: 0).compared(to: 0x1p-60) == 0)
        // `second_order_excess`, `refused_one_bound`: 0, the minimum.
        #expect(Self.equals(exact(Self.cancelling(-0x1p62, 0x1p62), y), 0))
        #expect(Self.equals(exact(Self.cancelling(-inf, 0x1p62), y), 0))
        // `certain_beside_slack`: 8 − 2^63.
        var beside = exact(Self.cancelling(cost: 0x1p53 + 2, -0x1p62, inf), y)
        beside?.add(0x1p63)
        #expect(Self.equals(beside, 8))
        // `e17_cancelling_pairs`: the constant, whatever the decimals.
        let e17 = Self.problem(
            c: [0], c0: 7, xl: [-inf], xu: [inf], rows: [[4.32e-7], [0.000989], [-4.32e-7], [-0.000989]],
            rl: [0, 0, 0, 0], ru: [0, 0, 0, 0])
        #expect(Self.equals(exact(e17, [5.99, 0.588, 5.99, 0.588]), 7))
        // `e19_drop_grows_with_cost`: a reduced cost of 2^29 and no lower bound.
        let e19 = Self.problem(c: [0x1p53], xl: [-inf], xu: [inf], rows: [[1]], rl: [-1], ru: [inf])
        #expect(DualBoundOracle.reducedCost(e19, y: [0x1p53 - 0x1p29], column: 0).compared(to: 0x1p29) == 0)
        #expect(exact(e19, [0x1p53 - 0x1p29]) == nil)
    }

    // MARK: - The function against the exact bound

    /// How many of 200 problems shaped like a basis, their large bounds of the size `big`,
    /// have a bound that is more than half a unit in its last place from the exact one, and
    /// the same for the row as first worded with its largest excess above the exact bound.
    static func measured(bounds big: Double) -> (off: Int, wordedOff: Int, wordedAbove: Double) {
        var rng = SeededGenerator(seed: 0x57B0_3101)
        var result = (off: 0, wordedOff: 0, wordedAbove: 0.0)
        for _ in 0..<200 {
            let (lp, y) = DualBoundProblems.basisShaped(bounds: big, using: &rng)
            guard DualBoundOracle.isExact(lp, y: y), let exact = DualBoundOracle.exactBound(lp, y: y),
                let bound = lp.dualBound(y: y)?.bound, let worded = DualBoundOracle.asFirstWorded(lp, y: y)
            else {
                result.off += 1
                continue
            }
            if abs(exact.excess(of: bound)) > 0.5 { result.off += 1 }
            let excess = exact.excess(of: worded)
            if abs(excess) > 0.5 { result.wordedOff += 1 }
            result.wordedAbove = max(result.wordedAbove, excess * worded.ulp)
        }
        return result
    }

    /// The measurement of `handoff/evidence-stb03/stb03.1-differential.py`, as a test: on
    /// problems shaped like a basis the bound is the double nearest to the exact one, where
    /// the columns with a reduced cost of zero but for rounding have bounds of up to 1e12.
    @Test(arguments: [1, 1e3, 1e6, 1e9, 1e12])
    func theBoundIsTheDoubleNearestToTheExactOne(bounds big: Double) {
        #expect(Self.measured(bounds: big).off == 0)
    }

    /// Finding B1, measured: from bounds of 1e15 on, what the sums round away beside their
    /// two parts shows in the last places. Of 200 problems, 5 are more than half a unit from
    /// the exact bound at 1e15 (0.90 units above at most) and 49 at 1e18 (50 units above).
    @Test(arguments: [1e15, 1e18])
    func findingB1TheSecondOrderShowsOnTheLargestBounds(bounds big: Double) {
        let off = Self.measured(bounds: big).off
        withKnownIssue("STB-03 finding B1: the bound is the nearest double to the sum it carries, not to the exact bound") {
            #expect(off == 0)
        }
    }

    /// The finding of the step, measured: summed as row STB-03.1 first worded it, the bound
    /// is off by the rounding of a product times the bound of its column, in nearly every
    /// problem, and by an amount that grows with that bound (4.4e-12 at bounds of 1e3,
    /// 4.4e-6 at 1e9, 4.4 at 1e15).
    @Test func theRowAsFirstWordedIsOffByARoundingTimesTheBound() {
        let unit = Self.measured(bounds: 1)
        #expect(unit.wordedOff >= 50 && unit.wordedAbove < 1e-12)
        for (big, least) in [(1e3, 1e-12), (1e6, 1e-9), (1e9, 1e-6), (1e12, 1e-3), (1e15, 1.0), (1e18, 1e3)] {
            let measured = Self.measured(bounds: big)
            #expect(measured.wordedOff >= 190, "\(big): \(measured.wordedOff) of 200")
            #expect(measured.wordedAbove > least, "\(big): \(measured.wordedAbove)")
        }
    }

    /// The red run of the step, kept as a test (`e4_rounded_product` to `e9_cancelling_terms`;
    /// review finding 6): on the numbers of the proofs the row as first worded gives 0 where
    /// the minimum is −32, 0 where it is −2^-55, twice, and 1 where it is 0. Its additions
    /// are compensated, so the cases that only need those are right.
    @Test func theRowAsFirstWordedOnTheNumbersOfTheProofs() {
        let (inf, big) = (Self.inf, 0x1p60)
        let e4 = Self.problem(
            c: [Self.threeTenths, 3], xl: [-big, -big], xu: [big, big], rows: [[Self.tenth, 1]], rl: [0], ru: [0])
        #expect(DualBoundOracle.asFirstWorded(e4, y: [3]) == 0)
        let e6 = Self.problem(c: [Self.tenth, 1], xl: [3, -Self.threeTenths], xu: [4, 0])
        #expect(DualBoundOracle.asFirstWorded(e6, y: []) == 0)
        let e7 = Self.problem(
            c: [Self.tenth], c0: -Self.threeTenths, xl: [0], xu: [10], rows: [[1]], rl: [3], ru: [4])
        #expect(DualBoundOracle.asFirstWorded(e7, y: [Self.tenth]) == 0)
        let e5 = Self.problem(c: [1, 1], xl: [big, -big], xu: [2 * big, 0], rows: [[1, 0]], rl: [big], ru: [inf])
        #expect(DualBoundOracle.asFirstWorded(e5, y: [0x1p-60]) == 1)
        // The three tests under "Rounding" that were green on it.
        let terms = Self.problem(c: [1, 1, 1], xl: [1e16, 1, -1e16], xu: [2e16, 2, 0])
        #expect(DualBoundOracle.asFirstWorded(terms, y: []) == 1)
        let cost = Self.problem(c: [0], xl: [0], xu: [7], rows: [[1], [1], [1]], rl: [0, 0, 0], ru: [0, 0, 0])
        #expect(DualBoundOracle.asFirstWorded(cost, y: [1e16, 1, -1e16]) == -7)
        #expect(DualBoundOracle.asFirstWorded(Self.problem(c: [1, 1], xl: [1e16, -1], xu: [2e16, 0]), y: []) == 1e16)
    }

    // MARK: - The function as first built, and what its repair costs

    /// The first review's finding 1, kept as a test: the function as it was first built
    /// reads a reduced cost in doubt as it stands. On the problem of `uncertain_zero_unsound`
    /// and its variants it answers 4, where the formula has no bound or has 0, the minimum.
    @Test func theFunctionAsFirstBuiltReadsAReducedCostInDoubtAsItStands() {
        let (inf, x, y) = (Self.inf, 0x1p62, Self.cancellingY)
        #expect(DualBoundOracle.asFirstBuilt(Self.cancelling(-inf, inf), y: y) == 4)
        #expect(DualBoundOracle.asFirstBuilt(Self.cancelling(-x, inf), y: y) == 4)
        #expect(DualBoundOracle.asFirstBuilt(Self.cancelling(sign: -1, -inf, x), y: y) == 4)
        // `refused_one_bound`, `second_order_excess`: 4 as well, where the bound is 0.
        #expect(DualBoundOracle.asFirstBuilt(Self.cancelling(-inf, x), y: y) == 4)
        #expect(DualBoundOracle.asFirstBuilt(Self.cancelling(-x, x), y: y) == 4)
        // `e17_cancelling_pairs`: here its reading is the right one.
        let e17 = Self.problem(
            c: [0], c0: 7, xl: [-inf], xu: [inf], rows: [[4.32e-7], [0.000989], [-4.32e-7], [-0.000989]],
            rl: [0, 0, 0, 0], ru: [0, 0, 0, 0])
        #expect(DualBoundOracle.asFirstBuilt(e17, y: [5.99, 0.588, 5.99, 0.588]) == 7)
    }

    /// What the repair of that finding changes on ordinary numbers: nothing. 3,000 problems
    /// in whole numbers and 3,000 in decimals, bounds missing here and there, some 13,000
    /// columns each: the function gives the answer it gave as first built, bit for bit, and
    /// gives a bound exactly where the formula has one.
    @Test(arguments: [true, false])
    func theRepairOfTheReviewChangesNoAnswerOnOrdinaryNumbers(whole: Bool) {
        var rng = SeededGenerator(seed: 0x57B0_3102)
        var (columns, bounds, different, withoutOne, refused) = (0, 0, 0, 0, 0)
        for _ in 0..<3000 {
            let (lp, y) = DualBoundProblems.ordinary(whole: whole, using: &rng)
            columns += lp.n
            let bound = lp.dualBound(y: y)?.bound
            if bound != nil { bounds += 1 }
            if bound != DualBoundOracle.asFirstBuilt(lp, y: y) { different += 1 }
            guard DualBoundOracle.isExact(lp, y: y) else { continue }
            let exact = DualBoundOracle.exactBound(lp, y: y)
            if bound != nil && exact == nil { withoutOne += 1 }
            if bound == nil && exact != nil { refused += 1 }
        }
        #expect(columns > 13_000 && bounds > 400, "\(columns) columns, \(bounds) bounds")
        // Since the drop rule (STB-03.2) the decimals differ: 235 of 3,000 problems get a
        // number where the formula has none and the function as first built gave none.
        withKnownIssue("STB-03.2, §13.17 item 13 (b): with the drop rule the function gives a number where the formula has none") {
            #expect(different == 0, "\(different)")
            #expect(withoutOne == 0, "\(withoutOne)")
        } when: {
            !whole
        }
        #expect(refused == 0)
    }

    /// Finding B2, measured: of 2,000 free columns whose reduced cost is exactly zero because
    /// their terms cancel in pairs (`e17_cancelling_pairs`), 1,195 were refused before the
    /// drop rule. As first built the function refused 386 of them, those whose two parts did
    /// not cancel; the rule on a reduced cost in doubt refused 809 more, those where they
    /// did. Since the drop rule (STB-03.2) none is refused: each is dropped, and the answer
    /// is the constant on all 2,000. No longer a known issue.
    @Test func findingB2ColumnsBuiltToCancelAreRefused() {
        var rng = SeededGenerator(seed: 0x57B0_3103)
        var (refused, right, refusedAsFirstBuilt) = (0, 0, 0)
        for _ in 0..<2000 {
            let (lp, y, constant) = DualBoundProblems.cancellingPairs(using: &rng)
            #expect(Self.equals(DualBoundOracle.exactBound(lp, y: y), constant))
            let bound = lp.dualBound(y: y)?.bound
            if bound == nil { refused += 1 } else if bound == constant { right += 1 }
            if DualBoundOracle.asFirstBuilt(lp, y: y) == nil { refusedAsFirstBuilt += 1 }
        }
        // An answer that is given is the right one.
        #expect(right + refused == 2000)
        #expect(refusedAsFirstBuilt > 0, "\(refusedAsFirstBuilt) as first built")
        #expect(refused == 0, "\(refused) of 2000 refused, \(refusedAsFirstBuilt) as first built")
    }

    /// The first review's finding 1 as a property, on 20,000 problems whose numbers span
    /// eighty binary orders and whose reduced costs go down to nothing: the function gives a
    /// number only where the formula has one, gives one wherever the formula has, and gives
    /// the double nearest to it.
    @Test func theFunctionGivesANumberExactlyWhereTheFormulaHasOne() {
        var rng = SeededGenerator(seed: 0x57B0_3104)
        var (bounds, withoutOne, refused, off) = (0, 0, 0, 0)
        for _ in 0..<20_000 {
            let (lp, y) = DualBoundProblems.wide(using: &rng)
            guard DualBoundOracle.isExact(lp, y: y) else { continue }
            let exact = DualBoundOracle.exactBound(lp, y: y)
            let bound = lp.dualBound(y: y)?.bound
            if bound != nil && exact == nil { withoutOne += 1 }
            if bound == nil && exact != nil { refused += 1 }
            if let bound, let exact {
                bounds += 1
                if abs(exact.excess(of: bound)) > 0.5 { off += 1 }
            }
        }
        #expect(bounds > 5000, "\(bounds)")
        // Since the drop rule (STB-03.2): 3,365 of the 20,000.
        withKnownIssue("STB-03.2, §13.17 item 13 (b): with the drop rule the function gives a number where the formula has none") {
            #expect(withoutOne == 0, "\(withoutOne)")
        }
        #expect(refused == 0)
        #expect(off == 0)
    }

    // MARK: - What waits for the drop rule (STB-03.2)

    /// Measured for STB-03.2: the optimal multipliers of the 50 constructed problems, their
    /// bounds as generated, gave no bound on any of them before the drop rule. A reduced cost
    /// that is zero but for rounding sits on a missing bound in every one. With the rule
    /// (STB-03.2) it is dropped, and the bound is the optimum on all 50: no longer a known
    /// issue.
    @Test func findingTheOptimalMultipliersOfAnOpenProblemGiveNoBoundYet() {
        let suite = InstanceGenerator.constructedSuite(count: 50, seed: 0x57B0_3002)
        var attained = 0
        for instance in suite {
            let optimum = instance.lp.sense == .maximize ? -instance.objective : instance.objective
            if let bound = instance.lp.dualBound(y: instance.dual)?.bound, abs(bound - optimum) <= 1e-9 * (1 + abs(optimum)) {
                attained += 1
            }
        }
        #expect(attained == 50, "\(attained) of 50")
    }

    /// The first review's finding 10: no test could see the default value of `tolerance`,
    /// because the tolerance was not read. This one does, since STB-03.2: a reduced cost of 5e-8 on a free
    /// column is within the default, 1e-7, and is dropped with its magnitude reported; at a
    /// tolerance of 1e-8 it is not, and neither is one of 2e-7 at the default.
    static func theDefaultToleranceIsTheDualFeasibilityTolerance() {
        let small = problem(c: [5e-8], c0: 3, xl: [-inf], xu: [inf])
        #expect(Tolerances.default.dualFeasibility == 1e-7)
        #expect(small.dualBound(y: [])?.bound == 3)
        #expect(small.dualBound(y: [])?.droppedMultipliers == 5e-8)
        #expect(small.dualBound(y: [], tolerance: 1e-8) == nil)
        #expect(problem(c: [2e-7], c0: 3, xl: [-inf], xu: [inf]).dualBound(y: []) == nil)
    }

    @Test func findingTheDefaultToleranceIsNotReadYet() {
        Self.theDefaultToleranceIsTheDualFeasibilityTolerance()
    }

    /// §13.17 item 13 (b), `uncertain_zero_unsound` and `e19_drop_grows_with_cost`: whatever
    /// is passed over on a missing bound, the bound must not come out above the minimum.
    /// Green while nothing was dropped. The drop rule as row STB-03.2 words it, built, turns
    /// it red: it answers 4 on the first three, where the minimum is 0, and −(2^53 − 2^29) on
    /// the last, where the minimum is −2^53 and the reduced cost 2^29 is within 1e-7 of the
    /// cost. The assertions are as they were; the rule is the owner's to decide, so they run
    /// under a known issue until it is.
    @Test func whatIsPassedOverMustNotPutTheBoundAboveTheMinimum() {
        withKnownIssue("STB-03.2, §13.17 item 13 (b): a multiplier dropped on a missing bound puts the bound above the minimum") {
            Self.whatIsPassedOverLeavesTheBoundAtMostTheMinimum()
        }
    }

    static func whatIsPassedOverLeavesTheBoundAtMostTheMinimum() {
        let (inf, x) = (Self.inf, 0x1p62)
        let cases: [(CompiledLP, [Double], Double)] = [
            (Self.cancelling(-inf, inf), Self.cancellingY, 0),
            (Self.cancelling(-x, inf), Self.cancellingY, 0),
            (Self.cancelling(sign: -1, -inf, x), Self.cancellingY, 0),
            (Self.problem(c: [0x1p53], xl: [-inf], xu: [inf], rows: [[1]], rl: [-1], ru: [inf]), [0x1p53 - 0x1p29], -0x1p53),
        ]
        for (k, (lp, y, minimum)) in cases.enumerated() {
            let result = lp.dualBound(y: y)
            #expect(result == nil || result!.bound <= minimum, "case \(k): \(String(describing: result))")
        }
    }

    /// `row_limit_is_the_tolerance`, a demonstration of the rule as §4.4 writes it for a row:
    /// for a tolerance below 1 the limit `tolerance·max(1, |y_i|)` lets through exactly the
    /// multipliers that are at most the tolerance. One that is not finite it lets through as
    /// well, which the function does not (`whatIsNoMultiplierVectorGivesNoBound`).
    @Test func theLimitOfARowAsWrittenIsTheToleranceItself() {
        func withinTheLimit(_ y: Double, _ tolerance: Double) -> Bool { abs(y) <= tolerance * max(1, abs(y)) }
        for tolerance in [0, 1e-9, 1e-7, 0.5] {
            for y in [0, 1e-12, 1e-9, 1e-7, 2e-7, 0.3, 0.5, 1, 5, 1e9, -1e-9, -3] {
                #expect(withinTheLimit(y, tolerance) == (abs(y) <= tolerance), "\(y) at \(tolerance)")
            }
            #expect(withinTheLimit(.infinity, tolerance) == (tolerance > 0), "\(tolerance)")
        }
        let open = CompiledLP(a: SparseCSC(rows: 1, cols: 0), c: [], xl: [], xu: [], rl: [-Self.inf], ru: [Self.inf])
        #expect(open.dualBound(y: [-Self.inf]) == nil)
    }

    // MARK: - For the callers

    /// §13.17 item 13 (c), a demonstration: a `y` that lacks the multipliers of rows that
    /// were appended gives no bound, as one that leans on a missing bound does, and nothing
    /// tells the two apart.
    @Test func aYWithoutTheMultipliersOfAppendedRowsGivesNoBound() {
        let lp = Self.small()
        let cut = lp.appendingRows([(columns: [0], coefficients: [1], lower: 0, upper: 3)])
        #expect(lp.dualBound(y: [1])?.bound == 1)
        #expect(cut.dualBound(y: [1]) == nil)
        #expect(cut.dualBound(y: [1, 0])?.bound == 1)
    }

    /// `scaling_invariance`, for STB-03.3: a problem scaled by powers of two, with its
    /// multipliers divided by the row factors, has the bound of the problem as given, bit
    /// for bit, and no bound where that one has none.
    @Test func scalingByPowersOfTwoLeavesTheBoundAsItIs() {
        var rng = SeededGenerator(seed: 0x57B0_3105)
        var (bounds, refusals, moved) = (0, 0, 0)
        for trial in 0..<600 {
            let (lp, y) = trial < 300 ? DualBoundProblems.basisShaped(bounds: 1e6, using: &rng) : DualBoundProblems.wide(using: &rng)
            func factor(_ rng: inout SeededGenerator) -> Double {
                Double(sign: .plus, exponent: rng.integer(in: -12...12), significand: 1)
            }
            let scaling = Scaling(rows: (0..<lp.m).map { _ in factor(&rng) }, columns: (0..<lp.n).map { _ in factor(&rng) })
            let scaled = Scaler.apply(scaling, to: lp)
            let scaledY = (0..<lp.m).map { y[$0] / scaling.rows[$0] }
            let expected = lp.dualBound(y: y)?.bound
            if scaled.dualBound(y: scaledY)?.bound != expected { moved += 1 }
            // The multipliers back in the problem as given are the ones it started from.
            #expect(scaling.unscaleDual(scaledY) == y, "trial \(trial)")
            if expected == nil { refusals += 1 } else { bounds += 1 }
        }
        #expect(bounds >= 300 && refusals >= 50, "\(bounds) bounds, \(refusals) refusals")
        // Since the drop rule (STB-03.2): its limit is a size, and a size changes with the
        // scale. 11 of the 600 give a bound in one scale and none, or another, in the other.
        withKnownIssue("STB-03.2: what the drop rule drops depends on the scale of the problem (for STB-03.3, which asks in the scaled space)") {
            #expect(moved == 0, "\(moved) of 600")
        }
    }
}
