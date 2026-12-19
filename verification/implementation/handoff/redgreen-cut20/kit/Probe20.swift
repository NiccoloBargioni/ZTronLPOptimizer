// A throwaway probe for the settlement of the reviews of CUT-20 (scratch copy only).
import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

extension MIRCutTests {
    @Test func probe20() throws {
        // P1: points admitted with a tolerance.
        do {
            let lp = denseMIP(c: [-1, 0], rows: [[1, -1]], rl: [-inf], ru: [0.9], xu: [3, 4], integer: [0])
            let base = try #require(MIRCuts.mirBases(row: 0, lp: lp).first)
            let cut = MIRCuts.mirCut(base: base, x: [0.9, 0], lp: lp, vubs: MIRCuts.variableUpperBounds(of: lp))
            print("PROBE P1a", cut.map { "\($0.columns) \($0.coefficients) \($0.lower) v=\($0.violation(at: [0, -1e-9])) at LP \($0.violation(at: [0.9, 0]))" } ?? "nil")
            let big = denseMIP(c: [-1, 0], rows: [[1, 1e9]], rl: [-inf], ru: [0.5], xu: [1, 1], integer: [0])
            let bigBase = try #require(MIRCuts.mirBases(row: 0, lp: big).first)
            let bigCut = MIRCuts.mirCut(base: bigBase, x: [0.5, 0], lp: big, vubs: MIRCuts.variableUpperBounds(of: big))
            print("PROBE P1b", bigCut.map { "\($0.columns) \($0.coefficients) \($0.lower) v=\($0.violation(at: [1, -1e-9]))" } ?? "nil")
            // A variable upper bound missed by its row's tolerance: x ≤ 4y, y binary, z integer, z + x ≤ 4.9.
            let vub = denseMIP(c: [-1, -1, 0], rows: [[1, 1, 0], [0, 1, -4]], rl: [-inf, -inf], ru: [4.9, 0], xu: [5, inf, 1], integer: [0, 2])
            let vubs = MIRCuts.variableUpperBounds(of: vub)
            let vubBase = try #require(MIRCuts.mirBases(row: 0, lp: vub).first)
            for x in [[0.9, 4, 1.0], [4.9, 0, 0], [2.9, 2, 0.5]] {
                let c = MIRCuts.mirCut(base: vubBase, x: x, lp: vub, vubs: vubs)
                print("PROBE P1c at", x, c.map { "\($0.columns) \($0.coefficients) \($0.lower) v(4,1e-9,0)=\($0.violation(at: [4, 1e-9, 0])) v(0,4+4e-9,1)=\($0.violation(at: [0, 4 + 4e-9, 1]))" } ?? "nil")
            }
        }
        // P3: the uncertain branch.
        print("PROBE P3", MIRCuts.quotientDownward(1.4551804149449e-310, 1.726160611769185e-116), 1.4551804149449e-310 / 1.726160611769185e-116)
        // P5: a tie decided by rounding.
        do {
            let r = Self.relaxedRow([0.9, -1, 1.2], uppers: [5, 5, 5], rhs: 1.8)
            let point = MIRPoint(integer: [3.5, 0.875, 2.5], slack: [])
            print("PROBE P5 divisors", MIRCuts.divisors(r, at: point))
            for d in [0.9, 1.2, 1.0, 0.6, 0.3, 0.15, 0.5, 0.25, 0.125] {
                let row = MIRCuts.mirRow(r, delta: d)
                print("PROBE P5 delta", d, row.map { "\($0.integerTerms.map(\.coefficient)) \($0.rhs) eff \(String(describing: $0.efficacy(at: point)))" } ?? "nil")
            }
            let best = MIRCuts.bestMIRRow(r, at: point)
            print("PROBE P5 best", best.map { "\($0.delta) \($0.row.integerTerms.map(\.coefficient)) \($0.row.rhs)" } ?? "nil")
        }
        // P7: the input that tells the halving rules apart.
        do {
            let r = Self.relaxedRow([3, 0.75, 1.25], uppers: [3, 5, 5], rhs: 1)
            let point = MIRPoint(integer: [0, 3.125, 2.625], slack: [])
            let best = MIRCuts.bestMIRRow(r, at: point)
            print("PROBE P7", MIRCuts.divisors(r, at: point), best.map { "\($0.delta) \($0.row.integerTerms.map(\.coefficient)) \($0.row.rhs) eff \(String(describing: $0.row.efficacy(at: point)))" } ?? "nil")
            for d in [0.75, 1.25, 0.375, 0.1875, 0.09375, 0.625, 0.3125, 0.15625, 0.01171875] {
                let row = MIRCuts.mirRow(r, delta: d)
                print("PROBE P7 delta", d, row.map { "\($0.integerTerms.map(\.coefficient)) \($0.rhs) eff \(String(describing: $0.efficacy(at: point)))" } ?? "nil")
            }
        }
        // P8: a coefficient whose square overflows.
        do {
            let r = Self.relaxedRow([1, 1e160], uppers: [3, 3], rhs: 0.5)
            let row = MIRCuts.mirRow(r, delta: 1)
            let point = MIRPoint(integer: [0.5, 0], slack: [])
            print("PROBE P8", row.map { "\($0.integerTerms.map(\.coefficient)) v \($0.violation(at: point)) eff \(String(describing: $0.efficacy(at: point)))" } ?? "nil", String(describing: MIRCuts.bestMIRRow(r, at: point)?.delta))
        }
        // P10: the side of a turned row.
        do {
            let r = Self.relaxedRow([0.1], uppers: [3], rhs: 1)
            let turned = MIRCuts.complemented(r, term: 0, at: MIRPoint(integer: [1], slack: []))
            print("PROBE P10", String(describing: turned?.row.rhs), 1.0.addingProduct(-0.1, 3), 1.0 - 0.1 * 3)
        }
        // P6: a row that needs two terms turned; P11: a gain within 1e-9.
        var rng = SeededGenerator(seed: 0x20_05_11)
        var twoFlips = 0, smallGains = 0, tried = 0, greedyWorse = 0
        let coefficients: [Double] = [1, 2, 3, 0.5, 1.5, 2.5, 0.7, 1.1, 0.9, 1.3, -1, -2, -0.5, -1.5, 0.3, 1.2, 0.75, 1.25]
        for _ in 0..<60_000 {
            let n = Int.random(in: 1...3, using: &rng)
            let a = (0..<n).map { _ in coefficients.randomElement(using: &rng)! }
            let uppers = (0..<n).map { _ in Double(Int.random(in: 1...4, using: &rng)) }
            let values = uppers.map { Double(Int.random(in: 0...Int($0 * 8), using: &rng)) / 8 }
            let rhs = Double(Int.random(in: -40...80, using: &rng)) / 20
            let r = Self.relaxedRow(a, uppers: uppers, rhs: rhs)
            let point = MIRPoint(integer: values, slack: [])
            tried += 1
            let passed = MIRCuts.complementationPass(r, at: point)
            let passedEfficacy = passed.best.flatMap { $0.row.efficacy(at: passed.point) } ?? 0
            // Every subset of the terms that can be turned.
            var bestOfAll = 0.0, bestMask = 0
            for mask in 0..<(1 << n) {
                var row = r, at = point, ok = true
                for p in 0..<n where mask & (1 << p) != 0 {
                    guard values[p] > 0, values[p] < uppers[p], let t = MIRCuts.complemented(row, term: p, at: at) else { ok = false; break }
                    (row, at) = (t.row, t.point)
                }
                guard ok, let b = MIRCuts.bestMIRRow(row, at: at), let e = b.row.efficacy(at: at) else { continue }
                if e > bestOfAll { (bestOfAll, bestMask) = (e, mask) }
            }
            if passed.best == nil && bestOfAll > 1e-6 {
                twoFlips += 1
                if twoFlips <= 4 { print("PROBE P6 witness a", a, "uppers", uppers, "rhs", rhs, "at", values, "mask", bestMask, "efficacy", bestOfAll) }
            }
            if passedEfficacy > 0 && bestOfAll > passedEfficacy + 1e-6 { greedyWorse += 1; if greedyWorse <= 2 { print("PROBE P6b greedy", passedEfficacy, "all", bestOfAll, "a", a, "uppers", uppers, "rhs", rhs, "at", values, "mask", bestMask) } }
            // P11: the first eligible term's turn rises by rounding alone.
            if let p = (0..<n).first(where: { values[$0] > 0 && values[$0] < uppers[$0] }),
               let held = MIRCuts.bestMIRRow(r, at: point)?.row.efficacy(at: point),
               let t = MIRCuts.complemented(r, term: p, at: point),
               let other = MIRCuts.bestMIRRow(t.row, at: t.point)?.row.efficacy(at: t.point),
               other > held, other <= held + 1e-9 {
                smallGains += 1
                if smallGains <= 4 { print("PROBE P11 witness a", a, "uppers", uppers, "rhs", rhs, "at", values, "term", p, "held", held, "turned", other, "kept", passed.row.integerTerms[p].complemented) }
            }
        }
        print("PROBE P6/P11 tried", tried, "need more than the pass gives", twoFlips, "greedy below the best subset", greedyWorse, "gains within 1e-9", smallGains)
        // P9: the cost of the pass by the number of terms.
        func seconds(_ n: Int) -> Double {
            let a = (0..<n).map { 1 + Double($0 % 97) * 0.37 + Double($0) * 1e-3 }
            let r = Self.relaxedRow(a, uppers: [Double](repeating: 10, count: n), rhs: 1234.56)
            let point = MIRPoint(integer: (0..<n).map { 0.5 + Double($0 % 7) }, slack: [])
            let clock = ContinuousClock()
            let d = clock.measure { _ = MIRCuts.complementationPass(r, at: point) }
            return Double(d.components.seconds) + Double(d.components.attoseconds) * 1e-18
        }
        for n in [100, 200, 400, 800] { print("PROBE P9", n, seconds(n)) }
    }
}
