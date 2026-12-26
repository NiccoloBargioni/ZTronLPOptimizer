// Review of the whole group DEF-01 (specification v0.2 §13.1, row DEF-01.8), the interior
// point's part (step DEF-01.6): the measure on a crossover vertex and on an interior point,
// and an answer that came without crossover. Target: ZTronLPInteriorPointTests.

import Foundation
import Testing
@testable import ZTronLPCore
@testable import ZTronLPInteriorPoint
import ZTronLPSimplex
@testable import ZTronLPTestSupport

private func denseLP(c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double]) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() { for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) } }
    return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
}

enum ReviewDEF01GroupIP {
    static let scratch = NSTemporaryDirectory() + "ReviewDEF01Group"  // the session: was an absolute path into the review's folder

    /// The healthy family of the review's simplex file, the same recipe and seeds.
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

    /// The objective of a point and of row duals (minimization form) by weak duality, and the
    /// largest reduced cost beyond 1e-6·max(1, its terms) that names a bound which is not there.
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

    static func gap(_ lp: CompiledLP, x: [Double], y: [Double]) -> Double {
        let p = pair(lp, x: x, y: y)
        return p.unbounded > 0 ? .infinity : Swift.abs(p.primal - p.dual) / Swift.max(1, Swift.abs(p.primal))
    }

    static func minimized(_ values: [Double]?, _ lp: CompiledLP) -> [Double] {
        let flip: Double = lp.sense == .maximize ? -1 : 1
        return (values ?? []).map { flip * $0 }
    }

    static func relative(_ value: Double?, _ reference: Double) -> Double {
        Swift.abs((value ?? .nan) - reference) / Swift.max(1, Swift.abs(reference))
    }
}

@Suite struct ReviewDEF01GroupConfirmationTests {
    typealias G = ReviewDEF01GroupIP

