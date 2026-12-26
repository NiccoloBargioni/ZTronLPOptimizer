// Review of the whole group DEF-01 (specification v0.2 §13.1, row DEF-01.8), the part that
// needs a search: the regression of the group's repair (§13.17 item 84: a reference solve of
// a node LP through presolve and the certified postsolve gave a wrong optimum for three
// hours) audited again on families of the review. Target: ZTronLPBranchAndBoundTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What the audited engine of the review saw; shared by the workers of one search.
final class ReviewDEF01GroupNodeAudit: @unchecked Sendable {
    private let lock = NSLock()
    var nodes = 0, cutoffs = 0, falseCutoffs = 0, boundsAbove = 0, optimalChecked = 0, optimalAbove = 0
    /// Reference solves of a node LP through presolve and the certified postsolve; of them,
    /// those solved a second time, those that did not end optimal, and those whose optimum is
    /// not the one of the solves without presolve (1e-6 relative).
    var references = 0, secondSolves = 0, notOptimal = 0, disagree = 0, referencesApart = 0
    var worst = 0.0
    var notes: [String] = []
    var files = 0
    var aboveFiles = 0

    func with<T>(_ body: (ReviewDEF01GroupNodeAudit) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(self)
    }
}

struct ReviewDEF01GroupAuditWorker: ~Copyable {
    var engine: SimplexEngine
    let lp: CompiledLP
}

