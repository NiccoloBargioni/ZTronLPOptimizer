import Foundation
import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The final check does not refuse a healthy answer, and still catches a wrong one: the repair of
// findings 1 to 3 of the review of row DEF-04.9 (specification v0.2 §13.4). What decides here is
// the rule of the independent checker (`Scripts/miplib/check_solution.py`), evaluated without
// rounding; the mathematics is in `verification/lean/FinalCheckAcceptance.lean`.

private let inf = Double.infinity

/// A sum of products of two doubles without rounding: fixed point, 32 bits a limb, the last place
/// 2⁻²²⁴⁰.
private struct ExactSum {
    private var limbs = [Int64](repeating: 0, count: 140)

    private static func split(_ d: Double) -> (UInt64, Int) {
        let raw = Int(d.exponentBitPattern)
        return raw == 0
            ? (d.significandBitPattern, -1074) : (d.significandBitPattern | (1 << 52), raw - 1075)
    }

    mutating func add(_ a: Double, _ b: Double) {
        precondition(a.isFinite && b.isFinite)
        let (ma, ea) = Self.split(a), (mb, eb) = Self.split(b)
        let negative = (a.sign == .minus) != (b.sign == .minus)
        let product = ma.multipliedFullWidth(by: mb)
        let position = ea + eb + 2240
        let shift = UInt64(position % 32)
        var k = position / 32
        var carry: UInt64 = 0
        for word in [product.low & 0xFFFF_FFFF, product.low >> 32, product.high & 0xFFFF_FFFF, product.high >> 32, 0] {
            let shifted = (word << shift) | carry
            carry = shifted >> 32
            limbs[k] += negative ? -Int64(shifted & 0xFFFF_FFFF) : Int64(shifted & 0xFFFF_FFFF)
            k += 1
        }
    }

    /// Adds 1,000,000 · a · b, as the seven powers of two of a million: each a·2^k is exact.
    mutating func addMillion(_ a: Double, _ b: Double) {
        for power in [524_288.0, 262_144, 131_072, 65_536, 16_384, 512, 64] { add(a * power, b) }
    }

    /// −1, 0 or 1: the sign of the sum.
    var sign: Int {
        var digits = limbs
        for k in 0..<(digits.count - 1) {
            let low = digits[k] & 0xFFFF_FFFF
            digits[k + 1] += (digits[k] - low) >> 32
            digits[k] = low
        }
        if digits[digits.count - 1] < 0 { return -1 }
        return digits.contains { $0 != 0 } ? 1 : 0
    }
}

/// The checker's rule on bounds and rows, without rounding: every side missed by at most
/// `part` · 1e-6 · max(1, |side|). With `part` 1 it is the checker's own.
private func theCheckerAccepts(_ x: [Double], _ lp: CompiledLP, part: Double = 1) -> Bool {
    /// Whether `sign`·(Σ terms − side) ≤ part · 1e-6 · max(1, |side|), times a million.
    func holds(_ terms: [(Double, Double)], _ side: Double, _ sign: Double) -> Bool {
        var sum = ExactSum()
        for (a, b) in terms { sum.addMillion(sign * a, b) }
        sum.addMillion(-sign * side, 1)
        sum.add(-part, max(1, abs(side)))
        return sum.sign <= 0
    }
    func within(_ terms: [(Double, Double)], _ lower: Double, _ upper: Double) -> Bool {
        (lower == -inf || holds(terms, lower, -1)) && (upper == inf || holds(terms, upper, 1))
    }
    for j in 0..<lp.n where !within([(1, x[j])], lp.xl[j], lp.xu[j]) { return false }
    for i in 0..<lp.m {
        let terms = (lp.aT.colStart[i]..<lp.aT.colStart[i + 1]).map { (lp.aT.values[$0], x[Int(lp.aT.rowIndex[$0])]) }
        if !within(terms, lp.rl[i], lp.ru[i]) { return false }
    }
    return true
}

