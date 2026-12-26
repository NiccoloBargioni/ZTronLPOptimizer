import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The violation branch and bound's record carries (specification v0.2 §4.3, step STB-04.3), and
// a root point of the wrong length (review of STB-04.3, finding 4). Fix cycle of the closing
// review of group STB-04, B3 and B6.

/// max x with x in [0, 10] and the singleton row 2·x ≤ 3: no integer column. The bound-only
/// presolve turns the row into the bound x ≤ 1.5 on the copy the search works on, and keeps the
/// row.
private func singletonRow() -> CompiledLP {
    denseMIP(c: [1], rows: [[2]], rl: [-.infinity], ru: [3], xu: [10], integer: [], sense: .maximize)
}

@Suite struct IncumbentViolationTests {
    /// B6: which problem the record's violation is measured on. A node engine that answers the
    /// root with x = 1.6 (`FixedAnswerEngine`): on a pure LP the root's point is the answer. On
    /// the problem handed to `solve` it misses the row by 0.2 and no bound; on the copy the
    /// bound-only presolve tightened it is also 0.1 above the bound 1.5. What should hold: the
    /// record measures the problem as given (§4.3). (Mutant: `on: lp` in `finished`.)
    @Test func theAnswerIsMeasuredOnTheProblemAsGivenNotOnTheTightenedCopy() async throws {
        let lp = singletonRow()
        let tightened = Presolve.run(lp, tolerances: .default, mode: .boundsOnly).reduced
        #expect(tightened.xu == [1.5], "the bound-only presolve: \(tightened.xu)")
        let x = [1.6]
        #expect(Violation(of: x, on: tightened).bounds > 0.09, "the tightened copy counts the bound")

        let analysis = try await BranchAndBound(
            engine: FixedAnswerEngine(x: x, objective: -1.6), heuristics: .none
        ).solve(lp)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        #expect(analysis.primal == x)
        let violation = try #require(analysis.violation)
        #expect(violation == Violation(of: x, on: lp), "\(violation)")
        #expect(violation.bounds == 0, "\(violation)")
        #expect(abs(violation.rows - 0.2) <= 1e-15, "\(violation)")
    }
}

// The finding is the owner's to decide (notes of STB-04.3: "crash or refuse"); this suite fails
// on purpose until it is.
@Suite struct RootPointLengthFindingTests {
    /// Review of STB-04.3, finding 4. On the pure-LP path `finished` measures the root's point
    /// (`Violation(of:on:)`, through `CompiledLP.maxViolation`), and nothing checks its length
    /// first, as `IncumbentRule.admits` does on the tree path. A user's node engine that breaks
    /// its contract (`NodeLPStrategy`: n structural values) and answers with n + m values, or with
    /// fewer than n, stops the process: the first fails the precondition of `SparseCSC.multiply`,
    /// the second reads past the end of the point. What should hold: that LP is answered as a
    /// failure of its engine, a numerical failure without a point, and the process goes on. The
    /// solve runs in a child process, so that the trap of today's code fails this test and not
    /// the run.
    @Test func aRootPointOfTheWrongLengthIsAFailureOfThatLPAndNotACrash() async {
        await #expect(processExitsWith: .success) {
            let lp = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [1], ru: [.infinity], xu: [5, 5], integer: [])
            for point in [[0.5, 0.5, 0], [1.0]] {
                let analysis = try await BranchAndBound(
                    engine: FixedAnswerEngine(x: point, objective: 1), heuristics: .none
                ).solve(lp)
                guard case .numericalFailure = analysis.status, analysis.primal == nil else {
                    fatalError("a root point of \(point.count) values for 2 columns: \(analysis.status)")
                }
            }
        }
    }
}
