// Review of the whole group DEF-01 (specification v0.2 §13.1, defense D1, row DEF-01.8): the
// certified postsolve as it stands after its repair pass and the repair of the regression
// (`REP-cutoff`). Findings are bare failing tests, red on purpose; confirmations are green.
// No repair. Target: ZTronLPSimplexTests. The parts that need a search or the interior point
// are in the files of the same name of `ZTronLPBranchAndBoundTests` and
// `ZTronLPInteriorPointTests`.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPTestSupport
@testable import ZTronLPSimplex

enum ReviewDEF01Group {
    /// A healthy LP with a known optimum, none of the group's own family: the recipe of
    /// `PresolveRoundTripTests.everyPlantInstance` on other seeds, with the magnitudes of rows
    /// and columns spread over 0, 2, 4, 6 or 8 decades.
    static func healthy(_ s: Int) -> PlantedInstance {
        var options = ConstructedOptions()
        options.degenerate = s % 5 == 1
        options.freeColumns = s % 5 == 2
        options.rangeRows = s % 5 == 3
        options.maximize = s % 5 == 4
        options.scaleSpread = [0, 2, 4, 6, 8][(s / 5) % 5]
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + s % 9, columns: 20 + s % 13, seed: 50_000 + UInt64(s), options: options)
        let rows = InstanceGenerator.planted(base, rows: 6, seed: 60_000 + UInt64(s), kinds: PlantedRowKind.allCases)
        return InstanceGenerator.planted(rows, columns: 14, seed: 70_000 + UInt64(s), kinds: PlantedColumnKind.everyKind)
    }

    /// The largest excess over a bound of a column or a row, by the rule of the independent
    /// checker of §13.4 (bounds and rows to 1e-6·max(1, |bound|)), here in doubles: the excess
    /// over what the rule allows, 0 where the point is accepted.
    static func checkerMiss(_ lp: CompiledLP, _ x: [Double]) -> Double {
        var activity = [Double](repeating: 0, count: lp.m)
        var worst = 0.0
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { activity[Int(lp.a.rowIndex[p])] += lp.a.values[p] * x[j] }
            if lp.xl[j].isFinite { worst = Swift.max(worst, lp.xl[j] - x[j] - 1e-6 * Swift.max(1, Swift.abs(lp.xl[j]))) }
            if lp.xu[j].isFinite { worst = Swift.max(worst, x[j] - lp.xu[j] - 1e-6 * Swift.max(1, Swift.abs(lp.xu[j]))) }
        }
        for i in 0..<lp.m {
            if lp.rl[i].isFinite { worst = Swift.max(worst, lp.rl[i] - activity[i] - 1e-6 * Swift.max(1, Swift.abs(lp.rl[i]))) }
            if lp.ru[i].isFinite { worst = Swift.max(worst, activity[i] - lp.ru[i] - 1e-6 * Swift.max(1, Swift.abs(lp.ru[i]))) }
        }
        return worst
    }

    /// What a point and row duals (minimization form) are worth as a pair, by weak duality
    /// and nothing of the package's measure: the objective of the point, the objective of
    /// the duals (each reduced cost on the bound its sign names), and the largest reduced
    /// cost, beyond 1e-6·max(1, its terms), that names a bound which is not there.
    static func pair(_ lp: CompiledLP, x: [Double], y: [Double]) -> (primal: Double, dual: Double, unbounded: Double) {
        var primal = 0.0, dual = 0.0, worst = 0.0
        guard x.count == lp.n, y.count == lp.m else { return (.nan, .nan, .infinity) }
        for j in 0..<lp.n {
            primal += lp.c[j] * x[j]
            var d = lp.c[j]
            var terms = Swift.abs(lp.c[j])
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let part = lp.a.values[p] * y[Int(lp.a.rowIndex[p])]
                d -= part
                terms += Swift.abs(part)
            }
            let bound = d > 0 ? lp.xl[j] : lp.xu[j]
            if bound.isFinite { dual += d * bound } else if Swift.abs(d) > 1e-6 * Swift.max(1, terms) { worst = Swift.max(worst, Swift.abs(d)) }
        }
        for i in 0..<lp.m {
            let bound = y[i] > 0 ? lp.rl[i] : lp.ru[i]
            if bound.isFinite { dual += y[i] * bound } else if Swift.abs(y[i]) > 1e-6 { worst = Swift.max(worst, Swift.abs(y[i])) }
        }
        return (primal, dual, worst)
    }

    /// Whether duals are no optimal duals beside the point: a bound that is not there is
    /// named, or the two objectives are apart by more than 1e-6 relative.
    static func isNoOptimalPair(_ lp: CompiledLP, x: [Double], y: [Double]) -> Bool {
        let p = pair(lp, x: x, y: y)
        return p.unbounded > 0 || Swift.abs(p.primal - p.dual) > 1e-6 * Swift.max(1, Swift.abs(p.primal))
    }

    static func kind(_ step: Presolve.Step) -> String { String("\(step)".prefix { $0 != "(" }) }

    static func minimized(_ values: [Double]?, _ lp: CompiledLP) -> [Double] {
        let flip: Double = lp.sense == .maximize ? -1 : 1
        return (values ?? []).map { flip * $0 }
    }

    static func reducedAnswer(_ pre: Presolve) async throws -> (x: [Double], y: [Double], d: [Double], basis: Basis)? {
        guard pre.reduced.m > 0 || pre.reduced.n > 0 else { return ([], [], [], Basis(status: [], basic: [])) }
        let answer = try await Simplex(.dual, presolve: false).solve(pre.reduced)
        guard answer.status == .optimal else { return nil }
        return (answer.primal ?? [], minimized(answer.dual, pre.reduced), minimized(answer.reducedCosts, pre.reduced), answer.basis)
    }

    static func seconds(_ body: () -> Void) -> Double {
        let start = DispatchTime.now().uptimeNanoseconds
        body()
        return Double(DispatchTime.now().uptimeNanoseconds - start) * 1e-9
    }

    static func relative(_ value: Double?, _ reference: Double) -> Double {
        Swift.abs((value ?? .nan) - reference) / Swift.max(1, Swift.abs(reference))
    }
}

