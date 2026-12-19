// A throwaway probe (scratch copy only): the pass with the efficacy not clipped at 0.
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension MIRCutTests {
    /// The best rounding as `bestRounding` chooses it, whatever its sign.
    static func unclipped(_ r: RelaxedRow, at point: MIRPoint) -> (delta: Double, efficacy: Double)? {
        var held: (delta: Double, efficacy: Double)?
        for delta in MIRCuts.divisors(r, at: point) {
            guard let e = MIRCuts.mirRow(r, delta: delta)?.efficacy(at: point) else { continue }
            if held == nil || e > held!.efficacy || (e == held!.efficacy && delta > held!.delta) { held = (delta, e) }
        }
        guard let first = held else { return nil }
        for part in [2.0, 4, 8] {
            let delta = first.delta / part
            guard let e = MIRCuts.mirRow(r, delta: delta)?.efficacy(at: point) else { continue }
            if e > held!.efficacy { held = (delta, e) }
        }
        return held
    }

    @Test func probe20b() throws {
        let cases: [([Double], [Double], Double, [Double])] = [
            ([2.5, -2.0, 0.9], [1, 4, 1], 1.0, [0.625, 0.875, 0.875]),
            ([-0.5, 1.3, 3.0], [2, 1, 1], 2.6, [1.75, 0.875, 0.5]),
            ([0.3, 2.5, -1.0], [1, 2, 4], 1.15, [0.75, 1.375, 3.25]),
            ([1.25, 1.3, -2.0], [3, 4, 4], -1.8, [0.875, 3.0, 3.75]),
        ]
        for (a, uppers, rhs, values) in cases {
            var row = Self.relaxedRow(a, uppers: uppers, rhs: rhs)
            var point = MIRPoint(integer: values, slack: [])
            var held = Self.unclipped(row, at: point)
            var trace = ["start \(String(describing: held))"]
            for p in a.indices where point.integer[p] > 0 && point.integer[p] < row.integerTerms[p].upper {
                guard let t = MIRCuts.complemented(row, term: p, at: point) else { continue }
                let candidate = Self.unclipped(t.row, at: t.point)
                let rises = (candidate?.efficacy ?? -.infinity) > (held?.efficacy ?? -.infinity) + 1e-9
                trace.append("term \(p): \(String(describing: candidate)) \(rises ? "kept" : "left")")
                if rises { (row, point, held) = (t.row, t.point, candidate) }
            }
            let clipped = MIRCuts.complementationPass(Self.relaxedRow(a, uppers: uppers, rhs: rhs), at: MIRPoint(integer: values, slack: []))
            print("PROBE P6u", a, uppers, rhs, values, "| pass:", clipped.best.map { "\($0.delta)" } ?? "nil", "|", trace.joined(separator: " ; "))
        }
    }
}
