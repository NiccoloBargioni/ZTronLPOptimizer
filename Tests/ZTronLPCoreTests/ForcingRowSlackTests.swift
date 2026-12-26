// Which slack a forcing row may give up, and which rows the first test of rule P3 lets through to its
// measures: the repair of findings 1 and 2 of the closing review of group PRE-08 (specification v0.2
// §7.2 P3; `forcingSide(row:)`, `openDistance(row:atMinimum:)`, `nothingElseLoses(row:atMinimum:slack:)`).
// The arithmetic is in verification/lean/ForcingSlack.lean and ForcingSlack2.lean; what the engine makes
// of the rows is in ForcingRowSlackSolveTests.swift of ZTronLPSimplexTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct ForcingRowSlackTests {
    // MARK: The models

    /// `x + y ≤ 1000 + 9e-11` with x in [1000, 2000] and y in [0, 1] is within σ = 1e-9 and
    /// ρ = 1e-10 and leaves y a range of 9.004e-11.
    private static let bound = 1000 + 9e-11
    private static let slack = bound - 1000

    /// A column beside x and y: its entry in the second row, its range [0, upper] and its cost.
    private struct Beside {
        var a: Double
        var upper: Double
        var cost = 0.0
    }

    /// The row above, and `multiplier·y + Σ a·w ≥ side` over y and the columns `rest`.
    private static func model(
        _ multiplier: Double, _ rest: [Beside], atLeast side: Double, costOfY: Double = 0, costOfX: Double = 0,
        entryOfX: Double = 0
    ) -> CompiledLP {
        denseLP(
            rows: [[1, 1] + rest.map { _ in 0 }, [entryOfX, multiplier] + rest.map(\.a)],
            rl: [-inf, side], ru: [bound, inf], c: [costOfX, costOfY] + rest.map(\.cost),
            xl: [1000, 0] + rest.map { _ in 0 }, xu: [2000, 1] + rest.map(\.upper))
    }

    /// The two models of the finding, each with a point that holds it exactly.
    private static let needsTheSlack = model(1e12, [Beside(a: -1, upper: 100, cost: 1)], atLeast: 50)
    private static let paysForTheSlack = model(1e12, [Beside(a: -1, upper: 100, cost: -1)], atLeast: 0)

    /// The side on which the first row of `lp` is forcing.
    private static func side(_ lp: CompiledLP, mode: Presolve.Mode = .full) -> PresolveWorkspace.RowSide? {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: [.forcingRows])).forcingSide(row: 0)
    }

    /// `lp` with columns and rows negated: bit j of `flips` for column j, bit n + i for row i.
    private static func flipped(_ lp: CompiledLP, _ flips: Int) -> CompiledLP {
        var rows = [[Double]](repeating: [Double](repeating: 0, count: lp.n), count: lp.m)
        var (rl, ru, c, xl, xu) = (lp.rl, lp.ru, lp.c, lp.xl, lp.xu)
        for j in 0..<lp.n {
            let negated = flips >> j & 1 == 1
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let i = Int(lp.a.rowIndex[p])
                rows[i][j] = negated != (flips >> (lp.n + i) & 1 == 1) ? -lp.a.values[p] : lp.a.values[p]
            }
            if negated { (c[j], xl[j], xu[j]) = (-c[j], -xu[j], -xl[j]) }
        }
        for i in 0..<lp.m where flips >> (lp.n + i) & 1 == 1 { (rl[i], ru[i]) = (-ru[i], -rl[i]) }
        return denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu)
    }

    // MARK: Finding 1, a slack that the data state

    /// Defect (red before the repair). Both models of the finding, and every model that comes from
    /// them by negating columns and rows (the row is then forcing at its lower side, its columns
    /// at their upper bounds): the row is not forcing. The presolve of a run that removes rows keeps
    /// the optimum, and that of a run that keeps them leaves y the range that the second row needs:
    /// 5e-11 in the first model, and all of the slack for the optimum of the second.
    @Test func aRowIsNotForcingWhereAnotherRowMultipliesItsSlack() {
        for (lp, v, best, needed) in [(Self.needsTheSlack, 40.0, 0.0, 5e-11), (Self.paysForTheSlack, 90, -90, 9e-11)] {
            for flips in 0..<32 {
                let model = Self.flipped(lp, flips)
                let point = [1000, Self.slack, v].enumerated().map { flips >> $0.offset & 1 == 1 ? -$0.element : $0.element }
                #expect(model.maxViolation(at: point) == (0, 0), "flips \(flips)")
                #expect(Self.side(model) == nil && Self.side(model, mode: .boundsOnly) == nil, "flips \(flips)")
                let pre = Presolve.run(model)
                #expect(!Self.isInfeasible(pre), "flips \(flips): \(pre.outcome)")
                if pre.outcome == .solved {
                    let x = pre.expandPrimal([])
                    #expect(model.maxViolation(at: x) == (0, 0) && model.internalObjective(at: x) <= best, "flips \(flips): \(x)")
                }
                let kept = Presolve.run(model, mode: .boundsOnly)
                #expect(!Self.isInfeasible(kept), "flips \(flips): \(kept.outcome)")
                if kept.outcome == .reduced {
                    let range = flips >> 1 & 1 == 1 ? -kept.reduced.xl[1] : kept.reduced.xu[1]
                    #expect(range >= 0.999 * needed, "flips \(flips): \(range)")
                }
            }
        }
    }

    private static func isInfeasible(_ pre: Presolve) -> Bool {
        if case .infeasible = pre.outcome { return true }
        return false
    }

    /// Healthy. The same row is forcing where nothing else loses anything by the fixing: beside no other
    /// row, beside a row whose side the way to the bound leads towards or that is at its infinity,
    /// under a cost that leads to the bound. No point loses more than its place then.
    @Test func aRowWithAStatedSlackIsForcingWhereNothingElseLoses() {
        #expect(Self.side(denseLP(rows: [[1, 1]], rl: [-inf], ru: [Self.bound], c: [0, 0], xl: [1000, 0], xu: [2000, 1])) == .upper)
        let w = Beside(a: -1, upper: 100, cost: 1)
        #expect(Self.side(Self.model(-1e12, [w], atLeast: -50)) == .upper)
        #expect(Self.side(Self.model(1e12, [w], atLeast: -inf)) == .upper)
        #expect(Self.side(Self.model(-1e12, [w], atLeast: -50, costOfY: 1e12, costOfX: 1)) == .upper)
    }

    /// Defect (red before the repair). Where something else loses the row is not forcing, however little
    /// that is: 9e-11 of the second row and 9e-8 of it, a row that holds without y (rule P2 removes
    /// such a row before this one is asked), a cost of 1e-9 beside one of 1e6. What stands behind that
    /// row or in the units of that cost is not asked, so no tolerance could be put on the loss.
    @Test func aRowWithAStatedSlackIsNotForcingWhereAnythingElseLoses() {
        let w = Beside(a: -1, upper: 100, cost: 1)
        for multiplier in [1.0, 50, 1000] {
            #expect(Self.side(Self.model(multiplier, [w], atLeast: 5e-8)) == nil, "\(multiplier)")
        }
        #expect(Self.side(Self.model(1e12, [w], atLeast: -100)) == nil)
        #expect(Self.side(Self.model(-1e12, [w], atLeast: -50, costOfY: -1e-9, costOfX: 1000)) == nil)
        #expect(Self.side(Self.model(-1e12, [w], atLeast: -50, costOfY: -1e9, costOfX: 1)) == nil)
    }

    /// The objective is multiplied by nothing, and may lose a part in 1e10 of its value where that is
    /// known. `min −x + y` over `5e-8·x + y ≤ 101000 + 9e-8` with x in [2e10, 2e10 + 1] and y in
    /// [1e5, 1e5 + 5e-4] is −19999900001, and the presolve answers −19999900000 with the row's columns at
    /// their bounds (`PresolveM2RepairTests.modeFullOnTheLinearProgramIsUnchanged`). Beside a z of 2e10 with
    /// the cost 1 the two are 99999 and 100000. Defect (red before the repair): the answer was 100000
    /// (HiGHS 1.16.1: 99999, with presolve and without). A z with a range leaves the value open.
    @Test func aLossOfTheObjectiveIsJudgedByItsValueWhereThatIsKnown() {
        func lp(_ z: ClosedRange<Double>, cost: Double) -> CompiledLP {
            denseLP(
                rows: [[5e-8, 1, 0]], rl: [-inf], ru: [101000 + 9e-8], c: [-1, 1, cost], xl: [2e10, 1e5, z.lowerBound],
                xu: [2e10 + 1, 1e5 + 5e-4, z.upperBound])
        }
        #expect(Self.side(lp(0...1, cost: 0)) == .upper)
        for model in [lp(2e10...2e10, cost: 1), lp(2e10...3e10, cost: 1)] {
            #expect(model.maxViolation(at: [2e10 + 1, 1e5, 2e10]) == (0, 0))
            #expect(Self.side(model) == nil)
            let pre = Presolve.run(model)
            #expect(!Self.isInfeasible(pre) && (pre.outcome != .solved || model.internalObjective(at: pre.expandPrimal([])) <= 99999.000001))
        }
    }

    /// Healthy. A slack that the run has made itself, by moving an end outward for what it is not known
    /// to, is not one that the data state: `x + y ≤ 1000` beside `1e12·y − v ≥ 50`, x known to be at least
    /// 1000 and its end written 1e-11 further out.
    @Test func aSlackThatAMovedEndMakesIsNotAStatedOne() {
        let lp = denseLP(
            rows: [[1, 1, 0], [0, 1e12, -1]], rl: [-inf, 50], ru: [1000, inf], c: [0, 0, 1], xl: [900, 0, 0], xu: [2000, 1, 100])
        for noted in [false, true] {
            var ws = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly, options: .init(rules: [.forcingRows]))
            ws.setBounds(column: 0, lower: 1000 - 1e-11, upper: 2000)
            if noted { ws.noteDoubt(column: 0, lower: .init(outside: 1e-11), upper: nil) }
            #expect(ws.forcingSide(row: 0) == (noted ? .upper : nil), "noted \(noted)")
        }
    }

    /// The size of a slack that is given up unasked. `0.1·x + y ≤ 100 + k·ulp(100)` with x in [1000, 2000],
    /// y in [0, 1] beside `1e14·y − v ≥ 50`: 0.1 is not a double, and the row has 0.39 of a unit less
    /// slack than the k of its bound. Up to four units in the last place of the terms, and the half of the
    /// bound, it is rounding; the fifth is a slack that the data state. With `x + y ≤ 1000 + k·ulp(1000)`
    /// every number is exact, and one unit is stated.
    @Test func aSlackIsRoundingUpToFourUnitsOfTermsThatCanHaveBeenRounded() {
        func side(_ coefficient: Double, _ ru: Double) -> PresolveWorkspace.RowSide? {
            Self.side(
                denseLP(
                    rows: [[coefficient, 1, 0], [0, 1e14, -1]], rl: [-inf, 50], ru: [ru, inf], c: [0, 0, 1],
                    xl: [1000, 0, 0], xu: [2000, 1, 100]))
        }
        for units in 0...12 {
            #expect(side(0.1, 100 + Double(units) * 100.0.ulp) == (units <= 4 ? .upper : nil), "\(units) units")
            #expect(side(1, 1000 + Double(units) * 1000.0.ulp) == (units == 0 ? .upper : nil), "\(units) units")
        }
    }

    /// Healthy. A row that is forcing as written is taken beside any multiplier: `0.7·x + 1.3·y ≤ 8.8`
    /// with x ≥ 7 and y ≥ 3 has a slack of 8.9e-16 in doubles, 0.89 beside `1e15·y − v ≥ 3e15`.
    @Test func aRowForcingAsWrittenIsTakenBesideAnyMultiplier() {
        for multiplier in [1.0, 1e6, 1e12, 1e15] {
            let lp = denseLP(
                rows: [[0.7, 1.3, 0], [0, multiplier, -1]], rl: [-inf, 3 * multiplier], ru: [8.8, inf], c: [0, -multiplier, 1],
                xl: [7, 3, 0], xu: [10, 4, 100])
            #expect(Self.side(lp) == .upper, "\(multiplier)")
            let ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.forcingRows]))
            #expect((ws.minActivity(row: 0) - 8.8) + ws.activity.minFiniteLow[0] < 0)
        }
    }

    /// Healthy. A row without slack is forcing whatever the others multiply: met exactly, or missed
    /// (by 9.004e-11 here), it loses no point. So is one whose slack has no range to use.
    @Test func aRowWithoutSlackIsForcingWhateverTheOthersMultiply() {
        for ru in [1000, 1000 - 9e-11] {
            for (lp, cost) in [(Self.needsTheSlack, 0.0), (Self.paysForTheSlack, 0), (Self.needsTheSlack, -1e12)] {
                let exact = denseLP(
                    rows: [[1, 1, 0], [0, 1e12, -1]], rl: lp.rl, ru: [ru, inf], c: [0, cost, lp.c[2]], xl: lp.xl, xu: lp.xu)
                #expect(Self.side(exact) == .upper, "\(ru)")
            }
        }
        let fixed = denseLP(
            rows: [[1, 1, 0], [0, 1e12, -1]], rl: [-inf, 50], ru: [Self.bound, inf], c: [0, 0, 1], xl: [1000, 0, 0], xu: [1000, 0, 100])
        #expect(Self.side(fixed) == .upper)
    }

    /// Defect (red before the repair). The objective multiplies the slack as a row does:
    /// `min −1e12·y` is −90 at y = 9.004e-11 and was answered with 0. HiGHS 1.16.1: −90.04, with
    /// presolve and without.
    @Test func aRowIsNotForcingWhereTheCostMultipliesItsSlack() {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [Self.bound], c: [0, -1e12], xl: [1000, 0], xu: [2000, 1])
        #expect(Self.side(lp) == nil)
        let pre = Presolve.run(lp)
        #expect(!Self.isInfeasible(pre))
        #expect(pre.outcome != .solved || lp.internalObjective(at: pre.expandPrimal([])) <= -90, "\(pre.outcome)")
        // 0.09 of an objective in which x has 1000.
        #expect(Self.side(Self.model(1, [], atLeast: 0, costOfY: -1e9, costOfX: 1)) == nil)
    }

    /// Defect (red before the repair). Columns that are narrower than the slack are asked like the others:
    /// `x + Σ y_j ≤ 1000 + 9e-11` with nine y_j in [0, 1e-11] beside `2000·Σ y_j − v ≥ 1.5e-7`. Each of them
    /// alone is worth 2e-8 there, a fifth of the tolerance, and together they are worth 1.8e-7.
    @Test func columnsNarrowerThanTheSlackAreAskedToo() {
        func columns(_ x: Double, _ y: Double, _ v: Double) -> [Double] {
            var values = [Double](repeating: y, count: 11)
            values[0] = x
            values[10] = v
            return values
        }
        func side(_ multiplier: Double, _ least: Double) -> PresolveWorkspace.RowSide? {
            let lp = denseLP(
                rows: [columns(1, 1, 0), columns(0, multiplier, -1)], rl: [-inf, least], ru: [Self.bound, inf],
                c: columns(0, 0, 0), xl: columns(1000, 0, 0), xu: columns(2000, 1e-11, 100))
            return Self.side(lp)
        }
        #expect(side(2000, 1.5e-7) == nil)
        #expect(side(-2000, -1) == .upper)
    }

    /// Defect (red before the repair). No tolerance of the second row covers what it loses. Four models
    /// with a point that holds them exactly; each was called infeasible, and each keeps out one that
    /// looks right:
    /// 1. a part of the row's bound: 0.09 is less than 1e-7 of 1e6, and v has to make up for it;
    /// 2. the tolerance alone: 9e-8 of the row are 0.09 of a column with the coefficient 1e-6;
    /// 3. what the largest coefficient that stays makes of it: w can leave first (here by rule
    ///    P4), and the row is then an end of z;
    /// 4. what any column that stays makes of it: they can all leave, and the row is then held to
    ///    the tolerance itself (here a second forcing row fixes w).
    @Test func noToleranceOfTheOtherRowCoversWhatItLoses() {
        let y = Self.slack
        let last = denseLP(
            rows: [[1, 1, 0, 0], [0, 1e6, 1e3, 0], [0, 0, 1, 1]], rl: [-inf, 1000.000085, 2], ru: [Self.bound, inf, inf],
            c: [0, 0, 0, 0], xl: [1000, 0, 0, 0], xu: [2000, 1, 1, 1])
        let models: [(lp: CompiledLP, point: [Double])] = [
            (Self.model(1e9, [Beside(a: 1, upper: 999_999.95)], atLeast: 1e6), [1000, y, 999_999.95]),
            (Self.model(1e3, [Beside(a: 1e-6, upper: 1e-3)], atLeast: 5e-8), [1000, y, 0]),
            (
                Self.model(1e6, [Beside(a: 1e3, upper: 1, cost: -1), Beside(a: 1e-2, upper: 1e-3)], atLeast: 1000.000085),
                [1000, y, 1, 0]
            ),
            (last, [1000, y, 1, 1]),
        ]
        for (k, (lp, point)) in models.enumerated() {
            #expect(lp.maxViolation(at: point) == (0, 0), "model \(k + 1)")
            #expect(Self.side(lp) == nil, "model \(k + 1)")
            #expect(!Self.isInfeasible(Presolve.run(lp)), "model \(k + 1): \(Presolve.run(lp).outcome)")
        }
        // Not a part of the terms that have moved into the row, and not the tolerance in the units of v
        // alone: `1e12·y − 1e9·v + q ≥ 1e9` with q fixed at 1e9 loses 90, a relative 9e-8 of these terms and
        // 9e-8 of v, and v costs −1e9. The optimum is −90 and was answered with 0.
        let scaled = denseLP(
            rows: [[1, 1, 0, 0], [0, 1e12, -1e9, 1]], rl: [-inf, 1e9], ru: [Self.bound, inf], c: [0, 0, -1e9, 0],
            xl: [1000, 0, 0, 1e9], xu: [2000, 1, 1, 1e9])
        #expect(scaled.maxViolation(at: [1000, y, 9e-8, 1e9]) == (0, 0))
        let pre = Presolve.run(scaled)
        #expect(!Self.isInfeasible(pre))
        #expect(pre.outcome != .solved || scaled.internalObjective(at: pre.expandPrimal([])) <= -90, "\(pre.outcome)")
    }

    /// Healthy. A row that holds at the forced point wherever the others stand is redundant: the run
    /// solves the problem. One that does not hold there keeps its range.
    @Test func aRowThatHoldsAtTheForcedPointDoesNotKeepTheRunFromTheAnswer() {
        let holds = Self.model(1e12, [], atLeast: 1000, entryOfX: 1), needs = Self.model(1e12, [], atLeast: 1000.5, entryOfX: 1)
        for lp in [holds, needs] {
            let pre = Presolve.run(lp)
            #expect(!Self.isInfeasible(pre), "\(pre.outcome)")
            #expect(pre.outcome != .solved || lp.maxViolation(at: pre.expandPrimal([])).rows <= 1e-7)
        }
        #expect(Presolve.run(holds).outcome == .solved && Self.side(needs) == nil)
    }

    /// `x + y ≤ 1000 + 9e-11` and a chain of rows w_1 ≤ m·y, w_2 ≤ m·w_1, … behind it, each with its own
    /// column: `needs` asks the last of them for 50, `pays` is paid for it.
    private static func chain(of length: Int, each multiplier: Double, needs: Bool) -> CompiledLP {
        let n = 2 + length
        var rows = [[Double](repeating: 0, count: n)]
        (rows[0][0], rows[0][1]) = (1, 1)
        for link in 0..<length {
            var row = [Double](repeating: 0, count: n)
            (row[1 + link], row[2 + link]) = (multiplier, -1)
            rows.append(row)
        }
        var (c, xl, xu) = ([Double](repeating: 0, count: n), [Double](repeating: 0, count: n), [Double](repeating: 100, count: n))
        (xl[0], xu[0], xu[1], xl[n - 1], c[n - 1]) = (1000, 2000, 1, needs ? 50 : 0, needs ? 1 : -1)
        return denseLP(
            rows: rows, rl: [-inf] + [Double](repeating: 0, count: length), ru: [bound] + [Double](repeating: inf, count: length),
            c: c, xl: xl, xu: xu)
    }

    /// Defect (red before the repair). A chain of rows multiplies what each of them loses: twelve rows
    /// of a tenfold each make 90 of the 9e-11, as one row of 1e12 does. No link of any of these is more
    /// than its row's tolerance where the multiplier is 1000 or less. The row is not forcing,
    /// whatever the length: the first link loses, and it is not asked how much. Neither is "infeasible"
    /// the answer, nor an objective of 0 where −90.04 is the optimum (HiGHS 1.16.1 with presolve).
    @Test(arguments: [(1, 1e12), (2, 1e6), (3, 1e4), (4, 1e3), (6, 1e2), (12, 10)])
    func aChainOfAnyLengthHasNothingToMultiply(_ length: Int, _ multiplier: Double) {
        for needs in [true, false] {
            let lp = Self.chain(of: length, each: multiplier, needs: needs)
            var point = [1000, Self.slack]
            for _ in 0..<length { point.append(0.999 * multiplier * point[point.count - 1]) }
            #expect(lp.maxViolation(at: point) == (0, 0))
            #expect(Self.side(lp) == nil && Self.side(lp, mode: .boundsOnly) == nil)
            let pre = Presolve.run(lp)
            #expect(!Self.isInfeasible(pre), "\(pre.outcome)")
            #expect(pre.outcome != .solved || lp.internalObjective(at: pre.expandPrimal([])) <= (needs ? 50 : -88), "\(pre.outcome)")
        }
    }

    /// Defect (red before the repair). A slack of the size of rounding is given up, and another row can
    /// multiply it: `0.1·x + y ≤ 100.00000000000004` with x ≥ 1000 beside `5e14·y − v ≥ 10`, which holds at
    /// y = 3e-14 and v = 4. The first row is forcing, nothing of the second is left to give 10, and
    /// "infeasible" is not the answer: that verdict of a run that took a row with slack is checked
    /// without the rule (`handsOnComputedEnds`).
    @Test func aSlackThatAnotherRowMultipliesProvesNoInfeasibility() {
        let lp = denseLP(
            rows: [[0.1, 1, 0], [0, 5e14, -1]], rl: [-inf, 10], ru: [100.00000000000004, inf], c: [0, 0, 1],
            xl: [1000, 0, 0], xu: [2000, 1, 100])
        #expect(lp.maxViolation(at: [1000, 3e-14, 4]) == (0, 0))
        #expect(Self.side(lp) == .upper)
        #expect(!Self.isInfeasible(Presolve.run(lp)), "\(Presolve.run(lp).outcome)")
    }

    /// Healthy. A problem without a point is still called so beside a row with slack.
    @Test func aProblemWithoutAPointIsStillCalledInfeasible() {
        let none = denseLP(
            rows: [[1, 1, 0, 0], [0, 1, 1, 0], [0, 0, 1, 1]], rl: [-inf, 1, -inf], ru: [Self.bound, inf, 0.5],
            c: [0, 0, 0, 0], xl: [1000, 0, 0, 0], xu: [2000, 1, 1, 1])
        #expect(Self.isInfeasible(Presolve.run(none)))
    }

    // MARK: Finding 2, the first test

    /// The rows of the review: forcing at the upper side as written in decimals, one row a problem,
    /// 2,000 of them from the seed 4242. `cancelling` moves the bound into a last column of
    /// coefficient −1 whose upper bound it is, so that the row's own bound is 0.
    private static func decimalRows(_ exponents: ClosedRange<Int>, fixed: Int, cancelling: Bool = false) -> [CompiledLP] {
        var rng = SeededGenerator(seed: 4242)
        return (0..<2000).map { _ in
            let active = Int.random(in: 2...5, using: &rng)
            var a: [Double] = [], xl: [Double] = [], xu: [Double] = []
            var sum = Decimal(0)
            for j in 0..<(active + fixed) {
                let mantissa = Int.random(in: 1...999, using: &rng)
                let exponent = Int.random(in: exponents, using: &rng)
                let negative = Bool.random(using: &rng)
                let coefficient = "\(negative ? "-" : "")\(mantissa)e\(exponent)"
                a.append(Double(coefficient)!)
                let end = Int.random(in: 0...9, using: &rng) < 3
                    ? "0" : "\(Int.random(in: 1...999, using: &rng))e\(Int.random(in: -2...0, using: &rng))"
                let b = Double(end)!
                let width = Double(Int.random(in: 1...20, using: &rng))
                xl.append(negative && j < active ? b - width : b)
                xu.append(negative || j >= active ? b : b + width)
                sum += Decimal(string: coefficient)! * Decimal(string: end)!
            }
            let ru = Double("\(sum)")!
            guard cancelling else {
                return denseLP(rows: [a], rl: [-inf], ru: [ru], c: a.map { _ in 0 }, xl: xl, xu: xu)
            }
            return denseLP(
                rows: [a + [-1]], rl: [-inf], ru: [0], c: [0] + a.map { _ in 0 }, xl: xl + [ru - Swift.max(1, abs(ru))],
                xu: xu + [ru])
        }
    }

    /// How many of the rows are not taken, and how many of these are within σ and ρ; `asEquations`, with
    /// the upper side as the lower one too.
    private static func refused(_ rows: [CompiledLP], asEquations: Bool = false) -> (all: Int, withinBoth: Int) {
        var count = (all: 0, withinBoth: 0)
        for given in rows {
            let lp = asEquations ? given.withRowBounds(rl: given.ru, ru: given.ru) : given
            var ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.fixedColumns, .forcingRows]))
            guard ws.fixedColumns() == nil, ws.forcingSide(row: 0) == nil else { continue }
            count.all += 1
            let allowed = ws.forcingAllowances(row: 0, atMinimum: true)
            let distance = (ws.minActivity(row: 0) - ws.ru[0]) + ws.activity.minFiniteLow[0]
            if abs(distance) <= allowed.rounding && ws.forcingReach(row: 0, atMinimum: true) <= allowed.range { count.withinBoth += 1 }
        }
        return count
    }

    /// Defect (red before the repair), healthy rows refused. Of the 2,000 rows of the review with
    /// coefficients of 1e3 to 1e6 none is refused (101 were), and in no family is a row refused
    /// that σ and ρ let through. The others lost 124 of 2,000 (large, beside a fixed column), 490 and
    /// 458 (the same rows with their bound in a column) and 3 and 26 (coefficients of 1e-6 to 1e8).
    @Test func everyRowThatIsForcingAsWrittenIsTakenWithinTheMeasures() {
        #expect(Self.refused(Self.decimalRows(3...6, fixed: 0)) == (0, 0))
        #expect(Self.refused(Self.decimalRows(3...6, fixed: 1)) == (5, 0))
        #expect(Self.refused(Self.decimalRows(3...6, fixed: 0, cancelling: true)) == (0, 0))
        #expect(Self.refused(Self.decimalRows(3...6, fixed: 1, cancelling: true)) == (1, 0))
        #expect(Self.refused(Self.decimalRows(-1...1, fixed: 0)) == (0, 0))
        #expect(Self.refused(Self.decimalRows(-3...3, fixed: 0)).withinBoth == 0)
        #expect(Self.refused(Self.decimalRows(-6...6, fixed: 0)).withinBoth == 0)
        #expect(Self.refused(Self.decimalRows(-6...6, fixed: 0, cancelling: true)).withinBoth == 0)
    }

    /// Defect (red before the repair), healthy rows refused. The same rows written as equations: the
    /// point that is forced has to hold the bound from both sides, and with terms of 1e9 and more it
    /// misses it by more than the plain tolerance, for the rounding of the row's own numbers (at most
    /// one unit in the last place of its terms). 40 of the first 2,000 were refused for that.
    @Test func everyEquationThatIsForcingAsWrittenIsTakenWithinTheMeasures() {
        for (exponents, fixed) in [(3...6, 0), (3...6, 1), (-1...1, 0), (-3...3, 0), (-6...6, 0)] {
            let refused = Self.refused(Self.decimalRows(exponents, fixed: fixed), asEquations: true)
            print("PRE-08 repair, equations \(exponents), \(fixed) fixed: refused \(refused.all), \(refused.withinBoth) within the measures")
            #expect(refused.withinBoth == 0, "\(exponents), \(fixed) fixed: \(refused)")
        }
        // A point that misses the other side by more than rounding is not taken, whatever the terms:
        // `6.04e6·x + 99.6e6·y` between 7890680000 + 1e-4 and the same bound, 105 units in its last place.
        let apart = denseLP(
            rows: [[6_040_000, 99_600_000]], rl: [7_890_680_000.0001], ru: [7_890_680_000.0001], c: [0, 0], xl: [68, 75.1], xu: [69, 82.1])
        #expect(Self.side(apart) == nil)
    }

    /// Healthy. A row whose bound was summed in doubles from its own terms is forcing at any length,
    /// beside a row that makes 1e9 times as much of every column: 200 rows of each length. The sum can be
    /// off by a unit in the last place for each term; here its slack is at most 1 such unit with 2 terms,
    /// 2.4 with 20 and 6.6 with 300.
    @Test(arguments: [2, 5, 20, 100, 300])
    func aRowWhoseBoundWasSummedInDoublesIsForcing(_ length: Int) {
        var rng = SeededGenerator(seed: UInt64(length))
        var taken = 0, withSlack = 0, largest = 0.0
        for _ in 0..<200 {
            let a = (0..<length).map { _ in Double(Int.random(in: 101...999, using: &rng)) / 100 }
            let xl = (0..<length).map { _ in Double(Int.random(in: 101...999, using: &rng)) / 100 }
            let sum = zip(a, xl).reduce(0) { $0 + $1.0 * $1.1 }
            let lp = denseLP(
                rows: [a + [0], a.map { _ in 1e9 } + [-1]], rl: [-inf, 1e9 * xl.reduce(0, +)], ru: [sum, inf],
                c: a.map { _ in 0 } + [1], xl: xl + [0], xu: xl.map { $0 + 1 } + [100])
            if Self.side(lp) == .upper { taken += 1 }
            let ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.forcingRows]))
            let slack = -((ws.minActivity(row: 0) - sum) + ws.activity.minFiniteLow[0]) / sum.ulp
            if slack > 0 { withSlack += 1 }
            largest = Swift.max(largest, slack)
        }
        print("PRE-08 repair, summed bounds: \(length) terms, \(withSlack) of 200 with slack, at most \(largest) units in the last place")
        #expect(taken == 200)
    }

    /// Healthy for the measures: the wider first test takes no row that σ or ρ refuses. The row of
    /// the finding sums to 1.07e9, where P1's tolerance is 107, σ = 1.07e-3 and ρ = 8.7e-3.
    @Test func aRowThatIsNotForcingByMoreThanTheMeasuresIsNotTaken() {
        for (moved, expected) in [
            (200.0, nil), (1, nil), (1e-2, nil), (2e-3, nil), (5e-4, .upper), (0, .upper), (-5e-4, .upper), (-2e-3, nil),
            (-1, nil), (-200, nil),
        ] as [(Double, PresolveWorkspace.RowSide?)] {
            let upper = denseLP(
                rows: [[-87_300_000, -25_700_000]], rl: [-inf], ru: [-1_071_690_000 + moved], c: [0, 0], xl: [-2, 33.7], xu: [0, 41.7])
            #expect(Self.side(upper) == expected, "moved by \(moved)")
            let lower = denseLP(
                rows: [[87_300_000, 25_700_000]], rl: [1_071_690_000 - moved], ru: [inf], c: [0, 0], xl: [-2, 33.7], xu: [0, 41.7])
            let mirrored: PresolveWorkspace.RowSide? = expected == nil ? nil : .lower
            #expect(Self.side(lower) == mirrored, "moved by \(moved)")
        }
        // Terms that cancel, within the first test for a range of 2e9 and not within σ = 4e-3.
        let cancels = denseLP(rows: [[1e6, -1e6]], rl: [-inf], ru: [1], c: [0, 0], xl: [2000, 1000], xu: [3000, 2000])
        #expect(Self.side(cancels) == nil)
    }

    // MARK: Families

    /// A problem whose first row is forcing within a slack its numbers state, a second row that
    /// makes up to 9e13 times as much of it, up to two columns beside, and a point that holds
    /// both and uses nine tenths of the slack; `terms`, the magnitude of what the forced columns have
    /// in the second row. `nil` where rounding spoils one of these.
    private static func stated(_ rng: inout SeededGenerator) -> (lp: CompiledLP, point: [Double], terms: Double)? {
        let active = rng.integer(in: 2...4)
        let rest = rng.integer(in: 0...2)
        let n = active + rest
        var a = [Double](repeating: 0, count: n), beside = a, c = a, xl = a, xu = a, point = a
        var least = 0.0, smallest = Double.infinity
        for j in 0..<active {
            let size = [1.0, 2, 5][rng.integer(in: 0...2)]
            let end = j == 0 ? 1000 : [0, 0, 1, 0.5][rng.integer(in: 0...3)]
            let negative = rng.chance(0.5)
            a[j] = negative ? -size : size
            (xl[j], xu[j]) = negative ? (-end - 1, -end) : (end, end + 1)
            point[j] = negative ? -end : end
            least += size * end
            smallest = Swift.min(smallest, size * Swift.max(1, end))
        }
        let ru = least + 1e-10 * smallest * rng.uniform(in: 0.3...0.95)
        let slack = ru - least
        guard slack <= 0.99e-10 * smallest else { return nil }
        let used = 0.9 * slack / abs(a[1])
        point[1] += a[1] > 0 ? used : -used
        let multiplier = Double(rng.integer(in: 1...9)) * [1, 10, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13][rng.integer(in: 0...13)]
        beside[1] = a[1] > 0 ? multiplier : -multiplier
        if rng.chance(0.3) { beside[0] = rng.chance(0.5) ? 1 : -1 }
        let terms = 1000 * abs(beside[0]) + multiplier * abs(a[1] > 0 ? xl[1] : xu[1])
        for j in active..<n {
            beside[j] = [1e-4, 1e-2, 1, 50, 1000][rng.integer(in: 0...4)] * (rng.chance(0.5) ? 1 : -1)
            xu[j] = [1e-3, 1, 100][rng.integer(in: 0...2)]
            c[j] = [0.0, 1, -1][rng.integer(in: 0...2)]
            let best = beside[j] > 0 ? xu[j] : 0
            point[j] = rng.chance(0.5) ? best : xu[j] * rng.uniform()
        }
        if rng.chance(0.2) { c[1] = a[1] > 0 ? -multiplier : multiplier }
        let gain = multiplier * abs(point[1] - (a[1] > 0 ? xl[1] : xu[1]))
        let activity = zip(beside, point).reduce(0) { $0 + $1.0 * $1.1 }
        let lp = denseLP(rows: [a, beside], rl: [-inf, activity - 0.1 * gain], ru: [ru, inf], c: c, xl: xl, xu: xu)
        return lp.maxViolation(at: point) == (0, 0) && gain > 0 ? (lp, point, terms) : nil
    }

    /// Defect (red before the repair). 3,000 such problems. The second row loses in each of them, and the
    /// rule takes the first in none (it took it in all). None is called infeasible (542 were). None solved
    /// by the presolve is worse than the point beyond 1e-6 of the objective or misses a row by more than
    /// 1e-6 and eight units in the last place of its terms (136 were or did; a row that becomes the end
    /// of a column is rounded: 6 units at the most).
    @Test func noProblemLosesItsPointToARowWithSlack() {
        var rng = SeededGenerator(seed: 20_261_224)
        var problems = 0, taken = 0, infeasible = 0, worse = 0
        while problems < 3000 {
            guard let (lp, point, terms) = Self.stated(&rng) else { continue }
            problems += 1
            let pre = Presolve.run(lp)
            let known = lp.internalObjective(at: point)
            if Self.isInfeasible(pre) { infeasible += 1 }
            if pre.outcome == .solved {
                let x = pre.expandPrimal([])
                let miss = lp.maxViolation(at: x)
                let missesARow = miss.rows > Swift.max(1e-6, 8 * terms.ulp)
                let isWorse = lp.internalObjective(at: x) > known + 1e-6 * Swift.max(1, abs(known))
                if missesARow || isWorse || miss.bounds > 1e-6 { worse += 1 }
            }
            if Presolve.run(lp, options: .init(rules: [.forcingRows])).statistics.fired(.forcingRows) > 0 { taken += 1 }
        }
        print("PRE-08 repair, stated slack: \(problems) problems, taken \(taken), infeasible \(infeasible), worse \(worse)")
        #expect(infeasible == 0 && worse == 0 && taken == 0, "infeasible \(infeasible), worse \(worse), taken \(taken) of \(problems)")
    }

    /// Defect (red before the repair). 1,000 chains of one to eight rows behind a row whose slack the
    /// numbers state, which make 1 to 80 of the slack between them, each link its random part of the
    /// 1e10 to 1e13 that this takes: the presolve solves none of them at less than 0.999 of the
    /// optimum, and calls none infeasible that asks for half of it.
    @Test func noChainOfRowsLosesWhatItMakesOfTheSlack() {
        var rng = SeededGenerator(seed: 20_261_225)
        var lost = 0, infeasible = 0
        for _ in 0..<1000 {
            let length = rng.integer(in: 1...8)
            let end = Double(rng.integer(in: 1...999))
            let ru = end + rng.uniform(in: 0.05...0.95) * 1e-10
            let best = rng.uniform(in: 1...80)
            let parts = (0..<length).map { _ in rng.uniform(in: 0.05...1) }
            let multipliers = parts.map { pow(best / (ru - end), $0 / parts.reduce(0, +)) }
            let n = 2 + length
            var rows = [[Double](repeating: 0, count: n)]
            (rows[0][0], rows[0][1]) = (1, 1)
            for (link, multiplier) in multipliers.enumerated() {
                var row = [Double](repeating: 0, count: n)
                (row[1 + link], row[2 + link]) = (multiplier, -1)
                rows.append(row)
            }
            var (c, xl, xu) = ([Double](repeating: 0, count: n), [Double](repeating: 0, count: n), [Double](repeating: 100, count: n))
            (xl[0], xu[0], xu[1], c[n - 1]) = (end, end + 1000, 1, -1)
            let rl = [-inf] + [Double](repeating: 0, count: length), upper = [ru] + [Double](repeating: inf, count: length)
            let pays = denseLP(rows: rows, rl: rl, ru: upper, c: c, xl: xl, xu: xu)
            let pre = Presolve.run(pays)
            if pre.outcome == .solved && pays.internalObjective(at: pre.expandPrimal([])) > -0.999 * best { lost += 1 }
            xl[n - 1] = best / 2
            if Self.isInfeasible(pre) || Self.isInfeasible(Presolve.run(denseLP(rows: rows, rl: rl, ru: upper, c: c, xl: xl, xu: xu))) {
                infeasible += 1
            }
        }
        #expect(lost == 0 && infeasible == 0, "lost \(lost), infeasible \(infeasible) of 1000")
    }

    /// Rows forcing as written beside two rows that keep a column of their own, all three tight at
    /// the point that is written, coefficients from the same range: how many are left alone.
    private static func leftAlone(_ exponents: ClosedRange<Int>, keeping: Int) -> (taken: Int, leftAlone: Int) {
        var rng = SeededGenerator(seed: 99)
        func decimal(_ digits: ClosedRange<Int>, _ exponents: ClosedRange<Int>, signed: Bool) -> Decimal {
            let text = "\(signed && Bool.random(using: &rng) ? "-" : "")\(Int.random(in: digits, using: &rng))e\(Int.random(in: exponents, using: &rng))"
            return Decimal(string: text)!
        }
        var count = (taken: 0, leftAlone: 0)
        for lp in decimalRows(exponents, fixed: 0) {
            let n = lp.n
            let first = (0..<n).map { lp.a.values[lp.a.colStart[$0]] }
            // The bound each column is forced to, as the decimal it is.
            let ends = (0..<n).map { Decimal(string: "\(first[$0] > 0 ? lp.xl[$0] : lp.xu[$0])")! }
            var rows = [first + [Double](repeating: 0, count: 2 * keeping)]
            var (rl, ru, xl, xu) = (lp.rl, lp.ru, lp.xl, lp.xu)
            for k in 0..<2 {
                var row = [Double](repeating: 0, count: n + 2 * keeping), at = Decimal(0)
                for j in 0..<n where Int.random(in: 0...9, using: &rng) < 7 {
                    let entry = decimal(1...999, exponents, signed: true)
                    row[j] = Double("\(entry)")!
                    at += entry * ends[j]
                }
                for own in 0..<keeping {
                    let entry = decimal(1...999, exponents, signed: true), stands = decimal(1...999, -1 ... -1, signed: false)
                    row[n + k * keeping + own] = Double("\(entry)")!
                    at += entry * stands
                    xl.append(Double("\(stands)")! - Double(Int.random(in: 0...20, using: &rng)))
                    xu.append(Double("\(stands)")! + Double(Int.random(in: 0...20, using: &rng)))
                }
                rows.append(row)
                let below = Bool.random(using: &rng)
                rl.append(below ? Double("\(at)")! : -inf)
                ru.append(below ? inf : Double("\(at)")!)
            }
            guard side(lp) == .upper else { continue }
            count.taken += 1
            if side(denseLP(rows: rows, rl: rl, ru: ru, c: xl.map { _ in 0 }, xl: xl, xu: xu)) == nil { count.leftAlone += 1 }
        }
        return count
    }

    /// Healthy. Rows that are forcing as written are all taken, whatever the rows beside them make of
    /// their rounding: rows whose columns are all fixed, and rows that keep a column or two of their own
    /// and are tight at the point that is written. (A tolerance on what those rows lose left 5, 133,
    /// 130 and 192 of the second kind to the engine, and nine planted problems lost their optimum so:
    /// `ForcingRowSlackSolveTests` in ZTronLPSimplexTests.)
    @Test(arguments: [0, 1, 2])
    func rowsForcingAsWrittenAreAllTakenBesideOthers(keeping: Int) {
        for (exponents, taken) in [(-1...1, 2000), (-3...3, 1738), (-6...6, 1070), (3...6, 2000)] {
            #expect(Self.leftAlone(exponents, keeping: keeping) == (taken, 0), "\(exponents)")
        }
    }

    /// Healthy. The planted family of PRE-08.5 and the netlib files: every row that was taken is
    /// taken, 359 of the family (98 met exactly, 138 missed within rounding, 123 with slack), 22 of
    /// beaconfd (all exactly) and none of the other files.
    @Test func thePlantedFamilyAndNetlibLoseNoForcingRow() throws {
        var instances = 0, seed: UInt64 = 0, fired = (alone: 0, all: 0)
        while instances < 100 {
            defer { seed += 1 }
            let base = PRE14MeasureTests.plantingBase(seed)
            let onABound = (0..<base.lp.n).filter {
                base.lp.xl[$0] < base.lp.xu[$0] && (base.primal[$0] == base.lp.xl[$0] || base.primal[$0] == base.lp.xu[$0])
            }.count
            guard onABound >= 4 else { continue }
            instances += 1
            let lp = InstanceGenerator.planted(base, rows: Swift.min(6, onABound / 4), seed: seed, kinds: [.forcing]).lp
            fired.alone += Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.v01.union(.forcingRows))).statistics.fired(.forcingRows)
            fired.all += Presolve.run(lp).statistics.fired(.forcingRows)
        }
        #expect(fired == (359, 359))
        for name in NetlibFixtures.names {
            let count = Presolve.run(try NetlibFixtures.load(name)).statistics.fired(.forcingRows)
            #expect(count == (name == "beaconfd" ? 22 : 0), "\(name): \(count)")
        }
    }
}