/// What the review measured and found to hold. The numbers are printed (`DEF01G …`).
@Suite struct ReviewDEF01GroupConfirmationTests {
    typealias G = ReviewDEF01Group

    /// Point 3, the measure against a right answer: of 2,000 healthy seeded LPs with a known
    /// optimum (none of the group's family; dual and primal method in turn) the 1,200 whose
    /// rows and columns are spread over 0, 2 or 4 decades. Counted: the answers, the second
    /// solves, the answers refused. The 800 over 6 and 8 decades are the finding
    /// `aHealthyAnswerIsNotLostToTheSecondSolve`: on 2026-12-24 the 2,000 together had 45
    /// second solves and 23 solves without an answer, all of them there.
    @Test(arguments: 0..<8) func healthySolvesAreNotSolvedAgain(chunk: Int) async throws {
        var solved = 0, optimal = 0, off = 0, checks = 0, repairs = 0, kept = 0, refused = 0
        var notes: [String] = []
        var worstOff = 0.0
        for s in stride(from: chunk, to: 2000, by: 8) where (s / 5) % 5 <= 2 {
            let planted = G.healthy(s)
            let lp = planted.lp
            let method: Simplex.Method = s % 2 == 0 ? .dual : .primal
            let answer = try await Simplex(method).solve(lp)
            solved += 1
            checks += answer.postsolveChecks
            repairs += answer.postsolveRepairs
            if answer.postsolveViolation != nil && answer.postsolveRepairs == 0 { kept += 1 }
            let error = G.relative(answer.objectiveValue, planted.objective)
            if answer.status == .optimal { optimal += 1 } else { refused += 1 }
            if answer.status == .optimal && error > 1e-6 { off += 1; worstOff = Swift.max(worstOff, error) }
            if answer.status != .optimal || error > 1e-6 || answer.postsolveRepairs > 0 || answer.postsolveViolation != nil {
                let plain = try await Simplex(method, presolve: false).solve(lp)
                let miss = answer.primal.map { G.checkerMiss(lp, $0) } ?? .nan
                notes.append(
                    "s\(s) \(method) spread \([0, 2, 4, 6, 8][(s / 5) % 5]): \(answer.status) off \(error) repairs \(answer.postsolveRepairs) violation \(String(describing: answer.postsolveViolation)) checker miss \(miss); without presolve \(plain.status) off \(G.relative(plain.objectiveValue, planted.objective)); \(answer.defenses.map(\.detail))")
            }
        }
        print("DEF01G healthy chunk \(chunk): solved \(solved), optimal \(optimal), not optimal \(refused), objective off \(off) (worst \(worstOff)), measured \(checks), second solves \(repairs), violations kept without a second solve \(kept)")
        for note in notes { print("DEF01G healthy note: \(note)") }
        #expect(repairs == 0 && refused == 0 && off == 0, "\(notes)")
    }

    /// Point 3, netlib, and point 7 there: second solves, and what the measure costs beside
    /// the solve it follows (the measure alone, best of five).
    @Test func netlibIsNotSolvedAgain() async throws {
        var repairs = 0, wrong = 0
        var solveSeconds = 0.0, measureSeconds = 0.0
        for name in NetlibFixtures.names {
            let lp = try NetlibFixtures.load(name)
            guard let reference = ReferenceValues.netlib(named: name) else { continue }
            let pre = Presolve.run(lp.relaxed(), tolerances: .default, mode: .full)
            for method in [Simplex.Method.dual, .primal] {
                let answer = try await Simplex(method).solve(lp)
                let error = G.relative(answer.objectiveValue, reference.optimalObjective)
                repairs += answer.postsolveRepairs
                if answer.status != .optimal || error > 1e-6 { wrong += 1 }
                var measure = Double.infinity
                for _ in 0..<5 {
                    measure = Swift.min(measure, G.seconds {
                        _ = Simplex.postsolveViolation(
                            of: answer, on: lp.relaxed(), tolerances: .default, quotients: pre.postsolveQuotients)
                    })
                }
                solveSeconds += answer.seconds
                measureSeconds += measure
                print("DEF01G netlib \(name) \(method): \(answer.status) off \(error), steps \(pre.stepCount), measured \(answer.postsolveChecks), second solves \(answer.postsolveRepairs), solve \(answer.seconds) s, measure alone \(measure) s")
            }
        }
        print("DEF01G netlib: second solves \(repairs), wrong \(wrong), solves \(solveSeconds) s, measures \(measureSeconds) s, share \(measureSeconds / solveSeconds)")
        #expect(repairs == 0 && wrong == 0)
    }

