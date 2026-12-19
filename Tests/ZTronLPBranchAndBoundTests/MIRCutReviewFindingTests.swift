// Open findings of the reviews of groups CUT-19, CUT-20 and CUT-21, and of group CUT-22 from its
// own mark on (the separator in the cut loop) (specification v0.2 §6.10:
// the mixed enumeration oracle, the base inequalities, the bound substitution; the rounding, the
// divisors, the complementation, the cut; the aggregation of rows). Each test states what should
// hold and
// FAILS on the code as it stands: the suite is red on purpose, and it is kept apart from
// `MIRCutTests` so that the group's filter stays green. A test leaves this file when the owner
// has decided its finding and the code or the specification has changed with it.
// Reports: `verification/implementation/handoff/review-cut19.*/report.md`,
// `handoff/review-cut20.*/report.md` and `handoff/review-cut21.*/report.md` (one a step),
// `handoff/review-cut19/report.md`, `handoff/review-cut20/report.md` and
// `handoff/review-cut21/report.md` (the closing reviews of the groups), and
// `handoff/review-cut22/report.md` (the review of group CUT-22).

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

@Suite struct MIRCutReviewFindingTests {
    static let simplex = Simplex(.dual, presolve: false)
    static func solveLP(_ lp: CompiledLP) async throws -> SimplexAnalysis { try await simplex.solve(lp) }

    // MARK: Review of CUT-19.1

