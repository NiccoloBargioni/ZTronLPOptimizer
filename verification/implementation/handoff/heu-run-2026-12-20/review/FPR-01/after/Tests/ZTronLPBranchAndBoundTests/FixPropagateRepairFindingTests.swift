import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

/// Findings on the fix-and-propagate dive (specification §8.4). Each test says what should
/// hold and fails on the code as it stands.
@Suite struct FixPropagateRepairFindingTests {
    // Seen in `FixPropagateRepair.dive`
    // (Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift, line 188: the test
    // `working.work - workAtStart >= workLimit` before a column is fixed): the dive goes into
    // repair mode as soon as the work done equals the limit, also where fixing the columns
    // that are left costs no work. Input: three binary columns that enter no row, with the
    // limit of §8.4, 100·nnz, which is 0 here. Nothing needs propagating, the whole dive
    // would cost 0 work, which is within the limit, and `repairMode` comes back true: on a
    // problem without nonzeros every dive at the limit of §8.4 asks for a repair.
    @Test func aDiveThatNeedsNoWorkStaysOutOfRepairMode() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 0, cols: 3, []),
            c: [1, 1, 1], xl: [0, 0, 0], xu: [1, 1, 1], rl: [], ru: [], integerColumns: [0, 1, 2])
        let dive = FixPropagateRepair(lp: lp)
            .dive(strategy: .objective, attempt: 0, seed: 1, workLimit: 100 * lp.nnz)
        #expect(dive.repairMode == false)
    }
}
