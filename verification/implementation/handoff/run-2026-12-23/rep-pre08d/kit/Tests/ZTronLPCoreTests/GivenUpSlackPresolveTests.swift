// What forcing rows gave up as rounding, measured by the duals of the answer, and the second run of a presolve
// that solves a model alone (specification v0.2 §13.17 item 101; `Presolve.lossOfForcedRows(at:duals:)`): the
// repair of `PresolveReviewFindingTests/aSlackOfTheSizeOfRoundingIsNotGivenUpWhereAnotherRowMultipliesIt`.
// Target: ZTronLPCoreTests.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport

@Suite struct GivenUpSlackPresolveTests {
    /// The passes of a run in mode `.full`, once: what the run is before it asks what its forcing rows gave up.
    static func passes(_ lp: CompiledLP) -> Presolve {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options())
        _ = workspace.runPasses(stop: { false })
        return workspace.assemble(withCliqueTable: true)
    }

    /// `min −v` over the finding's rows, `a·x + y ≤ side` with x ≥ 1000 and `v ≤ multiplier·y`.
    static func finding(_ a: Double = 0.1, _ side: Double = 100.00000000000004, _ multiplier: Double = 5e14) -> CompiledLP {
        denseLP(
            rows: [[a, 1, 0], [0, multiplier, -1]], rl: [-inf, 0], ru: [side, inf], c: [0, 0, -1], xl: [1000, 0, 0],
            xu: [2000, 1, 100])
    }

    /// The measure on the finding: the side is 100 + 4.263e-14, 0.1·1000 is 100 + 5.55e-15, the slack is 3.708e-14, and
    /// the dual of the row is −5e14: 18.54. Nothing where the dual is 0, where the row is met or missed, for an
    /// answer of another problem, and for a presolve that took no such row.
    @Test func whatAForcingRowGaveUpIsItsDualTimesItsSlack() {
        let lp = Self.finding()
        let pre = Self.passes(lp)
        #expect(pre.outcome == .solved && pre.statistics.fired(.forcingRows) == 1)
        let (x, y) = (pre.expandPrimal([]), pre.expandDual([]))
        #expect(x == [1000, 0, 0] && y == [-5e14, 1], "\(x), \(y)")
        let slack = (100.00000000000004 - 100) - (-100.0).addingProduct(0.1, 1000)
        let loss = pre.lossOfForcedRows(at: x, duals: y)
        #expect(Swift.abs(loss - 5e14 * slack) <= 1e-12 * loss && Swift.abs(loss - 18.54) < 0.01, "\(loss)")
        #expect(pre.floorOfForcedRows(at: x, duals: y) == -loss)
        #expect(pre.lossOfForcedRows(at: x, duals: [0, 1]) == 0)
        #expect(pre.lossOfForcedRows(at: [1000, 1, 0], duals: y) == 0)
        #expect(pre.lossOfForcedRows(at: [1000, 0], duals: y) == 0)
        #expect(Presolve.identity(lp).lossOfForcedRows(at: x, duals: y) == 0)
    }

    /// The seeded proof for a presolve that solves the model alone: 512 of the 1,024 models of `GivenUpSlackModel`
    /// have nothing beside them. Every one is answered by `.solved`, and either with the optimum of the doubles as
    /// stored, to 1e-6, or with the floor beside it that says that it is to be asked again, and that floor is that
    /// optimum. The answer is never farther from it than the one of the run with rule P3, which was off on every
    /// model.
    @Test func noAnswerThatGaveUpASlackComesWithoutAWord() {
        var alone = 0, flagged = 0, worse = 0, better = 0
        for k in 0..<1024 {
            let model = GivenUpSlackModel(k)
            let pre = Presolve.run(model.lp)
            guard pre.outcome == .solved else {
                #expect(model.shape.contains(.beside) && pre.outcome == .reduced && pre.forcedFloor == nil, "\(k)")
                continue
            }
            alone += 1
            let loss = model.loss(at: pre.expandPrimal([]))
            let before = model.loss(at: Self.passes(model.lp).expandPrimal([]))
            #expect(Swift.abs(loss) <= Swift.abs(before), "\(k): \(loss), \(before)")
            if loss > 1e-6 { worse += 1 }
            if loss < -1e-6 { better += 1 }
            if let floor = pre.forcedFloor {
                flagged += 1
                #expect(Swift.abs(floor - model.optimum) <= 1e-9 * Swift.max(1, Swift.abs(model.optimum)), "\(k): \(floor)")
            } else {
                #expect(Swift.abs(loss) <= 1e-6, "\(k): \(loss)")
            }
        }
        #expect(alone == 512 && flagged == 512, "\(alone) solved alone, \(flagged) flagged, \(worse) worse, \(better) beyond")
    }

    /// Healthy: rows that are forcing as typed, `a·x + y ≤ 1000·a` with x ≥ 1000, are not asked again, whatever is
    /// behind them. Of the eight the doubles of three leave y a slack, up to 4.4e-14, and the products as doubles
    /// leave none.
    @Test func aRowThatIsForcingAsWrittenIsNotAskedAgain() {
        var short = 0
        for a in [0.1, 0.2, 0.3, 0.4, 0.6, 0.7, 0.8, 0.9] {
            let side = (a * 10).rounded() * 100
            if (-side).addingProduct(a, 1000) < 0 { short += 1 }
            for multiplier in [1e6, 5e14] {
                let pre = Presolve.run(Self.finding(a, side, multiplier))
                #expect(pre.outcome == .solved && pre.statistics.fired(.forcingRows) == 1 && pre.forcedFloor == nil, "\(a)")
                #expect(pre.expandPrimal([]) == [1000, 0, 0], "\(a)")
                #expect(pre.lossOfForcedRows(at: pre.expandPrimal([]), duals: pre.expandDual([])) == 0, "\(a)")
            }
        }
        #expect(short == 3, "\(short)")
    }

    /// The row that rule P3 took can stand for others, and the slack is found there too: the finding's row twice over
    /// with the side that counts on one copy, which rule P7 merges, and the row as an equation with a slack
    /// column, which rule P5 takes out. A column that a row of its own holds at 0 makes P3 take the row after them.
    @Test func aSlackIsFoundOnTheRowsThatTheForcingRowStandsFor() {
        for (k, name) in [(32 + 16, "the row itself"), (128 + 32 + 16, "a merged row"), (64 + 32 + 16, "a slack column")] {
            let model = GivenUpSlackModel(k)
            let pre = Self.passes(model.lp)
            let (x, y) = (pre.expandPrimal([]), pre.expandDual([]))
            var forced: Int?, merged = 0, columns = 0
            for step in pre.steps.reversed() {  // the row that was taken is the last of these steps
                switch step {
                case .forcingRow(let row, _, _): forced = row
                case .duplicateRow(let kept, _, _, _, _) where kept == forced: merged += 1
                case .slackColumn(_, let row, _, _, _, _, _) where row == forced: columns += 1
                default: break
                }
            }
            #expect(pre.outcome == .solved && forced != nil, "\(name)")
            #expect((merged > 0) == (k & 128 > 0) && (columns > 0) == (k & 64 > 0), "\(name): \(merged), \(columns)")
            let loss = pre.lossOfForcedRows(at: x, duals: y)
            let lost = model.multiplier * model.slack
            #expect(Swift.abs(loss - lost) <= 1e-9 * lost, "\(name): \(loss), \(lost)")
        }
    }

    /// The second run is a run: it asks whether to stop, and a run that is told to is `nil`, wherever in the two it is.
    @Test func aStopInTheSecondRunStopsTheRun() {
        let lp = Self.finding()
        var calls = 0
        let whole = Presolve.run(lp, stop: { calls += 1; return false })
        #expect(whole?.outcome == .solved && whole?.forcedFloor != nil)
        let total = calls
        calls = 0
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options())
        _ = workspace.runPasses(stop: { calls += 1; return false })
        #expect(total > calls, "\(total) times asked, \(calls) in the first run")
        for last in 0..<total {
            var count = 0
            let stopped = Presolve.run(lp, stop: { count += 1; return count > last })
            #expect(stopped == nil, "\(last) of \(total)")
        }
    }

    /// What is compared: an answer is replaced by one that is nearer to the floor by more than the checker's 1e-6 of
    /// the objective, on either side of the floor, and by no other.
    @Test func anAnswerGivesWayToANearerOneOnly() {
        #expect(Presolve.isNearer(-18.54, than: 0, to: -18.54))
        #expect(Presolve.isNearer(-21.3, than: 0, to: -18.54))
        #expect(Presolve.isNearer(-18.54, than: -21.3, to: -18.54))
        #expect(!Presolve.isNearer(0, than: 0, to: -18.54))
        #expect(!Presolve.isNearer(-37.1, than: 0, to: -18.54))
        #expect(!Presolve.isNearer(-0.9e-6, than: 0, to: -18.54))
        #expect(!Presolve.isNearer(-1e9 - 999.9, than: -1e9, to: -1e9 - 999.9))
        #expect(Presolve.isNearer(-1e9 - 1001, than: -1e9, to: -1e9 - 1001))
        #expect(!Presolve.isNearer(.nan, than: 0, to: -18.54) && !Presolve.isNearer(-1, than: 0, to: -.infinity))
    }
}
