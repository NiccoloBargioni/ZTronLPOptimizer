// SCRATCH: exploration only, never part of the plan.
import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

private func roundTrip(_ pairs: [(Double, Double)]) throws -> [(Double, Double)] {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for i in pairs.indices { entries.append((i, 0, 1)) }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: pairs.count, cols: 1, entries), c: [1],
        xl: [0], xu: [inf], rl: pairs.map(\.0), ru: pairs.map(\.1))
    let again = try MPSFormat.read(MPSFormat.write(lp))
    return (0..<pairs.count).map { (again.rl[$0], again.ru[$0]) }
}

/// Whether some R within `reach` ulps of |other − anchor| reproduces `other` from `anchor`.
private func exactWidthExists(_ lo: Double, _ hi: Double, reach: Int) -> Bool {
    for (anchor, other, plus) in [(lo, hi, true), (hi, lo, false)] {
        var up = Swift.abs(other - anchor)
        var down = up
        for _ in 0...reach {
            if (plus ? anchor + up : anchor - up) == other { return true }
            if down > 0, (plus ? anchor + down : anchor - down) == other { return true }
            up = up.nextUp
            down = down.nextDown
        }
    }
    return false
}

@Suite struct ScratchIOTests {
    @Test func e4Ranges() throws {
        var rng = SeededGenerator(seed: 20261122)
        func sample(_ kind: Int) -> (Double, Double) {
            var a = 0.0, b = 0.0
            switch kind {
            case 0: a = rng.uniform(in: -1e6...1e6); b = rng.uniform(in: -1e6...1e6)
            case 1: a = rng.uniform(in: -1...1) * pow(10, Double(rng.integer(in: -12...12))); b = rng.uniform(in: -1...1) * pow(10, Double(rng.integer(in: -12...12)))
            case 2: a = -rng.uniform(in: 0...100); b = rng.uniform(in: 0...100)
            case 3: a = rng.uniform(in: 1...2); b = rng.uniform(in: 2...4)
            case 4: a = Double(rng.integer(in: -9...9)); b = rng.uniform(in: -50...50)
            case 5: a = rng.uniform(in: -1...1) * pow(2, Double(rng.integer(in: -300...300))); b = rng.uniform(in: -1...1) * pow(2, Double(rng.integer(in: -300...300)))
            default: a = rng.uniform(in: -20...20); b = a + rng.uniform(in: 1e-6...1e4)
            }
            return a < b ? (a, b) : (b, a)
        }
        for kind in 0...6 {
            var total = 0, inexact = 0, impossible = 0, anchoredExact = 0
            var worstMaxUlp = 0.0      // error / ulp(max(|lo|,|hi|))
            var worstOwnUlp = 0.0      // error / ulp(of the bound that moved)
            var worstRel = 0.0
            var example = ""
            for _ in 0..<60 {
                var pairs: [(Double, Double)] = []
                while pairs.count < 1000 {
                    let p = sample(kind)
                    if p.0 < p.1 && p.0.isFinite && p.1.isFinite { pairs.append(p) }
                }
                let back = try roundTrip(pairs)
                for i in pairs.indices {
                    total += 1
                    let (lo, hi) = pairs[i]
                    let (lo2, hi2) = back[i]
                    if lo2 == lo && hi2 == hi { continue }
                    inexact += 1
                    if !exactWidthExists(lo, hi, reach: 2000) { impossible += 1 }
                    if lo2 == lo || hi2 == hi { anchoredExact += 1 }
                    let big = Swift.max(Swift.abs(lo), Swift.abs(hi))
                    let err = Swift.max(Swift.abs(lo2 - lo), Swift.abs(hi2 - hi))
                    let moved = lo2 != lo ? lo : hi
                    let u = err / big.ulp
                    if u > worstMaxUlp { worstMaxUlp = u; example = "[\(lo), \(hi)] -> [\(lo2), \(hi2)]" }
                    worstOwnUlp = Swift.max(worstOwnUlp, err / moved.ulp)
                    worstRel = Swift.max(worstRel, err / big)
                }
            }
            print("SCRATCH ranges kind \(kind): total=\(total) inexact=\(inexact) impossibleWithin2000ulps=\(impossible) oneBoundExact=\(anchoredExact) worstErr/ulp(max)=\(worstMaxUlp) worstErr/ulp(movedBound)=\(worstOwnUlp) worstRelToMax=\(worstRel) e.g. \(example)")
        }
        // The finders' examples.
        let examples: [(Double, Double)] = [(-8.0, 10.050132380851457), (-2.0, 3.3), (0.1, 0.3)]
        let back = try roundTrip(examples)
        for i in examples.indices { print("SCRATCH example \(examples[i]) -> \(back[i]) exactExists=\(exactWidthExists(examples[i].0, examples[i].1, reach: 100000))") }
    }
}