/// Random pure LPs with rows and columns over many decades around a point that is known to
/// satisfy them (the family `lpwide` of the review's probe): in 2 of 100 the root run of a
/// simplex engine ends on a point that the rule for incumbents does not admit.
private func wideLP(_ k: Int) -> CompiledLP {
    var rng = SeededGenerator(seed: UInt64(k) &+ 7_000_000)
    func decimal(_ range: ClosedRange<Double>, _ digits: Double) -> Double {
        (rng.uniform(in: range) * digits).rounded() / digits
    }
    func decade(_ range: ClosedRange<Int>) -> Double { pow(10, Double(rng.integer(in: range))) }
    let n = rng.integer(in: 3...10), m = rng.integer(in: 2...8)
    var known = [Double](), xu = [Double]()
    for _ in 0..<n {
        let upper = decade(-2...3) * decimal(0.5...2, 1e7)
        xu.append(upper)
        known.append(upper * (rng.chance(0.3) ? 1 : decimal(0...1, 1e3)))
    }
    var rows = [(entries: [(Int, Double)], lower: Double, upper: Double)]()
    for _ in 0..<m {
        var entries = [(Int, Double)](), activity = 0.0
        for j in 0..<n where rng.chance(0.5) {
            let value = decimal(-9...9, 1e4) * decade(-3...4)
            if value != 0 { entries.append((j, value)); activity += value * known[j] }
        }
        if entries.isEmpty { continue }
        let slack = rng.chance(0.6) ? 0 : abs(activity) * rng.uniform()
        switch rng.integer(in: 0...2) {
        case 0: rows.append((entries, activity, activity))
        case 1: rows.append((entries, activity - slack, inf))
        default: rows.append((entries, -inf, activity + slack))
        }
    }
    if rows.isEmpty { rows = [([(0, 1.0)], -inf, xu[0])] }
    return NodePropagationTests.problem(
        c: (0..<n).map { _ in decimal(-5...5, 1e3) }, xl: [Double](repeating: 0, count: n), xu: xu, integers: [], rows: rows)
}

@Suite struct FinalCheckAcceptanceTests {
    // MARK: - The two sides of the check, by name

    /// A healthy answer is not refused: on 400 random LPs with both simplex methods, a point the
    /// final check refuses is one that the checker rejects, and a point it returns is one that
    /// the rule for incumbents admits or the checker accepts. With the rule for incumbents alone
    /// 17 of these 800 answers were refused, and the checker accepts 16 of the 17 points.
    @Test func aHealthyAnswerIsNotRefused() async throws {
        var returnedBeyondTheRule = 0, refused = 0
        for k in 0..<400 {
            let lp = wideLP(k)
            for engine in [Simplex(.primal), Simplex(.dual)] {
                let answer = try await BranchAndBound(engine: engine, deterministic: true).solve(lp)
                if let x = answer.primal {
                    #expect(answer.status == .optimal && answer.defenses.isEmpty, "\(k): \(answer.status)")
                    if !IncumbentRule.admits(x, on: lp, feasibility: 1e-7) {
                        returnedBeyondTheRule += 1
                        #expect(theCheckerAccepts(x, lp), "\(k): a returned point is not accepted by the checker")
                    }
                } else if answer.defenses.contains(where: { $0.kind == .finalCheckFailed }) {
                    refused += 1
                    // A pure LP: the point that was refused is the root's.
                    let x = try #require(answer.root.primal)
                    #expect(!theCheckerAccepts(x, lp), "\(k), \(engine.method): a healthy answer is refused: \(answer.defenses)")
                }
            }
        }
        #expect(returnedBeyondTheRule >= 5, "the set shows the case: \(returnedBeyondTheRule) returned, \(refused) refused")
    }

