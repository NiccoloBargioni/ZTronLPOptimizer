import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// A small model with rows of every kind and coefficients that are not dyadic, built from
/// `seed`: 2 to 6 columns in [−10, 10], some integer, 2 to 8 rows.
private func reviewModel(seed: Int) -> CompiledLP {
    let coefficients: [Double] = [1, -1, 0.1, -0.1, 0.3, -0.7, 1.3, -2.9, 0.2, 3]
    var rng = SeededGenerator(seed: UInt64(50_000 + seed))
    let n = rng.integer(in: 2...6)
    let m = rng.integer(in: 2...8)
    var rows: [[Double]] = []
    var rl: [Double] = []
    var ru: [Double] = []
    for _ in 0..<m {
        rows.append((0..<n).map { _ in rng.chance(0.6) ? coefficients[rng.integer(in: 0...9)] : 0 })
        let low = rng.uniform(in: -5...5)
        let high = low + rng.uniform(in: 0...3)
        switch rng.integer(in: 0...3) {
        case 0: rl.append(low); ru.append(.infinity)
        case 1: rl.append(-.infinity); ru.append(low)
        case 2: rl.append(low); ru.append(high)
        default: rl.append(low); ru.append(low)
        }
    }
    let integer = (0..<n).filter { _ in rng.chance(0.4) }
    let c = (0..<n).map { _ in rng.chance(0.5) ? rng.uniform(in: -2...2) : 0 }
    return denseMIP(
        c: c, rows: rows, rl: rl, ru: ru, xl: [Double](repeating: -10, count: n), xu: [Double](repeating: 10, count: n),
        integer: integer)
}

/// Tests the review of group FJ-03 added where an error would have passed every test of the
/// group.
extension FeasibilityJumpTests {
    /// The increment grows by 1.01 at every local minimum, the one without a violated row too
    /// (row FJ-03.4; HiGHS divides `weightUpdateIncrement` by its decay outside the branch).
    /// No test of the group fixed it after a candidate: each read the increment it then added.
    @Test func theIncrementGrowsAfterACandidate() {
        // x + y ≥ 1 over binaries with the costs 1 and 2, from (1, 1): no row is violated and,
        // while the objective has no weight, no column can gain.
        let lp = denseMIP(c: [1, 2], rows: [[1, 1]], rl: [1], ru: [.infinity], xu: [1, 1], integer: [0, 1])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [1, 1])
        #expect(engine.step() == .candidate)
        #expect(engine.increment == 1.01, "after the first candidate the increment is \(engine.increment)")
        #expect(engine.objectiveWeight == 1, "the objective weight is \(engine.objectiveWeight)")
        // y gains its cost now and moves to 0; (1, 0) is the next minimum without a violated
        // row, and it adds the grown increment.
        #expect(engine.step() == .moved && engine.values == [1, 0])
        #expect(engine.step() == .candidate)
        #expect(engine.objectiveWeight == 1 + 1.01, "the objective weight is \(engine.objectiveWeight)")
        #expect(engine.increment == 1.01 * 1.01, "after the second candidate the increment is \(engine.increment)")
    }

    /// Only the first `step()` recomputes every column; from then on a step costs what its
    /// move or its local minimum costs, and no more. A step that recomputed every column each
    /// time would keep every score current and pass every other test of the group, at nnz
    /// more work per step.
    @Test func onlyTheFirstStepRecomputesEveryColumn() {
        var moved = 0
        var minima = 0
        for seed in 1...20 {
            let lp = reviewModel(seed: seed)
            var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: UInt64(seed), run: 0)
            for step in 1...150 {
                // The same step by hand: every column recomputed on the first step only, then
                // a sampled move, or the local-minimum handling.
                var byHand = engine
                if step == 1 { for column in 0..<lp.n { byHand.recompute(column: column) } }
                if let column = byHand.sampleMove() {
                    byHand.jump(column: column, to: byHand.jumpValue[column])
                    moved += 1
                } else {
                    byHand.bumpWeights()
                    minima += 1
                }
                _ = engine.step()
                #expect(engine.work == byHand.work, "model \(seed), step \(step): work \(engine.work), by hand \(byHand.work)")
                #expect(engine.values == byHand.values && engine.weights == byHand.weights, "model \(seed), step \(step)")
            }
        }
        #expect(moved >= 500 && minima >= 500, "\(moved) moves and \(minima) local minima")
    }

    /// A confirmation: weights that many rescales take below the smallest double become 0,
    /// as in HiGHS (the same arithmetic), and nothing goes stale or NaN. A row of weight 0
    /// leaves the scores until it is violated at a local minimum, when it gets the increment
    /// of that moment. Here row 1, x ≤ 1, is never violated, and the empty row 0 ≥ 1 always
    /// is: after 18 rescales row 1's weight 1 is 0 exactly.
    @Test func weightsThatUnderflowLeaveTheScoresCurrent() {
        let lp = denseMIP(c: [0], rows: [[0], [1]], rl: [1, -.infinity], ru: [.infinity, 1], xu: [1], integer: [0])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        var rescales = 0
        var bumps = 0
        while rescales < 18 && bumps < 200_000 {
            let largest = engine.weights[0]
            #expect(engine.step() == .bumped)
            bumps += 1
            if engine.weights[0] < largest { rescales += 1 }
        }
        #expect(rescales == 18, "\(rescales) rescales in \(bumps) bumps")
        #expect(engine.weights[1] == 0, "the weight of the row never violated is \(engine.weights[1])")
        #expect(engine.weights[0] > 0 && engine.weights[0] <= 1e20 && engine.increment > 0, "weights \(engine.weights), increment \(engine.increment)")
        #expect(engine.weightedViolation.isFinite && !engine.score.contains { $0.isNaN }, "a total or a score is not a number")
        var fresh = engine
        fresh.recompute(column: 0)
        #expect(fresh.score == engine.score && fresh.jumpValue == engine.jumpValue && engine.good.isEmpty)
    }

}
