// The limit on column bounds (README §2.5 and §4): a magnitude of 2⁵³ or more is rejected,
// everything below is accepted and taken exactly. Finding B5-05.

import Testing
import ZTronLPCore
@testable import ZTronLPCPSAT

@Suite struct BoundLimitTests {
    private let p53 = 9_007_199_254_740_992.0   // 2⁵³

    /// One integer column with cost 1 and no rows. (`CompiledLP.c` is the minimization form.)
    private func column(_ lower: Double, _ upper: Double, maximize: Bool = false) -> CompiledLP {
        CompiledLP(
            a: SparseCSC(rows: 0, cols: 1), c: [maximize ? -1 : 1], sense: maximize ? .maximize : .minimize,
            xl: [lower], xu: [upper], rl: [], ru: [], integerColumns: [0])
    }

    @Test func boundsBelowTheLimitAreAcceptedAndExact() async throws {
        for distance in 1...5 {
            let bound = p53 - Double(distance)
            let model = try CPModel(column(-bound, bound))
            #expect(model.upper == [9_007_199_254_740_992 - Int64(distance)])
            #expect(model.lower == [Int64(distance) - 9_007_199_254_740_992])
        }
        // B5-05 M8 on a domain of ten values: the optimum is the bound itself. The constant keeps
        // |objective| below 10; at 9e15 the relative gap (1e-4 of |objective|) would let the
        // search stop at any point of the domain.
        let high = try await CPSAT(deterministic: true).solve(
            column(p53 - 10, p53 - 1, maximize: true).withObjective([1], constant: -(p53 - 1)))
        #expect(high.status == .optimal)
        #expect(high.primal == [p53 - 1])
        let low = try await CPSAT(deterministic: true).solve(column(-(p53 - 1), -(p53 - 10)))
        #expect(low.status == .optimal)
        #expect(low.primal == [-(p53 - 1)])
    }

    @Test func boundsAtTheLimitAreRejected() {
        for lp in [column(0, p53), column(-p53, 0), column(0, 1e17)] {
            do {
                _ = try CPModel(lp)
                Issue.record("a bound of magnitude 2^53 or more was accepted")
            } catch SolverError.unsupported(let message) {
                #expect(message.contains("too large"))
            } catch {
                Issue.record("expected unsupported, got \(error)")
            }
        }
    }
}
