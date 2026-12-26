// Review of group PRE-21, items 1 and 5 of the brief: M1 among the default rules on the
// MIPLIB 3 debug subset and on a sparse model of 3000 rows. The root presolve's cost with
// and without M1, whether the passes reach `maxPasses` (the bounds after 20 passes against
// those after 100), and the default search against the search without M1.
// Target: ZTronLPBranchAndBoundTests. Measurements, printed; the expectations are what was
// measured in the review's debug build.

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite("PRE-21 review: the cost of M1 at the root")
struct BoundTighteningReviewCostTests {
    typealias Rules = Presolve.Options.Rules
    static let withoutM1 = Rules.all.subtracting(.boundTightening)
    static let names = ["p0033", "stein27", "stein45", "enigma", "lseu", "mod008", "flugpl", "egout", "misc03", "p0201"]

    static func seconds(_ d: Duration) -> Double {
        Double(d.components.seconds) + Double(d.components.attoseconds) * 1e-18
    }

    static func measure(_ name: String, _ lp: CompiledLP) -> (capped: Bool, outcomeSame: Bool) {
        let clock = ContinuousClock()
        var with = Presolve.run(lp, mode: .boundsOnly)
        let tWith = clock.measure { with = Presolve.run(lp, mode: .boundsOnly) }
        var without = with
        let tWithout = clock.measure { without = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.withoutM1)) }
        let long = Presolve.run(lp, mode: .boundsOnly, options: .init(maxPasses: 100))
        let capped = long.reduced.xl != with.reduced.xl || long.reduced.xu != with.reduced.xu
        print(
            "PRE21-cost \(name): m \(lp.m) n \(lp.n); with M1 \(with.outcome) \(Self.seconds(tWith)) s, M1 fired \(with.statistics.fired(.boundTightening)),",
            "bounds \(with.statistics.boundsTightened); without M1 \(without.outcome) \(Self.seconds(tWithout)) s; bounds differ at 100 passes: \(capped)")
        return (capped, "\(with.outcome)" == "\(without.outcome)")
    }

    @Test func theRootPresolveOnMIPLIB3() throws {
        for name in Self.names {
            guard let lp = try Corpora.loadMIPLIB3(name) else {
                Issue.record("\(name) missing")
                continue
            }
            let r = Self.measure(name, lp)
            #expect(r.outcomeSame, "\(name)")
        }
    }

    /// 3000 rows, 3000 columns, 4 to 8 entries a row, half the columns integer in [0, 20],
    /// the others in [0, 50] or [0, ∞), fractional data, `≤` rows built around a point.
    @Test func theRootPresolveOnAModelOf3000Rows() {
        var rng = SeededGenerator(seed: 2121)
        let (m, n) = (3000, 3000)
        var entries: [(row: Int, col: Int, value: Double)] = []
        let point = (0..<n).map { _ in Double(rng.integer(in: 0...10)) }
        var rl = [Double](repeating: -.infinity, count: m)
        var ru = [Double](repeating: .infinity, count: m)
        for i in 0..<m {
            var activity = 0.0
            var used = Set<Int>()
            for _ in 0..<rng.integer(in: 4...8) {
                let j = rng.integer(in: 0...(n - 1))
                if !used.insert(j).inserted { continue }
                let v = rng.uniform(in: 0.5...9.5) * (rng.chance(0.8) ? 1 : -1)
                entries.append((i, j, v))
                activity += v * point[j]
            }
            if rng.chance(0.5) { ru[i] = activity + rng.uniform(in: 0...5) } else { rl[i] = activity - rng.uniform(in: 0...5) }
        }
        let integer = (0..<n).filter { $0 % 2 == 0 }.map(Int32.init)
        let xu = (0..<n).map { $0 % 2 == 0 ? 20.0 : ($0 % 3 == 0 ? Double.infinity : 50) }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: (0..<n).map { _ in rng.uniform(in: -1...1) },
            xl: [Double](repeating: 0, count: n), xu: xu, rl: rl, ru: ru, integerColumns: integer)
        let r = Self.measure("sparse3000", lp)
        #expect(r.outcomeSame)
    }

    // The review's third measurement, `theDefaultSearchOnMIPLIB3` (six searches with and without
    // M1, 79 s in a debug build, a 120 s limit each), is not in the test target: under the load
    // of a whole-suite run its limits would decide it. The file as the reviewer wrote it and
    // what it measured are in `verification/implementation/handoff/review-pre21/group/`
    // (`confirmations/`, `logs/cost.results.txt`): the same status and objective on all six;
    // nodes with M1 against without: p0033 933/933, p0201 303/572, misc03 558/826,
    // flugpl 3805/5611, stein27 4387/4343, egout 5827/5558.
}