    /// Point 5, healthy answers: of 400 LPs of the review's family the 240 over 0, 2 and 4
    /// decades, by the interior point with its default crossover and without crossover.
    /// Counted: answers, measures, second solves. Asserted: no second solve and no optimum
    /// that is not the known one. Not asserted: that every solve ends optimal (without
    /// crossover the interior point gives up on some of them, with it the crossover does:
    /// neither is the certified postsolve). The 160 over 6 and 8 decades are the finding
    /// `aHealthyInteriorAnswerIsNotLostToTheSecondSolve`; all 400 on 2026-12-24: with the
    /// crossover 391 optimal, 12 second solves, 1 answer lost; without it 272 optimal, none.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none]) func healthyInteriorAnswersAreNotSolvedAgain(
        crossover: InteriorPoint.Crossover
    ) async throws {
        var solved = 0, optimal = 0, off = 0, checks = 0, repairs = 0
        var worst = 0.0
        var notes: [String] = []
        for s in 0..<400 where ((s * 5 + s % 5) / 5) % 5 <= 2 {
            let planted = G.healthy(s * 5 + s % 5)
            let lp = planted.lp
            let answer = try await InteriorPoint(crossover: crossover).solve(lp)
            solved += 1
            checks += answer.postsolveChecks
            repairs += answer.postsolveRepairs
            let error = G.relative(answer.objectiveValue, planted.objective)
            if answer.status == .optimal { optimal += 1 }
            let limit = crossover == .none ? 1e-5 : 1e-6
            if answer.status == .optimal && error > limit { off += 1; worst = Swift.max(worst, error) }
            if answer.status != .optimal || error > limit || answer.postsolveRepairs > 0 {
                notes.append(
                    "s\(s * 5 + s % 5) spread \([0, 2, 4, 6, 8][((s * 5 + s % 5) / 5) % 5]): \(answer.status) off \(error) second solves \(answer.postsolveRepairs) violation \(String(describing: answer.postsolveViolation)); \(answer.defenses.map(\.detail))")
            }
        }
        print("DEF01G interior healthy \(crossover): solved \(solved), optimal \(optimal), objective off \(off) (worst \(worst)), measured \(checks), second solves \(repairs)")
        for note in notes.prefix(40) { print("DEF01G interior healthy note: \(note)") }
        #expect(repairs == 0 && off == 0 && solved == 240, "\(notes.prefix(8))")
    }

    /// Point 5, the hook: on 40 instances every step whose turned dual moves the expanded
    /// duals by more than 1e-6, with the default crossover and without crossover. Counted:
    /// the solves that see the fault (a second solve), and the answers that leave optimal
    /// with duals whose objective is apart from the point's by more than 1e-4 relative where
    /// the clean answer's is within 1e-6.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none]) func theHookThroughTheInteriorPoint(
        crossover: InteriorPoint.Crossover
    ) async throws {
        var faults = 0, seen = 0, unseen = 0, unseenWrong = 0, seenRight = 0
        var notes: [String] = []
        for s in 0..<40 {
            let planted = G.healthy(s * 7)
            let lp = planted.lp
            let clean = try await InteriorPoint(crossover: crossover).solve(lp)
            guard clean.status == .optimal, clean.postsolveChecks == 1, clean.postsolveRepairs == 0, let cleanX = clean.primal else { continue }
            let cleanGap = G.gap(lp, x: cleanX, y: G.minimized(clean.dual, lp))
            let pre = Presolve.run(lp.relaxed(), tolerances: .default, mode: .full)
            var reducedDuals: [Double] = []
            if pre.reduced.m > 0 || pre.reduced.n > 0 {
                let reduced = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                guard reduced.status == .optimal else { continue }
                reducedDuals = G.minimized(reduced.dual, pre.reduced)
            }
            let expanded = pre.expandDual(reducedDuals)
            for k in 0..<pre.stepCount {
                var faulty = pre
                faulty.postsolveFault = .flipDual(step: k)
                let moved = zip(expanded, faulty.expandDual(reducedDuals)).map { Swift.abs($0 - $1) }.max() ?? 0
                guard moved > 1e-3 else { continue }
                faults += 1
                var hooked = InteriorPoint(crossover: crossover)
                hooked.presolveOptions.postsolveFault = .flipDual(step: k)
                // Where the run is, for a run that does not come back.
                try? "hook \(crossover): instance s\(s * 7), step \(k) of \(pre.stepCount)\n".write(
                    toFile: G.scratch + "/ip-progress-hook-\(crossover).txt", atomically: true, encoding: .utf8)
                let answer = try await hooked.solve(lp)
                let gap = answer.primal.map { G.gap(lp, x: $0, y: G.minimized(answer.dual, lp)) } ?? .nan
                if answer.postsolveRepairs == 1 {
                    seen += 1
                    if answer.status == .optimal, G.relative(answer.objectiveValue, planted.objective) <= 1e-6, gap <= 1e-6 { seenRight += 1 }
                } else {
                    unseen += 1
                    if answer.status == .optimal, gap > 1e-4, cleanGap <= 1e-6 {
                        unseenWrong += 1
                        if notes.count < 12 {
                            notes.append("s\(s * 7) step \(k) of \(pre.stepCount): moved \(moved), not seen; the answer leaves optimal, its duals apart from its point by \(gap) relative (clean \(cleanGap))")
                        }
                    }
                }
            }
        }
        print("DEF01G interior hook \(crossover): faults \(faults), seen \(seen) (answer right after \(seenRight)), not seen \(unseen), of them optimal with duals that are none \(unseenWrong)")
        for note in notes { print("DEF01G interior hook note: \(note)") }
        #expect(faults > 0 && unseenWrong == 0, "\(notes.prefix(4))")
    }
}

@Suite struct ReviewDEF01GroupFindingTests {
    /// High, the interior point's side of the simplex file's finding of the same name. The 160
    /// healthy LPs over 6 and 8 decades by the interior point with its default crossover: the
    /// crossover's vertex is measured, a `complementarity` is found, the second solve runs
    /// without presolve and without scaling. On 2026-12-24: 12 second solves, 11 ended on the
    /// known optimum, 1 as `noPostsolvedAnswerHolds` (no answer).
    @Test func aHealthyInteriorAnswerIsNotLostToTheSecondSolve() async throws {
        typealias G = ReviewDEF01GroupIP
        var solved = 0, repairs = 0, lost = 0, right = 0
        var notes: [String] = []
        for s in 0..<400 where ((s * 5 + s % 5) / 5) % 5 >= 3 {
            let planted = G.healthy(s * 5 + s % 5)
            let answer = try await InteriorPoint().solve(planted.lp)
            solved += 1
            guard answer.postsolveRepairs == 1 else { continue }
            repairs += 1
            if answer.status == .optimal, G.relative(answer.objectiveValue, planted.objective) <= 1e-6 { right += 1 } else {
                lost += 1
                notes.append("s\(s * 5 + s % 5): \(answer.status)")
            }
        }
        print("DEF01G interior lost: \(solved) healthy LPs over 6 and 8 decades, second solves \(repairs), right after it \(right), lost \(lost)")
        for note in notes { print("DEF01G interior lost note: \(note)") }
        #expect(repairs == 0, "\(repairs) second solves, \(lost) answers lost")
    }

