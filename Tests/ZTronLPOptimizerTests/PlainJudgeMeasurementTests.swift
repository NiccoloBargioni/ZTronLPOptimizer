import Foundation
import Testing
@testable import ZTronLPCore
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// A measurement of 2026-12-24 (specification v0.2 §13.17 item 100 (e); records in
// verification/implementation/handoff/run-2026-12-23/rep-limit/probe-38452/).
//
// `ReviewMPR03Group.miss` judges a point by the checker's rule with the rows summed in plain
// doubles, and says of itself that it is "a judge for misses well away from 1". On a row whose
// terms are 1e13 one step of such a sum is 2⁻¹⁶, fifteen times the checker's limit of 1e-6, and the
// judge is then no judge at all: of the LP answer to seed 38452 of its family as it stood before
// the step `Simplex.withinTheCheck` it says 0.0 where the point misses a row by 38.86 times the
// limit, and of the answer after that step it says 15.26 where the miss is 9.99. Read from that
// judge, the step looked like a regression on two models; in exact arithmetic it made each answer
// nearer. The measure that the step itself uses (`Simplex.missByTheCheck`, compensated sums) agrees
// with the exact rule on every point here.
//
// The points are stored, as the bits the solves returned on 2026-12-24, so that the test measures
// the judges and not a solver.

private let inf = Double.infinity

/// A sum of products of two doubles without rounding: fixed point, 32 bits a limb, the last place
/// 2⁻²²⁴⁰ (as in `FinalCheckAcceptanceTests`).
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
private func exactlyWithin(_ x: [Double], _ lp: CompiledLP, part: Double) -> Bool {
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

@Suite struct PlainJudgeMeasurementTests {
    /// A point of one model of the family, and what the three judges say of it, in units of the
    /// checker's limit.
    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        let seed: UInt64
        let bits: [UInt64]
        /// The exact miss lies in (`above`, `atMost`].
        let above: Double
        let atMost: Double
        /// What `ReviewMPR03Group.miss` says.
        let plain: Double

        var testDescription: String { name }
    }

    static let cases: [Case] = [
        Case(
            name: "seed 38452, the LP answer of the default presolve before the step", seed: 38_452,
            bits: [
                0x3ff0_0000_0000_0000, 0x401c_0000_0000_0000, 0x400a_db6d_b750_7507, 0x4000_0000_0000_0000,
                0x4051_8000_0000_0000, 0x4085_e000_0000_0000, 0x40bb_5800_0000_0000, 0x40f1_1700_0000_0000,
                0x4125_5cc0_0000_0000, 0x415a_b3f0_0000_0000, 0x4190_b076_0000_0000, 0x41c4_dc93_8000_0000,
                0x41fa_13b8_6000_0000, 0x4230_4c53_3c00_0000, 0x4264_5f68_0b00_0000, 0x4299_7742_0dc0_0000,
            ], above: 38.85, atMost: 38.86, plain: 0.0),
        Case(
            name: "seed 38452, the LP answer of the default presolve after the step", seed: 38_452,
            bits: [
                0x3ff0_0000_0000_0000, 0x401c_0000_0000_0000, 0x400a_db99_699d_7521, 0x4000_0000_0000_0000,
                0x4051_8000_0000_2015, 0x4085_e000_0000_281a, 0x40bb_5800_0000_321f, 0x40f1_1700_0000_1f53,
                0x4125_5cc0_0000_2728, 0x415a_b3f0_0000_30f1, 0x4190_b076_0000_1e97, 0x41c4_dc93_8000_263c,
                0x41fa_13b8_6000_2fcb, 0x4230_4c53_3c00_1dde, 0x4264_5f68_0b00_2556, 0x4299_7742_0dc0_2eab,
            ], above: 9.98, atMost: 9.99, plain: 15.2587890625),
        Case(
            name: "seed 58660, the LP answer with the presolve under Rules.milp before the step", seed: 58_660,
            bits: [
                0x3ff0_0000_0001_3a2d, 0xc008_0000_0000_0000, 0x4034_0000_0000_c45c, 0x406a_4000_0000_f572,
                0x40a0_7c00_0000_9967, 0x40d4_9d80_0000_bfc0, 0x4109_c530_0000_efb0, 0x4140_1b43_0000_95ce,
                0x4174_2214_6000_bb41, 0x41a9_2a99_8c00_ea11, 0x41df_753f_f181_2495, 0x4213_a947_f718_b6dc,
                0x4248_9399_f4e3_e493, 0x427e_b880_721d_7db7,
            ], above: 6.59, atMost: 6.60, plain: 0.2384185791015625),
        Case(
            name: "seed 58660, the LP answer with the presolve under Rules.milp after the step", seed: 58_660,
            bits: [
                0x3ff0_0000_0000_0000, 0x4000_0000_0000_0000, 0x4034_0000_0000_c45a, 0x406a_4000_0000_f570,
                0x40a0_7c00_0000_9966, 0x40d4_9d80_0000_bfbf, 0x4109_c530_0000_efaf, 0x4140_1b43_0000_95cd,
                0x4174_2214_6000_bb40, 0x41a9_2a99_8c00_ea0f, 0x41df_753f_f181_2493, 0x4213_a947_f718_b6db,
                0x4248_9399_f4e3_e492, 0x427e_b880_721d_7db6,
            ], above: 1.93, atMost: 1.94, plain: 3.814697265625),
    ]

    /// The exact rule brackets the miss; the compensated measure lies in the bracket; the plain
    /// judge says what it said on 2026-12-24, which is on the other side of the other point's
    /// number each time: it calls the farther point of a model the nearer one.
    @Test(arguments: cases) func theFamilysPlainJudgeIsAStepOfItsSumOffWhereARowHasLargeTerms(_ c: Case) {
        let model = ReviewMPR03Group.model(c.seed).relaxed
        let lp = model.lp
        let point = c.bits.map { Double(bitPattern: $0) }
        #expect(point.count == lp.n)
        guard point.count == lp.n else { return }
        #expect(exactlyWithin(point, lp, part: c.atMost), "the exact miss is above \(c.atMost)")
        #expect(!exactlyWithin(point, lp, part: c.above), "the exact miss is at most \(c.above)")
        let compensated = Simplex.missByTheCheck(point, on: lp)
        #expect(compensated > c.above && compensated <= c.atMost, "compensated sums: \(compensated)")
        let plain = ReviewMPR03Group.miss(point, model)
        #expect(plain == c.plain, "plain sums: \(plain)")
        #expect(!(plain > c.above && plain <= c.atMost))
    }

    /// The step took the nearer point on both models, which the plain judge shows the other way
    /// round.
    @Test func theStepTookTheNearerPointWhereThePlainJudgeShowsTheFarther() {
        for (before, after) in [(Self.cases[0], Self.cases[1]), (Self.cases[2], Self.cases[3])] {
            #expect(after.atMost < before.above, "\(after.name)")
            #expect(after.plain > before.plain, "\(after.name)")
        }
    }
}
