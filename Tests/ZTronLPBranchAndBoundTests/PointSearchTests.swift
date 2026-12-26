// The search for a point behind an unbounded root LP: it ends, it finds what is near, and a point that cannot be
// read proves nothing (specification v0.2 §9.5; §13.17, item 69).
//
// Everything here compiles without the repair, and says in its comment what it gave then. The rule for reading a
// point has its own tests in `PointReadingTests.swift`.
//
// The time limits of 120 s here are guards that end a test on the code of before the repair, where these searches
// have no end; what a test says is in nodes. (The session's: the pass had 10 and 15 s. Alone these searches take
// under a second; inside a whole run of the target, beside some 280 other tests, the 1,040 nodes of the first
// took 13.9 s in one run and 15.0 s in the next, and with a guard of 15 s three tests were red there by the clock.)

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity
private let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
private let old = UnboundedRelaxationTests.todaysWarning

@Suite struct PointSearchTests {
    /// A tree that ends, after far more nodes than any limit here, and whose LPs have one row each, so that a busy
    /// machine has solved its root long before the limits of the tests: the parity of `PointSearchModels.parity` over
    /// 25 binary columns, 2·Σ b + s = 25 with s in 0...½, which no whole values hold (11 columns take some 1,075
    /// nodes), and the ray, an integer column z in no row.
    ///
    /// (The session's. The pass had 100 binary columns in 20 rows of that kind here. Inside a whole run of the target a
    /// limit of 0.3 or 0.5 s came before that root LP was solved, and the answer was
    /// `.noSolution(stoppedBy: .timeLimit)` with no warning: two of the pass's three tests on the caller's limits and
    /// the older ones that ask their limits of this model were red there, and green alone.)
    static let long: CompiledLP = PointSearchModels.parity(columns: 25)

    // MARK: - Finding 1: the search ends on its own

    /// 2x − 2y + s = 1 with s in 0...½ has no point with x and y whole, and a branch that goes on for ever. The search for
    /// a point ends by its own count of nodes, and the answer says so in a second warning. Without the repair the
    /// time limit ended it, whatever it was, and one warning was all the answer had.
    @Test(arguments: [false, true]) func aModelWithoutAPointIsLeftOpenByTheSearchsOwnLimit(deterministic: Bool) async throws {
        var context = SolveContext()
        context.timeLimit = 120
        let answer = try await BranchAndBound(deterministic: deterministic).solve(PointSearchModels.withoutAPoint, context: context)
        #expect(answer.status == .infeasibleOrUnbounded && answer.primal == nil, "\(answer.status)")
        #expect(answer.warnings.first == old, "\(answer.warnings)")
        #expect(answer.warnings.count == 2 && answer.warnings.last?.contains("its own limit") == true, "\(answer.warnings)")
    }

    /// The same at the interface that the answer rests on: undecided, and not "infeasible", which the limit does not show.
    @Test func theLimitProvesNothing() async throws {
        var context = SolveContext()
        context.timeLimit = 120
        let started = Deadline.now
        let (outcome, point) = try await BranchAndBound(deterministic: true)
            .feasibilitySearch(PointSearchModels.withoutAPoint, context: context)
        #expect(outcome == .undecided && point == nil, "\(outcome)")
        #expect(secondsSince(started) < 110, "ended by the caller's 120 s")
    }

    /// The caller's limit on nodes is one for the whole search. At 30, inside the first run, at 40, where that one would give
    /// way to the second, and at 1,000, inside the second, it is the caller's that ends it: the old answer with its one
    /// warning. At 1,100 the search ends by itself first and says so; without the repair that had one warning too.
    @Test func theCallersNodesAreForTheWholeSearch() async throws {
        for (limit, warnings) in [(30, 1), (40, 1), (1_000, 1), (1_100, 2)] {
            let answer = try await BranchAndBound(nodeLimit: limit, deterministic: true).solve(PointSearchModels.withoutAPoint)
            #expect(answer.status == .infeasibleOrUnbounded && answer.warnings.first == old, "\(limit): \(answer.status)")
            #expect(answer.warnings.count == warnings, "a limit of \(limit) nodes: \(answer.warnings)")
        }
    }

