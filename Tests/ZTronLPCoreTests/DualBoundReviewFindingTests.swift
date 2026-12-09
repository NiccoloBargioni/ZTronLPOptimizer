import Testing
import ZTronLPCore
import ZTronLPTestSupport

// The review of step STB-03.2 (Opus 5.5 · high, 2026-12-07), as failing tests.
//
// Every test here fails on the code as it stands, and none runs under a known issue: the
// owner's word on the review was "do not fix now, document all that's undocumented with a
// failing test". Each states what a sentence, a name or the rule says and the code or the
// numbers do not bear out; the number in a test's comment is the review's. Nothing was
// repaired. They are a suite of their own so that `--filter DualBoundTests` still runs the
// step's suite alone; `--filter DualBoundReviewFindingTests` runs these.
//
// Not here, because no test of the function as it is can fail on them: the review's
// findings 1, 2, 3 and three of 5 (a wrapper wider than its failure, counts that are in
// comments only, a boundary and an accumulation that no test reaches). The function is right
// there, so the test that is missing passes; what shows the gap is a changed function that
// the suite lets through: `verification/implementation/handoff/redgreen-stb03/stb03.2-review-mutants.tsv`
// (seven of eight pass; the one for finding 2 is caught by two direct examples).

@Suite struct DualBoundReviewFindingTests {
    static let inf = Double.infinity

    /// The 2,000 free columns built to cancel (`findingB2ColumnsBuiltToCancelAreRefused`),
    /// counted: those with no bound, and those whose bound comes with nothing dropped.
    static func columnsBuiltToCancel() -> (refused: Int, nothingDropped: Int) {
        var rng = SeededGenerator(seed: 0x57B0_3103)
        var (refused, nothingDropped) = (0, 0)
        for _ in 0..<2000 {
            let (lp, y, _) = DualBoundProblems.cancellingPairs(using: &rng)
            guard let result = lp.dualBound(y: y) else {
                refused += 1
                continue
            }
            if result.droppedMultipliers == 0 { nothingDropped += 1 }
        }
        return (refused, nothingDropped)
    }

    // MARK: - Finding 6: "none is refused: each is dropped"

    /// The comment of `findingB2ColumnsBuiltToCancelAreRefused` says of the 2,000 columns
    /// that each is dropped. The columns that were never refused read exactly zero with
    /// nothing rounded away beside them, and are passed over with nothing dropped.
    @Test func eachColumnBuiltToCancelIsReportedAsDropped() {
        let counted = Self.columnsBuiltToCancel()
        #expect(counted.nothingDropped == 0, "\(counted.nothingDropped) of 2000 give their bound with nothing dropped")
    }

    // MARK: - Finding 7: "a bound in one scale and none, or another, in the other"

    /// The comment of `scalingByPowersOfTwoLeavesTheBoundAsItIs` and the notes say that a
    /// scaling can change one bound into another. On the 600 problems of that test every
    /// change is between a bound and none.
    @Test func aScalingChangesSomeBoundIntoAnotherBound() {
        var rng = SeededGenerator(seed: 0x57B0_3105)
        var (toAnother, toOrFromNone) = (0, 0)
        for trial in 0..<600 {
            let (lp, y) = trial < 300 ? DualBoundProblems.basisShaped(bounds: 1e6, using: &rng) : DualBoundProblems.wide(using: &rng)
            func factor(_ rng: inout SeededGenerator) -> Double {
                Double(sign: .plus, exponent: rng.integer(in: -12...12), significand: 1)
            }
            let scaling = Scaling(rows: (0..<lp.m).map { _ in factor(&rng) }, columns: (0..<lp.n).map { _ in factor(&rng) })
            let scaled = Scaler.apply(scaling, to: lp).dualBound(y: (0..<lp.m).map { y[$0] / scaling.rows[$0] })?.bound
            let given = lp.dualBound(y: y)?.bound
            if scaled == given { continue }
            if scaled != nil && given != nil { toAnother += 1 } else { toOrFromNone += 1 }
        }
        #expect(toAnother > 0, "\(toAnother) to another bound, \(toOrFromNone) between a bound and none")
    }

    // MARK: - Finding 8: five tests whose names say the opposite of what they assert

    /// Each expectation is what the name of a test of `DualBoundTests` says, asked of the
    /// function. The tests themselves assert the opposite since the drop rule.
    @Test func fiveTestsAssertWhatTheirNamesSay() {
        let inf = Self.inf
        // `anInfiniteBoundNeedsAZeroMultiplier`: 1e-12 is not zero.
        #expect(DualBoundTests.problem(c: [1e-12], c0: 3, xl: [-inf], xu: [inf]).dualBound(y: []) == nil)
        // `findingB2AReducedCostThatCancelsExactlyIsRefused`.
        let e17 = DualBoundTests.problem(
            c: [0], c0: 7, xl: [-inf], xu: [inf], rows: [[4.32e-7], [0.000989], [-4.32e-7], [-0.000989]],
            rl: [0, 0, 0, 0], ru: [0, 0, 0, 0])
        #expect(e17.dualBound(y: [5.99, 0.588, 5.99, 0.588]) == nil)
        // `findingB2ColumnsBuiltToCancelAreRefused`.
        let refused = Self.columnsBuiltToCancel().refused
        #expect(refused > 0, "\(refused) of 2000 refused")
        // `findingTheOptimalMultipliersOfAnOpenProblemGiveNoBoundYet`.
        let suite = InstanceGenerator.constructedSuite(count: 50, seed: 0x57B0_3002)
        let withABound = suite.filter { $0.lp.dualBound(y: $0.dual) != nil }.count
        #expect(withABound == 0, "\(withABound) of 50 give a bound")
        // `findingTheDefaultToleranceIsNotReadYet`: a tolerance that is not read changes nothing.
        let small = DualBoundTests.problem(c: [5e-8], c0: 3, xl: [-inf], xu: [inf])
        #expect(small.dualBound(y: [], tolerance: 1e-8)?.bound == small.dualBound(y: [])?.bound)
    }

