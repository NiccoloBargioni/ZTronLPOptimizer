import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

// The switch of specification §13.17 item 42 (the owner, 2026-12-20: "Build the switch"):
// `Presolve.Options.boundTighteningTolerance`, how rule M1 (bound tightening by activity,
// §7.3) reads the feasibility tolerance. `.column`, the default, is the reading of HiGHS:
// the bound is the quotient, the tolerance is in the column's units. `.row` is the reading
// of the search's incumbent rule: a bound is taken only where no point that rule admits
// lies outside it (the bounds of `LinearPropagator`). The tests hold each reading to what it
// does on the models where the two part, for the measurement that decides between them.

@Suite("Presolve: bound tightening by activity (M1), the switch of its tolerance")
struct BoundTighteningToleranceSwitchTests {
    typealias Rules = Presolve.Options.Rules
    typealias Reading = Presolve.Options.BoundTighteningTolerance

    static func run(_ lp: CompiledLP, _ reading: Reading, mode: Presolve.Mode = .boundsOnly, rules: Rules = .all) -> Presolve {
        Presolve.run(lp, mode: mode, options: .init(rules: rules, boundTighteningTolerance: reading))
    }

    static func isInfeasible(_ pre: Presolve) -> Bool {
        if case .infeasible = pre.outcome { return true }
        return false
    }

    // MARK: - The default

    /// The default is the column's reading: a run that names nothing is the run that names it.
    @Test func theDefaultIsTheColumnsReading() {
        #expect(Presolve.Options().boundTighteningTolerance == .column)
        #expect(Presolve.Options(rules: .all).boundTighteningTolerance == .column)
        #expect(Reading.allCases == [.column, .row])
        for seed in 0..<UInt64(10) {
            let lp = PresolveMILPTests.tighteningInstance(seed)
            let byDefault = Presolve.run(lp, mode: .boundsOnly)
            let named = Self.run(lp, .column)
            #expect(byDefault.outcome == named.outcome && byDefault.reduced == named.reduced, "seed \(seed)")
            #expect(byDefault.statistics == named.statistics, "seed \(seed)")
        }
    }

    // MARK: - Where the two readings part

    /// Behind a coefficient below 1 (`BoundTighteningSmallCoefficientFindingTests`):
    /// `0.05·x + y ≤ 0.05 − 2e-8`, x binary, y in [0, 1]. The point (1, 0) misses the row by
    /// 2e-8, which the search admits. The quotient is 1 − 4e-7: the column's reading rounds
    /// it to 0 and cuts the point off, the row's reading keeps x ≤ 1.
    @Test func behindASmallCoefficientTheRowsReadingKeepsThePointTheSearchAdmits() {
        let lp = denseLP(rows: [[0.05, 1]], rl: [-inf], ru: [0.05 - 2e-8], c: [-1, 0], xl: [0, 0], xu: [1, 1], integer: [0])
        #expect(lp.maxViolation(at: [1, 0]).rows <= Tolerances.default.primalFeasibility)
        let column = Self.run(lp, .column)
        #expect(column.outcome == .reduced && column.reduced.xu[0] == 0, "the column's reading: x ≤ \(column.reduced.xu[0])")
        let row = Self.run(lp, .row)
        #expect(row.outcome == .reduced && row.reduced.xu[0] == 1, "the row's reading: x ≤ \(row.reduced.xu[0])")
    }

