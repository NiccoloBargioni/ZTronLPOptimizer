// Which point proves a model unbounded, and what the second run of the search for a point minimizes (specification
// v0.2 §9.5; §13.17, item 69; `PointSearch.swift`).
//
// These tests name what the repair added, so they do not compile without it.

import Testing
import ZTronLPCore
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity
private let feasibility = Simplex(.primal).searchTolerances.primalFeasibility

@Suite struct PointReadingTests {
    /// One row over integer columns without bounds, with a continuous column in 0...`rest` where that is given.
    static func row(_ a: [Double], from lower: Double, to upper: Double, rest: Double? = nil) -> CompiledLP {
        let n = a.count + (rest == nil ? 0 : 1)
        return PointSearchModels.dense(
            c: [Double](repeating: 0, count: n), rows: [a + (rest == nil ? [] : [1])], rl: [lower], ru: [upper],
            xl: [Double](repeating: -inf, count: a.count) + (rest == nil ? [] : [0]),
            xu: [Double](repeating: inf, count: a.count) + (rest.map { [$0] } ?? []), integer: Array(a.indices))
    }

    /// Points that the rule for incumbents takes, as it should, and that prove nothing.
    ///
    /// The first is the finding's row, −0.1a + 0.3b + 0.4c = −1.15, which no whole values hold: the nearest are 0.05
    /// off. At b = −7.57e14 and c = 5.6775e14 the rule allows the row 0.5 for its rounding.
    @Test func aPointThatMayMissItsRowProvesNothing() {
        let tenths = [-0.1, 0.30000000000000004, 0.4]
        let cases: [(name: String, lp: CompiledLP, point: [Double])] = [
            ("the finding's row", Self.row(tenths, from: -1.15, to: -1.15), [11, -7.57e14, 5.6775e14]),
            ("the same with a continuous column that cannot help", Self.row(tenths, from: -1.15, to: -1.15, rest: 0.04),
             [11, -7.57e14, 5.6775e14, 0]),
            ("thirds", Self.row([1.0 / 3, -2.0 / 3], from: 1.0 / 6, to: 1.0 / 6), [2e15, 1e15]),
            ("whole numbers beyond 2⁵³", Self.row([3, -3], from: 1, to: 1), [2e15, 2e15]),
            ("rounds by less than half a step, and the multiple is outside", Self.row(tenths, from: -1.11, to: -1.11),
             [11, -2e13, 1.5e13]),
        ]
        for (name, lp, point) in cases {
            #expect(IncumbentRule.takes(point, on: lp, feasibility: feasibility), "the premise, \(name): the rule takes it")
            #expect(!IncumbentRule.canBeRead(point, on: lp, feasibility: feasibility), "\(name)")
        }
    }

    /// The healthy inputs: points that hold their rows, near and far, in every kind of row the reading tells apart. A
    /// reading that refuses one of them costs a right answer.
    @Test func aPointThatHoldsItsRowsIsAProof() {
        let tenths = [-0.1, 0.30000000000000004, 0.4]
        let cases: [(name: String, lp: CompiledLP, point: [Double])] = [
            ("near", Self.row(tenths, from: -1.1, to: -1.1), [11, 0, 0]),
            ("tenths at 10⁹", Self.row(tenths, from: -1.1, to: -1.1), [11, -4e9, 3e9]),
            ("tenths at 10¹³", Self.row(tenths, from: -1.1, to: -1.1), [11, -2e13, 1.5e13]),
            ("a continuous column makes up for the rest", Self.row(tenths, from: -1.15, to: -1.15, rest: 0.1), [12, 0, 0, 0.05]),
            ("the same at 10¹³", Self.row(tenths, from: -1.15, to: -1.15, rest: 0.1), [12, -2e13, 1.5e13, 0.05]),
            ("thirds at 10⁹", Self.row([1.0 / 3, -2.0 / 3], from: 1.0 / 3, to: 1.0 / 3), [2e9 + 1, 1e9]),
            ("whole numbers at 10¹⁵", Self.row([3, -3], from: 0, to: 0), [1e15, 1e15]),
            ("far, and far inside its side", Self.row([0.1], from: -inf, to: 5e14), [1e15]),
            ("no step", Self.row([0.7312345678901, -1.2345678912345], from: -1, to: 1), [0, 0]),
            ("a row without sides", Self.row(tenths, from: -inf, to: inf), [1, 7.57e14, 5.6775e14]),
        ]
        for (name, lp, point) in cases {
            #expect(IncumbentRule.takes(point, on: lp, feasibility: feasibility), "the premise, \(name): the rule takes it")
            #expect(IncumbentRule.canBeRead(point, on: lp, feasibility: feasibility), "\(name)")
        }
    }

    /// Coefficients without a common step leave the rule's word as it is, whatever the size: a point of seed 20084 of the
    /// PRE-21 review misses its row by 6.1e-5 at terms of 5.2e11, holds it within one unit in the last place, and is a
    /// proof (`seed20084IsUnboundedAndItsPointIsOneWithinOneUnitInTheLastPlace`).
    @Test func withoutAStepTheRulesWordStands() {
        let lp = Self.row([0.7312345678901, -1.2345678912345], from: 0, to: 0)
        let isInteger = lp.integerMask()
        let row = IntegerRow(0, of: lp, isInteger: isInteger)
        #expect(row?.step(on: lp) == nil && row?.partsOfTheLeast(on: lp) == nil, "the premise: no step")
        // Whole values whose two terms are equal but for the last places of the coefficients.
        let point = [12_345_678_912_345.0, 7_312_345_678_901]
        #expect(IncumbentRule.takes(point, on: lp, feasibility: feasibility), "the premise: the rule takes it")
        #expect(IncumbentRule.canBeRead(point, on: lp, feasibility: feasibility))
    }

