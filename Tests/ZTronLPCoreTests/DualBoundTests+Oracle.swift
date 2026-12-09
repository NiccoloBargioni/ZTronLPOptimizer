import ZTronLPCore
import ZTronLPTestSupport

// What the tests of `CompiledLP.dualBound` measure the function against.
//
// `ExactSum` adds doubles and products of doubles with no rounding at all, so that
// `DualBoundOracle.exactBound` is the formula of §4.4 on a problem's own numbers, as the
// rationals have it: the reduced costs, their signs, the sum. The oracle is checked on the
// numbers of `verification/lean/DualBound.lean` (`theOracleReadsTheNumbersOfTheProofs`).
//
// The two stand-ins are the function as it was at two earlier moments, kept so that what was
// found about each stays a test: row STB-03.1 as it was first worded, and the function as it
// was first built, before its review.

/// A sum of doubles with no rounding: a list of doubles, smallest first, whose digits do not
/// overlap and which add up to exactly what was added (Shewchuk's expansions).
struct ExactSum {
    private(set) var parts: [Double] = []

    /// Adds a double. Each part takes the running sum in and hands the rounding on as a part
    /// of its own.
    mutating func add(_ x: Double) {
        var running = x
        var kept: [Double] = []
        kept.reserveCapacity(parts.count + 1)
        for part in parts {
            let sum = running + part
            let shadow = sum - running
            let rounded = (running - (sum - shadow)) + (part - shadow)
            if rounded != 0 { kept.append(rounded) }
            running = sum
        }
        if running != 0 { kept.append(running) }
        parts = kept
    }

    /// Adds `a·b`: the rounded product and what it rounded away. Exact for a product that is
    /// zero or at least 2^-968 in magnitude (`DualBoundOracle.isExact`).
    mutating func add(_ a: Double, times b: Double) {
        let product = a * b
        add(product)
        add((-product).addingProduct(a, b))
    }

    /// Adds `other·b`.
    mutating func add(_ other: ExactSum, times b: Double) {
        for part in other.parts { add(part, times: b) }
    }

    /// −1, 0 or 1: the largest part decides.
    var sign: Int {
        guard let largest = parts.last else { return 0 }
        return largest > 0 ? 1 : -1
    }

    /// The sign of `self − x`.
    func compared(to x: Double) -> Int {
        var difference = self
        difference.add(-x)
        return difference.sign
    }

    /// The sum as a double, to within a rounding or two: the parts added from the smallest.
    var estimate: Double { parts.reduce(0, +) }

    /// How far `x` is above the sum, in units of the last place of `x` (to within a
    /// rounding): negative where `x` is below.
    func excess(of x: Double) -> Double {
        var difference = self
        difference.add(-x)
        return -difference.estimate / x.ulp
    }
}

enum DualBoundOracle {
    /// True where every product the formula takes of `lp` and `y` is zero or large enough
    /// for its rounding to be a double, so that `exactBound` is exact.
    static func isExact(_ lp: CompiledLP, y: [Double]) -> Bool {
        func exact(_ a: Double, _ b: Double) -> Bool { a == 0 || b == 0 || abs(a * b) >= 0x1p-968 }
        for i in 0..<lp.m where !exact(y[i], y[i] > 0 ? lp.rl[i] : lp.ru[i]) { return false }
        for j in 0..<lp.n {
            for p in lp.a.range(ofColumn: j) where !exact(lp.a.values[p], y[Int(lp.a.rowIndex[p])]) { return false }
        }
        return true
    }

    /// The reduced cost of column `j` with no rounding.
    static func reducedCost(_ lp: CompiledLP, y: [Double], column j: Int) -> ExactSum {
        var d = ExactSum()
        d.add(lp.c[j])
        for p in lp.a.range(ofColumn: j) { d.add(-lp.a.values[p], times: y[Int(lp.a.rowIndex[p])]) }
        return d
    }

    /// The formula of §4.4 with no rounding. `nil` where a multiplier that is not zero leans
    /// on a bound that is not finite.
    static func exactBound(_ lp: CompiledLP, y: [Double]) -> ExactSum? {
        var total = ExactSum()
        total.add(lp.c0)
        for i in 0..<lp.m where y[i] != 0 {
            let bound = y[i] > 0 ? lp.rl[i] : lp.ru[i]
            guard bound.isFinite else { return nil }
            total.add(y[i], times: bound)
        }
        for j in 0..<lp.n {
            let d = reducedCost(lp, y: y, column: j)
            if d.sign == 0 { continue }
            let bound = d.sign > 0 ? lp.xl[j] : lp.xu[j]
            guard bound.isFinite else { return nil }
            total.add(d, times: bound)
        }
        return total
    }

    /// A sum with its additions compensated (Neumaier), and nothing else.
    private struct Compensated {
        var sum = 0.0
        var lost = 0.0

        mutating func add(_ x: Double) {
            let total = sum + x
            lost += abs(sum) >= abs(x) ? (sum - total) + x : (x - total) + sum
            sum = total
        }

        mutating func add(_ a: Double, times b: Double) {
            let product = a * b
            lost += (-product).addingProduct(a, b)
            add(product)
        }

        var value: Double { sum + lost }
    }

    /// Row STB-03.1 as it was first worded, "by Neumaier summation": the additions are
    /// compensated, the products are the rounded ones, and a reduced cost meets its bound as
    /// one double (`handoff/redgreen-stb03/stb03.1-as-worded.swift.txt`).
    static func asFirstWorded(_ lp: CompiledLP, y: [Double]) -> Double? {
        guard y.count == lp.m else { return nil }
        var total = Compensated()
        total.add(lp.c0)
        for i in 0..<lp.m where y[i] != 0 {
            let bound = y[i] > 0 ? lp.rl[i] : lp.ru[i]
            guard bound.isFinite else { return nil }
            total.add(y[i] * bound)
        }
        for j in 0..<lp.n {
            var d = Compensated()
            d.add(lp.c[j])
            for p in lp.a.range(ofColumn: j) { d.add(-lp.a.values[p] * y[Int(lp.a.rowIndex[p])]) }
            let reducedCost = d.value
            if reducedCost == 0 { continue }
            let bound = reducedCost > 0 ? lp.xl[j] : lp.xu[j]
            guard bound.isFinite else { return nil }
            total.add(reducedCost * bound)
        }
        let bound = total.value
        return bound.isFinite ? bound : nil
    }

    /// The function as it was first built, before its review: the sums carry what their
    /// products round away, and a reduced cost is taken as its two parts read, zero where
    /// they cancel (`handoff/redgreen-stb03/stb03.1-before-the-review.swift.txt`).
    static func asFirstBuilt(_ lp: CompiledLP, y: [Double]) -> Double? {
        guard y.count == lp.m else { return nil }
        var total = Compensated()
        total.add(lp.c0)
        for i in 0..<lp.m where y[i] != 0 {
            let bound = y[i] > 0 ? lp.rl[i] : lp.ru[i]
            guard bound.isFinite else { return nil }
            total.add(y[i], times: bound)
        }
        for j in 0..<lp.n {
            var d = Compensated()
            d.add(lp.c[j])
            for p in lp.a.range(ofColumn: j) { d.add(-lp.a.values[p], times: y[Int(lp.a.rowIndex[p])]) }
            let reducedCost = d.value
            if reducedCost == 0 { continue }
            let bound = reducedCost > 0 ? lp.xl[j] : lp.xu[j]
            guard bound.isFinite else { return nil }
            total.add(d.sum, times: bound)
            total.add(d.lost, times: bound)
        }
        let bound = total.value
        return bound.isFinite ? bound : nil
    }
}
