// Filed by the session on 2026-12-13 as the reviewer wrote it (Fable 5.2 at xhigh effort, the
// closing review of group PRE-11; report and mutants:
// verification/implementation/handoff/review-pre11/group/). Every test passes on the code;
// the session ran each mutant itself (handoff/review-pre11/group/session-mutants.txt).
//
// Closing review of group PRE-11 (2026-12-13). Repair A: one gap closed and one sweep of the
// threshold. Compiles inside pkg/Tests/ZTronLPCoreTests.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPNumerics

@Suite struct ReviewPRE11GroupCoreGapTests {
    /// Mutant F (`mutants/F-a-singleton-without-cost-is-not-exact.diff`): the rule passes
    /// `exactQuotient: false` for a singleton without cost. Then the quotient 0 is read as
    /// one that underflowed and the threshold is 2⁻¹⁰⁷⁵·|a_ik|.
    ///
    ///     t free without cost, k with the cost 1e-30:   t + 1e300·k = 1
    ///
    /// The singleton has no cost, so no cost moves and none is written as 0: k keeps 1e-30.
    /// (The mutant's threshold is 2.5e-24 and writes 0.)
    @Test func aSingletonWithoutCostWritesNoCostAsZeroThroughTheRule() throws {
        let inf = Double.infinity
        let a = SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1e300)])
        let lp = CompiledLP(a: a, c: [0, 1e-30], xl: [-inf, 0], xu: [inf, 1], rl: [1], ru: [1])
        for zeroCost in Presolve.Options.ZeroCost.allCases {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: [.freeColumnSingletons], zeroCost: zeroCost))
            #expect(pre.reduced.n == 1 && pre.reduced.m == 0, "\(pre.reduced.m)x\(pre.reduced.n)")
            #expect(pre.reduced.c == [1e-30], "\(zeroCost): \(pre.reduced.c)")
        }
    }

    /// A sweep of `exact_zero_is_caught` in doubles, over the corners the brief names: with
    /// a = 3·2^ea, c_j = mj·2^ej and w = 3·mw·2^ew the cost that makes the exact update 0 is
    /// c_k = mj·mw·2^(ej+ew−ea), a double wherever that exponent is at least −1074. Every
    /// such case in which the rule would write at all (a finite quotient and a finite
    /// update) must come out as 0 under the default threshold. Counted and printed.
    @Test func everyExactZeroOfTheSweepIsWrittenAsZero() {
        let exponents = [-1074, -1073, -1060, -1030, -1023, -1022, -1021, -1000, -970, -969, -968, -600, -53, -1, 0, 1, 52, 53, 600, 968, 969, 1000, 1020]
        let odd: [Double] = [1, 3, 5, 7, 11, 1_048_575, 4_503_599_627_370_495, 9_007_199_254_740_991]
        func make(_ m: Double, _ e: Int) -> Double? {
            // m·2^e exactly, or nil where it is not a double.
            let bits = m.exponent + 1                       // m < 2^bits
            guard e >= -1074, e + bits <= 1023 else { return nil }
            return scalbn(m, e)
        }
        var cases = 0, kept = 0, subnormalQuotients = 0, zeroQuotients = 0
        var firstKept = ""
        for ea in exponents { for ej in exponents { for ew in exponents {
            for mj in odd { for mw in [1.0, 3, 5, 1_048_575] {
                guard mj * mw < 0x1p53 else { continue }
                guard let a = make(3, ea), let cj = make(mj, ej), let w = make(3 * mw, ew),
                      let ck = make(mj * mw, ej + ew - ea) else { continue }
                for (sa, sw) in [(1.0, 1.0), (-1.0, 1.0), (1.0, -1.0)] {
                    let q = cj / (sa * a)
                    let entry = sw * w
                    let exact = sa * sw * ck                 // c_k with c_k·a = c_j·w
                    guard q.isFinite else { continue }
                    let raw = PresolveWorkspace.costAfterFreeSingleton(exact, quotient: q, entry: entry)
                    guard raw.isFinite else { continue }
                    cases += 1
                    if q == 0 { zeroQuotients += 1 } else if q.magnitude < Double.leastNormalMagnitude { subnormalQuotients += 1 }
                    let written = PresolveWorkspace.freeSingletonCost(
                        exact, quotient: q, entry: entry, exactQuotient: false, zeroCost: .withinAccountedRounding)
                    if written != 0 {
                        kept += 1
                        if firstKept.isEmpty { firstKept = "a=\(sa * a) c_j=\(cj) w=\(entry) c_k=\(exact) q=\(q) raw=\(raw)" }
                    }
                }
            } }
        } } }
        print("REVIEWSWEEP cases=\(cases) subnormalQuotients=\(subnormalQuotients) zeroQuotients=\(zeroQuotients) kept=\(kept) first=\(firstKept)")
        #expect(cases > 10_000)
        #expect(kept == 0, "\(kept) exact zeros kept of \(cases); the first: \(firstKept)")
    }
}