    /// Point 7: the measure beside the solve on 200 LPs of the review, and alone on a model
    /// of 100,000 entries (a transport problem, 450 rows, 50,000 columns; the measure reads
    /// the matrix, not the answer).
    @Test func theMeasureCostsLittleBesideTheSolve() async throws {
        var solveSeconds = 0.0, measureSeconds = 0.0
        for s in 0..<200 {
            let lp = G.healthy(s).lp
            let answer = try await Simplex(.dual).solve(lp)
            let pre = Presolve.run(lp.relaxed(), tolerances: .default, mode: .full)
            var measure = Double.infinity
            for _ in 0..<3 {
                measure = Swift.min(measure, G.seconds {
                    _ = Simplex.postsolveViolation(of: answer, on: lp.relaxed(), tolerances: .default, quotients: pre.postsolveQuotients)
                })
            }
            solveSeconds += answer.seconds
            measureSeconds += measure
        }
        let large = InstanceGenerator.transport(sources: 200, sinks: 250, seed: 1)
        let x = [Double](repeating: 0, count: large.n), y = [Double](repeating: 0, count: large.m)
        let status = [BasisStatus](repeating: .atLower, count: large.n) + [BasisStatus](repeating: .basic, count: large.m)
        var alone = Double.infinity
        for _ in 0..<3 {
            alone = Swift.min(alone, G.seconds {
                _ = large.optimalityViolation(
                    x: x, y: y, d: large.reducedCosts(forDuals: y), status: status, tolerances: .default,
                    quotients: PostsolveQuotients())
            })
        }
        print("DEF01G cost: 200 LPs, solves \(solveSeconds) s, measures \(measureSeconds) s, share \(measureSeconds / solveSeconds); a model of \(large.nnz) entries: the measure alone \(alone) s (debug build)")
        #expect(measureSeconds < solveSeconds)
    }

    /// Point 6: with the audit off nothing of it runs (no snapshots, the answer bit for bit
    /// that of an audited solve), and on healthy LPs over 0, 2 and 4 decades the audit names
    /// no step: 180 of the 300 LPs of the 2026-12-24 run. The 60 over 8 decades are the
    /// finding `theAuditNamesNoStepOfAHealthySolveOverEightDecades`.
    @Test func theAuditNamesNoStepOfAHealthySolve() async throws {
        var context = SolveContext()
        context.audit = [.presolve]
        var named = 0, different = 0, solved = 0
        var notes: [String] = []
        for s in 0..<300 where ((s * 3 + 1) / 5) % 5 <= 2 {
            let lp = G.healthy(s * 3 + 1).lp
            let plain = try await Simplex(.dual).solve(lp)
            let audited = try await Simplex(.dual).solve(lp, context: context)
            solved += 1
            if case .numericalFailure(let text) = audited.status, text.contains("presolve audit") {
                named += 1
                notes.append("s\(s * 3 + 1): \(text)")
            } else if audited.status != plain.status || audited.primal != plain.primal || audited.dual != plain.dual
                || audited.objectiveValue != plain.objectiveValue || audited.basis.status != plain.basis.status {
                different += 1
                notes.append("s\(s * 3 + 1): audited \(audited.status), plain \(plain.status)")
            }
            #expect(Presolve.run(lp.relaxed(), tolerances: .default, mode: .full).snapshots == nil)
        }
        print("DEF01G audit healthy: \(solved) solves, a step named on \(named), another answer on \(different)")
        for note in notes { print("DEF01G audit healthy note: \(note)") }
        #expect(named == 0 && different == 0, "\(notes)")
    }

    /// Point 6, memory: the snapshots of an audited presolve of a model of 100,000 entries
    /// (transport, 450 rows, 50,000 columns) with 100 fixed columns, counted from the arrays.
    @Test func whatTheSnapshotsOfALargeModelWeigh() {
        let base = InstanceGenerator.transport(sources: 200, sinks: 250, seed: 1)
        var xl = base.xl, xu = base.xu
        for j in 0..<100 { xu[j * 400] = xl[j * 400] }
        let lp = base.withColumnBounds(xl: xl, xu: xu)
        var asked = Presolve.Options()
        asked.keepsSnapshots = true
        var kept: Presolve? = nil
        let with = G.seconds { kept = Presolve.run(lp, tolerances: .default, mode: .full, options: asked) }
        let without = G.seconds { _ = Presolve.run(lp, tolerances: .default, mode: .full) }
        let snapshots = kept?.snapshots ?? []
        let bytes = snapshots.reduce(0) { $0 + 8 * ($1.xl.count + $1.xu.count + $1.c.count + $1.rl.count + $1.ru.count) + $1.columnActive.count + $1.rowActive.count }
        let perStep = snapshots.isEmpty ? 0 : bytes / snapshots.count
        let atBudget = 50_000_000 / (lp.m + lp.n)
        print("DEF01G snapshots: \(lp.nnz) entries, m \(lp.m), n \(lp.n), steps \(kept?.stepCount ?? -1), snapshots \(snapshots.count), bytes \(bytes) (\(perStep) a step); the budget allows \(atBudget) steps = \(atBudget * perStep) bytes; presolve \(with) s with, \(without) s without")
        #expect(!snapshots.isEmpty)
    }
}

