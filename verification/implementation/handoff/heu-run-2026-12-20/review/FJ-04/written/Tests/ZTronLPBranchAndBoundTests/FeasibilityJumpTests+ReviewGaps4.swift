import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

/// Tests the review of group FJ-04 added where an error would have passed every test of the
/// group.
extension FeasibilityJumpTests {
    /// The rule a candidate is kept by (HiGHS's, `feasibilityjump.hh`, `solve`): lower than the
    /// best kept by more than 1e-4 times the larger of 1 and the candidate's own magnitude. Every
    /// test of the group reads `improves(_:on:)` through the code itself (the replay by hand of
    /// `restartsShareOneBudget` calls it), so a margin of 1e-2 passes all of them.
    @Test func aCandidateIsKeptWhenItImprovesByTheRelativeMargin() {
        #expect(FeasibilityJump.improves(0, on: .infinity))
        #expect(FeasibilityJump.improves(-1.0002, on: -1), "2e-4 below −1")
        #expect(!FeasibilityJump.improves(-1.00005, on: -1), "5e-5 below −1")
        #expect(FeasibilityJump.improves(-0.4998, on: -0.4996), "2e-4 below, magnitude below 1")
        #expect(!FeasibilityJump.improves(-0.49995, on: -0.4999), "5e-5 below, magnitude below 1")
        // Relative to the candidate's magnitude, not the best's: 1.00005 below −10000 is
        // 1.00005e-4 of the best and 0.99995e-4 of the candidate.
        #expect(!FeasibilityJump.improves(-10_001.00005, on: -10_000))
        #expect(FeasibilityJump.improves(-10_001.5, on: -10_000))
        #expect(!FeasibilityJump.improves(-1, on: -1) && !FeasibilityJump.improves(-0.9, on: -1))
    }

    /// Each run of a search draws from a generator of its own, seeded from the seed and the
    /// run's index (§8.3, "Determinism"). `equalSeedsGiveEqualPoints` compares two searches of
    /// one seed, and a generator seeded from the seed alone passes it, and every other test of
    /// the group: the restarts would then repeat run 0's draws. For seeds other than 0 (seed 0
    /// is the open finding `twoRunsOfOneSeedDoNotShareTheirDraws`) the first 200 draws of two
    /// runs of one seed have no number in common.
    @Test func twoRunsOfOneSeedStartTheirGeneratorsApart() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [0], ru: [1], xu: [1], integer: [0])
        for seed: UInt64 in [1, 7, 12_345, 0xDEAD_BEEF] {
            for (one, other) in [(0, 1), (1, 2), (0, 5)] {
                var first = FeasibilityJump(lp: lp, tolerances: .default, seed: seed, run: one).generator
                var second = FeasibilityJump(lp: lp, tolerances: .default, seed: seed, run: other).generator
                let drawn = Set((0..<200).map { _ in first.next() })
                let drawnToo = Set((0..<200).map { _ in second.next() })
                #expect(drawn.isDisjoint(with: drawnToo), "seed \(seed), runs \(one) and \(other): \(drawn.intersection(drawnToo).count) draws in common")
            }
        }
    }
}