    /// A wrong point and a wrong objective are still caught, on 50 small MILPs solved to the end:
    /// a row, a bound, an integer column missed by a little more than the checker accepts; an
    /// objective off by a little more than one part in a billion. The same by a little less passes.
    @Test func aWrongPointAndAWrongObjectiveAreStillCaught() async throws {
        for k in 0..<50 {
            let lp = FinalCheckTests.model(k)
            let answer = try await BranchAndBound(engine: Simplex(.dual)).solve(lp)
            let x = try #require(answer.primal), value = try #require(answer.objectiveValue)
            func passes(_ point: [Double], _ objective: Double?, on lp: CompiledLP) -> Bool {
                FinalCheck.refusal(of: point, objective: objective, on: lp, feasibility: 1e-7) == nil
            }
            #expect(passes(x, value, on: lp), "\(k)")

            // A row moved under the point, the one with the largest activity: it is missed by a
            // part of what the checker accepts of it.
            let activity = lp.rowActivity(x)
            let row = try #require((0..<lp.m).max { activity[$0] < activity[$1] })
            for (part, good) in [(0.5, true), (0.99, true), (1.01, false), (2, false), (1e6, false)] {
                // activity − side = part · 1e-6 · side, for a side above 1.
                var ru = lp.ru
                ru[row] = activity[row] / (1 + part * 1e-6)
                #expect(ru[row] > 1)
                #expect(passes(x, value, on: lp.withRowBounds(rl: lp.rl, ru: ru)) == good, "\(k): row, \(part)")
            }
            // An integer column off a whole number, inside its bounds; the rows are let go.
            let column = Int(lp.integerColumns[0]), free = [Double](repeating: inf, count: lp.m)
            let loose = lp.withRowBounds(rl: free.map { -$0 }, ru: free)
            let inward = x[column] == 0 ? 1.0 : -1.0
            for (off, good) in [(5e-7, true), (0.99e-6, true), (1.01e-6, false), (1e-3, false), (0.5, false)] {
                var moved = x
                moved[column] += inward * off
                #expect(passes(moved, nil, on: loose) == good, "\(k): integer column, \(off)")
            }
            // A column outside its bound, whole, so that only the bound is missed.
            var outside = x
            outside[column] = lp.xu[column] + 1
            #expect(!passes(outside, nil, on: loose), "\(k): bound")
            // The objective.
            let unit = max(1, abs(value))
            for (part, good) in [(0.9, true), (1.1, false), (1e3, false), (1e9, false)] {
                #expect(passes(x, value + part * 1e-9 * unit, on: lp) == good, "\(k): objective, \(part)")
                #expect(passes(x, value - part * 1e-9 * unit, on: lp) == good, "\(k): objective, −\(part)")
            }
            #expect(!passes(x, -value, on: lp), "\(k): the objective of the other sense")
        }
    }

    // MARK: - The acceptance against the checker's rule, without rounding

    /// At the edge of what the checker accepts, on rows whose terms cancel by up to 15 decades
    /// and on columns: what is accepted here the checker accepts, and what the checker accepts
    /// with 5 parts in a million of its limit to spare is accepted here.
    @Test func theAcceptanceIsNeverWiderThanTheCheckers() {
        var rng = SeededGenerator(seed: 4_909)
        func size(_ decades: ClosedRange<Int>) -> Double {
            (rng.chance(0.5) ? 1 : -1) * rng.uniform(in: 1...10) * pow(10, Double(rng.integer(in: decades)))
        }
        var accepted = 0, rejected = 0, between = 0
        for k in 0..<6_000 {
            var entries = [(Int, Double)](), x = [Double]()
            for j in 0..<rng.integer(in: 1...9) {
                entries.append((j, size(-3...4)))
                x.append(size(-3...4))
            }
            if k % 3 == 0 {
                // Two terms that cancel but for their last places, far above the rest.
                let (a, value) = (size(3...8), size(3...7))
                for sign in [1.0, -1] {
                    entries.insert((x.count, sign * a), at: rng.integer(in: 0...entries.count))
                    x.append(sign > 0 ? value : value * (1 + 1e-13 * rng.uniform(in: -1...1)))
                }
            }
            // The side, so that it is missed by (1 + off) · 1e-6 · max(1, |side|), up to rounding.
            let free = NodePropagationTests.problem(
                c: x.map { _ in 0 }, xl: x.map { _ in -inf }, xu: x.map { _ in inf }, integers: [], rows: [(entries, -inf, inf)])
            let onColumn = k % 5 == 4
            let value = onColumn ? x[0] : free.compensatedRowActivity(at: x)[0]
            let off = [0, 1e-10, 1e-7, 0.9e-6, 1.1e-6, 1e-5, 1e-3].randomElement(using: &rng)! * (rng.chance(0.5) ? 1 : -1)
            let part = (1 + off) * 1e-6, above = rng.chance(0.5)
            let sign: Double = above ? 1 : -1  // the value is above an upper side, or below a lower one
            var side = value - sign * part
            if abs(side) > 1 { side = value / (1 + sign * (value > 0 ? 1 : -1) * part) }
            var lp = free
            if onColumn {
                var (xl, xu) = (free.xl, free.xu)
                if above { xu[0] = side } else { xl[0] = side }
                lp = free.withColumnBounds(xl: xl, xu: xu)
            } else {
                // Now and then an equality: the other side holds.
                let equality = rng.chance(0.3)
                lp = free.withRowBounds(rl: [!above || equality ? side : -inf], ru: [above || equality ? side : inf])
            }
            let here = FinalCheck.isAcceptedByTheChecker(x, on: lp), there = theCheckerAccepts(x, lp)
            if here { accepted += 1 } else { rejected += 1 }
            #expect(!here || there, "\(k): accepted here and rejected by the checker, off \(off), side \(side)")
            if !here, there {
                between += 1
                #expect(!theCheckerAccepts(x, lp, part: 1 - 5e-6), "\(k): refused with room to spare, off \(off), side \(side)")
            }
        }
        // The set has all three kinds: accepted by both, refused by both, and the strip between.
        #expect(accepted > 1_000 && rejected - between > 1_000 && between > 500, "\(accepted), \(rejected), \(between)")
    }

