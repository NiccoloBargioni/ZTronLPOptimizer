// Open findings of the reviews of group CUT-19 (specification v0.2 §6.10: the mixed enumeration
// oracle, the base inequalities, the bound substitution). Each test states what should hold and
// FAILS on the code as it stands: the suite is red on purpose, and it is kept apart from
// `MIRCutTests` so that the group's filter stays green. A test leaves this file when the owner
// has decided its finding and the code or the specification has changed with it.
// Reports: `verification/implementation/handoff/review-cut19.*/report.md` (one a step) and
// `handoff/review-cut19/report.md` (the closing review of the group).

import Testing
import ZTronLPCore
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
}
