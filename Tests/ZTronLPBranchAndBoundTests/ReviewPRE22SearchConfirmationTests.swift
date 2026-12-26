// Review of group PRE-22 (rules P2, P3, P4 as bound changes in the root presolve of branch
// and bound): measurements and confirmations that need the search or the test target of
// branch and bound. Target: ZTronLPBranchAndBoundTests.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite("PRE-22 review: confirmations and measurements with the search")
struct ReviewPRE22SearchConfirmationTests {
    typealias Rules = Presolve.Options.Rules
    static let m2: Rules = [.redundantRows, .forcingRows, .dominatedColumns]

    /// Question H. The default search (the three members in its root presolve) against the
    /// search without them, on the mixed models of the PRE-21 review probe: 300 with every
    /// coefficient at least 1 (the probe's family, seeds 10 000 on) and 300 with coefficients
    /// down to 1e-6 (seeds 20 000 on), with primal and dual node engines. Equal status,
    /// objectives within 1e-6·max(1, |objective|), and the default's reported violation within
    /// the tolerance wherever the other's is. Every difference is printed.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theDefaultSearchAnswersAsWithoutM2OnMixedModels(_ method: Simplex.Method) async throws {
        let tolerance = Simplex(method).searchTolerances.primalFeasibility
        var differing: [String] = []
        var differingSeeds: [UInt64] = []
        var fired = [0, 0, 0], optimal = 0, models = 0
        for (offset, minimum) in [(UInt64(10_000), 1.0), (UInt64(20_000), 0.0)] {
            for seed in 0..<UInt64(300) {
                let (lp, _) = PRE21ReviewModels.model(seed: seed &+ offset, mixed: true, minimumCoefficient: minimum)
                models += 1
                let pre = Presolve.run(lp, tolerances: Simplex(method).searchTolerances, mode: .boundsOnly)
                if pre.statistics.fired(.redundantRows) > 0 { fired[0] += 1 }
                if pre.statistics.fired(.forcingRows) > 0 { fired[1] += 1 }
                if pre.statistics.fired(.dominatedColumns) > 0 { fired[2] += 1 }
                let with = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
                let without = try await BranchAndBound(
                    engine: Simplex(method), deterministic: true, presolveRules: Rules.all.subtracting(Self.m2)).solve(lp)
                if with.status == .optimal { optimal += 1 }
                let ow = with.primal.map { lp.objective(at: $0) }
                let oo = without.primal.map { lp.objective(at: $0) }
                var why: [String] = []
                if with.status != without.status { why.append("status") }
                // Two answers `.unbounded` agree: since group UNB-01 each carries a feasible point of
                // its own, and the objective at such a point is no answer to compare.
                let bothUnbounded = with.status == .unbounded && without.status == .unbounded
                if !bothUnbounded, let a = ow, let b = oo, abs(a - b) > 1e-6 * Swift.max(1, abs(a), abs(b)) { why.append("objective") }
                if let v = with.violation, Swift.max(v.rows, v.bounds) > tolerance {
                    let other = without.violation.map { Swift.max($0.rows, $0.bounds) } ?? .infinity
                    if Swift.max(v.rows, v.bounds) > Swift.max(tolerance, 2 * other) { why.append("violation") }
                }
                if !why.isEmpty {
                    let line =
                        "seed \(seed &+ offset) (min coefficient \(minimum)) \(why): default \(with.status) \(ow ?? .nan) "
                        + "violation \(String(describing: with.violation)); without M2 \(without.status) \(oo ?? .nan) "
                        + "violation \(String(describing: without.violation)); P2 \(pre.statistics.fired(.redundantRows)) "
                        + "P3 \(pre.statistics.fired(.forcingRows)) P4 \(pre.statistics.fired(.dominatedColumns)) "
                        + "M1 \(pre.statistics.fired(.boundTightening))"
                    differing.append(line)
                    differingSeeds.append(seed &+ offset)
                    print("REVIEW-PRE22 H \(method) \(line)")
                }
            }
        }
        print(
            "REVIEW-PRE22 H \(method): \(models) models; P2 fired on \(fired[0]), P3 on \(fired[1]), P4 on \(fired[2]);",
            "optimal by default \(optimal); differ \(differing.count)")
        // Measured: none of 600 differs, with either node engine. Until 2026-12-23 it was
        // [20 234]: the default search answered "optimal" there, at a point the incumbent rule
        // admits (the model's own anchor is feasible), and the search without M2 "infeasible"
        // (its root presolve, M1 without M2, makes a column's bounds cross:
        // `theModelOfSeed20234`), filed with the PRE-21 review's seed 119. The presolve does not
        // take such ends for a proof any more (`PresolveVerdict.swift`); both answer
        // −4980588008.538, as HiGHS 1.16.1 does with its presolve. (Of the 600, all of which
        // have a point, the default search had called 7 others infeasible, with M2 and without.)
        //
        // Since 2026-12-24 one differs again, [20 206], by its objective: 3997.8528 by default and
        // 3997.8646 without M2, 2.9e-6 of it (`[]` until then). Rule M1 no longer writes an end
        // that it knows too coarsely as it computed it (specification v0.2 §13.17 item 92): x2
        // gets its upper end moved out by 4e-7, row 3, which gave it, is then freed by P2, and the
        // engine stops x2 on the end, 5.5e-10 beyond row 3. The point is within every tolerance;
        // HiGHS 1.16.1 has 3997.86477 with its presolve and 3996.74713 without. That the default
        // answer is not the model's own to 1e-6 is a finding of that repair and has its failing
        // test: `LargeSidesRepairSearchFindingTests`.
        #expect(differingSeeds == [20_206], "\(differing)")
    }

    /// Question F. The tests of M1 that list every point now run without P4; nothing checks
    /// that the default presolve, P4 in, keeps the optimum on fractional data. The dyadic
    /// family of the PRE-21 probe (1500 pure-integer models, exact row sums): the optimum by
    /// enumeration of the model as given against that of the default `.boundsOnly` presolve's
    /// problem; the presolved optimum's point must be a point of the model.
    @Test func theDefaultPresolveKeepsTheOptimumOnDyadicData() {
        var models = 0, compared = 0, differ = 0, outside = 0, infeasibleWrongly = 0, p4 = 0
        for seed in 0..<UInt64(1500) {
            let (lp, _) = PRE21ReviewModels.model(seed: seed, mixed: false, dyadic: true)
            models += 1
            let pre = Presolve.run(lp, mode: .boundsOnly)
            if pre.statistics.fired(.dominatedColumns) > 0 { p4 += 1 }
            guard let points = IntegerEnumeration.feasiblePoints(of: lp) else { continue }
            let exact = points.filter { PRE21ReviewModels.nearlyExact($0, lp, relative: 0) }
            guard let best = exact.min(by: { lp.objective(at: $0) < lp.objective(at: $1) }) else { continue }
            compared += 1
            guard case .reduced = pre.outcome else {
                infeasibleWrongly += 1
                print("REVIEW-PRE22 F-dyadic seed \(seed): presolve \(pre.outcome) with an exact point")
                continue
            }
            let inside = exact.filter { x in (0..<lp.n).allSatisfy { x[$0] >= pre.reduced.xl[$0] && x[$0] <= pre.reduced.xu[$0] } }
            guard let after = inside.min(by: { lp.objective(at: $0) < lp.objective(at: $1) }) else {
                outside += 1
                print("REVIEW-PRE22 F-dyadic seed \(seed): no exact point inside the presolved box")
                continue
            }
            let (a, b) = (lp.objective(at: after), lp.objective(at: best))
            if abs(a - b) > 1e-9 * Swift.max(1, abs(b)) {
                differ += 1
                print("REVIEW-PRE22 F-dyadic seed \(seed): best exact objective \(b), inside the presolved box \(a)")
            }
        }
        print(
            "REVIEW-PRE22 F-dyadic: \(models) models, \(compared) with an exact point, P4 fired on \(p4);",
            "optimum lost \(differ), no point left \(outside), wrongly infeasible \(infeasibleWrongly)")
        #expect(differ == 0 && outside == 0 && infeasibleWrongly == 0)
    }

    /// Question H, the one model of 600 whose status differs (seed 20 234, coefficients down
    /// to 1e-6): the answers with each member taken out, without M1, the anchor's objective,
    /// and the model written as MPS for HiGHS (`review/highs/h-20234.mps`).
    @Test func theModelOfSeed20234() async throws {
        let (lp, anchor) = PRE21ReviewModels.model(seed: 20_234, mixed: true, minimumCoefficient: 0)
        let mps = MPSFormat.write(lp)
        try mps.write(toFile: "/private/tmp/claude-501/s/894850763072/scratchpad/pre22/review/highs/h-20234.mps", atomically: true, encoding: .utf8)
        let anchorViolation = Violation(of: anchor, on: lp)
        print("REVIEW-PRE22 H20234 anchor objective \(lp.objective(at: anchor)) violation \(anchorViolation) anchor \(anchor)")
        print("REVIEW-PRE22 H20234 xl \(lp.xl) xu \(lp.xu) rl \(lp.rl) ru \(lp.ru) integer \(lp.integerColumns)")
        let sets: [(String, Rules)] = [
            ("default", .all), ("without M2", Rules.all.subtracting(Self.m2)),
            ("without P2", Rules.all.subtracting(.redundantRows)), ("without P3", Rules.all.subtracting(.forcingRows)),
            ("without P4", Rules.all.subtracting(.dominatedColumns)), ("without M1", Rules.all.subtracting(.boundTightening)),
            ("without M1 and M2", Rules.all.subtracting(Self.m2).subtracting(.boundTightening)),
        ]
        for (name, rules) in sets {
            let pre = Presolve.run(lp, tolerances: Simplex(.primal).searchTolerances, mode: .boundsOnly, options: .init(rules: rules))
            let r = try await BranchAndBound(deterministic: true, presolveRules: rules).solve(lp)
            print(
                "REVIEW-PRE22 H20234 \(name): presolve \(pre.outcome); search \(r.status) \(r.primal.map { lp.objective(at: $0) } ?? .nan)",
                "violation \(String(describing: r.violation)); x \(String(describing: r.primal))")
        }
    }

    /// Question C. The session's "kind 3" answer is one the incumbent rule admits on the problem
    /// as given (the rule of §9.5, written in `IncumbentRule`), and the root presolve hands on
    /// no record of a column that improves forever there.
    @Test func theKind3AnswerIsWithinTheIncumbentRule() async throws {
        let mixed = RowAgainstABoundModels.Neighbour.merge(5e-8).lp(integer: true)
        let r = try await BranchAndBound(deterministic: true).solve(mixed)
        let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
        let admitted = r.primal.map { IncumbentRule.admits($0, on: mixed, feasibility: feasibility) } ?? false
        print("REVIEW-PRE22 kind3 rule: \(r.status) x \(String(describing: r.primal)) admitted on the problem as given: \(admitted)")
        #expect(r.status == .optimal && admitted)
    }

    /// Question C, a maximisation model: the default search against the search without M2 on
    /// 150 mixed models of the probe with the objective maximised (the stored cost negated).
    @Test func maximisedModelsAnswerAsWithoutM2() async throws {
        var differ: [UInt64] = [], p4 = 0
        for seed in 0..<UInt64(150) {
            let (base, _) = PRE21ReviewModels.model(seed: seed &+ 30_000, mixed: true, minimumCoefficient: 1)
            let lp = CompiledLP(
                a: base.a, c: base.c, sense: .maximize, xl: base.xl, xu: base.xu, rl: base.rl, ru: base.ru,
                integerColumns: base.integerColumns)
            if Presolve.run(lp, mode: .boundsOnly).statistics.fired(.dominatedColumns) > 0 { p4 += 1 }
            let with = try await BranchAndBound(deterministic: true).solve(lp)
            let without = try await BranchAndBound(deterministic: true, presolveRules: Rules.all.subtracting(Self.m2)).solve(lp)
            let a = with.primal.map { lp.objective(at: $0) }, b = without.primal.map { lp.objective(at: $0) }
            var same = with.status == without.status
            // Two answers `.unbounded` agree: since group UNB-01 each carries a feasible point of
            // its own, and the objective at such a point is no answer to compare.
            if same, with.status != .unbounded, let a, let b, abs(a - b) > 1e-6 * Swift.max(1, abs(a), abs(b)) { same = false }
            if !same {
                differ.append(seed &+ 30_000)
                print("REVIEW-PRE22 max seed \(seed &+ 30_000): default \(with.status) \(a ?? .nan); without M2 \(without.status) \(b ?? .nan)")
            }
        }
        print("REVIEW-PRE22 max: 150 maximised models, P4 fired on \(p4), differ \(differ.count)")
        // Until 2026-12-23 it was []: on seed 30 117 both said "infeasible", the default by its
        // presolve. The default now answers −110657719.7477, the best of the 54 integer points
        // by enumeration in exact arithmetic (its row, with a side of 1.2e12, is missed by 8.6e-14
        // of the side). Without M2 the engine still calls the root LP infeasible, over the box
        // M1 has left: `theSearchWithoutM2FindsThePointOfAModelOfATrillion`. (HiGHS 1.16.1,
        // whose tolerance is absolute, says "Infeasible" with presolve and without.)
        // Read again on 2026-12-24, when it was [30_117]: since the engine's repair of that day
        // (`SimplexEngine+RowSides.swift`, specification v0.2 §13.17 item 86) the search without
        // M2 finds the point too, −110657720.25 beside the default's −110657719.75, which this
        // comparison takes for one answer (`theSearchWithoutM2FindsThePointOfAModelOfATrillion`
        // is green). The old line: #expect(differ == [30_117], "\(differ)")
        #expect(differ == [], "\(differ)")
    }

    /// Question F, `thePointTheTreeRefusesIsRefusedByTheRowsAsGiven`: its subject is what the
    /// tree refuses. Since PRE-22.5 the tree's problem is the default presolve's, with rows
    /// freed. Does the incumbent rule on that problem still refuse the point?
    @Test func theTreeStillRefusesThePointOfAggregation11() {
        let lp = MIRCutTests.aggregationModel(11)
        let tolerances = Simplex(.primal).searchTolerances
        let byDefault = Presolve.run(lp, tolerances: tolerances, mode: .boundsOnly)
        let rounded = [1.0, 2.0, 2.0, 1.0, 1.0, 3.1100517346503684, 0.0, 0.0, -1.2161708883169402]
        let onSearch = IncumbentRule.admits(rounded, on: byDefault.reduced, feasibility: tolerances.primalFeasibility)
        print("REVIEW-PRE22 agg11: admitted on the default search's problem: \(onSearch); rl \(byDefault.reduced.rl) ru \(byDefault.reduced.ru)")
        #expect(!onSearch)
    }
}