    /// At a large magnitude (`BoundTighteningLargeMagnitudeFindingTests`, the review's
    /// finding 2): a pure-integer model whose only integer point misses an equality row by
    /// 4.997e-5, less than one unit in the last place of the row's side and far less than
    /// the rounding the incumbent rule allows on a row of that size. The column's reading
    /// ends the run as infeasible; the row's reading does not.
    @Test func atALargeMagnitudeTheRowsReadingDoesNotRefuseTheModel() {
        let lp = Self.largeMagnitudeModel
        #expect(Self.isInfeasible(Self.run(lp, .column)), "the column's reading: \(Self.run(lp, .column).outcome)")
        let row = Self.run(lp, .row)
        #expect(row.outcome == .reduced, "the row's reading: \(row.outcome)")
        let without = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Rules.all.subtracting(.boundTightening)))
        #expect(without.outcome == .reduced)
    }

    /// The twin of the test above since 2026-12-23. That test's first line asks the column's
    /// reading to end the run as infeasible; the verdict rests on ends that M1 computed, the
    /// rows as given do not prove it, and the problem is now handed on as it was given
    /// (`Presolve.verdict`). By enumeration of the 576 integer points, three miss no row by
    /// more than 4.997e-5; the best of them, below, is in the box either reading leaves (the
    /// other two need not be: a rule may fix x_0 at its cheaper end). HiGHS 1.16.1 answers
    /// that point, −5037771691.1579, without presolve and "Infeasible" with it.
    @Test func atALargeMagnitudeNoReadingRefusesTheModel() {
        let lp = Self.largeMagnitudeModel
        let best = [-763988904.0, 23222525, 632436088, 944573177, 312869682, 919228758]
        for reading in Reading.allCases {
            let pre = Self.run(lp, reading)
            #expect(pre.outcome == .reduced, "\(reading): \(pre.outcome)")
            guard pre.outcome == .reduced, pre.reduced.n == 6 else { continue }
            #expect(
                (0..<6).allSatisfy { pre.reduced.xl[$0] <= best[$0] && best[$0] <= pre.reduced.xu[$0] },
                "\(reading): \(best) is outside \(pre.reduced.xl) to \(pre.reduced.xu)")
        }
    }

    /// The model of `ZTronLPBranchAndBoundTests/BoundTighteningLargeMagnitudeFindingTests`.
    static let largeMagnitudeModel = CompiledLP(
        a: SparseCSC.fromTriplets(rows: 4, cols: 6, [
            (0, 2, 1.0), (0, 4, 94.0172558096537),
            (1, 0, -124.79486756652064), (1, 1, 1.0), (1, 2, -1.0), (1, 3, -1.0), (1, 4, -755.4905291702977),
            (1, 5, -58.587405869703105),
            (2, 1, -27.043057153156873), (2, 2, -3.2554853136968664), (2, 3, -198.9480354877345),
            (2, 4, -508.0928062602682), (2, 5, 1.0),
            (3, 5, -16.77154089606334),
        ]),
        c: [-1.1974401329229822, -0.8948864533180769, 2.3775587739500628, -4.025073518133183, -0.9854343176922882,
            -3.617365189719388],
        xl: [-763988906.0, 23222524.0, 632436088.0, 944573177.0, 312869679.0, 919228756.0],
        xu: [-763988904.0, 23222525.0, 632436091.0, 944573178.0, 312869682.0, 919228758.0],
        rl: [-inf, -inf, -348655478368.8474, -15416882707.63451],
        ru: [41090768101.418625, -127847318242.17401, -348655478368.8474, -15416882707.63451],
        integerColumns: [0, 1, 2, 3, 4, 5])

    // MARK: - The row's reading is still a tightening

    /// `2x + y ≤ 1` with x binary: x ≤ ½ rounds to x ≤ 0 in either reading (the row's
    /// allowance, about 1e-7, is far from the half unit). A continuous column keeps its
    /// bounds in the row's reading: `x + y ≤ 1` over [0, 10]² stays as it is, where the
    /// column's reading writes the quotient, 1. And an integer column has what the
    /// continuous ones give it: in `x − y ≤ 0.5`, `y + z ≤ 1` with x integer in [0, 5] and
    /// y, z in [0, 10], y ≤ 1 is not written and x ≤ 1 is.
    @Test func theRowsReadingTightens() {
        let binary = denseLP(rows: [[2, 1]], rl: [-inf], ru: [1], c: [-1, 0], xl: [0, 0], xu: [1, 1], integer: [0])
        let pre = Self.run(binary, .row)
        #expect(pre.outcome == .reduced && pre.reduced.xu[0] == 0, "x ≤ \(pre.reduced.xu[0])")
        #expect(pre.statistics.fired(.boundTightening) >= 1 && pre.statistics.boundsTightened >= 1)
        #expect(pre.reduced.n == 2 && pre.reduced.m == 1 && pre.isIdentityMapping)

        let continuous = denseLP(rows: [[1, 1]], rl: [-inf], ru: [1], c: [-1, -1], xl: [0, 0], xu: [10, 10])
        let kept = Self.run(continuous, .row)
        #expect(kept.outcome == .reduced && kept.reduced.xl == [0, 0] && kept.reduced.xu == [10, 10])
        #expect(kept.statistics.fired(.boundTightening) == 0)
        // The column's reading has the quotient itself.
        #expect(Self.run(continuous, .column).reduced.xu == [1, 1])

        let chain = denseLP(
            rows: [[1, -1, 0], [0, 1, 1]], rl: [-inf, -inf], ru: [0.5, 1], c: [-1, 0, 0], xl: [0, 0, 0], xu: [5, 10, 10],
            integer: [0])
        // M1's bounds, so without P4: since PRE-22.5 it fixes through the bounds in this mode
        // (M2 of §7.3) and takes z, which has no cost and which no row keeps from falling,
        // to 0; the default run is the second one.
        let through = Self.run(chain, .row, rules: Rules.all.subtracting(.dominatedColumns))
        #expect(through.outcome == .reduced)
        #expect(through.reduced.xu == [1, 10, 10], "x ≤ \(through.reduced.xu[0]), y ≤ \(through.reduced.xu[1])")
        let byDefault = Self.run(chain, .row)
        #expect(byDefault.outcome == .reduced)
        #expect(byDefault.reduced.xu == [1, 10, 0], "x ≤ \(byDefault.reduced.xu[0]), y ≤ \(byDefault.reduced.xu[1])")
    }

    /// The row's reading keeps every integer point, as the column's does
    /// (`PresolveMILPTests.tighteningKeepsEveryIntegerPoint`): on the same instances the list
    /// of feasible points of the reduced model, by enumeration, is that of the model as
    /// given. And it finds something: the firings are printed beside the column's.
    ///
    /// (Brought up to date in PRE-22.5, 2026-12-20: the runs are without `.dominatedColumns`.
    /// Since then P4 fixes through the bounds in this mode, M2 of §7.3, and a dominated
    /// column fixed so keeps the optimum and not every point: `fix_lower_drops_points` in
    /// `verification/lean/BoundRulesAsBounds.lean`. P2 and P3 keep every point and stay in.)
    @Test func theRowsReadingKeepsEveryIntegerPoint() {
        let rules = Rules.all.subtracting(.dominatedColumns)
        var failed = 0, total = 0
        var fired: [Reading: Int] = [.column: 0, .row: 0]
        var tightened: [Reading: Int] = [.column: 0, .row: 0]
        for seed in 0..<UInt64(PresolveMILPTests.tighteningCount) {
            let lp = PresolveMILPTests.tighteningInstance(seed)
            let column = Self.run(lp, .column, rules: rules)
            if column.statistics.fired(.boundTightening) > 0 { fired[.column]! += 1 }
            tightened[.column]! += column.statistics.boundsTightened
            let pre = Self.run(lp, .row, rules: rules)
            if pre.statistics.fired(.boundTightening) > 0 { fired[.row]! += 1 }
            tightened[.row]! += pre.statistics.boundsTightened
            guard pre.outcome == .reduced, let before = IntegerEnumeration.feasiblePoints(of: lp),
                let after = IntegerEnumeration.feasiblePoints(of: pre.reduced)
            else {
                Issue.record("seed \(seed): outcome \(pre.outcome), or no list")
                failed += 1
                continue
            }
            if after != before {
                Issue.record("seed \(seed): \(before.count) points before, \(after.count) after")
                failed += 1
            }
            total += before.count
        }
        print(
            "M1 switch theRowsReadingKeepsEveryIntegerPoint: \(PresolveMILPTests.tighteningCount) instances, \(failed) failed,",
            "\(total) points; M1 fired on \(fired[.column]!) instances (column) and \(fired[.row]!) (row),",
            "bounds tightened \(tightened[.column]!) (column) and \(tightened[.row]!) (row)")
        #expect(failed == 0)
        #expect(2 * fired[.row]! > PresolveMILPTests.tighteningCount, "the row's reading fired on \(fired[.row]!)")
    }

    // MARK: - Crossings

    /// Beyond the tolerance a crossing is infeasible in either reading: `1000·z + f ≥ 1001.001`
    /// with f fixed at 1 and z ≤ 1 asks for z ≥ 1.000001.
    @Test(arguments: Reading.allCases)
    func aCrossingBeyondTheToleranceIsInfeasible(_ reading: Reading) {
        let lp = BoundTighteningRepairTests.fixedNeighbour(1000, rl: 1001.001)
        let pre = Self.run(lp, reading)
        #expect(Self.isInfeasible(pre), "\(reading): \(pre.outcome)")
    }

    /// Within the tolerance (`1000·z + f ≥ 1001.000001` asks for z ≥ 1.000000001 against
    /// z ≤ 1) the column's reading fixes z at the row's value (the repair of the review's
    /// finding 1). The row's reading leaves the column as it was: a bound that crosses the
    /// column's other bound inside the tolerance is not written, and the search judges the
    /// column as it does without M1.
    @Test func aCrossingWithinTheToleranceIsLeftAloneInTheRowsReading() {
        let lp = BoundTighteningRepairTests.fixedNeighbour(1000, rl: 1001.000001)
        let column = Self.run(lp, .column)
        #expect(column.outcome == .reduced && column.reduced.xl[0] == column.reduced.xu[0] && column.reduced.xl[0] > 1)
        let row = Self.run(lp, .row)
        #expect(row.outcome == .reduced, "\(row.outcome)")
        #expect(row.reduced.xl[0] <= row.reduced.xu[0], "z in [\(row.reduced.xl[0]), \(row.reduced.xu[0])]")
        #expect(row.reduced.xu[0] == 1, "z ≤ \(row.reduced.xu[0])")
    }

    /// A row of one column against a bound (the pick of 2026-12-14) is judged in the row's
    /// reading as without M1, as it is in the column's
    /// (`BoundTighteningRepairTests.aRowOfOneColumnAgainstABoundIsJudgedAsWithoutM1`).
    @Test(arguments: [
        (1000.0, 1000.000001, 1.0), (1.0, 1 + 5e-8, 1.0), (0.7, 7e11, 1e12), (250.0, 250.00001, 1.0),
    ])
    func aRowOfOneColumnAgainstABoundIsJudgedAsWithoutM1(_ model: (a: Double, rl: Double, xu: Double)) {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(0, 0, model.a)]), c: [1],
            xl: [0], xu: [model.xu], rl: [model.rl], ru: [inf])
        let with = Self.run(lp, .row)
        let without = Self.run(lp, .row, rules: Rules.all.subtracting(.boundTightening))
        #expect(with.outcome == without.outcome, "with M1 \(with.outcome), without \(without.outcome)")
        #expect(with.reduced == without.reduced, "with M1 [\(with.reduced.xl[0]), \(with.reduced.xu[0])], without [\(without.reduced.xl[0]), \(without.reduced.xu[0])]")
    }

    // MARK: - Where the switch is not read

    /// M1 does nothing in mode `.full`, so the switch changes nothing there; and without the
    /// rule it changes nothing in mode `.boundsOnly`.
    @Test func theSwitchIsReadByM1Only() {
        for seed in 0..<UInt64(10) {
            let lp = PresolveMILPTests.tighteningInstance(seed)
            let fullColumn = Self.run(lp, .column, mode: .full)
            let fullRow = Self.run(lp, .row, mode: .full)
            #expect(fullColumn.outcome == fullRow.outcome && fullColumn.reduced == fullRow.reduced, "seed \(seed), mode .full")
            let withoutM1 = Rules.all.subtracting(.boundTightening)
            let column = Self.run(lp, .column, rules: withoutM1)
            let row = Self.run(lp, .row, rules: withoutM1)
            #expect(column.outcome == row.outcome && column.reduced == row.reduced, "seed \(seed), without M1")
        }
    }
}