    /// A tree that ends is searched to its end, although it takes more nodes than the small limits: where the rows bound columns
    /// that have no bounds of their own, and where a column without an end stands beside columns that have one. Both are
    /// infeasible. This holds without the repair as well: it is here so that the small limits, which are for columns
    /// without an end, do not come before a proof. (A draft of the repair with the small limits alone left the second kind
    /// open at 13 columns, where the tree has 4,071 nodes.)
    @Test(arguments: [(true, false), (false, true)]) func aTreeThatEndsIsSearchedToItsEnd(byRows: Bool, open: Bool) async throws {
        let lp = PointSearchModels.parity(byRows: byRows, open: open)
        for deterministic in [true, false] {
            let answer = try await BranchAndBound(deterministic: deterministic).solve(lp)
            #expect(answer.root.status == .unbounded, "the premise: \(answer.root.status)")
            #expect(answer.status == .infeasible, "\(answer.status), \(answer.warnings)")
        }
        // The premise that the small limits are in the way: it is not decided after 740 nodes, 20 for each of 12 columns and
        // 500 for the open one.
        let (outcome, _) = try await BranchAndBound(nodeLimit: 740, deterministic: true).feasibilitySearch(lp, context: SolveContext())
        #expect(outcome == .undecided, "the premise: \(outcome) within 740 nodes")
    }

    // MARK: - The caller's limits (beside the older tests that waited on a search without an end)

    /// The caller's time ends a search for a point that is not at its own limit yet, with the answer and the one warning
    /// from before the search had one. (Beside `aLimitOfTheCallerLeavesTheOldAnswer` and
    /// `whatACallerSeesOfASearchForAPointThatDoesNotEnd`: the model they had is now left after a fraction of a second,
    /// and since the repair they ask their limits of this model too.)
    @Test func theCallersTimeEndsALongSearch() async throws {
        var context = SolveContext()
        context.timeLimit = 0.3
        let started = Deadline.now
        let answer = try await BranchAndBound().solve(Self.long, context: context)
        let seconds = secondsSince(started)
        #expect(answer.status == .infeasibleOrUnbounded && answer.primal == nil, "\(answer.status)")
        #expect(answer.warnings == [old], "\(answer.warnings)")
        #expect(seconds >= 0.25, "the search ran to the limit: \(seconds) s")
        #expect(answer.nodesProcessed == 0 && answer.lpIterations == 0 && answer.incumbents == 0)
    }

    // (The pass had a third test here, `aLongSearchHasWhatIsLeftOfTheCallersTime`: a limit of 1.5 s with a root that
    // sleeps for 1 s. `ReviewUNB01Step3Tests/theSearchForAPointHasWhatIsLeftOfTheCallersTime` asks that of this model
    // since the repair, with the upper end that tells the time that is left from a new limit, which the pass's test
    // did not have. Both are red inside a whole run of the target, where that root is not through after 1.5 s; the
    // session kept the older one and left the second out.)

    /// A caller that cancels its task gets the old answer with the old warning alone. (Beside
    /// `aCancellationEndsTheSearchForAPointWithTheOldAnswer`, which has this model since the repair and cancels after
    /// a fixed 0.3 s; here the cancellation waits for the search for a point to have begun.)
    @Test func aCancellationEndsALongSearch() async throws {
        var guarded = SolveContext()
        guarded.timeLimit = 60
        let engine = CountedSimplex()
        let started = Deadline.now
        let task = Task { try await BranchAndBound(engine: engine).solve(Self.long, context: guarded) }
        // The first LP is the root's. From the second on the search for a point runs, however busy the machine is.
        while await engine.count.solves < 2, secondsSince(started) < 30 { try await Task.sleep(nanoseconds: 5_000_000) }
        task.cancel()
        let answer = try await task.value
        #expect(answer.status == .infeasibleOrUnbounded && answer.warnings == [old], "\(answer.status), \(answer.warnings)")
        #expect(secondsSince(started) < 30, "ended by the time limit of 60 s, and not by the cancellation")
    }