    /// The three tests without a margin that `FinalCheckAcceptance.lean` refutes, on its numbers:
    /// each point is one the checker rejects, and that measure would have accepted.
    @Test func aPointTheCheckerRejectsByAHairIsRefused() {
        // R1: 1e-22 − (−1e-6) rounds to the double 1e-6, the limit without a factor.
        let hair = NodePropagationTests.problem(c: [0], xl: [1e-22], xu: [inf], integers: [], rows: [([(0, 1.0)], -inf, inf)])
        #expect(1e-22 - -1e-6 <= 1e-6, "the premise: accepted at 1e-6 itself")
        #expect(!theCheckerAccepts([-1e-6], hair))
        #expect(!FinalCheck.isAcceptedByTheChecker([-1e-6], on: hair))
        // R2: the plain sum of 1e12 + 0.1 − 1e12 is 819/8192, the side; the activity is 0.1.
        let cancel = NodePropagationTests.problem(
            c: [0, 0, 0], xl: [0, 0, 0], xu: [1, 1, 1], integers: [], rows: [([(0, 1e12), (1, 0.1), (2, -1e12)], -inf, 819.0 / 8192)])
        #expect(cancel.rowActivity([1, 1, 1])[0] == 819.0 / 8192, "the premise: the plain sum sees no miss")
        #expect(!theCheckerAccepts([1, 1, 1], cancel))
        #expect(!FinalCheck.isAcceptedByTheChecker([1, 1, 1], on: cancel))
        // R3: 2¹²⁰ + 2⁶⁰ + 1/4 − 2¹²⁰ − 2⁶⁰: the compensated sum is 0, the activity 1/4.
        let deep = NodePropagationTests.problem(
            c: [0, 0, 0, 0, 0], xl: [0, 0, 0, 0, 0], xu: [1, 1, 1, 1, 1], integers: [],
            rows: [([(0, 0x1p120), (1, 0x1p60), (2, 0.25), (3, -0x1p120), (4, -0x1p60)], -inf, 0)])
        #expect(deep.compensatedRowActivity(at: [1, 1, 1, 1, 1])[0] == 0, "the premise: the compensated sum sees no miss")
        #expect(!theCheckerAccepts([1, 1, 1, 1, 1], deep))
        #expect(!FinalCheck.isAcceptedByTheChecker([1, 1, 1, 1, 1], on: deep))
    }