/// Planted faults (point 3 and point 6), confirmations: each test prints its counts by step
/// kind. The moved value under the `.milp` rules is the finding
/// `aMovedMergedColumnIsSeenUnderTheMILPRules`.
extension ReviewDEF01GroupConfirmationTests {

    struct Count {
        var steps = 0, restoresADual = 0, moved = 0, wrong = 0, seen = 0, unseenWrongAnswer = 0, repairedRight = 0
        var auditNamed = 0, auditOther = 0, auditNone = 0, auditNoSnapshots = 0
    }

    /// The hook of DEF-01.5 at every step of 40 instances, under the default rules and
    /// under `.milp` (doubleton equations): which kinds restore a dual, where turning it
    /// moves a dual and leaves duals that are no optimal duals (judged by weak duality, not
    /// by the measure), whether the solve sees it (a second solve), whether the answer that
    /// leaves is right, and whether the replay of DEF-01.8 names the step.
    @Test(arguments: [false, true]) func theHookAtEveryStepKind(milp: Bool) async throws {
        var counts: [String: Count] = [:]
        var notes: [String] = []
        for seed in 0..<40 {
            var options = ConstructedOptions()
            options.degenerate = seed % 5 == 1
            options.freeColumns = seed % 5 == 2
            options.rangeRows = seed % 5 == 3
            options.maximize = seed % 5 == 4
            let base = InstanceGenerator.constructedOptimum(
                rows: 8 + seed % 9, columns: 20 + seed % 13, seed: 90_000 + UInt64(seed), options: options)
            let rows = InstanceGenerator.planted(base, rows: 6, seed: 91_000 + UInt64(seed), kinds: PlantedRowKind.allCases)
            let planted = InstanceGenerator.planted(
                rows, columns: 14, seed: 92_000 + UInt64(seed), kinds: milp ? PlantedColumnKind.plantable : PlantedColumnKind.everyKind)
            let lp = planted.lp
            var asked = Presolve.Options()
            if milp { asked.rules = .milp }
            let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: asked)
            var strategy = Simplex(.dual)
            strategy.presolveOptions = asked
            let clean = try await strategy.solve(lp)
            guard clean.status == .optimal, clean.postsolveChecks == 1, clean.postsolveRepairs == 0, let x = clean.primal,
                pre.unboundedColumn == nil, let reduced = try await G.reducedAnswer(pre)
            else {
                notes.append("seed \(seed): passed over (\(clean.status), repairs \(clean.postsolveRepairs))")
                continue
            }
            let expanded = pre.expandDual(reduced.y)
            let cleanPair = G.pair(lp, x: x, y: expanded)
            for k in 0..<pre.stepCount {
                let kind = G.kind(pre.steps[k])
                var count = counts[kind] ?? Count()
                defer { counts[kind] = count }
                count.steps += 1
                if Presolve.restoredDualRow(of: pre.steps[k]) != nil { count.restoresADual += 1 }
                var faulty = pre
                faulty.postsolveFault = .flipDual(step: k)
                let turned = faulty.expandDual(reduced.y)
                let moved = zip(expanded, turned).map { Swift.abs($0 - $1) }.max() ?? 0
                guard moved > 1e-6 else { continue }
                count.moved += 1
                let turnedPair = G.pair(lp, x: x, y: turned)
                let gap = Swift.abs(turnedPair.primal - turnedPair.dual)
                guard G.isNoOptimalPair(lp, x: x, y: turned), !G.isNoOptimalPair(lp, x: x, y: expanded),
                    gap > 100 * Swift.abs(cleanPair.primal - cleanPair.dual) || turnedPair.unbounded > 0
                else { continue }
                count.wrong += 1
                var hooked = strategy
                hooked.presolveOptions.postsolveFault = .flipDual(step: k)
                let answer = try await hooked.solve(lp)
                let name = "seed \(seed)\(milp ? " milp" : ""), step \(k) of \(pre.stepCount) (\(kind))"
                if answer.postsolveRepairs == 1 {
                    count.seen += 1
                    let right = answer.status == .optimal && G.relative(answer.objectiveValue, planted.objective) <= 1e-7
                        && !G.isNoOptimalPair(lp, x: answer.primal ?? [], y: G.minimized(answer.dual, lp))
                    if right { count.repairedRight += 1 } else {
                        notes.append("\(name): seen, and the answer is \(answer.status) \(answer.objectiveValue ?? .nan) for \(planted.objective)")
                    }
                } else if answer.status == .optimal, G.isNoOptimalPair(lp, x: answer.primal ?? [], y: G.minimized(answer.dual, lp)) {
                    count.unseenWrongAnswer += 1
                    let p = G.pair(lp, x: answer.primal ?? [], y: G.minimized(answer.dual, lp))
                    notes.append("\(name): NOT seen; the answer leaves optimal with duals worth \(p.dual) beside a point worth \(p.primal), a missing bound named by \(p.unbounded); moved \(moved)")
                }
                // The replay of DEF-01.8 on the same fault.
                var audited = asked
                audited.keepsSnapshots = true
                audited.postsolveFault = .flipDual(step: k)
                let replay = Presolve.run(lp, tolerances: .default, mode: .full, options: audited)
                if replay.snapshots == nil {
                    count.auditNoSnapshots += 1
                } else if let found = replay.auditedExpand(x: reduced.x, y: reduced.y, d: reduced.d, basis: reduced.basis) {
                    if found.index == k { count.auditNamed += 1 } else {
                        count.auditOther += 1
                        notes.append("\(name): the replay names step \(found.index) (\(found.rule.name))")
                    }
                } else {
                    count.auditNone += 1
                    notes.append("\(name): the replay names no step")
                }
            }
        }
        for (kind, c) in counts.sorted(by: { $0.key < $1.key }) {
            print("DEF01G hook\(milp ? " milp" : "") \(kind): steps \(c.steps), restore a dual \(c.restoresADual), turning moves a dual \(c.moved), leaves no optimal pair \(c.wrong), seen \(c.seen), answer right after it \(c.repairedRight), not seen and wrong duals leave \(c.unseenWrongAnswer); replay: names the step \(c.auditNamed), another \(c.auditOther), none \(c.auditNone), no snapshots \(c.auditNoSnapshots)")
        }
        for note in notes { print("DEF01G hook note: \(note)") }
        let wrong = counts.values.reduce(0) { $0 + $1.wrong }
        let seen = counts.values.reduce(0) { $0 + $1.seen }
        let right = counts.values.reduce(0) { $0 + $1.repairedRight }
        #expect(wrong > 0 && seen == wrong && right == seen, "\(wrong) wrong, \(seen) seen, \(right) right after the second solve")
    }

    /// The hook has no fault of a value. The measure itself, then, at every step kind that
    /// gives a column its value back: the column's value of a clean answer is moved by
    /// 1e-3·max(1, |x|) (inside its bounds where one direction allows it), and the measure is
    /// asked with the presolve's quotients. Wrong, judged without the measure: the point
    /// misses a bound or a row by the checker's rule, or costs more than 1e-6 relative more
    /// or less.
    @Test(arguments: [false]) func aMovedValueAtEveryStepKind(milp: Bool) async throws {
        struct Moved { var columns = 0, wrong = 0, seen = 0, unseen = 0 }
        var counts: [String: Moved] = [:]
        var notes: [String] = []
        for seed in 0..<40 {
            var options = ConstructedOptions()
            options.degenerate = seed % 5 == 1
            options.freeColumns = seed % 5 == 2
            options.rangeRows = seed % 5 == 3
            options.maximize = seed % 5 == 4
            options.scaleSpread = seed >= 20 ? 4 : 0
            let base = InstanceGenerator.constructedOptimum(
                rows: 8 + seed % 9, columns: 20 + seed % 13, seed: 93_000 + UInt64(seed), options: options)
            let rows = InstanceGenerator.planted(base, rows: 6, seed: 94_000 + UInt64(seed), kinds: PlantedRowKind.allCases)
            let planted = InstanceGenerator.planted(
                rows, columns: 14, seed: 95_000 + UInt64(seed), kinds: milp ? PlantedColumnKind.plantable : PlantedColumnKind.everyKind)
            let lp = planted.lp
            var asked = Presolve.Options()
            if milp { asked.rules = .milp }
            let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: asked)
            var strategy = Simplex(.dual)
            strategy.presolveOptions = asked
            let clean = try await strategy.solve(lp)
            guard clean.status == .optimal, clean.postsolveViolation == nil, let x = clean.primal else { continue }
            let y = G.minimized(clean.dual, lp), d = G.minimized(clean.reducedCosts, lp)
            let objective = lp.internalObjective(at: x)
            for k in 0..<pre.stepCount {
                let kind = G.kind(pre.steps[k])
                var columns: [Int] = []
                switch pre.steps[k] {
                case .fixedColumn(let column, _), .emptyColumn(let column, _, _), .dominatedColumn(let column, _, _):
                    columns = [column]
                case .slackColumn(let column, _, _, _, _, _, _): columns = [column]
                case .freeColumnSingleton(let column, _, _, _, _): columns = [column]
                case .mergedColumn(let kept, let removed, _, _, _, _, _): columns = [kept, removed]
                case .doubleton(_, let removed, _, _): columns = [removed]
                case .forcingRow(_, _, let forced): columns = forced.prefix(1).map(\.column)
                default: break
                }
                for column in columns {
                    var count = counts[kind] ?? Moved()
                    defer { counts[kind] = count }
                    count.columns += 1
                    let step = 1e-3 * Swift.max(1, Swift.abs(x[column]))
                    var moved = x
                    if x[column] + step <= lp.xu[column] { moved[column] += step } else { moved[column] -= step }
                    let wrong = G.checkerMiss(lp, moved) > 0
                        || Swift.abs(lp.internalObjective(at: moved) - objective) > 1e-6 * Swift.max(1, Swift.abs(objective))
                    guard wrong else { continue }
                    count.wrong += 1
                    let seen = lp.optimalityViolation(
                        x: moved, y: y, d: d, status: clean.basis.status, tolerances: .default, quotients: pre.postsolveQuotients)
                    if seen != nil { count.seen += 1 } else {
                        count.unseen += 1
                        notes.append("seed \(seed)\(milp ? " milp" : ""), step \(k) (\(kind)), column \(column): moved by \(moved[column] - x[column]), checker miss \(G.checkerMiss(lp, moved)), objective \(lp.internalObjective(at: moved)) for \(objective): the measure passes it")
                    }
                }
            }
        }
        for (kind, c) in counts.sorted(by: { $0.key < $1.key }) {
            print("DEF01G moved value\(milp ? " milp" : "") \(kind): columns \(c.columns), wrong \(c.wrong), seen \(c.seen), passed \(c.unseen)")
        }
        for note in notes { print("DEF01G moved value note: \(note)") }
        let unseen = counts.values.reduce(0) { $0 + $1.unseen }
        #expect(unseen == 0, "\(notes)")
    }
}

