import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

/// Review probe (PRE-09, open matter A): the two red entries of
/// `aRayOfWhatPresolveLeavesIsARayOfTheProblemAsGiven` with the smallest edits proposed.
extension UnboundedClaimTests {
    @Test(arguments: bothMethods)
    func probe_theTwoEntriesWithTheProposedEdits(_ method: Simplex.Method) async throws {
        let entries: [(name: String, rule: Presolve.Options.Rules, smaller: Bool, lp: CompiledLP, point: [Double], ray: [Double])] = [
            // Edit 1: the column in no row is P4's under the defaults (§7.4 order); either rule counts.
            ("an empty column", [.emptyColumns, .dominatedColumns], true,
             denseLP(c: [-1, -1, 2], rows: [[1, -1, 0], [-1, 1, 0]], rl: [-inf, -inf], ru: [1, 2]), [0, 0, 0], [1, 1, 0]),
            // Edit 2: w and v cost −1, so that the kept upper side up-locks them and P4 leaves them.
            ("a redundant side", .redundantRows, false,
             denseLP(c: [-1, -1, -1, -1], rows: [[1, -1, 0, 0], [-1, 1, 0, 0], [0, 0, 1, 1]], rl: [-inf, -inf, -1],
                     ru: [1, 2, 5], xu: [inf, inf, 4, 4]), [0, 0, 0, 0], [1, 1, 0, 0]),
        ]
        for (name, rule, smaller, lp, point, exact) in entries {
            let pre = Presolve.run(lp, mode: .full)
            #expect(pre.statistics.fired(rule) >= 1, "\(name)")
            #expect((pre.reduced.m < lp.m || pre.reduced.n < lp.n) == smaller, "\(name): \(pre.reduced.m) × \(pre.reduced.n)")
            #expect(pre.unboundedColumn == nil, "\(name)")
            #expect(Self.isFeasible(lp, point), "\(name)")
            #expect(Self.isATrueRay(lp, exact), "\(name)")
            #expect(pre.expandPrimalRay(pre.reducePrimal(exact)) == exact, "\(name)")
            #expect(Self.isATrueRay(pre.reduced, pre.reducePrimal(exact)), "\(name)")
            for presolve in [true, false] {
                let analysis = try await Simplex(method, presolve: presolve).solve(lp)
                Self.theAnswerIsUnboundedWithARayThatHolds(analysis, lp, "\(name), presolve \(presolve)")
            }
        }
    }
}

/// Review probe (PRE-09, open matter A): the large-term model with a row `x + y ≥ 2` that
/// locks y downwards (the vertex (1, 1) unchanged), so that P4 has nothing to take.
@Suite struct Pre09OpenALargeTermEdit {
    @Test(arguments: bothMethods)
    func probe_theLargeTermModelWithALockingRow(_ method: Simplex.Method) async throws {
        let lp = denseLP(c: [1, 1], rows: [[1e12, -1e12], [1, 1]], rl: [1e-3, 2], ru: [inf, inf], xl: [0, 1], xu: [1, 2])
        let pre = Presolve.run(lp, mode: .full)
        print("PROBE A2 locking row: P4=\(pre.statistics.fired(.dominatedColumns)) outcome=\(pre.outcome) reduced \(pre.reduced.m)x\(pre.reduced.n)")
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(lp)
            let x = analysis.primal ?? []
            print("PROBE A2 \(method) presolve \(presolve): \(analysis.status) x=\(x) x0-1=\(x.first.map { $0 - 1 } ?? .nan) violation=\(String(describing: analysis.violation)) warnings=\(analysis.warnings.count)")
            #expect(analysis.status == .optimal)
            #expect(x.count == 2 && x[0] > 1 && x[0] - 1 <= 8 * (1.0).ulp)
            #expect((analysis.violation?.rows ?? .infinity) <= Violation.reportThreshold)
        }
    }
}