    /// A step that no power of ten finds: thirds, sevenths of the least, and none.
    @Test func theStepOfARowThatNoPowerOfTenMakesWhole() {
        func step(_ a: [Double]) -> Double? {
            let lp = Self.row(a, from: 0, to: 0)
            return IntegerRow(0, of: lp, isInteger: lp.integerMask())?.partsOfTheLeast(on: lp)
        }
        #expect(step([2.0 / 3, 5.0 / 3]) == (2.0 / 3) / 2)
        #expect(step([1.0 / 3, -4.0 / 3]) == 1.0 / 3)
        #expect(step([1.0 / 7, 1.0 / 3]) == (1.0 / 7) / 3)
        #expect(step([0.7312345678901, 1.2345678912345]) == nil)
    }

    /// Which columns the second run brings near to zero, and how: x in −∞...∞ by a column of its own, y ≥ 2 and w ≤ −1 by
    /// their own costs; not the boxed b, not the continuous t, not z in no row.
    @Test func theDistanceIsTheCostOfTheOpenColumns() {
        let lp = PointSearchModels.dense(
            c: [5, 5, 5, 5, 5, 5], rows: [[1, 2, 3, 4, 5, 0]], rl: [7], ru: [9], xl: [-inf, 2, -inf, 0, -inf, 0],
            xu: [inf, inf, -1, 1, inf, inf], integer: [0, 1, 2, 3, 5])
        #expect(lp.openIntegerColumns == [0, 1, 2])
        let steered = lp.withDistanceAsCost(of: lp.openIntegerColumns)
        #expect(steered.n == 7 && steered.m == 3 && steered.c == [0, 1, -1, 0, 0, 0, 1], "\(steered.c)")
        #expect(steered.xl == lp.xl + [0] && steered.xu == lp.xu + [inf] && steered.integerColumns == lp.integerColumns)
        #expect(steered.rl == [7, -inf, -inf] && steered.ru == [9, 0, 0])
        // d as large as |x| holds both rows, and one less does not.
        for x in [-4.0, 0, 4] {
            let near = steered.a.multiply([x, 2, -1, 0, 0, 0, 4])
            #expect(near[1] <= 0 && near[2] <= 0, "\(x): \(near)")
        }
        #expect(steered.a.multiply([-4, 2, -1, 0, 0, 0, 3])[2] > 0 && steered.a.multiply([4, 2, -1, 0, 0, 0, 3])[1] > 0)
    }

    /// The premise of `aTreeThatEndsIsSearchedToItsEnd`: after the root presolve every column has an end where the rows
    /// bound them, and the column without one is still there, beside the others, where there is one.
    @Test func whatTheRootPresolveLeavesOpen() {
        let cases: [(lp: CompiledLP, before: [Int], after: [Int])] = [
            (PointSearchModels.parity(byRows: true), Array(0..<11), []), (PointSearchModels.parity(open: true), [12], [12]),
        ]
        for (lp, before, after) in cases {
            #expect(lp.openIntegerColumns == before, "\(lp.openIntegerColumns)")
            let strategy = BranchAndBound()
            let bounded = strategy.rootPresolve(
                lp.withObjective([Double](repeating: 0, count: lp.n)).withSidesAsRead(feasibility: feasibility),
                tolerances: strategy.engine.searchTolerances, as: .boundsOnly).reduced
            #expect(bounded.openIntegerColumns == after, "\(bounded.openIntegerColumns)")
            #expect(bounded.splitIntegerColumns.count == 11 + after.count, "\(bounded.splitIntegerColumns)")
        }
    }

    /// Bounds a thousand apart are an end, and bounds further apart are none.
    @Test func aBoundOfAMillionIsNoEnd() {
        let lp = PointSearchModels.dense(
            c: [0, 0, 0], rows: [[1, 1, 1]], rl: [0], ru: [inf], xl: [0, 0, -500], xu: [1_000, 1_000_000, 501],
            integer: [0, 1, 2])
        #expect(lp.openIntegerColumns == [1, 2], "\(lp.openIntegerColumns)")
    }

    /// With the distance as its cost, a search to the end has the nearest point of the wandering model:
    /// (4, 8, 5, 5, 9) is at distance 31, and no point is nearer than what is found.
    @Test func theNearestPointOfTheWanderingModel() async throws {
        let lp = PointSearchModels.wandering
        let steered = lp.withDistanceAsCost(of: lp.openIntegerColumns)
        #expect(steered.n == lp.n && steered.m == lp.m, "columns from zero are their own distance")
        var context = SolveContext()
        (context.timeLimit, context.threads) = (30, 1)
        let answer = try await BranchAndBound(nodeLimit: 5_000).solve(steered, context: context)
        #expect(answer.primal.map { PointSearchModels.isExact($0, lp) } ?? false, "\(answer.status)")
        #expect(answer.objectiveValue.map { $0 <= 31 } ?? false, "\(String(describing: answer.objectiveValue))")
    }
}