    // MARK: - Finding 9 (and the branch of 5c): a row's limit at a tolerance of 1 or more

    /// The doc comment says a larger multiplier gives `nil`, and names the row's limit only
    /// for a tolerance below 1. At a tolerance of 1 the limit `tolerance·max(1, |y_i|)` is
    /// at least `|y_i|`: no multiplier of a row is larger, and 1e300 is dropped. No other
    /// test asks for a finite multiplier on a missing bound at such a tolerance.
    @Test func aRowsMultiplierFarBeyondTheToleranceGivesNoBound() {
        let open = CompiledLP(a: SparseCSC(rows: 1, cols: 0), c: [], xl: [], xu: [], rl: [-Self.inf], ru: [Self.inf])
        #expect(open.dualBound(y: [1e300]) == nil)
        let atOne = open.dualBound(y: [1e300], tolerance: 1)
        #expect(atOne == nil, "\(String(describing: atOne))")
    }

    // MARK: - Findings 10 and 4: the guard of §13.17 item 13 (b), bare and case by case

    /// `whatIsPassedOverMustNotPutTheBoundAboveTheMinimum` with no wrapper, one case at a
    /// time. The run recorded as "before the wrappers" had that test wrapped already, and
    /// its wrapper covers the four cases together: with the limit of a column taken as the
    /// tolerance alone the last case gives no bound, and the other three keep the wrapper
    /// satisfied.
    @Test(arguments: 0..<4)
    func whatIsPassedOverLeavesTheBoundAtMostTheMinimum(_ k: Int) {
        let (inf, x) = (Self.inf, 0x1p62)
        let cases: [(CompiledLP, [Double], Double)] = [
            (DualBoundTests.cancelling(-inf, inf), DualBoundTests.cancellingY, 0),
            (DualBoundTests.cancelling(-x, inf), DualBoundTests.cancellingY, 0),
            (DualBoundTests.cancelling(sign: -1, -inf, x), DualBoundTests.cancellingY, 0),
            (DualBoundTests.problem(c: [0x1p53], xl: [-inf], xu: [inf], rows: [[1]], rl: [-1], ru: [inf]), [0x1p53 - 0x1p29], -0x1p53),
        ]
        let (lp, y, minimum) = cases[k]
        let result = lp.dualBound(y: y)
        #expect(result == nil || result!.bound <= minimum, "case \(k): \(String(describing: result))")
    }

    // MARK: - Finding 11: what is reported as dropped

    /// The comment in the function calls the magnitude it reports "as large as it may be".
    /// A reduced cost beyond doubt is reported as it reads, and the reading is a rounded
    /// sum: here 0.3·1e-9, whose product rounds downwards, on a free column. The reduced
    /// cost is above the 3e-10 that is reported, by 9.6e-27.
    @Test func whatIsReportedAsDroppedIsAtLeastTheMultiplier() throws {
        let lp = DualBoundTests.problem(c: [0], xl: [-Self.inf], xu: [Self.inf], rows: [[0.3]], rl: [0], ru: [0])
        let y = [-1e-9]
        let result = try #require(lp.dualBound(y: y))
        let exact = DualBoundOracle.reducedCost(lp, y: y, column: 0)
        #expect(exact.sign == 1)
        #expect(exact.compared(to: result.droppedMultipliers) <= 0, "reported \(result.droppedMultipliers), the reduced cost is above it")
    }

    // MARK: - Finding 12: a row's multiplier is dropped from its term and kept in the reduced costs

    /// `min 5e-8·x` over −1e12 ≤ x ≤ 0 and the row x ≤ 5, with the multiplier 5e-8 on the
    /// row's missing lower bound. The multiplier is dropped from the row's term and stays in
    /// `Aᵀy`, so the reduced cost is 0 and the bound is 0, where the minimum is −50,000. No
    /// test of the suite has a row's multiplier dropped above the minimum. Taken as zero in
    /// the reduced cost as well, as the review proposes, it gives the minimum.
    @Test func aRowsMultiplierThatIsDroppedLeavesTheBoundAtMostTheMinimum() throws {
        let lp = DualBoundTests.problem(c: [5e-8], xl: [-1e12], xu: [0], rows: [[1]], rl: [-Self.inf], ru: [5])
        let minimum = 5e-8 * -1e12
        let result = try #require(lp.dualBound(y: [5e-8]))
        #expect(result.droppedMultipliers == 5e-8)
        #expect(result.bound <= minimum, "\(result.bound) where the minimum is \(minimum)")
        #expect(lp.dualBound(y: [0])?.bound == minimum)
    }
}
