// MPS stores a range row as one bound (RHS) and the width of the range (RANGES). For some
// pairs of bounds no width gives back the other bound exactly. MPSFormat.write then keeps the
// bound of smaller magnitude exact; the other reads back within 2⁻⁵¹ of its magnitude.

import Testing
import ZTronLPCore

private typealias Bounds = (lo: Double, hi: Double)

/// One column and one range row per pair; the rows' bounds after a write and a read.
private func readBack(_ pairs: [Bounds]) throws -> [Bounds] {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for i in pairs.indices { entries.append((i, 0, 1)) }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: pairs.count, cols: 1, entries), c: [1], xl: [0], xu: [inf],
        rl: pairs.map { $0.lo }, ru: pairs.map { $0.hi })
    let again = try MPSFormat.read(MPSFormat.write(lp))
    try #require(again.m == pairs.count)
    return (0..<again.m).map { (lo: again.rl[$0], hi: again.ru[$0]) }
}

/// The promise for one range row: both bounds bit for bit; or else still a range, the bound of
/// smaller magnitude bit for bit and the other within 2⁻⁵¹ of its magnitude.
private func keepsItsPromise(_ original: Bounds, _ read: Bounds) -> Bool {
    if read.lo == original.lo && read.hi == original.hi { return true }
    guard read.lo < read.hi else { return false }
    if abs(original.lo) <= abs(original.hi) {
        return read.lo == original.lo && abs(read.hi - original.hi) <= abs(original.hi) * 0x1p-51
    }
    return read.hi == original.hi && abs(read.lo - original.lo) <= abs(original.lo) * 0x1p-51
}

/// SplitMix64, written out here so that the pairs depend on nothing but this file.
private struct PairStream {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// ±m·2^e with m uniform in [1, 2) and e in −3…3.
    mutating func value() -> Double {
        let mantissa = 1 + Double(next() >> 12) * 0x1p-52
        let exponent = Int(next() % 7) - 3
        let sign: Double = next() & 1 == 0 ? 1 : -1
        return sign * mantissa * Double(sign: .plus, exponent: exponent, significand: 1)
    }
}

@Suite("MPS range rows")
struct MPSRangeRowTests {
    /// B1-09's pair and two more without an exact width, lower bound the smaller one. The
    /// expected values follow from IEEE arithmetic: R = fl(hi − lo), read back as fl(lo + R).
    @Test func pairsWithoutAnExactWidthKeepTheSmallerBound() throws {
        let pairs: [Bounds] = [(-8.0, 10.050132380851457), (-2.0, 3.0000000000000004), (-5.33076279692319, 6.077545062833609)]
        let expected: [Bounds] = [(-8.0, 10.050132380851458), (-2.0, 3.0), (-5.33076279692319, 6.07754506283361)]
        let read = try readBack(pairs)
        var wrong: [String] = []
        for i in pairs.indices where read[i] != expected[i] || !keepsItsPromise(pairs[i], read[i]) {
            wrong.append("\(pairs[i]) reads back as \(read[i])")
        }
        withKnownIssue("A1-06, B1-09: without an exact width the upper bound is kept and the smaller, lower bound moves") {
            #expect(wrong.isEmpty, "\(wrong.joined(separator: "; "))")
        }
    }

    /// 3000 pairs of mixed sign and magnitude between 1/8 and 16.
    @Test func everyRangeRowKeepsItsPromise() throws {
        var stream = PairStream(state: 20_261_125)
        var pairs: [Bounds] = []
        while pairs.count < 3000 {
            let a = stream.value()
            let b = stream.value()
            if a == b { continue }
            pairs.append((lo: Swift.min(a, b), hi: Swift.max(a, b)))
        }
        let read = try readBack(pairs)
        var inexact = 0
        var broken: [String] = []
        for i in pairs.indices {
            if read[i] != pairs[i] { inexact += 1 }
            if !keepsItsPromise(pairs[i], read[i]) { broken.append("\(pairs[i]) reads back as \(read[i])") }
        }
        // The pairs really contain rows without an exact width.
        #expect(inexact >= 100, "\(inexact) of \(pairs.count) pairs read back changed")
        withKnownIssue("A1-06, B1-09: the fallback moves the lower bound whatever its magnitude") {
            #expect(broken.isEmpty, "\(broken.count) of \(inexact) changed pairs, e.g. \(broken.prefix(3))")
        }
    }

    /// Controls: a pair with an exact width reads back bit for bit, and a pair without one
    /// whose upper bound is the smaller keeps that bound, as it always did.
    @Test func exactWidthsAndSmallerUpperBoundsAreUnchanged() throws {
        let pairs: [Bounds] = [(-0.3, 0.3), (0.1, 0.3), (-2.0, 2.5), (0, 5), (-10.050132380851457, 8.0)]
        let expected: [Bounds] = [(-0.3, 0.3), (0.1, 0.3), (-2.0, 2.5), (0, 5), (-10.050132380851458, 8.0)]
        let read = try readBack(pairs)
        for i in pairs.indices {
            #expect(read[i] == expected[i], "\(pairs[i]) reads back as \(read[i])")
            #expect(keepsItsPromise(pairs[i], read[i]))
        }
    }
}
