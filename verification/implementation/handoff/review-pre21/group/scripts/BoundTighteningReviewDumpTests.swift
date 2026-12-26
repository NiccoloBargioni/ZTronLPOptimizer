// Review of group PRE-21: a dump of the models the probes flagged, for exact arithmetic
// outside Swift (Python fractions) and for HiGHS. Target: ZTronLPBranchAndBoundTests.
// Prints only; no expectation.

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex

@Suite("PRE-21 review: dump of flagged models")
struct BoundTighteningReviewDumpTests {
    typealias Rules = Presolve.Options.Rules

    static func dump(_ name: String, _ lp: CompiledLP) {
        var rows: [[(Int, Double)]] = Array(repeating: [], count: lp.m)
        for j in 0..<lp.n {
            for k in lp.a.colStart[j]..<lp.a.colStart[j + 1] { rows[Int(lp.a.rowIndex[k])].append((j, lp.a.values[k])) }
        }
        let rowText = rows.map { "[" + $0.map { "(\($0.0), \($0.1))" }.joined(separator: ", ") + "]" }.joined(separator: ", ")
        print("DUMP \(name) = {'rows': [\(rowText)], 'rl': \(lp.rl), 'ru': \(lp.ru), 'xl': \(lp.xl), 'xu': \(lp.xu), 'c': \(lp.c), 'int': \(lp.integerColumns), 'sense': '\(lp.sense)'}")
    }

    @Test func dumpFixedNeighbour() {
        Self.dump("fixedNeighbour", FixedNeighbourModels.model(1000, rl: 1000.000001, ru: .infinity, xl: 0, xu: 1))
    }

    @Test(arguments: [(UInt64(10_119), true), (10_191, true)])
    func dumpFlagged(_ item: (seed: UInt64, mixed: Bool)) async throws {
        let (lp, anchor) = PRE21ReviewModels.model(seed: item.seed, mixed: item.mixed, minimumCoefficient: item.mixed ? 1 : 0)
        let name = "s\(item.seed)"
        Self.dump(name, lp)
        print("DUMP \(name)_anchor = \(anchor)")
        let with = Presolve.run(lp, mode: .boundsOnly)
        let without = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Rules.all.subtracting(.boundTightening)))
        print("DUMP \(name)_pre = {'with': '\(with.outcome)', 'without': '\(without.outcome)', 'withXl': \(with.reduced.xl), 'withXu': \(with.reduced.xu), 'withoutXl': \(without.reduced.xl), 'withoutXu': \(without.reduced.xu)}")
        if item.mixed {
            let b = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
            let c = try await BranchAndBound(engine: Simplex(.dual), deterministic: true, presolveRules: Rules.all.subtracting(.boundTightening)).solve(lp)
            print("DUMP \(name)_bb = {'with': '\(b.status)', 'withX': \(b.primal ?? []), 'without': '\(c.status)', 'withoutX': \(c.primal ?? [])}")
        }
    }
}