/// What the review found: bare failing tests, red on purpose.
@Suite struct ReviewDEF01GroupFindingTests {
    typealias G = ReviewDEF01Group

    /// The specification's row `id` of §13.2 as it stands at the package root, or where the
    /// review read it; "" where neither file is there.
    static func row(_ id: String) -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let places = [root.appendingPathComponent("SPECIFICATION-v0.2.md").path, "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"]
        for place in places {
            guard let text = try? String(contentsOfFile: place, encoding: .utf8) else { continue }
            if let line = text.split(separator: "\n").first(where: { $0.hasPrefix("| \(id) |") }) { return String(line) }
        }
        return ""
    }

    /// Row DEF-01.4: "A repair that is `.optimal` without violation is returned, else the first
    /// answer with a warning". Since the repair pass (its report, D to F) that is not what the
    /// code does, four ways: a first answer that is not near is never returned; a second run
    /// that a limit ended on a point that holds is optimal (`optimalAtItsLimit`); a claim of
    /// the second run that its certificate proves is the answer; a miss that the postsolve
    /// did not make is not solved again at all (`carriedMissFactor`). §13.17 item 84 lists
    /// the sentences of §4.1 and §4.2 that are no longer true, and not this row.
    @Test func rowDEF014SaysWhatTheSecondSolveReturns() {
        let row = Self.row("DEF-01.4")
        #expect(!row.isEmpty, "the row was not read")
        #expect(!row.contains("else the first answer with a warning"))
    }

    /// Row DEF-01.5 names `expandDuals`. The function is `Presolve.expandDual(_:)`.
    @Test func rowDEF015NamesTheFunctionTheHookIsIn() {
        let row = Self.row("DEF-01.5")
        #expect(!row.isEmpty, "the row was not read")
        #expect(!row.contains("`expandDuals`"))
    }

    /// High. Healthy LPs with a known optimum whose rows and columns are spread over 6 or 8
    /// decades (800 of the review's 2,000; `Simplex(method, presolve: false)` answers them
    /// right). The measure finds a `complementarity` in the postsolved answer, the second
    /// solve runs without presolve and without scaling, and where it does not end the answer
    /// is lost: the solve returns no answer for a point that was right. Counted for every
    /// second solve: whether the first answer, made by hand as the solve makes it (the reduced
    /// problem solved, the point expanded), was right by the known optimum (1e-9) and by the
    /// checker's rule of §13.4; what the solve returned; what the reduced answer violates on
    /// the reduced problem itself (what the postsolve did not make). In 8 chunks.
    ///
    /// The run of 2026-12-24 (debug): 800 LPs, 45 second solves (5 over 6 decades, 40 over 8).
    /// The first answer was right on 42. Returned right 25, returned optimal and worse than
    /// a right first answer by the checker's rule 2 (seeds 871, 1398), lost 17 (16 at the
    /// second solve's iteration limit, 1 as `noPostsolvedAnswerHolds`), 15 of them with a
    /// right first answer that `Simplex(method, presolve: false)` finds too. On 44 of the 45
    /// the measured `complementarity` is, to the last digit or the eleventh, what the reduced
    /// answer violates on the reduced problem: the postsolve added nothing. Read:
    /// `Simplex.accounts` holds a complementarity against the carried `dual` part alone
    /// (`violation.complementarity <= factor * carried.dual`), and that part is 0 here; the
    /// second solve runs on `Scaler.scale(original, mode: .none)` with the default limit.
    @Test(arguments: 0..<8) func aHealthyAnswerIsNotLostToTheSecondSolve(chunk: Int) async throws {
        var solved = 0, secondSolves = 0, firstRight = 0, lost = 0, lostWhereFirstRight = 0, lostWherePlainIsRight = 0
        var returnedRight = 0, worseByTheChecker = 0, betterThanTheFirst = 0, carried = 0
        var notes: [String] = []
        for s in stride(from: chunk, to: 2000, by: 8) where (s / 5) % 5 >= 3 {
            let planted = G.healthy(s)
            let lp = planted.lp
            let method: Simplex.Method = s % 2 == 0 ? .dual : .primal
            let answer = try await Simplex(method).solve(lp)
            solved += 1
            guard answer.postsolveRepairs == 1 else { continue }
            secondSolves += 1
            let pre = Presolve.run(lp, tolerances: .default, mode: .full)
            let inner = try await Simplex(method, presolve: false).solve(pre.reduced)
            guard let innerX = inner.primal, innerX.count == pre.reduced.n else {
                notes.append("s\(s) \(method): the reduced problem by hand ends \(inner.status); returned \(answer.status)")
                if answer.status != .optimal { lost += 1 }
                continue
            }
            let first = pre.expandPrimal(innerX)
            let firstOff = G.relative(lp.objective(at: first), planted.objective)
            let firstMiss = G.checkerMiss(lp, first)
            let firstIsRight = inner.status == .optimal && firstOff <= 1e-9 && firstMiss == 0
            if firstIsRight { firstRight += 1 }
            let own = Simplex.postsolveViolation(of: inner, on: pre.reduced, tolerances: .default)
            if own != nil { carried += 1 }
            let off = G.relative(answer.objectiveValue, planted.objective)
            let miss = answer.primal.map { G.checkerMiss(lp, $0) } ?? .nan
            var ending = "optimal and right"
            if answer.status != .optimal {
                lost += 1
                ending = "LOST, " + String(describing: answer.status)
                if firstIsRight { lostWhereFirstRight += 1 }
                let plain = try await Simplex(method, presolve: false).solve(lp)
                if plain.status == .optimal, G.relative(plain.objectiveValue, planted.objective) <= 1e-9 { lostWherePlainIsRight += 1 }
            } else if off <= 1e-9 && miss == 0 {
                returnedRight += 1
                if !firstIsRight { betterThanTheFirst += 1 }
            } else {
                ending = "optimal, off \(off), checker miss \(miss)"
                if firstIsRight { worseByTheChecker += 1 }
            }
            let spread = [0, 2, 4, 6, 8][(s / 5) % 5]
            let measured = String(describing: answer.postsolveViolation)
            let ownText = String(describing: own)
            notes.append("s\(s) \(method) spread \(spread): first answer \(inner.status) off \(firstOff) checker miss \(firstMiss); returned: \(ending)")
            notes.append("   s\(s) measured \(measured); the reduced answer on the reduced problem \(ownText)")
        }
        print("DEF01G lost: chunk \(chunk): \(solved) healthy LPs over 6 and 8 decades, second solves \(secondSolves); the first answer was right on \(firstRight); returned right \(returnedRight) (the first was not on \(betterThanTheFirst)); returned optimal and worse than a right first answer \(worseByTheChecker); lost \(lost), of them a right first answer \(lostWhereFirstRight), right without presolve \(lostWherePlainIsRight); the reduced answer itself violates on \(carried)")
        for note in notes { print("DEF01G lost note: \(note)") }
        #expect(lostWhereFirstRight == 0 && worseByTheChecker == 0, "\(lostWhereFirstRight) right answers lost, \(worseByTheChecker) made worse, of \(secondSolves) second solves")
        #expect(lost == 0, "\(lost) of \(secondSolves) second solves end without an answer")
    }

    /// High, under the `.presolve` audit only. On healthy LPs over 8 decades the audited solve
    /// ends as a numerical failure that names a step: 8 of the 60 such LPs of the review's 300
    /// on 2026-12-24 (of the other 240 none). What the failure quotes is, digit for digit,
    /// what the reduced answer violates on the reduced problem (seed 322: 0.11649601520791691
    /// both; seed 220: 2.063168115795655e-05 both), and the step named is the last one on 6
    /// of the 8, the one the replay undoes first. Read: `auditedExpand` asks the reduced answer
    /// with the engine's reduced costs and every problem after it with reduced costs made
    /// afresh from the duals, so what the reduced answer carries is laid on the first step.
    @Test(arguments: [199, 220, 322, 499, 721, 745, 748, 871]) func theAuditNamesNoStepOfAHealthySolveOverEightDecades(s: Int) async throws {
        var context = SolveContext()
        context.audit = [.presolve]
        let planted = G.healthy(s)
        let audited = try await Simplex(.dual).solve(planted.lp, context: context)
        let pre = Presolve.run(planted.lp, tolerances: .default, mode: .full)
        let inner = try await Simplex(.dual, presolve: false).solve(pre.reduced)
        let carried = Simplex.postsolveViolation(of: inner, on: pre.reduced, tolerances: .default)
        let carriedText = String(describing: carried)
        print("DEF01G audit named: s\(s): \(audited.status); the reduced answer on the reduced problem: \(carriedText)")
        var named = false
        if case .numericalFailure(let text) = audited.status, text.contains("presolve audit") { named = true }
        #expect(!named, "\(audited.status)")
    }

    /// Beside the group (the engine and §4.1, not the certified postsolve: no second solve
    /// runs). Four of the same healthy LPs over 8 decades end as a numerical failure, "an
    /// unbounded ray could not be verified", where the solve without presolve is optimal.
    @Test(arguments: [47, 397, 1422, 1747]) func aHealthyModelIsNotLeftWithoutAnAnswerForARayThatProvesNothing(s: Int) async throws {
        let planted = G.healthy(s)
        let method: Simplex.Method = s % 2 == 0 ? .dual : .primal
        let answer = try await Simplex(method).solve(planted.lp)
        let plain = try await Simplex(method, presolve: false).solve(planted.lp)
        print("DEF01G ray: s\(s) \(method): \(answer.status), measured \(answer.postsolveChecks), second solves \(answer.postsolveRepairs), warnings \(answer.warnings); without presolve \(plain.status) off \(G.relative(plain.objectiveValue, planted.objective))")
        #expect(plain.status == .optimal)
        #expect(answer.status == .optimal, "\(answer.status)")
    }

    /// Low, and older than the group (the primal part is the one of `unscaledViolation`). The
    /// measure against a moved value under the `.milp` rules (doubleton equations), on the
    /// two instances where it passed one on 2026-12-24: each column of a merged pair of a
    /// clean answer moved by 1e-3·max(1, |x|). The point then misses an equation by 0.002 to
    /// 0.014, 2,000 to 14,000 times what the checker of §13.4 allows (1e-6·max(1, |bound|)),
    /// and the measure passes it, 4 of 14, with the quotients and without them: it allows a
    /// row 1e-7 of the sum of its terms, here 73,283 and 4,924,373. Not the quotients' room,
    /// which is 0 and 7.7e-9 there. Printed for each: the row, its terms, the rooms.
    @Test(arguments: [27, 35]) func aMovedMergedColumnIsSeenUnderTheMILPRules(seed: Int) async throws {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        options.scaleSpread = seed >= 20 ? 4 : 0
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + seed % 9, columns: 20 + seed % 13, seed: 93_000 + UInt64(seed), options: options)
        let rows = InstanceGenerator.planted(base, rows: 6, seed: 94_000 + UInt64(seed), kinds: PlantedRowKind.allCases)
        let planted = InstanceGenerator.planted(rows, columns: 14, seed: 95_000 + UInt64(seed), kinds: PlantedColumnKind.plantable)
        let lp = planted.lp
        var asked = Presolve.Options()
        asked.rules = .milp
        let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: asked)
        var strategy = Simplex(.dual)
        strategy.presolveOptions = asked
        let clean = try await strategy.solve(lp)
        let x = try #require(clean.primal)
        #expect(clean.status == .optimal && clean.postsolveViolation == nil)
        let y = G.minimized(clean.dual, lp), d = G.minimized(clean.reducedCosts, lp)
        let quotients = pre.postsolveQuotients
        var tried = 0, passed = 0, passedByTheQuotients = 0
        for k in 0..<pre.stepCount {
            guard case .mergedColumn(let kept, let removed, _, _, _, _, _) = pre.steps[k] else { continue }
            for column in [kept, removed] {
                let step = 1e-3 * Swift.max(1, Swift.abs(x[column]))
                var moved = x
                if x[column] + step <= lp.xu[column] { moved[column] += step } else { moved[column] -= step }
                guard G.checkerMiss(lp, moved) > 0 else { continue }
                tried += 1
                let seen = lp.optimalityViolation(
                    x: moved, y: y, d: d, status: clean.basis.status, tolerances: .default, quotients: quotients)
                guard seen == nil else { continue }
                passed += 1
                let plain = lp.optimalityViolation(x: moved, y: y, d: d, status: clean.basis.status, tolerances: .default)
                if plain != nil { passedByTheQuotients += 1 }
                var terms = MeasuredAnswer(of: lp, x: moved, y: y, d: d, status: clean.basis.status, tolerances: .default)
                terms.takeBack(quotients)
                var worstRow = -1, worstExcess = 0.0
                for i in 0..<lp.m {
                    let excess = Swift.max(lp.rl[i] - terms.activity[i], terms.activity[i] - lp.ru[i])
                    if excess > worstExcess { (worstRow, worstExcess) = (i, excess) }
                }
                let room: Double = terms.columnRoom.isEmpty ? 0 : terms.columnRoom[column]
                var rowRoom = 0.0, rowTerms = 0.0, rowDual = 0.0
                var rowStatus = "-"
                if worstRow >= 0 {
                    if !terms.rowRoom.isEmpty { rowRoom = terms.rowRoom[worstRow] }
                    rowTerms = terms.rowTerms[worstRow]
                    rowDual = y[worstRow]
                    rowStatus = String(describing: clean.basis.status[lp.n + worstRow])
                }
                let named = quotients.values.filter { $0.column == column }.map { "row \($0.row) over \($0.coefficient)" }
                let withoutQuotients = plain == nil ? "passed too" : "seen"
                let columnStatus = String(describing: clean.basis.status[column])
                let by = moved[column] - x[column]
                let cleanMiss = G.checkerMiss(lp, x), movedMiss = G.checkerMiss(lp, moved)
                print("DEF01G merged: seed \(seed) step \(k) column \(column) (\(columnStatus), d \(d[column])), moved by \(by); clean checker miss \(cleanMiss), moved \(movedMiss); without quotients \(withoutQuotients)")
                print("DEF01G merged:    row \(worstRow) off by \(worstExcess), its terms \(rowTerms), status \(rowStatus), dual \(rowDual); the column's room \(room), the row's \(rowRoom); quotients of the column \(named)")
            }
        }
        print("DEF01G merged: seed \(seed): moved and refused by the checker \(tried), passed by the measure \(passed), of them seen without the quotients \(passedByTheQuotients)")
        #expect(tried > 0 && passed == 0, "\(passed) of \(tried) pass")
    }
}
