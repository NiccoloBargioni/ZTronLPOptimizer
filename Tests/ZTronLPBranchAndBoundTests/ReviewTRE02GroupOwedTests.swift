import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Finding 4 of the review of the whole group TRE-02 (2026-12-24; specification v0.2 §13.17 item
// 79, `handoff/run-2026-12-23/grp-tre02/report.md`), for which the reviewer had no build left.
// Written by the session: the failing test the finding is owed, and a green one beside it that
// holds what the older test names. The reviewer ran the mutant ("the multiplier taken out of the
// allowance"): `DualProofRepairTests.theAllowanceIsTheSumOfWhatTheRowsAreGiven` stays green with
// it, two other tests notice it, so the code is held and the older test is not.

private enum ReviewTRE02GroupOwed {
    /// The example of `DualProofRepairTests.theAllowanceIsTheSumOfWhatTheRowsAreGiven`:
    /// 0.5x + 0.5z ≥ 1 and 3x ≥ 2, x continuous, z whole, both in [0, 10].
    static func example() -> CompiledLP {
        NodePropagationTests.problem(
            c: [0, 0], xl: [0, 0], xu: [10, 10], integers: [1],
            rows: [([(0, 0.5), (1, 0.5)], 1, Double.infinity), ([(0, 3)], 2, Double.infinity)])
    }

    static func allowance(_ y: [Double]) throws -> Double {
        try #require(DualProofRow.fromRay(y, lp: example()), "no row for the multipliers \(y)").allowance
    }
}

@Suite struct ReviewTRE02GroupOwedFindingTests {
    /// Low. The older test asks 1.5 τ of the multipliers 2 and 0.5 on rows that are given 0.5 τ
    /// and τ. That is 2·0.5 + 0.5·1, and it is also 0.5 + 1: with every multiplier 1 the
    /// allowance of its example is the same number, so the test cannot tell a sum that carries
    /// the multipliers from one that does not. What must hold: an example on which the two
    /// differ. This test stays red while the older test has the example it has.
    @Test func theExampleOfTheAllowanceTestTellsItsMultipliersFromNone() throws {
        let asTested = try ReviewTRE02GroupOwed.allowance([2, 0.5])
        let withoutMultipliers = try ReviewTRE02GroupOwed.allowance([1, 1])
        #expect(
            abs(asTested - withoutMultipliers) > 1e-12,
            "with the multipliers 2 and 0.5: \(asTested); with 1 and 1: \(withoutMultipliers)")
    }
}

@Suite struct ReviewTRE02GroupOwedConfirmationTests {
    /// What the older test names, on multipliers that tell: the allowance is the sum of each
    /// row's multiplier times what the row is given. Twice the multipliers, twice the
    /// allowance; one multiplier moved, the allowance moves by that row's part alone.
    @Test func theAllowanceCarriesEachRowsMultiplier() throws {
        let tau = Tolerances.default.primalFeasibility
        let base = try ReviewTRE02GroupOwed.allowance([2, 0.5])
        #expect(abs(base - 1.5 * tau) <= 1e-15, "\(base)")
        let doubled = try ReviewTRE02GroupOwed.allowance([4, 1])
        #expect(abs(doubled - 3 * tau) <= 1e-15, "\(doubled)")
        // The first row is given 0.5 τ: one more of it is 0.5 τ more.
        let first = try ReviewTRE02GroupOwed.allowance([3, 0.5])
        #expect(abs(first - 2 * tau) <= 1e-15, "\(first)")
        // The second row is given τ: one more of it is τ more.
        let second = try ReviewTRE02GroupOwed.allowance([2, 1.5])
        #expect(abs(second - 2.5 * tau) <= 1e-15, "\(second)")
    }

    /// Twin of `ReviewTRE02GroupConfirmationTests.withTheInteriorPointAsNodeEngineTheOptionDoesNothing`
    /// (2026-12-24). That test was written on a tree without group TRE-03 and is green there:
    /// the interior point as node engine handed the search no ray, and the search with
    /// `dualProofs` was the search without it, to the bit. In the checkout it is red on its
    /// second clause: since the repair of TRE-03 (specification v0.2 §13.17 item 87 (c))
    /// `InteriorPoint` hands on the ray and the duals of its node engine, rows are made, nodes
    /// are closed before their LP, and the counts of the search differ. It is left as written.
    /// What it holds that still must: the option changes no answer. Here the same models,
    /// each answer held against the enumeration of every point; and that the option now does
    /// something, so that this test says so the day it stops.
    @Test func withTheInteriorPointAsNodeEngineTheOptionChangesNoAnswer() async throws {
        typealias G = ReviewTRE02Group
        var (searches, closed) = (0, 0)
        var wrong: [String] = []
        for seed in 0..<G.cases(40, debug: 16) where seed % 8 != 4 {
            let lp = G.pure(seed)
            let best = IntegerEnumeration.feasiblePoints(of: lp).map { points in points.map { lp.internalObjective(at: $0) }.min() }
            let without = try await G.answer(lp, engine: InteriorPoint(), G.off)
            let with = try await G.answer(lp, engine: InteriorPoint(), G.alone)
            searches += 2
            closed += with.closed
            #expect(with.status == without.status, "pure \(seed): \(without.status), \(with.status)")
            if let a = with.value, let b = without.value {
                #expect(abs(a - b) <= 1e-9 * max(1, abs(b)), "pure \(seed): \(b) without, \(a) with")
            } else {
                #expect(with.value == nil && without.value == nil, "pure \(seed)")
            }
            // Against the enumeration, where it finished: `best` is nil where it did not, and
            // holds nil where the model has no point.
            if let best {
                for (name, found) in [("without", without), ("with", with)] {
                    let right = best.map { found.status == "optimal" && abs((found.value ?? G.inf) - $0) <= 1e-6 * max(1, abs($0)) }
                        ?? (found.status == "infeasible")
                    if !right { wrong.append("pure \(seed) \(name): \(found.status) \(found.value ?? .nan), enumeration \(best ?? .nan)") }
                }
            }
        }
        print("TWIN|interior point: \(searches) searches, \(closed) nodes closed before their LP with the option, wrong \(wrong.count)")
        #expect(wrong.isEmpty, "\(wrong.prefix(3))")
        #expect(closed > 0, "the option closes no node before its LP any more")
    }
}