    /// Finding 1 (medium). `mixedOptimum` answers `nil` for a model without a point and for
    /// every refusal alike, so a caller cannot tell "there is nothing" from "I cannot say":
    /// read as the first, a refusal lets a wrong claim about the model pass. Three situations
    /// that a caller must keep apart, and one answer for all three.
    @Test func theMixedOptimumTellsARefusalFromAModelWithoutAPoint() async throws {
        // No point: x + t ≥ 5 with x an integer in [0, 3] and t in [0, 1].
        let empty = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [5], ru: [inf], xu: [3, 1], integer: [0])
        // A model with the optimum 2.5 (maximize x + t over x + t ≤ 2.5), refused because it
        // has 4 assignments and the limit is 3.
        let feasible = denseMIP(
            c: [1, 1], rows: [[1, 1]], rl: [-inf], ru: [2.5], xu: [3, 1], integer: [0], sense: .maximize)
        // A model without a minimum: minimize −t with t unbounded above.
        let unbounded = denseMIP(c: [0, -1], rows: [[1, -1]], rl: [-inf], ru: [2], xu: [3, inf], integer: [0])
        let nothing = try await IntegerEnumeration.mixedOptimum(of: empty, lp: Self.solveLP)
        let overTheLimit = try await IntegerEnumeration.mixedOptimum(of: feasible, limit: 3, lp: Self.solveLP)
        let noMinimum = try await IntegerEnumeration.mixedOptimum(of: unbounded, lp: Self.solveLP)
        let answers = [nothing, overTheLimit, noMinimum].map { String(describing: $0) }
        #expect(Set(answers).count == 3, "infeasible, over the limit, unbounded: \(answers)")
    }

    /// Finding 2 (b) (low). The doc of the list says "the integers of [xl − 1e-9, xu + 1e-9]".
    /// From 2²³ on, one step of a double is more than 1e-9, and `xl − 1e-9` rounds back onto
    /// the integer below: an integer 1.86e-9 outside the bound is listed. (The older `box(of:)`
    /// has the same rule.) The error is on the strict side: one assignment more is looked at.
    @Test func theToleranceOfAnIntegerBoundIsTheStatedOneAtEveryMagnitude() async throws {
        let low = 8_388_608.0  // 2²³
        var asked: [Double] = []
        let stub: (CompiledLP) async throws -> SolveRecord = { assignment in
            asked.append(assignment.xl[0])
            return SolveRecord(status: .optimal, primal: assignment.xl)
        }
        // x an integer in [the double after 2²³, 2²³ + 2]: 2²³ is further than 1e-9 below.
        #expect(low.nextUp - low > IntegerEnumeration.feasibilityTolerance)
        let lp = denseMIP(c: [1], rows: [[1]], rl: [-inf], ru: [inf], xl: [low.nextUp], xu: [low + 2], integer: [0])
        _ = try await IntegerEnumeration.mixedOptimum(of: lp, lp: stub)
        #expect(asked == [low + 1, low + 2], "listed: \(asked)")
    }

    // MARK: Review of CUT-19.2

    /// Finding 1 (medium). The worst violation is `lower − a·x` at the point the solver
    /// returned, and the simplex takes a point for optimal when its reduced costs are within
    /// 1e-7 of their sign. For a cut whose coefficients are below that, on columns with wide
    /// ranges, the point can be far from the minimum, and a violated cut is called valid.
    ///
    /// The LP is case 16 of 3,000 random ones (84 of them stop above the minimum; none of
    /// 3,000 with coefficients of size 1 and ranges up to 4). In exact arithmetic the minimum
    /// of `a·x` is 4.7878232198e-05, at (997.99…, −0.0988…, 100001.56…, 29003.70…), the vertex
    /// of row 0 with three bounds. The simplex returns a point with the activity
    /// 7.7395972224e-05. So the cut `a·x ≥ 6e-05` is violated by 1.2121767802e-05, and the
    /// oracle answers −1.74e-05.
    @Test func theWorstViolationIsNotBelowTheExactOne() async throws {
        let lp = denseMIP(
            c: [0, 0, 0, 0],
            rows: [
                [-1.0588011819059306, 0.9173094137309779, -0.9259309446964465, -1.2330674945955091],
                [-8.60166498006798e-05, 0.8171569305514983, -1.621147872136906, -0.46832317285871516],
            ],
            rl: [-inf, -inf], ru: [-129414.8324220489, -94691.22967395376],
            xl: [-2.0072128167495036, -0.09886587170055616, 1.5651275758198526, -0.38945461823664385],
            xu: [997.9927871832505, 99.90113412829945, 100001.56512757581, 99999.61054538176],
            integer: [])
        let a = [-2.1789472171012022e-10, 3.7860585521214437e-10, 2.180648428920524e-10, 9.063981360375366e-10]
        let worst = try await IntegerEnumeration.worstCutViolation(
            columns: [0, 1, 2, 3], coefficients: a, atLeast: 6e-05, on: lp, lp: Self.solveLP)
        #expect(worst != nil)
        if let worst {
            #expect(worst >= 1.2e-05, "the cut is violated by 1.2121767802e-05; the oracle says \(worst)")
        }
    }

    /// Finding 2 (medium). On a model without a feasible assignment every cut is valid
    /// (`O1_valid_iff` holds with nothing to check), and the function answers `nil`, as it
    /// does when it refuses. A caller that requires a number fails on a healthy model; a
    /// caller that lets `nil` pass lets every refusal pass.
    @Test func theWorstViolationTellsAModelWithoutAPointFromARefusal() async throws {
        // No point: x + t ≥ 5 with x an integer in [0, 3] and t in [0, 1].
        let empty = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [5], ru: [inf], xu: [3, 1], integer: [0])
        // The row's model, x + t ≤ 2.5, refused because it has 4 assignments and the limit is 3.
        let feasible = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [-inf], ru: [2.5], xu: [3, 1], integer: [0])
        let nothing = try await IntegerEnumeration.worstCutViolation(
            columns: [0], coefficients: [-1], atLeast: -2, on: empty, lp: Self.solveLP)
        let refused = try await IntegerEnumeration.worstCutViolation(
            columns: [0], coefficients: [-1], atLeast: -2, on: feasible, limit: 3, lp: Self.solveLP)
        #expect(nothing != refused, "without a point: \(String(describing: nothing)); refused: \(String(describing: refused))")
    }

    // MARK: Review of CUT-19.3

    /// Finding 1 (the reviewer: medium; the session: low). `mirBases` takes a scaled working
    /// copy without a word, where the sibling functions of the Gomory and cover cuts stop on
    /// one (`precondition(lp.scaling == nil)`): the bases it returns are over the scaled
    /// columns. The substitutions of CUT-19.5 and CUT-19.6 do stop, so no rounded row comes of
    /// such a base; the stop would name the mistake where it is made.
    @Test func theBasesOfAScaledProblemAreRefused() async {
        // The premise: the copy made in the exit test below is a scaled one.
        let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-inf], ru: [6], xu: [1, 3], integer: [0])
        #expect(Scaler.scale(lp, mode: .equilibration).scaling != nil)
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(
                c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [1, 3], integer: [0])
            _ = MIRCuts.mirBases(row: 0, lp: Scaler.scale(lp, mode: .equilibration))
        }
    }

    #if DEBUG
        /// Finding 6 (a note of the reviewer's, low). `mirBases` assumes a transpose with each
        /// row in ascending column order and checks nothing of what it returns; the sibling
        /// functions assert the form of their result in a debug build. With a transpose handed
        /// in out of order, a base that is not well formed comes back.
        @Test func aTransposeOutOfOrderStopsADebugBuild() async {
            await #expect(processExitsWith: .failure) {
                // x + 2y ≤ 4, the transpose handed in with y before x.
                let a = SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, 2)])
                let unsorted = SparseCSC(rows: 2, cols: 1, colStart: [0, 2], rowIndex: [1, 0], values: [2, 1])
                let lp = CompiledLP(
                    a: a, c: [0, 0], xl: [0, 0], xu: [1, 1], rl: [-Double.infinity], ru: [4],
                    integerColumns: [], transpose: unsorted)
                _ = MIRCuts.mirBases(row: 0, lp: lp)
            }
        }
    #endif

    // MARK: Review of CUT-19.4

    /// Finding 7 (low, a note for CUT-20). The row keeps one bound per column, the row of
    /// lowest index. §6.10 step 1 substitutes through a variable upper bound that "is tight at
    /// x*"; with two such rows on a column and a point tight on the later one, the bound kept
    /// is not the tight one and the tight one is not to be had.
    @Test func theBoundAPointIsTightOnIsToBeHad() {
        // x ≤ 7·y₁ (row 0) and x ≤ 2·y₂ (row 1). Columns x, y₁, y₂.
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[1, -7, 0], [1, 0, -2]], rl: [-inf, -inf], ru: [0, 0], xu: [10, 1, 1],
            integer: [1, 2])
        let kept = MIRCuts.variableUpperBounds(of: lp)[0]
        // This holds today: a point tight on row 0 finds its bound.
        let onTheFirst = [7.0, 1, 1]
        if let kept { #expect(kept.bound * onTheFirst[Int(kept.binary)] - onTheFirst[0] == 0) }
        // The finding: (2, 1, 1) satisfies both rows and is tight on row 1 alone.
        let onTheSecond = [2.0, 1, 1]
        #expect(lp.maxViolation(at: onTheSecond).rows == 0)
        #expect(kept != nil)
        if let kept {
            #expect(kept.bound * onTheSecond[Int(kept.binary)] - onTheSecond[0] == 0, "the bound kept is 7·y₁, 5 away")
        }
    }

    // MARK: Review of CUT-19.5

    /// Finding 7 (low). "Its columns are columns of `lp`" is a precondition of
    /// `substituteContinuous` that nothing checks. A column outside the problem stops the
    /// process on an array index where the point or the flags end at the problem's columns;
    /// where they are longer and the flag is true, it comes out as an integer column of the
    /// row, of a problem that has no such column.
    @Test func aBaseColumnOutsideTheProblemStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(
                c: [0, 0], rows: [[1, 1]], rl: [-Double.infinity], ru: [4], xu: [1, 1], integer: [0])
            // Column 2 is no column of the problem; the point and the flags have three entries.
            _ = MIRCuts.substituteContinuous(
                MIRBase(columns: [0, 2], coefficients: [1, 1], rhs: 3), x: [0, 0, 0], lp: lp, vubs: [:],
                integer: [true, false, true])
        }
    }

    // MARK: The closing review of CUT-19

    /// Finding 2 (medium). An integer term says whether it is shifted or complemented and
    /// what its range is, and not the bound it is measured from: L = ⌊xl⌋ or U = ⌈xu⌉. CUT-20
    /// needs it twice (x̄ at the point, and the way back to the problem's columns) and has to
    /// round outward again; with the bound as it stands, as §6.10 writes it, the cut is wrong
    /// (x in [0.5, 3.5] at 3.4: `−x̄ ≤ −1` undone from 3.5 is `x ≤ 2.5`, which removes 3).
    /// The reviewer's proposal is a stored value `origin`.
    @Test func anIntegerTermCarriesTheBoundItIsMeasuredFrom() {
        let term = SubstitutedRow.IntegerTerm(column: 0, coefficient: -2, complemented: true, upper: 4)
        let labels = Mirror(reflecting: term).children.compactMap(\.label)
        #expect(labels.contains("complemented") && labels.contains("upper"), "this holds today")
        #expect(labels.contains("origin"), "the term holds \(labels)")
    }

    /// Finding 2 b (low). `upper` of an integer term is `U − L` to nearest. From 2⁵³ on that
    /// can be a double below the range: L = −1 and U = 2⁵³ give 2⁵³ where the range is
    /// 2⁵³ + 1, so a term flipped the other way with it, `x̄′ = upper − x̄`, is −1 at x = U.
    @Test func theUpperOfAnIntegerTermIsNotBelowTheRange() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [inf], xl: [-1], xu: [0x1p53], integer: [0])
        let row = MIRCuts.substituteIntegers(
            ContinuousSubstitution(integerColumns: [0], integerCoefficients: [1], continuousTerms: [], rhs: 0),
            x: [0], lp: lp)
        #expect(row?.integerTerms.first?.complemented == false, "this holds today")
        // The range is 2⁵³ + 1; the least double not below it is 2⁵³ + 2.
        #expect((row?.integerTerms.first?.upper ?? 0) >= 0x1p53 + 2)
    }

    /// Finding 3 (low, the owner's choice). The bounds of an integer column are rounded
    /// outward, which is valid and gives away a whole unit on a bound a hair outside an
    /// integer: 2.9999999999 is read as 2 and 3.0000000001 as 4, where the propagator
    /// (`roundedInward`), presolve rule 6 and the oracle's own `integerBox` read both as 3.
    /// On the reviewer's row the best cut is then `3x₁ + 2x₂ ≤ 12` (efficacy 0.139) where
    /// from 3 it is `x₁ + x₂ ≤ 4` (0.530).
    @Test func aBoundAHairOutsideAnIntegerIsThatInteger() {
        // 3x₁ + 2x₂ ≤ 12.5, x₁ in [2.9999999999, 10] at 3, x₂ in [0, 10] at 1.75.
        let low = denseMIP(
            c: [0, 0], rows: [[3, 2]], rl: [-inf], ru: [12.5], xl: [2.9999999999, 0], xu: [10, 10], integer: [0, 1])
        let shifted = MIRCuts.substituteContinuous(MIRCuts.mirBases(row: 0, lp: low)[0], x: [3, 1.75], lp: low, vubs: [:])
            .flatMap { MIRCuts.substituteIntegers($0, x: [3, 1.75], lp: low) }
        #expect(shifted?.integerTerms.first?.complemented == false, "this holds today")
        #expect(shifted?.integerTerms.first?.upper == 7, "x̄₁ = x₁ − 3 is at most 7")
        #expect(shifted?.rhs == 3.5, "12.5 − 3·3")
        // 2x ≤ 20 with x in [0, 3.0000000001] at 3: complemented from 3.
        let high = denseMIP(c: [0], rows: [[2]], rl: [-inf], ru: [20], xl: [0], xu: [3.0000000001], integer: [0])
        let complemented = MIRCuts.substituteContinuous(MIRCuts.mirBases(row: 0, lp: high)[0], x: [3], lp: high, vubs: [:])
            .flatMap { MIRCuts.substituteIntegers($0, x: [3], lp: high) }
        #expect(complemented?.integerTerms.first?.complemented == true, "this holds today")
        #expect(complemented?.integerTerms.first?.upper == 3)
        #expect(complemented?.rhs == 14, "20 − 2·3")
    }

    /// Finding 7 (low). What `variableUpperBounds` returns for a column is the binary and the
    /// bound, as row CUT-19.4 has it, and neither the row it was read from nor the column's
    /// coefficient there. CUT-20 needs both: the row is a source of every cut that used the
    /// bound (`Cut.origin`), and a point admitted with a tolerance τ on that row is above the
    /// bound by up to τ over the size of that coefficient.
    @Test func aVariableUpperBoundCarriesItsRowAndItsCoefficient() {
        let lp = denseMIP(c: [0, 0], rows: [[1, -5]], rl: [-inf], ru: [0], xu: [10, 1], integer: [1])
        let found = MIRCuts.variableUpperBounds(of: lp)[0]
        #expect(found?.binary == 1 && found?.bound == 5, "this holds today")
        let labels = found.map { Mirror(reflecting: $0).children.compactMap(\.label) } ?? []
        #expect(labels.contains("row"), "an entry holds \(labels)")
    }

    // MARK: Review of CUT-20.1 (and the session's own finding of the same kind)

    /// Finding 1 (medium). A cut of `mirCut` holds at the exact points of the problem, and a
    /// point that the problem admits with a tolerance can miss it by many times that
    /// tolerance: the distance of a continuous column from its bound, taken as at least 0, is
    /// below 0 there by some E, and the cut is missed by c′·E for a term that the relaxation
    /// dropped and by E·w/(δ(1 − f)) for one that it kept (`T1_vub_tolerance`, `T2_tolerance`,
    /// `T3_plain_cut_fails` of `verification/lean/MIRRounding.lean`). The cover cuts keep a
    /// margin for the points that the enumeration oracle admits (`coverOracleFeasibility`: a
    /// column within 1e-9 of its bounds, a row within 1e-9·max(1, Σ|a·x|, |bound|)); these
    /// cuts keep none. Three points admitted that way, and the cut read as a row with the
    /// same allowance:
    ///  - `z − x ≤ 0.9`, x ≥ 0: the cut `z − 10x ≤ 0` at (0, −1e-9) is missed by 1e-8, where
    ///    1e-9 is allowed;
    ///  - `z + 1e9·x ≤ 0.5`, x ≥ 0: the cut `z ≤ 0` at (1, −1e-9), where the row is `0 ≤ 0.5`,
    ///    is missed by 1;
    ///  - `z + x ≤ 4.9` with `x ≤ 4y`: the cut `z + 10x − 36y ≤ 4` at (4, 1e-9, 0), where the
    ///    bound's row is missed by 1e-9, is missed by 1e-8, where 4e-9 is allowed.
    @Test func aPointAdmittedWithAToleranceIsNotCutOffByMoreThanThat() throws {
        /// What the oracle lets a row be missed by at a point.
        func allowance(_ cut: Cut, at point: [Double]) -> Double {
            let activity = zip(cut.columns, cut.coefficients).reduce(0.0) { $0 + abs($1.1 * point[Int($1.0)]) }
            return 1e-9 * max(1, activity, abs(cut.lower))
        }
        let kept = denseMIP(c: [-1, 0], rows: [[1, -1]], rl: [-inf], ru: [0.9], xu: [3, 4], integer: [0])
        let dropped = denseMIP(c: [-1, 0], rows: [[1, 1e9]], rl: [-inf], ru: [0.5], xu: [1, 1], integer: [0])
        let bound = denseMIP(
            c: [-1, -1, 0], rows: [[1, 1, 0], [0, 1, -4]], rl: [-inf, -inf], ru: [4.9, 0], xu: [5, inf, 1],
            integer: [0, 2])
        let cases: [(lp: CompiledLP, x: [Double], admitted: [Double])] = [
            (kept, [0.9, 0], [0, -1e-9]), (dropped, [0.5, 0], [1, -1e-9]), (bound, [0.9, 4, 1], [4, 1e-9, 0]),
        ]
        for (k, this) in cases.enumerated() {
            let base = try #require(MIRCuts.mirBases(row: 0, lp: this.lp).first)
            let vubs = MIRCuts.variableUpperBounds(of: this.lp)
            let cut = try #require(MIRCuts.mirCut(base: base, x: this.x, lp: this.lp, vubs: vubs), "case \(k)")
            #expect(cut.violation(at: this.x) > 0.1, "case \(k): violated where it is separated; this holds today")
            let (missed, allowed) = (cut.violation(at: this.admitted), allowance(cut, at: this.admitted))
            #expect(missed <= allowed, "case \(k): missed by \(missed), allowed \(allowed)")
        }
    }

    // MARK: Review of CUT-20.2

    /// Finding 3 (medium by the reviewer, "or low"). Row CUT-20.2 gives no row "unless
    /// 0.05 ≤ f ≤ 0.95", and a side whose fraction is the window's end in decimals is inside
    /// it. Read on the fraction of the double, 74 of the 100 rows `x̄ ≤ k + 0.95` with k below
    /// 100 are refused, and 74 of the 100 rows `x̄ ≤ k + 0.05`: which of them, the last bit of
    /// the stored side decides (`decimalSidesAtTheWindowsEndsAreMostlyRefused` has what is
    /// built). A window taken with a relative hair, 1e-9, would keep them all.
    @Test func aDecimalSideAtTheWindowsEndIsRounded() {
        for end in [0.05, 0.95] {
            let refused = (0..<100).filter {
                MIRCuts.mirRow(MIRCutTests.relaxedRow([1], rhs: Double($0) + end), delta: 1) == nil
            }
            #expect(refused.isEmpty, "x̄ ≤ k + \(end): \(refused.count) of 100 refused")
        }
    }

    // MARK: Review of CUT-20.3

    /// Finding 3 (low). "Strictly between its bounds" is read with no tolerance, as row
    /// CUT-20.3 has it, so a column that sits on a bound with the noise of an LP solve, 1e-12
    /// off it, gives a divisor: it comes last in the list and costs a rounding there, and in
    /// the complementation pass a whole search of the divisors for each such term. HiGHS asks
    /// for a value above its feasibility tolerance (`HighsCutGeneration.cpp`, read on
    /// 2026-12-18). `2x̄₁ + 3x̄₂` at (0.5, 1e-12) has the divisors 2 and 3, where 2 alone is
    /// what the point has to say. (`whichTermsGiveADivisor` has what is built.)
    @Test func aValueThatIsNoiseAtABoundGivesNoDivisor() {
        let relaxed = MIRCutTests.relaxedRow([2, 3], uppers: [1, 1], rhs: 1.5)
        #expect(MIRCuts.divisors(relaxed, at: MIRPoint(integer: [0.5, 1e-12], slack: [])) == [2])
        #expect(MIRCuts.divisors(relaxed, at: MIRPoint(integer: [0.5, 1 - 1e-12], slack: [])) == [2])
    }

    // MARK: Review of CUT-20.4

    /// Finding 1 (medium). "Ties to the larger δ" is decided by the last bit. The divisors
    /// 1.2 and 1 round `0.9x̄₁ − x̄₂ + 1.2x̄₃ ≤ 1.8` to the same row in decimals,
    /// `0.5x̄₁ − x̄₂ + x̄₃ ≤ 1`: a tie, and the larger is 1.2, whose parts give no row, so the
    /// rule's answer is δ = 1.2. In doubles the first coefficient comes out as
    /// 0.4999999999999997 for 1.2 and 0.5 for 1, the efficacies as 1.5833333333333328 and
    /// 1.5833333333333333, and δ = 1 is "the best one": its part 0.25 is the answer. (Here the
    /// rounding picked the more efficacious row, 1.9114 against 1.5833; what is found is that
    /// the rule as written does not decide.) A tie read to a tolerance passes; so does any
    /// rule the owner puts in its place, with this test changed to it.
    @Test func divisorsThatGiveOneRowAreATie() throws {
        let relaxed = MIRCutTests.relaxedRow([0.9, -1, 1.2], uppers: [5, 5, 5], rhs: 1.8)
        let point = MIRPoint(integer: [3.5, 0.875, 2.5], slack: [])
        #expect(MIRCuts.divisors(relaxed, at: point) == [0.9, 1.2, 1], "this holds today")
        let wide = try #require(MIRCuts.mirRow(relaxed, delta: 1.2))
        let unit = try #require(MIRCuts.mirRow(relaxed, delta: 1))
        for (a, b) in zip(wide.integerTerms, unit.integerTerms) {
            #expect(abs(a.coefficient - b.coefficient) <= 1e-12, "one row; this holds today")
        }
        let efficacies = (wide.efficacy(at: point) ?? .nan, unit.efficacy(at: point) ?? .nan)
        #expect(abs(efficacies.0 - efficacies.1) <= 1e-12 && efficacies.0 != efficacies.1, "this holds today")
        let best = try #require(MIRCuts.bestMIRRow(relaxed, at: point))
        #expect(best.delta == 1.2, "the answer is δ = \(best.delta)")
    }

    /// Finding 2 (medium). A row that needs two terms turned before a rounding of it is
    /// violated gets no cut. §6.10 step 4 keeps a change "when the efficacy rises"; row
    /// CUT-20.5 has "the efficacy of `bestMIRRow`", which is no number where no rounding is
    /// violated, and the pass counts that as 0: the first of the two changes, which raises a
    /// rounding that is not violated towards one that is, is not kept. On
    /// `−0.5x̄₁ + 1.3x̄₂ + 3x̄₃ ≤ 2.6` at (1.75, 0.875, 0.5) with the ranges 2, 1, 1 the best
    /// rounding has the efficacy −0.2376; with x̄₁ turned −0.0559; with x̄₂ turned as well
    /// 0.2652, the cut of δ = 3. The pass returns nothing. (28 of 60,000 random rows of three
    /// terms are lost this way. HiGHS does not turn anything unless a divisor gave a violated
    /// row first: `HighsCutGeneration.cpp`, read on 2026-12-18.)
    @Test func aRowThatNeedsTwoTermsTurnedGetsItsCut() throws {
        let relaxed = MIRCutTests.relaxedRow([-0.5, 1.3, 3], uppers: [2, 1, 1], rhs: 2.6)
        let point = MIRPoint(integer: [1.75, 0.875, 0.5], slack: [])
        let first = try #require(MIRCuts.complemented(relaxed, term: 0, at: point))
        let second = try #require(MIRCuts.complemented(first.row, term: 1, at: first.point))
        let there = try #require(MIRCuts.bestMIRRow(second.row, at: second.point))
        let efficacy = there.row.efficacy(at: second.point) ?? .nan
        #expect(there.delta == 3 && abs(efficacy - 0.2651650429449553) <= 1e-12, "this holds today")
        #expect(MIRCuts.bestMIRRow(relaxed, at: point) == nil, "this holds today")
        #expect(MIRCuts.bestMIRRow(first.row, at: first.point) == nil, "this holds today")
        let passed = MIRCuts.complementationPass(relaxed, at: point)
        #expect(passed.best != nil, "the pass turned \(passed.row.integerTerms.map(\.complemented))")
    }

    /// Finding 5 (low). A row with a coefficient above 1.34e154 has no efficacy, because the
    /// square overflows, and `bestMIRRow` passes it over. The quotient is a double:
    /// `x̄₁ + 1e160·x̄₂ ≤ 0` at (0.5, 0) is violated by 0.5 and its norm is 1e160, so the
    /// efficacy is 5e-161. (A norm taken after dividing by the largest coefficient has it.)
    @Test func aRowWithAHugeCoefficientHasAnEfficacy() throws {
        let relaxed = MIRCutTests.relaxedRow([1, 1e160], uppers: [3, 3], rhs: 0.5)
        let point = MIRPoint(integer: [0.5, 0], slack: [])
        let row = try #require(MIRCuts.mirRow(relaxed, delta: 1))
        #expect(row.integerTerms.map(\.coefficient) == [1, 1e160] && row.violation(at: point) == 0.5, "this holds today")
        let efficacy = row.efficacy(at: point)
        #expect(efficacy != nil && abs((efficacy ?? 0) - 5e-161) <= 1e-170, "\(String(describing: efficacy))")
    }

    // MARK: Review of CUT-20.5

    /// Finding 1 (medium). The pass costs the square of the number of terms and more, with
    /// no cap: one `bestMIRRow`, which sorts the terms and rounds the row up to nine times,
    /// for every term strictly between its bounds. Four times the terms should cost about
    /// four times as much; measured in a debug build, 100 terms take 0.11 s and 400 take
    /// 1.4 s, twelve times as much (800 take 7 s). HiGHS tries each term at the best divisor
    /// already found, one rounding a term (`HighsCutGeneration.cpp`, read on 2026-12-18).
    /// The test allows eight times. It times the long run first and takes the least of three
    /// short ones after it, so that other tests running beside it at the start can make the
    /// short run look slow only where the long one is slowed as well.
    @Test func thePassIsNotQuadraticInTheTerms() {
        func seconds(_ n: Int) -> Double {
            let coefficients = (0..<n).map { 1 + Double($0 % 97) * 0.37 + Double($0) * 1e-3 }
            let relaxed = MIRCutTests.relaxedRow(coefficients, uppers: [Double](repeating: 10, count: n), rhs: 1234.56)
            let point = MIRPoint(integer: (0..<n).map { 0.5 + Double($0 % 7) }, slack: [])
            let elapsed = ContinuousClock().measure { _ = MIRCuts.complementationPass(relaxed, at: point) }
            return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) * 1e-18
        }
        let large = seconds(400)
        let small = min(seconds(100), seconds(100), seconds(100))
        #expect(large <= 8 * small, "100 terms: \(small) s; 400 terms: \(large) s")
    }

    // MARK: Review of CUT-21.1 (the rows to start from)

    /// Finding M1 (medium; §13.17, item 51 (a)). Tightness is read against the side alone,
    /// `1e-6·max(1, |rhs|)`, so a row with large terms and a small side is not tight at the
    /// best point there is. `a₀z₀ + a₁z₁ + a₂z₂ + a₃z₃ − t ≤ 0` with terms of 1e10 to 1e11,
    /// z at fractional values and t the double nearest to their sum: the slack is half a
    /// unit in the last place of t (1e-5 in exact arithmetic, 3e-5 as it is summed), ten
    /// times the tolerance, and the row is not started from. The solver's own test of a row
    /// is relative to the size of its terms (§4.3), and the expectation stands on that
    /// alone: HiGHS takes a slack within its feasibility tolerance, which is absolute, and
    /// would pass over this row too.
    @Test func aTightRowWithLargeTermsIsAStartRow() {
        let a = [42182615595.78746, 51133214255.66065, 81884987531.17117, 34204824444.48873]
        let lp = denseMIP(
            c: [0, 0, 0, 0, 0], rows: [a + [-1]], rl: [-inf], ru: [0], xu: [1, 1, 1, 1, 1e12], integer: [0, 1, 2, 3])
        let x = [0.5263037448063002, 0.47755954205652185, 0.9546968469613308, 0.8043499769193377, 152308012099.53043]
        let base = MIRBase(columns: [0, 1, 2, 3, 4], coefficients: a + [-1], rhs: 0)
        // The slack is a rounding of t: two units in its last place at most.
        #expect(abs(MIRCuts.slack(of: base, at: x)) <= 2 * x[4].ulp)
        #expect(MIRCuts.startRows(lp: lp, x: x).map(\.row) == [0])
    }

    /// Finding L7 (low; item 51 (b)). "Fractional" is read against a fixed 1e-6, whatever
    /// integrality tolerance the search was given: `startRows` takes none. With a tolerance
    /// of 1e-9 the search branches on a column at 2 + 5e-7 and no row starts from it.
    /// (The closing review, finding 2: with the default tolerance nothing starts there, as
    /// `MIRCutTests.fractionalIsMoreThanTheIntegralityTolerance` has it, so the tolerance is
    /// an argument of what is asked here. The repair hands it over in the one place marked
    /// below.)
    @Test func aColumnTheSearchBranchesOnIsFractional() {
        /// The rows to start from, for a search with the integrality tolerance `integrality`.
        func startRows(_ lp: CompiledLP, x: [Double], integrality: Double) -> [Int] {
            // The repair's place: `startRows` takes no tolerance today.
            MIRCuts.startRows(lp: lp, x: x).map(\.row)
        }
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [2], xu: [3], integer: [0])
        let (integrality, value) = (1e-9, 2 + 5e-7)
        // The search's own test of a column (`TreeSearch`), at that tolerance.
        #expect(abs(value - value.rounded()) > integrality)
        #expect(startRows(lp, x: [value], integrality: integrality) == [0])
    }

    // MARK: Review of CUT-21.2 (the column to cancel)

    /// Finding M1 (medium; item 51 (c)). The distance of a continuous column is measured
    /// from its simple bounds alone, so a column that sits on its variable upper bound is
    /// "strictly between" and, being far from 0, is named before the columns that are
    /// inside. x ≥ 0 with `x ≤ 3y`, y binary, and c in [0, 4], at x = 1.5, y = 0.5, c = 0.5:
    /// x is on its variable bound, where the substitution of `mirCut` measures it from, and
    /// c is 0.5 inside. HiGHS measures from the variable bound it chose
    /// (`HighsTransformedLp`: `ubDist` after `getBestVub`) and skips a distance of 0.
    /// (The closing review, finding 2: the variable bounds are an argument of what is asked
    /// here, as they are of `mirCut`. The repair hands them over in the one place marked
    /// below, or finds them there.)
    @Test func aColumnOnItsVariableBoundIsNotTheOneToCancel() {
        /// The column to cancel, given the variable upper bounds of the problem.
        func columnToCancel(
            _ base: MIRBase, x: [Double], lp: CompiledLP, vubs: [Int32: (binary: Int32, bound: Double)]
        ) -> Int32? {
            // The repair's place: `columnToCancel` is handed no variable bounds today.
            MIRCuts.columnToCancel(base, x: x, lp: lp)
        }
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 0, 2, 1], [1, -3, 0, 0]], rl: [-inf, -inf], ru: [5, 0], xu: [inf, 1, 3, 4],
            integer: [1, 2])
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        #expect(vubs[0]?.bound == 3)
        let base = MIRBase(columns: [0, 2, 3], coefficients: [1, 2, 1], rhs: 5)
        #expect(columnToCancel(base, x: [1.5, 0.5, 1.5, 0.5], lp: lp, vubs: vubs) == 3)
    }

    // MARK: Review of CUT-21.3 (the row that cancels it)

    /// Finding M1 (medium; item 51 (d)). §6.10 adds a row "which is an equality or tight at
    /// x*"; the row of the step asks for a tight side, and that is what is built, so an
    /// equality that the point misses by more than the tolerance on its cancelling side is
    /// passed over, though an equality gives a valid aggregate whatever its slack. Base
    /// `c − 4z ≤ 0`, row 1 the equality `−c + t = 0`, at c = 2, z = 0.5, t = 2 − 2e-6: the
    /// side `−c + t ≤ 0` has the slack 2e-6. HiGHS takes an equality without asking.
    @Test func anEqualityIsAPartnerWhateverItsSlack() {
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[1, -4, 0], [-1, 0, 1]], rl: [-inf, 0], ru: [0, 0], xu: [10, 3, 10], integer: [1])
        let base = MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0)
        let found = MIRCuts.partner(for: 0, in: base, used: [0], x: [2, 0.5, 2 - 2e-6], lp: lp)
        #expect(found?.row == 1 && found?.multiplier == 1)
    }

    /// Finding M2 (medium; item 51 (e)). On a column without a bound the row with the fewest
    /// entries is chosen though its quotient is no double, `aggregate` then refuses it (no
    /// bound can pay for the residue), and the aggregation ends; a row that cancels exactly
    /// is never tried. c free, z an integer in [0, 3], t and u in [0, 10], w in [0, 20]
    /// (columns 0 to 4), with `c − 4z ≤ 0` (row 0), `−3c + w ≤ 0` (row 1) and
    /// `−c + t − u ≤ 4` (row 2), all tight at (6, 1.5, 10, 0, 18). Through row 2 the
    /// aggregate is `−4z + t − u ≤ 4`, and its cut `z + (10 − t)/2 + u/2 ≥ 2` is violated by
    /// 0.5; through row 1, with the multiplier 1/3 to nearest, nothing.
    @Test func onAFreeColumnARowThatCancelsExactlyIsUsed() throws {
        let lp = denseMIP(
            c: [0, 0, 0, 0, 0], rows: [[1, -4, 0, 0, 0], [-3, 0, 0, 0, 1], [-1, 0, 1, -1, 0]], rl: [-inf, -inf, -inf],
            ru: [0, 0, 4], xl: [-inf, 0, 0, 0, 0], xu: [inf, 3, 10, 10, 20], integer: [1])
        let x = [6, 1.5, 10, 0, 18]
        let base = MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0)
        // The cut that is there to be found, by the row that cancels exactly.
        let exact = try #require(MIRCuts.aggregate(base, row: 2, multiplier: 1, cancelling: 0, lp: lp))
        #expect(exact == MIRBase(columns: [1, 2, 3], coefficients: [-4, 1, -1], rhs: 4))
        let cut = try #require(MIRCuts.mirCut(base: exact, x: x, lp: lp, vubs: [:]))
        #expect(cut.violation(at: x) == 0.5)
        // What the aggregation finds.
        #expect(!MIRCuts.aggregatedMIRCuts(start: (row: 0, base: base), x: x, lp: lp, vubs: [:]).isEmpty)
    }

    /// Finding M3 (medium; item 51 (f)). Nothing limits the multiplier: a row that holds the
    /// column with a tiny entry is the partner for its two entries, and puts 1e9 times its
    /// other entries into the aggregate. c in [0, 10], z an integer in [0, 3], t and u in
    /// [0, 10], with `c − 4z ≤ 0` (row 0), `−1e-9·c + t ≤ 0` (row 1) and `−c + t + u ≤ 0`
    /// (row 2), both tight at (2, 0.5, 2e-9, 2 − 2e-9). HiGHS passes over a row whose weight
    /// is outside [feastol, 1/feastol], 1e-6 to 1e6.
    @Test func aRowWithATinyEntryIsNotThePartner() {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, -4, 0, 0], [-1e-9, 0, 1, 0], [-1, 0, 1, 1]], rl: [-inf, -inf, -inf], ru: [0, 0, 0],
            xu: [10, 3, 10, 10], integer: [1])
        let base = MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0)
        let found = MIRCuts.partner(for: 0, in: base, used: [0], x: [2, 0.5, 2e-9, 2 - 2e-9], lp: lp)
        #expect(found?.row == 2 && found?.multiplier == 1, "row \(String(describing: found?.row)), multiplier \(String(describing: found?.multiplier))")
    }

    // MARK: Review of CUT-21.5 (the cuts of an aggregation)

    /// Finding M1 (medium; item 51 (g)). A column that cancels on paper together with the
    /// one that was named keeps a coefficient of the size of a rounding where the multiplier
    /// is no double, and, being far from its bounds, it is named next: its rows are used,
    /// and the aggregation ends. z an integer in [0, 3], x₁, x₂ and w in [0, 10] (columns 0
    /// to 3), with `z − x₁ − x₂ ≤ −9.25` (row 0) and `3x₁ + 3x₂ − 3w = 0` (row 1), at
    /// (0.5, 5, 4.75, 9.75). x₁ is cancelled with the multiplier above 1/3, x₂ keeps 2⁻⁵³
    /// and is named next; in exact arithmetic x₂ is gone, the aggregate is `z − w ≤ −9.25`,
    /// and the next column to cancel is w, 0.25 from its bound. HiGHS drops a coefficient
    /// below 1e-9 from the aggregate. (The closing review, finding 1: the test asks for the
    /// next column alone, which every repair gives: the residue dropped for its price, passed
    /// over, or never left.)
    @Test func aRoundingResidueIsNotTheNextColumnToCancel() throws {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, -1, -1, 0], [0, 3, 3, -3]], rl: [-inf, 0], ru: [-9.25, 0], xu: [3, 10, 10, 10],
            integer: [0])
        let x = [0.5, 5, 4.75, 9.75]
        let base = MIRBase(columns: [0, 1, 2], coefficients: [1, -1, -1], rhs: -9.25)
        #expect(MIRCuts.columnToCancel(base, x: x, lp: lp) == 1)
        let found = try #require(MIRCuts.partner(for: 1, in: base, used: [0], x: x, lp: lp))
        #expect(found.row == 1)
        let next = try #require(MIRCuts.aggregate(base, row: 1, multiplier: found.multiplier, cancelling: 1, lp: lp))
        #expect(MIRCuts.columnToCancel(next, x: x, lp: lp) == 3)
    }

    // MARK: Closing review of CUT-21 (the group)

    /// Finding 7 (low; §13.17, item 51 (j)). What is rounded is paid for by the lower bound
    /// wherever the column has one, whatever that costs, though the upper bound would pay
    /// less: the price is then a number of the size of the cuts' violations, and a cut that
    /// is violated by less is lost. Valid either way. `MIRCutTests.pricedModel`, base
    /// `c + z ≤ 0`, u = 2⁻⁵⁶:
    /// - t in [−1e15, 5], multiplier the double below 1/10: `3·multiplier` lies between two
    ///   doubles 4u apart. Stored downward, the lower bound pays 4u·1e15 = 0.0555; stored
    ///   upward, the upper bound would pay 4u·5 = 2.8e-16.
    /// - c in [−1e15, 5]: `partner` rounds the multiplier downward for a residue of 6u, and
    ///   the lower bound pays 6u·1e15 = 0.083; with the multiplier 0.1 the residue is −4u,
    ///   and the upper bound pays 4u·5.
    @Test func theCheaperBoundPaysForWhatIsRounded() throws {
        let base = MIRBase(columns: [0, 2], coefficients: [1, 1], rhs: 0)
        let wide = MIRCutTests.pricedModel(c: 0...8, t: -1e15...5)
        let rounded = try #require(MIRCuts.aggregate(base, row: 0, multiplier: (0.1).nextDown, cancelling: 0, lp: wide))
        #expect(rounded.rhs <= 1e-12, "the side is \(rounded.rhs)")
        let lp = MIRCutTests.pricedModel(c: -1e15...5, t: 0...8)
        let found = try #require(MIRCuts.partner(for: 0, in: base, used: [], x: [0, 0, 0], lp: lp))
        let next = try #require(MIRCuts.aggregate(base, row: found.row, multiplier: found.multiplier, cancelling: 0, lp: lp))
        #expect(next.rhs <= 1e-12, "the side is \(next.rhs)")
    }

    /// The closing review, point 3 (§13.17, item 51 (h)): where the farthest column has no
    /// row the aggregation ends, though the next farthest has one. The row of the step names
    /// one call of each function, and that is what is built; the reviewer would have it
    /// among the open findings, for a continuous column that the start row alone holds
    /// (overtime, a backlog, a slack) ends an aggregation at once. The model of
    /// `MIRCutTests.whenTheFarthestColumnHasNoRowTheAggregationEnds`: c₁ is named and has no
    /// row; through c₂ the aggregate is `z + c₁ − w ≤ 0.375` and the cut `z ≤ 0`, violated by
    /// 0.25. HiGHS tries one more column, the best of the other sign.
    @Test func whenTheFarthestColumnHasNoRowTheNextIsTried() throws {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 1, -1, 0], [0, 0, 1, -1]], rl: [-inf, 0], ru: [0.375, 0], xu: [3, 10, 10, 0.375],
            integer: [0])
        let x = [0.25, 0.5, 0.375, 0.375]
        let base = try #require(MIRCuts.mirBases(row: 0, lp: lp).first)
        let cuts = MIRCuts.aggregatedMIRCuts(start: (row: 0, base: base), x: x, lp: lp, vubs: [:])
        #expect(cuts.contains { $0.violation(at: x) == 0.25 }, "\(cuts.count) cuts")
    }

    // MARK: Group CUT-22 (MIR in the loop): what the row's own test measured

    /// Row CUT-22.3 (high; specification v0.2 §13.17, item 48, with the family `.mir`). The
    /// row: "`BranchAndBound` reaches the objective of `mixedOptimum` to 1e-6 with `mir` on
    /// and off". On two of the 100 small mixed models of CUT-19.1 that the row's test takes,
    /// the search with `mir` alone gives up: `.numericalFailure`, "a node LP solution is
    /// integral within the integrality tolerance, but its integral point violates the problem
    /// as given and no integer column is left to branch on" (model 4 at the node x3 ≥ 3,
    /// x1 = 0; model 20 at the node x6 ≥ 4), with both simplex engines and whatever the gap.
    /// Without cuts the search is optimal on both, and with every family on as well. Every
    /// cut the loop applied holds at every point of its model (`mirCutsAreValidInTheLoop`,
    /// part 1): what fails is the tree's rule for a point that is integral within the
    /// tolerance, which the LP with the cuts reaches, as in item 48 for the default cuts.
    @Test(arguments: [4, 20]) func theSearchWithMIRAloneLosesNoAnswer(_ k: Int) async throws {
        let lp = MIRCutTests.mixedModel(k)
        let reference = try #require(try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP))
        let off = try await BranchAndBound(cuts: .none).solve(lp)
        #expect(off.status == .optimal && abs((off.objectiveValue ?? .nan) - reference.objective) <= 1e-6)
        let on = try await BranchAndBound(cuts: MIRCutTests.onlyMIR).solve(lp)
        #expect(on.status == .optimal, "model \(k): \(on.status)")
        #expect(
            abs((on.objectiveValue ?? .nan) - reference.objective) <= 1e-6,
            "model \(k): \(String(describing: on.objectiveValue)), the oracle \(reference.objective)")
    }

    /// Row CUT-22.3 (low; §13.17, item 52 (a)). On model 94 of the same family the search
    /// with `mir` alone ends `.optimal` at 43.93843527, where the optimum is 43.93843685:
    /// 1.6e-6 below it in a minimization, where the row has 1e-6. The integers are the right
    /// ones (1, 4, −2). The point is that of the loop's last re-solve, which the tree takes as
    /// its root (§6.8): it misses a row of the model by 6.8e-8, inside the allowance of 1e-7
    /// by which the search admits a point, and on this model that much of a row is worth
    /// 1.6e-6 of the objective. Without cuts the search ends at the exact vertex. The bound
    /// reported, 43.93843513, is below the optimum, as it must be.
    @Test func theSearchWithMIRReachesTheOptimumToTheRowsTolerance() async throws {
        let lp = MIRCutTests.mixedModel(94)
        let reference = try #require(try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP))
        let on = try await BranchAndBound(cuts: MIRCutTests.onlyMIR).solve(lp)
        #expect(on.status == .optimal)
        let objective = on.objectiveValue ?? .nan
        #expect(abs(objective - reference.objective) <= 1e-6, "\(objective), the oracle \(reference.objective)")
    }

    // MARK: Group CUT-22: the review of the group (Opus 5.5 · high, 2026-12-19)

    /// Finding 1 (high; §13.17, item 52 (b)). With `gomory` and `mir` on together the search
    /// does not end on a lot-sizing model of four binaries, which the search without cuts
    /// solves in 5 nodes and each family alone in at most 3: it runs to its time limit and
    /// ends `.feasible` with the incumbent 69.9273, where the optimum is 63.9373. Measured
    /// with the release runner in 3 s: 195,976 nodes, 26 LP iterations in all, 2 nodes open;
    /// the bound it reports, 63.93729769, is below the optimum, so nothing wrong is claimed.
    /// A tree over four binaries has at most 31 nodes: nodes are processed again and again
    /// without an LP being solved. The cause is not settled. With the cover cuts added
    /// (every family on) it is the same. The limit of 2 s is what this test costs while it
    /// fails.
    @Test func theSearchWithGomoryAndMIREnds() async throws {
        let lp = try MIRCutTests.reviewLotSizing1283()
        let reference = try #require(try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP))
        var context = SolveContext()
        context.timeLimit = 2
        let settings: [(String, Cuts)] = [
            ("gomory, mir", Cuts(gomory: true, knapsackCover: false, mir: true)),
            ("gomory, cover, mir", Cuts(gomory: true, knapsackCover: true, mir: true)),
        ]
        for (label, cuts) in settings {
            let run = try await BranchAndBound(cuts: cuts).solve(lp, context: context)
            #expect(run.status == .optimal, "\(label): \(run.status) after \(run.nodesProcessed) nodes")
            #expect(run.nodesProcessed <= 31, "\(label): \(run.nodesProcessed) nodes on four binaries")
            #expect(
                abs((run.objectiveValue ?? .nan) - reference.objective) <= 1e-5,
                "\(label): \(String(describing: run.objectiveValue)), the oracle \(reference.objective)")
        }
    }

    /// What the review measured beside its findings (high by the rubric; §13.17, item 48 with
    /// the family `.mir`, and item 52 (c)): the search with `mir` alone gives up on lot-sizing
    /// models too, the kind of model the cuts are for, 4 of about 490 in the reviewer's probe.
    /// On this one (its seed 50) it ends `.numericalFailure` at the node Y = (1, 0, 1, 0),
    /// where without cuts and with the default cuts it is optimal at 85.001.
    @Test func theSearchWithMIRAloneLosesNoAnswerOnALotSizingModel() async throws {
        let lp = try MIRCutTests.reviewLotSizing50()
        let reference = try #require(try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP))
        let on = try await BranchAndBound(cuts: MIRCutTests.onlyMIR).solve(lp)
        #expect(on.status == .optimal, "\(on.status)")
        #expect(
            abs((on.objectiveValue ?? .nan) - reference.objective) <= 1e-5,
            "\(String(describing: on.objectiveValue)), the oracle \(reference.objective)")
    }

    /// Finding 4 (low; §13.17, item 52 (e)). `CutSummary.separated` counts what the separators
    /// returned, before the pool drops a cut it holds already. The separator of the
    /// mixed-integer rounding cuts returns one cut once for every start row that leads to it
    /// (on the fixed-charge model the cover `y₁ + y₂ + y₃ ≥ 3` three times), so the count of
    /// the family is above the number of cuts found, and a panel that reads it overstates.
    /// What should hold, either by counting after the pool or by a separator that returns a
    /// cut once: one round counts each cut once.
    @Test func aCutFoundTwiceIsSeparatedOnce() async throws {
        let lp = MIRCutTests.fixedChargeModel()
        var context = SolveContext()
        context.threads = 1
        let relaxation = try await Self.simplex.solve(lp, context: context)
        let x = try #require(relaxation.primal)
        let objective = try #require(relaxation.objectiveValue)
        let options = Cuts(gomory: false, knapsackCover: false, mir: true, maxRounds: 1)
        let found = MIRCuts.mirCuts(lp: lp, x: x, limit: options.maxCutsPerRound, minEfficacy: options.minEfficacy)
        var distinct: [Cut] = []
        for cut in found where !distinct.contains(where: { MIRCutTests.same($0, cut) }) { distinct.append(cut) }
        try #require(!distinct.isEmpty && found.count > distinct.count, "\(found.count) cuts, \(distinct.count) distinct")
        var gate = WorkGate(deadline: .none)
        let result = try await CutLoop.runCutLoop(
            lp: lp, x: x, basis: relaxation.basis, objective: objective, options: options, tolerances: Tolerances(),
            context: context, keepingSlackCuts: true, gate: &gate)
        #expect(result.summary.rounds == 1)
        #expect(
            result.summary.separated[.mir] == distinct.count,
            "\(String(describing: result.summary.separated[.mir])) counted, \(distinct.count) distinct cuts of \(found.count) returned")
    }
}