    /// The measure of an answer without a basis (`crossover: .none`, or a crossover that did
    /// not end optimal) asks the primal and the dual part only (row DEF-01.6). Those two do
    /// not make an optimum: a point inside its bounds and duals of the right signs, with
    /// objectives apart. Minimize x0 + x1 over [0, 1]², one loose row. The optimum is 0 at
    /// (0, 0); the answer (0.5, 0.5) with the duals 0 costs 1, and the measure passes it.
    @Test func anInteriorAnswerThatIsNoOptimumDoesNotPassTheMeasure() {
        let lp = denseLP(c: [1, 1], rows: [[1, 1]], rl: [-5], ru: [.infinity], xl: [0, 0], xu: [1, 1])
        let answer = InteriorPointAnalysis(
            base: SolveRecord(
                status: .optimal, objectiveValue: 1, bound: 1, primal: [0.5, 0.5], dual: [0], reducedCosts: [1, 1, 0]),
            iterations: 1, finalMu: 0, primalResidual: 0, dualResidual: 0, crossover: nil)
        let seen = InteriorPoint.postsolveViolation(of: answer, on: lp, tolerances: .default, quotients: PostsolveQuotients())
        #expect(seen != nil, "an answer worth 1 where the optimum is 0, duals worth 0: the measure finds nothing")
    }

    /// Rows DEF-01.7 and DEF-01.8 through the interior point. With `.presolve` in the audit its
    /// presolve keeps the snapshots (the repair of step 7's finding 2 hands the audit on), and
    /// nothing reads them: `auditedExpand` is called by `Simplex` alone. A fault of the
    /// postsolve that the interior point's solve sees is solved away under the audit as it is
    /// without it, and no step is named. On each of 12 instances the first step whose turned
    /// dual the plain solve sees.
    @Test func underTheAuditTheInteriorPointNamesTheFaultyStep() async throws {
        typealias G = ReviewDEF01GroupIP
        var context = SolveContext()
        context.audit = [.presolve]
        var tried = 0, named = 0, repaired = 0
        var notes: [String] = []
        for s in 0..<12 {
            let lp = G.healthy(s * 7).lp
            let pre = Presolve.run(lp.relaxed(), tolerances: .default, mode: .full)
            var reducedDuals: [Double] = []
            if pre.reduced.m > 0 || pre.reduced.n > 0 {
                let reduced = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                guard reduced.status == .optimal else { continue }
                reducedDuals = G.minimized(reduced.dual, pre.reduced)
            }
            let expanded = pre.expandDual(reducedDuals)
            for k in 0..<pre.stepCount {
                var faulty = pre
                faulty.postsolveFault = .flipDual(step: k)
                let moved = zip(expanded, faulty.expandDual(reducedDuals)).map { Swift.abs($0 - $1) }.max() ?? 0
                guard moved > 1e-3 else { continue }
                var hooked = InteriorPoint()
                hooked.presolveOptions.postsolveFault = .flipDual(step: k)
                try? "audit: instance s\(s * 7), step \(k) of \(pre.stepCount), the plain solve\n".write(
                    toFile: G.scratch + "/ip-progress-audit.txt", atomically: true, encoding: .utf8)
                let plain = try await hooked.solve(lp)
                guard plain.postsolveRepairs == 1 else { continue }
                try? "audit: instance s\(s * 7), step \(k) of \(pre.stepCount), the audited solve\n".write(
                    toFile: G.scratch + "/ip-progress-audit.txt", atomically: true, encoding: .utf8)
                let audited = try await hooked.solve(lp, context: context)
                tried += 1
                if case .numericalFailure(let text) = audited.status, text.contains("presolve audit") { named += 1 }
                if audited.postsolveRepairs == 1 { repaired += 1 }
                if notes.count < 4 { notes.append("s\(s * 7) step \(k): audited \(audited.status), second solves \(audited.postsolveRepairs)") }
                break
            }
        }
        print("DEF01G interior audit: faults the plain solve sees \(tried); under the audit a step is named on \(named), solved again without a name on \(repaired)")
        for note in notes { print("DEF01G interior audit note: \(note)") }
        #expect(tried > 0 && named == tried, "\(named) of \(tried) named, \(repaired) solved again without a name")
    }
}