    // MARK: - Finding 2: the search finds a point that is near

    /// The step 2 review's model, whose point (4, 8, 5, 5, 9) the search passed by on its way outward: found on one
    /// worker and on eight, as the caller asks for them, five times each. Without the repair the search on one worker
    /// ran to the time limit, and on eight it depended on the order in which they came.
    @Test func thePointOfTheWanderingModelIsFoundWhateverTheOrder() async throws {
        let lp = PointSearchModels.wandering
        for (deterministic, threads) in [(true, 1), (false, 1), (false, 8)] {
            for run in 0..<5 {
                var context = SolveContext()
                (context.timeLimit, context.threads) = (120, threads)
                let answer = try await BranchAndBound(deterministic: deterministic).solve(lp, context: context)
                #expect(answer.status == .unbounded, "\(threads) workers, run \(run): \(answer.status), \(answer.warnings)")
                #expect(answer.primal.map { PointSearchModels.isExact($0, lp) } ?? false, "\(String(describing: answer.primal))")
                if answer.status != .unbounded { return }
            }
        }
    }

    /// The 21 seeded models of the review's families whose point the search on one worker did not find in 5,000 nodes, of 762
    /// that have one (the step 2 review's model is the other that it missed): each is unbounded, by a point that holds it. They
    /// are the whole price of a search without costs. Without the repair each of them ran to its time limit.
    @Test func theSeededModelsWhoseSearchWentOutwardAreUnbounded() async throws {
        let seeds: [(kind: Int, seeds: [UInt64])] = [
            (0, [56, 101, 158, 192, 194, 230]), (2, [107, 180]),
            (3, [22, 38, 56, 89, 105, 108, 139, 169, 188, 196, 216, 249]),
        ]
        var models = seeds.flatMap { kind, seeds in
            seeds.map { ("family B, kind \(kind), seed \($0)", PointSearchModels.b(seed: $0, kind: kind).lp) }
        }
        models.append(("family A, seed 47", PointSearchModels.a(seed: 47)))
        #expect(models.count == 21)
        let lost = try await withThrowingTaskGroup(of: String?.self) { group in
            for (name, lp) in models {
                group.addTask {
                    var context = SolveContext()
                    context.timeLimit = 120
                    let answer = try await BranchAndBound(deterministic: true).solve(lp, context: context)
                    let holds = answer.primal.map { PointSearchModels.holdsInWholeNumbers($0, lp) } ?? false
                    return answer.status == .unbounded && holds ? nil : "\(name): \(answer.status)"
                }
            }
            return try await group.reduce(into: [String]()) { lost, line in if let line { lost.append(line) } }
        }
        #expect(lost.isEmpty, "\(lost.sorted())")
    }

    /// The search for a point of the parity models of the step 2 review holds under load: 24 searches at once, each with
    /// eight workers or as a deterministic one, on a machine that has fewer cores than that. (Its test
    /// `theSearchForAPointFindsThePointOfParityModels` was red in whole runs of the target and green alone.)
    @Test func theParityModelsHaveTheirPointUnderLoad() async throws {
        let parity = PointSearchModels.dense(
            c: [0, 0, 0, -1], rows: [[2, -2, -1, 0]], rl: [1], ru: [1], xl: [0, 0, 0, 0], xu: [inf, inf, 1, inf],
            integer: [0, 1, 2, 3])
        let three = PointSearchModels.dense(
            c: [0, 0, 0, -1], rows: [[3, -3, -1, 0]], rl: [1], ru: [1], xl: [0, 0, 0, 0], xu: [inf, inf, 5, inf],
            integer: [0, 1, 2, 3])
        let lost = try await withThrowingTaskGroup(of: String?.self) { group in
            for run in 0..<24 {
                let (lp, deterministic) = (run % 2 == 0 ? parity : three, run % 4 < 2)
                group.addTask {
                    var context = SolveContext()
                    (context.timeLimit, context.threads) = (60, 8)
                    let rules: Presolve.Options.Rules = run % 8 < 4 ? .all : []
                    let (outcome, point) = try await BranchAndBound(deterministic: deterministic, presolveRules: rules)
                        .feasibilitySearch(lp, context: context)
                    let holds = point.map { PointSearchModels.isExact($0, lp) } ?? false
                    return outcome == .feasible && holds ? nil : "run \(run): \(outcome), \(String(describing: point))"
                }
            }
            return try await group.reduce(into: [String]()) { lost, line in if let line { lost.append(line) } }
        }
        #expect(lost.isEmpty, "\(lost)")
    }