@Suite("PRE-22 review: the cost of M2 at the root")
struct ReviewPRE22CostTests {
    typealias Rules = Presolve.Options.Rules
    static let withoutM2 = Rules.all.subtracting([.redundantRows, .forcingRows, .dominatedColumns])
    static let names = ["p0033", "stein27", "stein45", "enigma", "lseu", "mod008", "flugpl", "egout", "misc03", "p0201"]

    static func seconds(_ d: Duration) -> Double {
        Double(d.components.seconds) + Double(d.components.attoseconds) * 1e-18
    }

    /// The default root presolve and the one without the three members, timed (best of 3),
    /// and the default at 20 passes against 100 (whether the passes stop at the limit).
    static func measure(_ name: String, _ lp: CompiledLP) -> Bool {
        let clock = ContinuousClock()
        var with = Presolve.run(lp, mode: .boundsOnly)
        var without = with
        var tWith = Double.infinity, tWithout = Double.infinity
        for _ in 0..<3 {
            tWith = Swift.min(tWith, seconds(clock.measure { with = Presolve.run(lp, mode: .boundsOnly) }))
            tWithout = Swift.min(tWithout, seconds(clock.measure { without = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.withoutM2)) }))
        }
        let long = Presolve.run(lp, mode: .boundsOnly, options: .init(maxPasses: 100))
        let capped = long.reduced != with.reduced
        print(
            "REVIEW-PRE22 cost \(name): m \(lp.m) n \(lp.n); default \(with.outcome) \(tWith) s,",
            "P2 \(with.statistics.fired(.redundantRows)) P3 \(with.statistics.fired(.forcingRows)) P4 \(with.statistics.fired(.dominatedColumns))",
            "M1 \(with.statistics.fired(.boundTightening)); without M2 \(without.outcome) \(tWithout) s; differs at 100 passes: \(capped)")
        return capped
    }

    @Test func theRootPresolveOnMIPLIB3() throws {
        for name in Self.names {
            guard let lp = try Corpora.loadMIPLIB3(name) else {
                Issue.record("\(name) missing")
                continue
            }
            #expect(!Self.measure(name, lp), "\(name)")
        }
    }

    /// The model of 3000 rows of the PRE-21 review (`BoundTighteningReviewCostTests`).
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
        #expect(!Self.measure("sparse3000", lp))
    }
}
