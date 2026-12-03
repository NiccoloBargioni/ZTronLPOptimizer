// The magnitude limit of column bounds (README §2.5 and §4 "Limits by design"): CP-SAT rejects
// a bound of magnitude 2⁵³ or more and accepts every bound below it.

import Testing
import ZTronLPCore
@testable import ZTronLPCPSAT

@Suite struct BoundLimitTests {
    /// 2⁵³.
    private static let limit = Int64(1) << 53

    /// One integer column x ∈ [lower, upper] and no rows.
    private func column(_ lower: Double, _ upper: Double) -> CompiledLP {
        CompiledLP(a: SparseCSC(rows: 0, cols: 1), c: [0], xl: [lower], xu: [upper], rl: [], ru: [], integerColumns: [0])
    }

    /// The message of the `SolverError.unsupported` that loading `lp` throws; `nil` when it loads.
    private func rejection(of lp: CompiledLP) -> String? {
        do {
            _ = try CPModel(lp)
            return nil
        } catch SolverError.unsupported(let message) {
            return message
        } catch {
            return "another error: \(error)"
        }
    }

    /// 2⁵³ − 1 … 2⁵³ − 4 are below the limit and are Doubles: they load as they are.
    private func checkBoundsJustBelowTheLimit() throws {
        for distance in 1...4 as ClosedRange<Int64> {
            let bound = Self.limit - distance
            #expect(Int64(exactly: Double(bound)) == bound)
            #expect(try CPModel(column(0, Double(bound))).upper == [bound], "upper bound 2^53 − \(distance)")
            #expect(try CPModel(column(-Double(bound), 0)).lower == [-bound], "lower bound −(2^53 − \(distance))")
        }
        let both = try CPModel(column(-Double(Self.limit - 1), Double(Self.limit - 1)))
        #expect(both.lower == [-(Self.limit - 1)] && both.upper == [Self.limit - 1])
    }

    @Test func boundsBelowTwoToThe53AreAccepted() throws {
        try checkBoundsJustBelowTheLimit()
    }

    /// x ∈ [2⁵³ − 3, 2⁵³ − 1], z ∈ [0, 5], z ≤ x − (2⁵³ − 3): the largest z is 2, at the
    /// largest x. (The objective is small on purpose: the optimality gap plays no part.)
    private func checkASolveAtTheLargestBound() async throws {
        let top = Double(Self.limit - 1)
        let low = Double(Self.limit - 3)
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, -1), (0, 1, 1)]), c: [0, -1], sense: .maximize,
            xl: [low, 0], xu: [top, 5], rl: [-.infinity], ru: [-low], integerColumns: [0, 1])
        let analysis = try await CPSAT(deterministic: true).solve(lp)
        #expect(analysis.status == .optimal)
        #expect(analysis.objectiveValue == 2)
        #expect(analysis.primal == [top, 2])
    }

    @Test func aSolveReachesTheLargestBound() async throws {
        try await checkASolveAtTheLargestBound()
    }

    /// Control: the limit itself and what lies beyond are rejected, as the README says.
    @Test func boundsOfTwoToThe53OrMoreAreRejected() {
        let limit = Double(Self.limit)
        for bound in [limit, limit + 2, 1e17] {
            #expect(rejection(of: column(0, bound))?.contains("too large") == true, "upper bound \(bound)")
            #expect(rejection(of: column(-bound, 0))?.contains("too large") == true, "lower bound \(-bound)")
        }
    }
}
