import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// Scratch probe of step SPX-01.1, in no kit: the 26 trace hashes of the netlib instances
/// with the options of `DualLoopTests.strategy`, and whether the standard library's sort keeps
/// ties in the order they arrive.
@Suite struct SPX011Probe {
    @Test(arguments: NetlibFixtures.names, [Simplex.Method.dual, .primal])
    func theTraceHashesOfNetlib(_ name: String, _ method: Simplex.Method) async throws {
        let lp = try NetlibFixtures.load(name)
        let traced = try await DualLoopTests.traced(lp, method)
        let o = traced.outcome
        print(
            "SPX011PROBE \(name) \(method) 0x\(String(traced.hash, radix: 16)) iterations \(o.iterations) phase1 \(o.phase1Iterations) factorizations \(o.refactorizations) status \(o.status) objective \(o.objective)")
    }

    @Test func todaysSortKeepsTiesInTheOrderTheyArrive() {
        var stable = true
        for count in [2, 3, 17, 64, 65, 200, 2_000] {
            var items = (0..<count).map { (ratio: Double(($0 * 31) % 7), index: $0) }
            items.sort { $0.ratio < $1.ratio }
            for k in 1..<count where items[k - 1].ratio == items[k].ratio && items[k - 1].index > items[k].index {
                stable = false
            }
        }
        print("SPX011PROBE sort by ratio alone keeps ties in the order of arrival: \(stable)")
    }
}
