import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

@Suite struct Pre09ProbesSimplex {
    @Test func probeLargeTermRow() async throws {
        let lp = denseLP(c: [1, 1], rows: [[1e12, -1e12]], rl: [1e-3], ru: [inf], xl: [0, 1], xu: [1, 2])
        for rules in [Presolve.Options.Rules.all, Presolve.Options.Rules.all.subtracting(.dominatedColumns)] {
            let pre = Presolve.run(lp, tolerances: Simplex().tolerances, mode: .full, options: .init(rules: rules))
            let x = pre.expandPrimal([Double](repeating: 0, count: pre.reduced.n))
            print("PROBE A1 rules P4=\(rules.contains(.dominatedColumns)) outcome=\(pre.outcome) reduced=\(pre.reduced.m)x\(pre.reduced.n) fired P4=\(pre.statistics.fired(.dominatedColumns)) single=\(pre.statistics.fired(.singletonRows)) fixed=\(pre.statistics.fired(.fixedColumns)) x=\(x) x0-1=\(x[0]-1) rowAct-rl=\(1e12*x[0]-1e12*x[1]-1e-3)")
        }
        for method in bothMethods {
            let analysis = try await Simplex(method).solve(lp)
            print("PROBE A1 engine \(method) status=\(analysis.status) x=\(String(describing: analysis.primal)) violation=\(String(describing: analysis.violation)) warnings=\(analysis.warnings)")
        }
    }

    @Test func probeRedundantSideAndEmptyColumn() async throws {
        let side = denseLP(
            c: [-1, -1, 0, 0], rows: [[1, -1, 0, 0], [-1, 1, 0, 0], [0, 0, 1, 1]], rl: [-inf, -inf, -1],
            ru: [1, 2, 5], xu: [inf, inf, 4, 4])
        let pre = Presolve.run(side, mode: .full)
        print("PROBE A3 side: reduced \(pre.reduced.m)x\(pre.reduced.n) P2=\(pre.statistics.fired(.redundantRows)) P4=\(pre.statistics.fired(.dominatedColumns)) empty rows=\(pre.statistics.fired(.emptyRows))")
        let side2 = denseLP(
            c: [-1, -1, -1, -1], rows: [[1, -1, 0, 0], [-1, 1, 0, 0], [0, 0, 1, 1]], rl: [-inf, -inf, -1],
            ru: [1, 2, 5], xu: [inf, inf, 4, 4])
        let pre2 = Presolve.run(side2, mode: .full)
        print("PROBE A3 side, costs -1: reduced \(pre2.reduced.m)x\(pre2.reduced.n) P2=\(pre2.statistics.fired(.redundantRows)) P4=\(pre2.statistics.fired(.dominatedColumns))")
        let empty = denseLP(c: [-1, -1, 2], rows: [[1, -1, 0], [-1, 1, 0]], rl: [-inf, -inf], ru: [1, 2])
        for rules in [Presolve.Options.Rules.all, .v01] {
            let p = Presolve.run(empty, mode: .full, options: .init(rules: rules))
            print("PROBE B empty column rules=\(rules.rawValue): P4=\(p.statistics.fired(.dominatedColumns)) rule4=\(p.statistics.fired(.emptyColumns)) removedCols=\(p.removedColumns) beyondV01=\(p.usedRulesBeyondV01) reduced \(p.reduced.m)x\(p.reduced.n) unb=\(String(describing: p.unboundedColumn))")
        }
        // B: an empty column that improves forever: x2 free below with cost 2.
        let forever = denseLP(c: [-1, -1, 2], rows: [[1, -1, 0], [-1, 1, 0]], rl: [-inf, -inf], ru: [1, 2], xl: [0, 0, -inf], xu: [inf, inf, inf])
        for rules in [Presolve.Options.Rules.all, .v01, Presolve.Options.Rules.v01.subtracting(.emptyColumns).union(.dominatedColumns)] {
            let p = Presolve.run(forever, mode: .full, options: .init(rules: rules))
            print("PROBE B forever rules=\(rules.rawValue): P4=\(p.statistics.fired(.dominatedColumns)) rule4=\(p.statistics.fired(.emptyColumns)) reduced \(p.reduced.m)x\(p.reduced.n) unb=\(String(describing: p.unboundedColumn)) dir=\(p.unboundedDirection) beyond=\(p.usedRulesBeyondV01)")
        }
        for method in bothMethods {
            let a = try await Simplex(method).solve(forever)
            print("PROBE B forever engine \(method): \(a.status) ray=\(String(describing: a.primalRay))")
        }
    }

    // PRE-09.5's model: min x − y, x + y ≤ 10, x ≤ 5 free below, y in [0, 20]
    @Test func probeImprovingColumn() async throws {
        let lp = denseLP(c: [1, -1], rows: [[1, 1]], rl: [-inf], ru: [10], xl: [-inf, 0], xu: [5, 20])
        let p = Presolve.run(lp, mode: .full)
        print("PROBE C: P4=\(p.statistics.fired(.dominatedColumns)) unb=\(String(describing: p.unboundedColumn)) beyond=\(p.usedRulesBeyondV01) reduced \(p.reduced.m)x\(p.reduced.n) steps-identity=\(p.isIdentityMapping)")
    }
}
