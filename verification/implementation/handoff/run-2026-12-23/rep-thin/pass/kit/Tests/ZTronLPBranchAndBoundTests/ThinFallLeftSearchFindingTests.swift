// What the repair of `aModelThatFallsForEverIsNotGivenABound` leaves (specification v0.2 §4.1, §9.5). Bare failing test: no repair.
// Target: ZTronLPBranchAndBoundTests.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
@testable import ZTronLPBranchAndBound

@Suite struct ThinFallLeftSearchFindingTests {
    /// Grade: medium. The loop of the finding with entry 1 in a search that is asked for interior point nodes: the root is asked
    /// once more by the interior point method, whose answer has no basis to look for a ray from, and the search ends
    /// `.optimal` with the bound −4.5e-5. A whole point that meets every row exactly has −2.9e-3. The default search and
    /// both simplex methods answer "unbounded".
    @Test func aSearchWithInteriorPointNodesGivesNoBoundEither() async throws {
        let (lp, far) = (ThinFallSearchRepairTests.loop(1), 1 + 0x1p16)
        let point = [far, far, far, far, 0x1p16]
        #expect(lp.a.multiply(point) == [0, 1, 0, 0])
        let answer = try await BranchAndBound(engine: InteriorPoint(), deterministic: true).solve(lp)
        #expect(answer.status != .optimal, "\(answer.status)")
        #expect((answer.bound ?? -.infinity) <= lp.objective(at: point), "\(answer.status), bound \(answer.bound ?? .nan)")
    }
}