    // MARK: - Finding 3: a point that cannot be read proves nothing

    /// Family A of the review with the cuts on, which take the LPs' points far out: of its 600 models 158 have an unbounded
    /// root. The presolve finds that four of them have no point; of the other 154, by HiGHS, 150 have one and four have
    /// none (seeds 7, 201, 220, 434). Every "unbounded" has a point that holds its rows in whole arithmetic, and no model
    /// that has one is missed. Without the repair seed 434 was called unbounded at values of 10¹⁵ that miss its first
    /// row, and seed 47 was left open.
    @Test func everyProofOfTheFamilyWithCutsIsAPoint() async throws {
        var (roots, unbounded, settled, wrong) = (0, 0, [UInt64](), [String]())
        for seed in 0..<UInt64(600) {
            let lp = PointSearchModels.a(seed: seed)
            let answer = try await BranchAndBound(cuts: .default, nodeLimit: 1_500, deterministic: true).solve(lp)
            guard answer.root.status == .unbounded else { continue }
            roots += 1
            if answer.warnings.contains(where: { $0.hasPrefix("bound tightening found the model infeasible") }) { settled.append(seed) }
            guard answer.status == .unbounded else { continue }
            unbounded += 1
            let point = answer.primal ?? []
            if !PointSearchModels.holdsInWholeNumbers(point, lp) || [7, 201, 220, 434].contains(seed) {
                wrong.append("seed \(seed) at \(point)")
            }
        }
        #expect(wrong.isEmpty, "\(wrong)")
        #expect(roots == 158 && unbounded == 150, "\(roots) unbounded roots, \(unbounded) called unbounded")
        #expect(settled.count == 4 && Set(settled).isDisjoint(with: [7, 201, 220, 434]), "settled by the presolve: \(settled)")
    }

    // MARK: - Finding 4, which stays as it is

    /// The picture of a ray that is one only within the tolerance (finding 4 of the group's review, not repaired: HiGHS
    /// 1.16.1 gives the same answer). min −1e-6·x with x = w and (1 + δ)·x − w − y ≤ 0 is bounded for every δ > 0, with
    /// its optimum at x = 1/δ. For δ ≥ 1e-10 it is found; below, the ray's miss of δ is inside the tolerance on a ray, and the
    /// answer is "unbounded" or leaves it open. A change of either side of that line shows here.
    @Test func theLineBetweenARayAndNoneIsWhereItWas() async throws {
        func answer(_ delta: Double) async throws -> BranchAndBoundAnalysis<SimplexAnalysis> {
            let lp = PointSearchModels.dense(
                c: [-1e-6, 0, 0], rows: [[1, -1, 0], [1 + delta, -1, -1]], rl: [0, -inf], ru: [0, 0], xl: [0, 0, 0],
                xu: [inf, inf, 1], integer: [0, 2])
            var context = SolveContext()
            context.timeLimit = 15
            return try await BranchAndBound(nodeLimit: 5000).solve(lp, context: context)
        }
        for delta in [1e-11, 1e-12, 1e-13, 1e-14] {
            let status = try await answer(delta).status
            #expect(status == .unbounded || status == .infeasibleOrUnbounded, "δ = \(delta): \(status)")
        }
        for delta in [1e-10, 1e-9, 1e-8, 1e-6] {
            let found = try await answer(delta)
            #expect(found.status == .optimal, "δ = \(delta): \(found.status)")
            let expected = -1e-6 / delta
            #expect(
                found.objectiveValue.map { Swift.abs($0 - expected) <= 1e-3 * Swift.abs(expected) } ?? false,
                "δ = \(delta): \(String(describing: found.objectiveValue)), not \(expected)")
        }
    }
}