    /// The margin of a row is what its sum can be wrong by and not the rounding floor of its
    /// terms: a tight row with terms of 1e12 (a floor of 1e-3) that holds does not take back the
    /// acceptance of a point that misses another row by 2e-9 of its side.
    @Test func aTightRowOfLargeTermsDoesNotRefuseAHealthyPoint() {
        let lp = NodePropagationTests.problem(
            c: [0, 0, 1], xl: [0, 0, 0], xu: [1e6, 1e6, 1e5], integers: [],
            rows: [([(0, 1e6), (1, -1e6)], 0, 0), ([(2, 1.0)], 5e4, inf)])
        let x = [1e6, 1e6, 5e4 - 1e-4]
        #expect(!IncumbentRule.admits(x, on: lp, feasibility: 1e-7), "the premise")
        #expect(lp.roundingFloors(at: x)[0] > 1e-6, "the premise: the floor alone is above the limit")
        #expect(theCheckerAccepts(x, lp))
        #expect(FinalCheck.isAcceptedByTheChecker(x, on: lp))
        #expect(FinalCheck.refusal(of: x, objective: 5e4 - 1e-4, on: lp, feasibility: 1e-7) == nil)
        // The large row missed by 1e-3, which the terms' size would explain: refused.
        #expect(!FinalCheck.isAcceptedByTheChecker([1e6 + 1e-9, 1e6, 5e4], on: lp))
    }