/// `Simplex` as a node engine, every call forwarded unchanged. After a node that ended at
/// the cutoff, and after every third node that ended optimal, the node's LP is solved by
/// itself four ways: primal and dual without presolve (the reference of the review) and primal
/// and dual through presolve and the certified postsolve (what the group changed).
struct ReviewDEF01GroupAuditedSimplex: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = ReviewDEF01GroupAuditWorker

    let inner: Simplex
    let audit: ReviewDEF01GroupNodeAudit
    let tag: String
    static let scratch = NSTemporaryDirectory() + "ReviewDEF01Group/nodes"  // the session: was an absolute path into the review's folder

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> ReviewDEF01GroupAuditWorker {
        ReviewDEF01GroupAuditWorker(engine: inner.makeWorker(lp: lp, context: context), lp: lp)
    }

    func solveRoot(_ w: inout ReviewDEF01GroupAuditWorker, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w.engine, gate: &gate)
    }

    /// The optimum of `node` in the minimization form by two solves without presolve, and
    /// `withPostsolve` by two more through presolve and the certified postsolve; `nil` where
    /// the two without presolve do not both end optimal. Every solve has 3,000 iterations (the
    /// node LPs have under 50 rows): in the first run of the review, without that limit, a
    /// reference whose second solve did not end took the 50,000 of the default, and eight
    /// chunks were at their third search after seven minutes.
    func reference(_ node: CompiledLP, _ what: String, withPostsolve: Bool) async throws -> Double? {
        var limited = SolveContext()
        limited.timeLimit = 5
        let plainPrimal = try await Simplex(.primal, maxIterations: 3000, presolve: false).solve(node, context: limited)
        let plainDual = try await Simplex(.dual, maxIterations: 3000, presolve: false).solve(node, context: limited)
        var throughSolves: [(String, SimplexAnalysis)] = []
        if withPostsolve {
            let throughPrimal = try await Simplex(.primal, maxIterations: 3000).solve(node, context: limited)
            let throughDual = try await Simplex(.dual, maxIterations: 3000).solve(node, context: limited)
            throughSolves = [("primal", throughPrimal), ("dual", throughDual)]
        }
        func value(_ a: SimplexAnalysis) -> Double? {
            guard a.status == .optimal, let x = a.primal else { return nil }
            return node.internalObjective(at: x)
        }
        let truth: Double?
        if let p = value(plainPrimal), let d = value(plainDual) {
            truth = Swift.min(p, d)
            if Swift.abs(p - d) > 1e-6 * Swift.max(1, Swift.abs(p)) {
                audit.with {
                    $0.referencesApart += 1
                    $0.notes.append("\(tag) \(what): the two solves without presolve are apart: primal \(p), dual \(d)")
                }
            }
        } else {
            truth = nil
        }
        var dump = false
        for (name, through) in throughSolves {
            let apart: Bool
            if let truth, let v = value(through) { apart = Swift.abs(v - truth) > 1e-6 * Swift.max(1, Swift.abs(truth)) } else { apart = false }
            let lost = truth != nil && through.status != .optimal
            audit.with {
                $0.references += 1
                $0.secondSolves += through.postsolveRepairs
                if lost { $0.notOptimal += 1 }
                if apart { $0.disagree += 1 }
                if lost || apart || through.postsolveRepairs > 0 {
                    $0.notes.append(
                        "\(tag) \(what): \(name) through presolve \(through.status) \(value(through).map { "\($0)" } ?? "-") second solves \(through.postsolveRepairs), without presolve \(truth.map { "\($0)" } ?? "-"); \(through.warnings.suffix(1))")
                }
            }
            if lost || apart { dump = true }
        }
        if dump {
            let index = audit.with { a -> Int in
                a.files += 1
                return a.files
            }
            if index <= 3 {
                try? FileManager.default.createDirectory(atPath: Self.scratch, withIntermediateDirectories: true)
                let name = tag.replacingOccurrences(of: " ", with: "_") + "_\(index).mps"
                try? MPSFormat.write(node).write(toFile: Self.scratch + "/" + name, atomically: true, encoding: .utf8)
            }
        }
        return truth
    }

    func solveNode(
        _ w: inout ReviewDEF01GroupAuditWorker, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        let result = try await inner.solveNode(
            &w.engine, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
        let count = audit.with { a -> Int in
            a.nodes += 1
            return a.nodes
        }
        var xl = w.lp.xl, xu = w.lp.xu
        for change in changes {
            xl[Int(change.column)] = change.lower
            xu[Int(change.column)] = change.upper
        }
        let node = w.lp.relaxed().withColumnBounds(xl: xl, xu: xu)
        switch result.outcome {
        case .cutoff:
            guard let cutoff else { break }
            let truth = try await reference(node, "cutoff \(cutoff)", withPostsolve: count % 2 == 0)
            audit.with {
                $0.cutoffs += 1
                guard let truth else { return }
                let shortfall = cutoff - truth
                if shortfall > 1e-6 * Swift.max(1, Swift.abs(cutoff)) {
                    $0.falseCutoffs += 1
                    $0.worst = Swift.max($0.worst, shortfall)
                    $0.notes.append("\(tag): FALSE CUTOFF: cutoff \(cutoff), the node's LP alone \(truth), bound handed over \(result.dualBound.map { "\($0)" } ?? "none")")
                }
                if let bound = result.dualBound, bound - truth > 1e-6 * Swift.max(1, Swift.abs(truth)) {
                    $0.boundsAbove += 1
                    $0.notes.append("\(tag): BOUND ABOVE at a cutoff: \(bound) handed over, the node's LP alone \(truth)")
                }
            }
        case .optimal(let objective, _, _):
            guard count % 3 == 0 else { break }
            let truth = try await reference(node, "optimal \(objective)", withPostsolve: count % 6 == 0)
            if let truth, let bound = result.dualBound, bound - truth > 1e-6 * Swift.max(1, Swift.abs(truth)) {
                // For a judge in exact arithmetic: the node's LP, with the bound handed over in its name.
                let index = audit.with { a -> Int in
                    a.aboveFiles += 1
                    return a.aboveFiles
                }
                if index <= 2 {
                    try? FileManager.default.createDirectory(atPath: Self.scratch, withIntermediateDirectories: true)
                    let name = tag.replacingOccurrences(of: " ", with: "_") + "_above\(index)_\(bound).mps"
                    try? MPSFormat.write(node).write(toFile: Self.scratch + "/" + name, atomically: true, encoding: .utf8)
                }
            }
            audit.with {
                $0.optimalChecked += 1
                guard let truth else { return }
                if let bound = result.dualBound, bound - truth > 1e-6 * Swift.max(1, Swift.abs(truth)) {
                    $0.boundsAbove += 1
                    $0.notes.append("\(tag): BOUND ABOVE at an optimal node: \(bound) handed over, the node's LP alone \(truth)")
                }
                if objective - truth > 1e-6 * Swift.max(1, Swift.abs(truth)) {
                    $0.optimalAbove += 1
                    $0.notes.append("\(tag): the node's optimum \(objective) is above the node's LP alone \(truth)")
                }
            }
        default:
            break
        }
        return result
    }

    func probe(
        _ w: inout ReviewDEF01GroupAuditWorker, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> Double? {
        try await inner.probe(&w.engine, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
    }

    func countedProbe(
        _ w: inout ReviewDEF01GroupAuditWorker, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> ProbeResult {
        try await inner.countedProbe(&w.engine, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing ReviewDEF01GroupAuditWorker) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker.engine)
    }
}

enum ReviewDEF01GroupSearches {
    typealias M = ReviewSPX01GroupSearchModel
    static let scratch = NSTemporaryDirectory() + "ReviewDEF01Group"  // the session: was an absolute path into the review's folder

    struct Search: Sendable {
        var kind: String, seed: Int, hard: Bool, method: Simplex.Method, cuts: Bool, threads: Int
        var model: String { "\(hard ? "hard" : "plain")_\(kind)_\(seed)" }
        var tag: String { "\(model) \(method) \(cuts ? "cuts" : "nocuts") t\(threads)" }
        var lp: CompiledLP { hard ? M.hard(kind, seed) : M.model(kind, seed) }
    }

    /// 496 searches on the ill-conditioned models of the SPX-01 review at seeds it did not
    /// use for its pins (30 to 38), and 144 on healthy mixed models: both node engines, with
    /// and without the default cuts, 1 and 3 workers.
    static var all: [Search] {
        var list: [Search] = []
        for threads in [1, 3] {
            for cuts in [false, true] {
                for method in [Simplex.Method.dual, .primal] {
                    for kind in M.hardKinds {
                        // `both8Parallel` 33 is left out: each of its 8 searches took three to four
                        // minutes in the review's runs (3 of them ended, 0 false cutoffs).
                        for seed in 30..<39 where !(kind == "both8Parallel" && seed == 33) {
                            list.append(Search(kind: kind, seed: seed, hard: true, method: method, cuts: cuts, threads: threads))
                        }
                    }
                    for kind in ["mixed", "fixedCharge", "bigM"] {
                        for seed in 20..<26 { list.append(Search(kind: kind, seed: seed, hard: false, method: method, cuts: cuts, threads: threads)) }
                    }
                }
            }
        }
        return list
    }
}

@Suite struct ReviewDEF01GroupConfirmationTests {
    typealias S = ReviewDEF01GroupSearches

    /// Point 2. Every `.cutoff` of the node engine, and every third optimal node, against the
    /// node's LP solved by itself without presolve; on every second of those the same LP
    /// through presolve and the certified postsolve beside it (second solves, answers lost,
    /// answers apart). The search's own answer goes to a file for HiGHS. A search has 60
    /// seconds and a reference solve 5 and 3,000 iterations; no search starts after 200
    /// seconds, and the count of those that ran is printed. The run of 2026-12-24 without
    /// these limits: 543 searches, 20,900 node LPs, 2,326 ended by the cutoff, none wrongly.
    @Test(arguments: 0..<8) func noNodeIsCutOffBelowItsCutoffAndNoReferenceIsLost(chunk: Int) async throws {
        var searches = 0
        var total = (nodes: 0, cutoffs: 0, falseCutoffs: 0, boundsAbove: 0, optimalChecked: 0, optimalAbove: 0)
        var reference = (solves: 0, second: 0, lost: 0, apart: 0, plainApart: 0)
        var notes: [String] = []
        var lines: [String] = []
        let started = DispatchTime.now().uptimeNanoseconds
        let all = S.all
        for index in stride(from: chunk, to: all.count, by: 8) {
            // The run has to end inside its hold of the build lock: no search starts after 200 s.
            if Double(DispatchTime.now().uptimeNanoseconds - started) * 1e-9 > 200 { break }
            let search = all[index]
            let lp = search.lp
            let audit = ReviewDEF01GroupNodeAudit()
            var context = SolveContext()
            context.threads = search.threads
            context.timeLimit = 60
            let analysis = try await BranchAndBound(
                engine: ReviewDEF01GroupAuditedSimplex(inner: Simplex(search.method), audit: audit, tag: search.tag),
                cuts: search.cuts ? .default : .none, nodeLimit: 60, deterministic: true
            ).solve(lp, context: context)
            searches += 1
            total.nodes += audit.nodes
            total.cutoffs += audit.cutoffs
            total.falseCutoffs += audit.falseCutoffs
            total.boundsAbove += audit.boundsAbove
            total.optimalChecked += audit.optimalChecked
            total.optimalAbove += audit.optimalAbove
            reference.solves += audit.references
            reference.second += audit.secondSolves
            reference.lost += audit.notOptimal
            reference.apart += audit.disagree
            reference.plainApart += audit.referencesApart
            notes += audit.notes.prefix(6)
            lines.append(
                "\(search.model)\t\(search.tag)\t\(lp.sense == .maximize ? "max" : "min")\t\(ReviewSPX01GroupSearchModel.name(analysis.status))\t\(analysis.objectiveValue.map { "\($0)" } ?? "-")\t\(analysis.bound.map { "\($0)" } ?? "-")\t\(analysis.nodesProcessed)")
            // After every search, so that a run that is stopped leaves what it had.
            try? lines.joined(separator: "\n").appending("\n").write(
                toFile: S.scratch + "/searches-\(chunk).tsv", atomically: true, encoding: .utf8)
            let running = "chunk \(chunk) after \(searches) searches: nodes \(total.nodes), cutoffs \(total.cutoffs), false \(total.falseCutoffs), bounds above \(total.boundsAbove), optimal checked \(total.optimalChecked), above \(total.optimalAbove); references \(reference.solves), second solves \(reference.second), lost \(reference.lost), apart \(reference.apart), plain apart \(reference.plainApart)\n"
            try? (running + notes.joined(separator: "\n") + "\n").write(
                toFile: S.scratch + "/audit-\(chunk).txt", atomically: true, encoding: .utf8)
            if chunk == 0 || !FileManager.default.fileExists(atPath: S.scratch + "/models/\(search.model).mps") {
                try? FileManager.default.createDirectory(atPath: S.scratch + "/models", withIntermediateDirectories: true)
                try? MPSFormat.write(lp).write(toFile: S.scratch + "/models/\(search.model).mps", atomically: true, encoding: .utf8)
            }
        }
        try? lines.joined(separator: "\n").appending("\n").write(
            toFile: S.scratch + "/searches-\(chunk).tsv", atomically: true, encoding: .utf8)
        let seconds = Double(DispatchTime.now().uptimeNanoseconds - started) * 1e-9
        print("DEF01G cutoff audit chunk \(chunk): \(searches) searches, \(total.nodes) node LPs, \(total.cutoffs) ended by the cutoff, \(total.falseCutoffs) wrongly, \(total.optimalChecked) optimal nodes checked, \(total.optimalAbove) above the LP alone, bounds handed over above the LP alone \(total.boundsAbove); reference solves through presolve \(reference.solves), second solves \(reference.second), lost \(reference.lost), apart \(reference.apart); solves without presolve apart \(reference.plainApart); \(seconds) s")
        for note in notes.prefix(40) { print("DEF01G cutoff audit note: \(note)") }
        // Asserted: no node was cut off below its cutoff. Printed and not asserted: the bounds
        // and optima above the reference, and the references through the postsolve that are
        // lost or apart. On these models a reference in doubles is no judge of those: one node
        // LP of `both8Parallel` 35 has the exact optimum 222.311970372973 (GLPK's exact simplex)
        // where the node engine and both solves without presolve say 222.28629, both solves
        // through presolve 222.20441, and HiGHS 222.20441 or 222.23045.
        #expect(total.falseCutoffs == 0, "\(notes.prefix(10))")
        #expect(searches > 0)
    }
}

/// What the audit of the searches found (point 2 of the review).
@Suite struct ReviewDEF01GroupFindingTests {
    typealias S = ReviewDEF01GroupSearches

    /// WRITTEN AFTER THE REVIEW'S LAST BUILD: NOT COMPILED AND NOT RUN. Every line of its body is
    /// a line of `noNodeIsCutOffBelowItsCutoffAndNoReferenceIsLost`, which ran this search twice
    /// (holds 4 and 6) and printed the note the assertion below is about.
    ///
    /// Beside the group (the node engine's bound, not the certified postsolve); not graded by
    /// the review, a wrong bound if it is what it looks like. `hard_parallel_35`, node engine
    /// `Simplex(.primal)`, no cuts, one worker, 60 nodes, deterministic. At one optimal node
    /// the engine's optimum is 185.508605542464 and the bound it hands over
    /// 185.50860271530678 (`Simplex(.dual)`: 185.50863145676846). The node's LP, written to a
    /// file (`G/scratch/exact/par35node.mps`), is worth 185.3278381: by the exact simplex of
    /// GLPK 5.0, by both solves of the package without presolve (185.32783814839317), and by
    /// HiGHS 1.16.1 (185.32783816), whose basis is exactly dual feasible with multipliers
    /// below 0.48 and has the exact value 185.327838148381. So the bound is 0.18 above what
    /// a point of the node costs. A second node, of `hard_both8Parallel_35` with the dual
    /// engine: bound 222.2917979351312, exact optimum 222.2763766. No wrong final answer was
    /// seen: the searches on `hard_parallel_35` end optimal at 186.58446717 where HiGHS says
    /// 186.58446705, and those on the other model end at the node limit with the bound
    /// 218.929, below HiGHS's 219.862.
    @Test func noBoundOfAnOptimalNodeIsAboveTheNodesOptimum() async throws {
        let search = S.Search(kind: "parallel", seed: 35, hard: true, method: .primal, cuts: false, threads: 1)
        let audit = ReviewDEF01GroupNodeAudit()
        var context = SolveContext()
        context.threads = search.threads
        context.timeLimit = 60
        let analysis = try await BranchAndBound(
            engine: ReviewDEF01GroupAuditedSimplex(inner: Simplex(search.method), audit: audit, tag: search.tag),
            cuts: .none, nodeLimit: 60, deterministic: true
        ).solve(search.lp, context: context)
        print("DEF01G node bound: \(search.tag): \(analysis.status), bounds above the node's LP alone \(audit.boundsAbove)")
        for note in audit.notes.prefix(6) { print("DEF01G node bound note: \(note)") }
        #expect(audit.boundsAbove == 0, "\(audit.notes.prefix(6))")
    }

    /// Low, beside the group. Two searches of one model contradict each other by the package's
    /// own rules. On the ill-conditioned model `hard_both8Parallel_33` (one worker, no cuts, 60
    /// nodes, deterministic) the search with `Simplex(.primal)` as its node engine ended on
    /// 2026-12-24 as feasible at the node limit with the point 172.38498112084366 and the
    /// bound 167.7706586895406; the search with `Simplex(.dual)` ended with the point
    /// 159.68350908983203 (search exhausted, no bound), a point its rule for incumbents
    /// admitted and that costs 8 less than the other search's bound. HiGHS 1.16.1 at a gap of
    /// 0 gives 155.279929932. In exact arithmetic it is the cheaper points that are not there:
    /// the relaxation of the model as written has the optimum 167.7681401 (GLPK 5.0, exact
    /// simplex), so nothing costs less, and with the whole values of HiGHS's answer fixed the
    /// model has no point at all. The cheaper points exist only within the tolerances; which
    /// of the two answers a caller gets depends on the node engine. (That 167.7707 itself is
    /// a bound was not proved: the exact optimum of the whole model was not computed.) Found
    /// by the review's audit of the searches. Run alone on 2026-12-24 (100 s, red): with the
    /// 50 seconds this test gives a search, the primal one stops at the time limit after 50
    /// nodes with the point 175.3714477630404 and the same bound; the dual one as above.
    @Test func theBoundOfASearchIsNotAboveThePointOfAnother() async throws {
        let lp = S.Search(kind: "both8Parallel", seed: 33, hard: true, method: .primal, cuts: false, threads: 1).lp
        var context = SolveContext()
        context.threads = 1
        context.timeLimit = 50
        let primal = try await BranchAndBound(engine: Simplex(.primal), cuts: .none, nodeLimit: 60, deterministic: true)
            .solve(lp, context: context)
        let dual = try await BranchAndBound(engine: Simplex(.dual), cuts: .none, nodeLimit: 60, deterministic: true)
            .solve(lp, context: context)
        let primalBound = primal.bound.map { "\($0)" } ?? "none"
        let dualBound = dual.bound.map { "\($0)" } ?? "none"
        let primalPoint = primal.objectiveValue.map { "\($0)" } ?? "none"
        let dualPoint = dual.objectiveValue.map { "\($0)" } ?? "none"
        print("DEF01G bound: primal engine \(primal.status) point \(primalPoint) bound \(primalBound) nodes \(primal.nodesProcessed)")
        print("DEF01G bound: dual engine \(dual.status) point \(dualPoint) bound \(dualBound) nodes \(dual.nodesProcessed)")
        // The package's own two answers: no bound of one above a point of the other.
        var points: [Double] = []
        if let value = primal.objectiveValue { points.append(value) }
        if let value = dual.objectiveValue { points.append(value) }
        let cheapest = try #require(points.min())
        for bound in [primal.bound, dual.bound] {
            guard let bound else { continue }
            #expect(bound <= cheapest + 1e-6 * Swift.max(1, Swift.abs(cheapest)), "a bound of \(bound) beside a point worth \(cheapest)")
        }
    }
}

/// What the review measured on the ill-conditioned models beside the search.
extension ReviewDEF01GroupConfirmationTests {
    typealias M = ReviewSPX01GroupSearchModel

    /// The objective of a point and of row duals (minimization form) by weak duality.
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

    /// Point 4 and point 6 on the relaxations of 210 ill-conditioned models, both methods:
    /// the answers that leave optimal, those of them that the measure of §13.1 as the
    /// specification words it (no take-back) refuses, what their duals are worth beside
    /// their point, and how often the replay of DEF-01.8 would be skipped because the reduced
    /// answer does not hold by the plain measure.
    @Test func whatLeavesWithADualThePlainMeasureRefuses() async throws {
        var solved = 0, optimal = 0, measured = 0, secondSolves = 0, refusedPlain = 0, refusedPlainMeasured = 0
        var replaySkipped = 0, withSteps = 0
        var worstGap = 0.0, worstPart = 0.0
        var notes: [String] = []
        for kind in M.hardKinds {
            for seed in 0..<30 {
                let lp = M.hard(kind, seed).relaxed()
                var asked = Presolve.Options()
                asked.keepsSnapshots = true
                let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: asked)
                if pre.stepCount > 0, pre.reduced.m > 0 {
                    withSteps += 1
                    let reduced = try await Simplex(.dual, presolve: false).solve(pre.reduced, context: SolveContext())
                    if reduced.status == .optimal, Simplex.postsolveViolation(of: reduced, on: pre.reduced, tolerances: .default) != nil {
                        replaySkipped += 1
                    }
                }
                for method in [Simplex.Method.dual, .primal] {
                    let answer = try await Simplex(method).solve(lp, context: SolveContext())
                    solved += 1
                    secondSolves += answer.postsolveRepairs
                    measured += answer.postsolveChecks
                    guard answer.status == .optimal, let x = answer.primal, let dual = answer.dual else { continue }
                    optimal += 1
                    guard let plain = Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) else { continue }
                    refusedPlain += 1
                    if answer.postsolveChecks == 1 { refusedPlainMeasured += 1 }
                    let p = Self.pair(lp, x: x, y: dual)
                    let gap = Swift.abs(p.primal - p.dual) / Swift.max(1, Swift.abs(p.primal))
                    worstGap = Swift.max(worstGap, gap)
                    worstPart = Swift.max(worstPart, plain.complementarity, plain.dual)
                    if notes.count < 12 {
                        notes.append("\(kind) \(seed) \(method): measured \(answer.postsolveChecks), plain measure \(plain), duals apart from the point by \(gap) relative, warnings \(answer.warnings.count)")
                    }
                }
            }
        }
        print("DEF01G plain measure: \(solved) solves, \(optimal) optimal, \(measured) measured after a postsolve, second solves \(secondSolves); optimal answers the plain measure refuses \(refusedPlain) (of them through a postsolve \(refusedPlainMeasured)), worst part \(worstPart), duals apart from the point by up to \(worstGap) relative; models with steps \(withSteps), of them with a reduced answer the plain measure refuses (the replay is skipped) \(replaySkipped)")
        for note in notes { print("DEF01G plain measure note: \(note)") }
        #expect(solved == 420)
    }
}
