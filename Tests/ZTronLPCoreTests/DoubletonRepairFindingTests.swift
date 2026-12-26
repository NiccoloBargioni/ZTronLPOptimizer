// Found while §13.17 item 76 was repaired, and not part of it: bare failing tests, no repair.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite struct DoubletonRepairFindingTests {
    /// The chain `x_i − 10·x_{i+1} = d_i`, i = 0..20, of the review of MPR-03 (`p6Chain(67)` of
    /// its probe), with boxes from [0, 1.0e8] down to [0, 7], one more row and two more
    /// columns: minimize x_0 − y − 0.3·z.
    static func chain() -> CompiledLP {
        let shifts = [
            -455_931_291.8144531, -41_448_299.255859375, -7_536_054.41015625, -15_072_108.8203125, -1_370_191.7109375,
            -249_125.765625, -498_251.53125, -45_295.59375, -90_591.1875, -90_591.1875, -90_591.1875, -90_591.1875,
            -90_591.1875, -8_235.5625, -1_497.375, -2_994.75, -2_994.75, -2_994.75, -272.25, -49.5, -9,
        ]
        let t = shifts.count
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<t {
            entries.append((i, i, 1))
            entries.append((i, i + 1, -10))
        }
        entries += [(t, t, 1), (t, t + 1, 2), (t, t + 2, 0.7)]
        var c = [Double](repeating: 0, count: t + 3)
        (c[0], c[t + 1], c[t + 2]) = (1, -1, -0.3)
        let upper: [Double] = [
            101_318_068, 101_318_068, 18_421_470, 3_349_361, 3_349_361, 608_978, 110_726, 110_726, 20_135, 20_135, 20_135,
            20_135, 20_135, 20_135, 3_664, 669, 669, 669, 669, 124, 25, 7, 10, 10,
        ]
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: t + 1, cols: t + 3, entries), c: c, c0: 0, sense: .minimize,
            xl: [Double](repeating: 0, count: t + 3), xu: upper, rl: shifts + [-inf], ru: shifts + [7.1],
            integerColumns: [Int32(t + 1)], names: nil)
    }

    /// High (behind `presolve: .reduce`): without the doubleton equations, too, a chain loses
    /// its optimum. Bound tightening (M1) carries x_0's box down the chain until the last
    /// boxes are 1e-9 wide and less; the rows between them are then redundant to the
    /// tolerance (P2) and leave, the columns go to an end of their boxes (P4), and the free
    /// column singletons (P6) climb the chain from there: x_0 is `10^15` times what x_15 is
    /// off by. The optimum of the model is −2.47 (the point below holds it exactly but for
    /// 7.5e-9 in one row); the reduced problem answers 175.06.
    ///
    /// The same growth as item 76 (a), through two older rules: P2 judges a row by the
    /// feasibility tolerance whatever stands behind its columns, and P6 has no memory of
    /// what its columns stand for.
    ///
    /// Repaired 2026-12-23. Neither P2 nor P4 was the cause (with either one off the optimum is
    /// lost still): M1 wrote the ends of x_1 to x_16 up to half a unit in the last place too
    /// far in, and P6 handed them back through the rows they came from, 10^16 times as much.
    /// M1 writes no end further in than its row gives it now (`outwardEnd`; `OutwardEndsTests`).
    @Test func aChainOfFreeColumnSingletonsKeepsTheOptimum() throws {
        let lp = Self.chain()
        let known: [Double] = [
            0, 45_593_129.181445315, 8_704_142.843730468, 1_624_019.7253886717, 1_669_612.8545701173, 303_980.4565507617,
            55_310.62221757617, 55_356.21534675761, 10_065.18090967576, 10_065.636840967576, 10_065.682434096758,
            10_065.686993409676, 10_065.687449340967, 10_065.687494934096, 1_830.1249994934096, 332.749999949341,
            332.7499999949341, 332.7499999994934, 332.74999999994935, 60.49999999999493, 10.999999999999492,
            1.9999999999999492, 2, 1.5714285714286436,
        ]
        let violation = lp.maxViolation(at: known)
        try #require(violation.bounds == 0 && violation.rows <= 1e-8)
        let pre = Presolve.run(
            lp, mode: .reduceMILP, options: .init(rules: Presolve.Options.Rules.milp.subtracting(.doubletonEquations)))
        guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else {
            Issue.record("the reduced problem has no optimum: \(pre.outcome)")
            return
        }
        let back = pre.expandPrimal(point)
        #expect(
            lp.internalObjective(at: back) <= lp.internalObjective(at: known) + 1e-6,
            "\(lp.internalObjective(at: back)) for \(lp.internalObjective(at: known)); \(pre.statistics.fired(.redundantRows)) redundant rows, \(pre.statistics.fired(.freeColumnSingletons)) free singletons")
    }

    /// High (the rule behind an option, `.reduce` or named in `.full`): a model with a point
    /// is called infeasible. The bound x6 ≥ −4.926 gives x2 ≤ −0.57016 (row 2), and that
    /// gives x0 ≥ 6669.384802 through row 1, where x2 = −0.57 − 2.4e-8·x0: what was a
    /// distance of 4.6e-13 for x2 is one of 1.9e-5 for x0. Then the singleton row 4 says
    /// x0 ≤ 6669.384783, and rule 2 judges the two by the 1e-7 of x0. In the units of the
    /// column that bound came from they agree.
    ///
    /// The model has no exact point (its rows were made around one and rounded to doubles),
    /// but one within 1e-14 in every row and bound, below; the default rules and HiGHS, with
    /// presolve and without, answer 6643.6357690508. 6 of 1,600 such models, with ratios up
    /// to 1e3 to 1e6 (HiGHS with presolve calls 3 of the 6 infeasible as well, and not this).
    ///
    /// Repaired 2026-12-23: an end is moved out by what its row is known to, and a verdict
    /// that rests on numbers the presolve computed is checked against the model's own
    /// (`PresolveVerdict.swift`; `HandedOnEndsTests`).
    @Test func aBoundHandedOnBehindASmallRatioDoesNotMakeAModelInfeasible() throws {
        let lp = denseLP(
            rows: [
                [1, 0, 0, 0, 0, -9315.83, 0], [0, 0, 4471.7, 0, 0, 1, 0], [0, 0, 1, 0, 0, 0, 2302.34],
                [0, 0, 0, 0, 0, 4.2, 0], [2.9, 0, 4.9, 0, 0, 0, 2.2], [-1.3, 0, 0, 1.7, 2.3, 0, 0],
                [-0.2, 1, 3.2, -3.1, -1, 0, 0], [0, 0, -3.2, -3.6, 0, -2.7, 0], [0, 4, 2.8, 0, 0, 0, 0],
            ],
            rl: [-45298.712, -2544.006, -11341.897, -inf, 19327.441587369136, -inf, -inf, -inf, -11.885143774996664],
            ru: [
                -45298.712, -2544.006, -11341.897, 25.573116095176406, 19327.584886149478, -8664.66246743149,
                -1338.400771428873, -13.78837466747292, -9.288447999998054,
            ],
            c: [1, 1.7, 1.4, -2, 1.5, 1.4, 4.5],
            xl: [
                6668.156435554408, -2.855439699561114, -3686.6920561911124, 0.73, 0.06991289474333384, 4.786710418672241,
                -4.926,
            ],
            xu: [
                6672.863067488041, -0.3359741450879221, 7425.815782623416, 4.556566002667346, 4.488142709554257,
                7.982286447236552, -2.558351268508234,
            ])
        let known = [
            6669.384782810163, -2.5721739437496547, -0.570159999999305, 3.162912096361026, 0.06991289474332384,
            5.578471996892404, -4.926,
        ]
        let violation = lp.maxViolation(at: known)
        try #require(violation.bounds <= 1e-13 && violation.rows <= 1e-11, "\(violation)")
        let rules = Presolve.Options.Rules.all
        if case .infeasible(let reason) = Presolve.run(lp, options: .init(rules: rules)).outcome {
            Issue.record("the default rules: \(reason)")
        }
        let outcome = Presolve.run(lp, options: .init(rules: rules.union(.doubletonEquations))).outcome
        if case .infeasible(let reason) = outcome { Issue.record("with the rule: \(reason)") }
    }
}