    /// What is not a point, or not a bound, is refused; a row without sides asks for nothing.
    @Test func aPointWithoutAMeasureIsRefused() {
        let lp = NodePropagationTests.problem(
            c: [0, 0], xl: [-inf, 0], xu: [inf, 2], integers: [1], rows: [([(1, 1.0)], 0, 2), ([(0, 1.0), (1, 1.0)], -inf, inf)])
        func accepts(_ x: [Double], _ lp: CompiledLP) -> Bool { FinalCheck.isAcceptedByTheChecker(x, on: lp) }
        #expect(accepts([0, 1], lp))
        #expect(!accepts([0], lp) && !accepts([0, 1, 0], lp) && !accepts([], lp))
        for bad in [Double.nan, inf, -inf] { #expect(!accepts([bad, 1], lp), "\(bad) in a column without bounds") }
        // Integer columns: 1e-6 either way, and a half beyond which every double is whole or a half.
        #expect(accepts([0, 1 + 0.99e-6], lp) && accepts([0, 1 - 0.99e-6], lp))
        #expect(!accepts([0, 1 + 1.01e-6], lp) && !accepts([0, 1 - 1.01e-6], lp))
        let wide = lp.withColumnBounds(xl: [-inf, 0], xu: [inf, inf]).withRowBounds(rl: [0, -inf], ru: [inf, inf])
        #expect(accepts([0, 1e15 + 1], wide) && !accepts([0, 1e15 + 0.5], wide))
        // Bounds that say nothing: NaN, and an infinity on the wrong side.
        for (lower, upper) in [(Double.nan, 2.0), (0, Double.nan), (inf, inf), (-inf, -inf)] {
            #expect(!accepts([0, 1], lp.withColumnBounds(xl: [-inf, lower], xu: [inf, upper])), "column \(lower), \(upper)")
            #expect(!accepts([0, 1], lp.withRowBounds(rl: [lower, -inf], ru: [upper, inf])), "row \(lower), \(upper)")
        }
        // An activity that overflows: refused where the row has a side, though the side −1e300 is met.
        let huge = NodePropagationTests.problem(
            c: [0, 0], xl: [0, 0], xu: [inf, inf], integers: [], rows: [([(0, 1e200), (1, 1e200)], -1e300, inf)])
        #expect(!accepts([1e200, 1], huge))
        #expect(accepts([1e200, 1], huge.withRowBounds(rl: [-inf], ru: [inf])), "a row without sides")
    }

    // MARK: - The objective

    /// Finding 3 without a search: costs that cancel. The plain sum of the same terms, in any
    /// order, passes; an objective outside the rounding bound does not.
    @Test func theObjectivesLimitIsTheRoundingOfAPlainSum() {
        var rng = SeededGenerator(seed: 4_910)
        var beyondTheOldLimit = 0
        for k in 0..<2_000 {
            let pairs = rng.integer(in: 1...6)
            var terms = [Double]()  // each a cost at the value 1
            for _ in 0..<pairs {
                let large = rng.uniform(in: 1...10) * pow(10, Double(rng.integer(in: 3...13)))
                terms += [large, -large * (rng.chance(0.5) ? 1 : 1 + 1e-12)]
            }
            for _ in 0..<rng.integer(in: 1...5) { terms.append(rng.uniform(in: -1...1)) }
            terms.shuffle(using: &rng)
            let constant = k % 2 == 0 ? 0 : terms.removeLast()
            let base = NodePropagationTests.problem(
                c: terms, xl: terms.map { _ in 0 }, xu: terms.map { _ in 1 }, integers: [], rows: [([(0, 1.0)], 0, 1)])
            let lp = CompiledLP(
                a: base.a, c: base.c, c0: constant, sense: k % 3 == 0 ? .maximize : .minimize,
                xl: base.xl, xu: base.xu, rl: base.rl, ru: base.ru)
            let one = [Double](repeating: 1, count: lp.n)
            let sums = [
                lp.objective(at: one), lp.reportedObjective(terms.reversed().reduce(0, +) + constant),
                lp.reportedObjective(terms.shuffled(using: &rng).reduce(constant, +)),
            ]
            let kept = FinalCheck.objective(of: lp, at: one), bound = FinalCheck.plainSumRounding(of: lp, at: one)
            for sum in sums {
                #expect(FinalCheck.refusal(of: one, objective: sum, on: lp, feasibility: 1e-7) == nil, "\(k): \(sum) for \(kept)")
                if abs(sum - kept) > 1e-9 * max(1, abs(sum)) { beyondTheOldLimit += 1 }
            }
            // Outside both limits, on either side.
            let outside = 1.01 * max(bound, 1e-9 * max(1, abs(kept)))
            for wrong in [kept + outside, kept - outside] {
                #expect(FinalCheck.refusal(of: one, objective: wrong, on: lp, feasibility: 1e-7) != nil, "\(k): \(wrong) for \(kept)")
            }
        }
        #expect(beyondTheOldLimit > 1_000, "the set shows the case: \(beyondTheOldLimit) of 6,000")
    }

    /// The bound on its numbers, and where it says nothing.
    @Test func theRoundingBoundIsTheSizeOfTheTerms() {
        let base = NodePropagationTests.problem(
            c: [3, -4], xl: [0, 0], xu: [9, 9], integers: [], rows: [([(0, 1.0)], 0, 9)])
        let lp = CompiledLP(a: base.a, c: base.c, c0: -5, xl: base.xl, xu: base.xu, rl: base.rl, ru: base.ru)
        // (2 columns + 4) · 2⁻⁵³ · (|−5| + |3·2| + |−4·0.5|).
        #expect(FinalCheck.plainSumRounding(of: lp, at: [2, 0.5]) == 6 * 0x1p-53 * 13)
        // Terms whose sizes overflow explain nothing: the limit is one part in a billion again.
        let huge = NodePropagationTests.problem(
            c: [1e200, -1e200], xl: [0, 0], xu: [inf, inf], integers: [], rows: [([(0, 0.0), (1, 1.0)], 0, inf)])
        #expect(FinalCheck.plainSumRounding(of: huge, at: [1e200, 1e200]) == 0)
        #expect(FinalCheck.refusal(of: [1e200, 1e200], objective: 0, on: huge, feasibility: 1e-7) != nil)
    }

    // MARK: - Corrected twins of two confirmations of the review

    /// Twin of `ReviewDEF04Step9ConfirmationTests.theToleranceIsTheRulesOnTheProblemAsGiven`,
    /// whose last part asks for the refusal of a point 1.2e-7 over the row 2·x ≤ 3: the checker
    /// accepts it (up to 3e-6), so it is returned, with that violation in the record. What
    /// stays: the measure is taken on the problem as given and not on the copy, where the row
    /// is a bound of the column.
    @Test func theToleranceIsTheCheckersOnTheProblemAsGiven() async throws {
        let lp = denseMIP(c: [1], rows: [[2]], rl: [-inf], ru: [3], xu: [10], integer: [], sense: .maximize)
        for (over, returned) in [(4e-8, true), (6e-8, true), (1.4e-6, true), (1.6e-6, false), (1e-3, false)] {
            let x = 1.5 + over
            let answer = try await BranchAndBound(engine: FixedAnswerEngine(x: [x], objective: -x)).solve(lp)
            #expect((answer.status == .optimal) == returned && answer.finalChecks == 1, "\(over): \(answer.status)")
            if returned {
                #expect(answer.violation?.bounds == 0)
                #expect(answer.violation.map { abs($0.rows - 2 * over) < 1e-14 } == true, "\(over): \(String(describing: answer.violation))")
            } else {
                #expect(answer.status == FinalCheckTests.failure && answer.defenses.map(\.kind) == [.finalCheckFailed])
            }
        }
        // 0.1·x ≤ 0.15 is the bound 1.5 of the copy. 5e-6 over that bound is beyond the checker's
        // 1.5e-6; the row as given is missed by 5e-7, within its 1e-6.
        let scaled = denseMIP(c: [1], rows: [[0.1]], rl: [-inf], ru: [0.15], xu: [10], integer: [], sense: .maximize)
        let copy = Presolve.run(scaled, tolerances: .default, mode: .boundsOnly).reduced
        let x = 1.5 + 5e-6
        #expect(!FinalCheck.isAcceptedByTheChecker([x], on: copy), "the premise")
        let answer = try await BranchAndBound(engine: FixedAnswerEngine(x: [x], objective: -x)).solve(scaled)
        #expect(answer.status == .optimal && answer.primal == [x], "\(answer.status)")
    }

    /// Twin of `ReviewDEF04Step9ConfirmationTests.aRowThePresolveFreedIsCheckedAsGiven`, which
    /// asks for the refusal of a point 5e-7 over a row with the side 10: the checker accepts up
    /// to 1e-5 there. Here the freed row has the side 0: ten columns of at most 1 less ten of at
    /// least 1 are at most 0 by the bounds. A point 5e-7 outside each bound is within what the
    /// checker accepts of a bound, and 1e-5 over the row as given, which it rejects.
    @Test func aRowThePresolveFreedIsCheckedAsGivenByTheCheckersRule() async throws {
        let ones = [Double](repeating: 1, count: 10), zeros = [Double](repeating: 0, count: 10)
        let lp = denseMIP(
            c: ones.map { -$0 } + ones, rows: [ones + ones.map { -$0 }], rl: [-inf], ru: [0], xl: zeros + ones,
            xu: ones + ones.map { 2 * $0 }, integer: [])
        let copy = Presolve.run(lp, tolerances: .default, mode: .boundsOnly).reduced
        for (off, returned) in [(4e-8, true), (5e-7, false)] {
            let x = ones.map { $0 + off } + ones.map { $0 - off }
            #expect(FinalCheck.isAcceptedByTheChecker(x, on: copy), "the premise, \(off)")
            let answer = try await BranchAndBound(engine: FixedAnswerEngine(x: x, objective: lp.internalObjective(at: x))).solve(lp)
            #expect((answer.status == .optimal) == returned, "\(off): \(answer.status)")
            if !returned { #expect(answer.status == FinalCheckTests.failure && answer.primal == nil, "\(answer.status)") }
        }
        // The review's own row, side 10, and its point, 5e-8 over each bound: returned.
        let sum = denseMIP(c: ones.map { -$0 }, rows: [ones], rl: [-inf], ru: [10], xu: ones, integer: [])
        let x = ones.map { $0 + 5e-8 }
        let answer = try await BranchAndBound(engine: FixedAnswerEngine(x: x, objective: sum.internalObjective(at: x))).solve(sum)
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(answer.violation.map { abs($0.rows - 5e-7) < 1e-13 } == true, "\(String(describing: answer.violation))")
    }
}
