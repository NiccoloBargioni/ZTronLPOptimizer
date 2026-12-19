// PRE-10.3 review probes: measurements of `Presolve.slackValue` in doubles.
import Foundation
import Testing
@testable import ZTronLPCore

@Suite struct PRE103Probes {
    struct RNG { var s: UInt64; mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
        mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) } }

    @Test func fuzzBoundsAndRowMiss() {
        var rng = RNG(s: 7)
        var outside = 0, nan = 0, worstExcess = 0.0, worstCase = ""
        var cases = 0
        for _ in 0..<400_000 {
            var a = (rng.unit() * 2 - 1) * pow(10, Double(Int(rng.next() % 13)) - 6)
            if a == 0 { a = 1 }
            let base = (rng.unit() * 2 - 1) * pow(10, Double(Int(rng.next() % 9)) - 3)
            let width = rng.unit() * pow(10, Double(Int(rng.next() % 9)) - 4)
            var lower = base, upper = base + width
            let k = rng.next() % 6
            if k == 0 { lower = -.infinity } else if k == 1 { upper = .infinity } else if k == 2 { upper = lower }
            let rb = (rng.unit() * 2 - 1) * pow(10, Double(Int(rng.next() % 9)) - 3)
            var rl = rb, ru = rb + (rng.next() % 3 == 0 ? 0 : rng.unit() * pow(10, Double(Int(rng.next() % 9)) - 4))
            let kr = rng.next() % 6
            if kr == 0 { rl = -.infinity } else if kr == 1 { ru = .infinity }
            let supL = a > 0 ? upper : lower, supU = a > 0 ? lower : upper
            let wl = Presolve.widenedBound(rl, coefficient: a, columnBound: supL)
            let wu = Presolve.widenedBound(ru, coefficient: a, columnBound: supU)
            if wl.isNaN || wu.isNaN { continue }
            // r: near a widened bound by ulps or by a tolerance, or inside.
            var r: Double
            let pick = rng.next() % 5
            let edge = rng.next() % 2 == 0 ? wl : wu
            if !edge.isFinite { r = (rng.unit() * 2 - 1) * 100 }
            else if pick == 0 { r = edge; for _ in 0..<Int(rng.next() % 5) { r = rng.next() % 2 == 0 ? r.nextUp : r.nextDown } }
            else if pick == 1 { r = edge + (rng.unit() * 2 - 1) * 1e-9 * Swift.max(1, abs(edge)) }
            else if wl.isFinite && wu.isFinite { r = wl + rng.unit() * (wu - wl) }
            else { r = edge + (rng.unit() * 2 - 1) * 10 }
            cases += 1
            let s = Presolve.slackValue(activity: r, coefficient: a, lower: lower, upper: upper, rowLower: rl, rowUpper: ru)
            if s.isNaN { nan += 1; continue }
            if !(lower <= s && s <= upper) { outside += 1; if outside < 5 { print("OUTSIDE r=\(r) a=\(a) [\(lower),\(upper)] row [\(rl),\(ru)] s=\(s)") } }
            let whole = r + a * s
            let miss = Swift.max(0, rl - whole, whole - ru)
            let missW = Swift.max(0, wl - r, r - wu)
            let scale = Swift.max(abs(r), abs(a * s), abs(rl.isFinite ? rl : 0), abs(ru.isFinite ? ru : 0), 1e-300)
            let excess = (miss - missW) / (scale * Double.ulpOfOne)
            if excess > worstExcess { worstExcess = excess; worstCase = "r=\(r) a=\(a) [\(lower),\(upper)] row [\(rl),\(ru)] s=\(s) miss=\(miss) missW=\(missW)" }
        }
        print("PROBE fuzz: cases \(cases), outside \(outside), NaN \(nan), worst (miss − widened miss) in ulps of the row's scale \(worstExcess): \(worstCase)")
        #expect(outside == 0)
    }
}

@Suite struct PRE103Confirmations {
    /// row 0: 3 ≤ x + s ≤ 8, row 1: 2s ≤ 5 (a singleton row that makes s ≤ 2.5 first);
    /// s in [1, 4], x in [−10, 10] with cost 1. Back from every x of the reduced range
    /// [0.5, 7] the slack is inside [1, 2.5] and both original rows hold exactly.
    @Test func aSingletonRowThatBoundedTheSlackIsKept() {
        let lp = denseLP(rows: [[1, 1], [0, 2]], rl: [3, -.infinity], ru: [8, 5], c: [1, 0], xl: [-10, 1], xu: [10, 4])
        let pre = Presolve.run(lp, options: .init(rules: [.singletonRows, .emptyRows, .slackColumns]))
        print("CONFIRM reduced xl \(pre.reduced.xl) xu \(pre.reduced.xu) m \(pre.reduced.m) origin \(pre.columnOrigin)")
        for x in [0.5, 1, 2, 5, 6.999999999, 7] {
            let full = pre.expandPrimal([x])
            print("CONFIRM x \(x) -> \(full) violation \(lp.maxViolation(at: full))")
            #expect(lp.maxViolation(at: full).rows == 0 && full[1] >= 1 && full[1] <= 2.5, "\(full)")
        }
    }
}

/// Wording (low): the doc comment of `expandPrimal` says the slack's value "is always inside
/// the column's working bounds"; with a NaN in the reduced point it is NaN (the comment of
/// `slackValue` says "a NaN apart", the one of `expandPrimal` does not).
@Suite struct PRE103WordingFinding {
    @Test func aSlackIsAlwaysInsideItsBoundsAsTheCommentOfExpandPrimalSays() {
        let lp = denseLP(rows: [[1, 1, 2]], rl: [3], ru: [8], c: [1, 1, 0], xl: [-10, -10, 1], xu: [10, 10, 4])
        let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
        let x = pre.expandPrimal([.nan, 0])
        #expect(1 <= x[2] && x[2] <= 4, "\(x)")
    }
}
