import Dispatch
import Foundation
import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

// The review of group AUT-01 (`Automatic` as a portfolio of branch and bound and CP-SAT on
// pure-integer models that CP-SAT accepts; specification v0.2 §9.4).
//
// `ReviewAUT01FindingTests`: one test per finding, red while the finding stands.
// `ReviewAUT01ConfirmationTests`: what the review checked and found sound that the group's own
// tests do not pin, and the tests that kill the mutants the group's tests let pass.

private let portfolioName = "Portfolio(BranchAndBound<Simplex(.primal)>, CPSAT)"
private let searchName = "BranchAndBound<Simplex(.primal)>"
private let oneThreadWarning = "one thread: the integer portfolio was not used"

/// The cancellation and limit latency the liveness tests allow (`LatencyBounds.max` of
/// `Tests/ZTronLPLivenessTests/L1CancellationTests.swift`, rule L1): 0.8 s in a debug build,
/// 0.2 s in a release build.
private var latencyBound: Double {
    #if DEBUG
    return 0.8 * LivenessHarness.instrumentationScale
    #else
    return 0.2 * LivenessHarness.instrumentationScale
    #endif
}

private func seconds() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }

private func context(threads: Int, timeLimit: Double? = 20) -> SolveContext {
    var context = SolveContext()
    context.threads = threads
    context.timeLimit = timeLimit
    return context
}

/// The package's root, from this file's path.
private let packageRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private func text(of path: String) throws -> String {
    try String(contentsOf: packageRoot.appendingPathComponent(path), encoding: .utf8)
}

/// Two integer columns x, y in 0...5, one row x + y against `side` (an equality, or `≤`),
/// maximizing x + 2y. With the side 5 − 4e-9 the point (0, 5) violates the row by 4e-9: more
/// than CP-SAT's snap of a fractional side to the next integer (1e-9, absolute,
/// `CPModel.boundSnap`), less than the oracle's allowance (1e-9 · 5) and the primal
/// feasibility tolerance of the other engines (1e-7).
private func nearIntegerSide(_ side: Double, equality: Bool) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)]),
        c: [-1, -2], sense: .maximize, xl: [0, 0], xu: [5, 5],
        rl: [equality ? side : -.infinity], ru: [side], integerColumns: [0, 1])
}

/// max x (or min x) over one integer column in [low, low + 100], no row.
private func largeBox(low: Double, maximize: Bool) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 0, cols: 1, []), c: [maximize ? -1 : 1],
        sense: maximize ? .maximize : .minimize, xl: [low], xu: [low + 100], rl: [], ru: [], integerColumns: [0])
}

/// A pure-integer model of `rows · columns` nonzeros that CP-SAT accepts and whose first column
/// has no whole value between its bounds (0.2...0.8): every engine answers `.infeasible`, and
/// CP-SAT's loader still reads every row (it goes on with a harmless domain).
private func largeEmptyDomainModel(rows m: Int, columns n: Int) -> CompiledLP {
    var rng = SeededGenerator(seed: 5)
    var entries: [(row: Int, col: Int, value: Double)] = []
    entries.reserveCapacity(m * n)
    for i in 0..<m { for j in 0..<n { entries.append((i, j, Double(rng.integer(in: 1...20)))) } }
    var xl = [Double](repeating: 0, count: n)
    var xu = [Double](repeating: 1, count: n)
    xl[0] = 0.2
    xu[0] = 0.8
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: (0..<n).map { _ in -Double(rng.integer(in: 1...30)) },
        xl: xl, xu: xu, rl: [Double](repeating: -.infinity, count: m), ru: [Double](repeating: Double(n * 10 / 4), count: m),
        integerColumns: (0..<n).map { Int32($0) })
}

/// The events a listener receives, in order.
private final class EventLog: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [SolverEvent] = []
    private var firstAt: Double? = nil
    let start = seconds()

    func record(_ event: SolverEvent) {
        lock.lock()
        defer { lock.unlock() }
        if firstAt == nil { firstAt = seconds() - start }
        stored.append(event)
    }

    var events: [SolverEvent] {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    var firstEventAfter: Double? {
        lock.lock()
        defer { lock.unlock() }
        return firstAt
    }
}

/// A small random pure-integer model with integer data, of one of the kinds below; its box has
/// at most 4⁵ points, so `IntegerEnumeration` is its oracle.
private func smallIntegerModel(seed: UInt64, kind: Int) -> CompiledLP {
    var rng = SeededGenerator(seed: seed &* 7919 &+ UInt64(kind))
    let n = rng.integer(in: 2...5)
    let m = rng.integer(in: 1...3)
    var xl: [Double] = []
    var xu: [Double] = []
    for _ in 0..<n {
        let low = Double(rng.integer(in: -3...1))
        xl.append(low)
        xu.append(low + Double(rng.integer(in: 0...3)))
    }
    func coefficient() -> Double {
        let k = Double(rng.integer(in: -6...6))
        switch kind {
        case 1: return k * 100_000 + Double(rng.integer(in: -3...3))   // large coefficients
        case 2: return k / 4                                             // quarters
        case 3: return k / 10 + Double(rng.integer(in: 0...2)) / 100     // two decimals
        case 4: return 2 * k                                             // even coefficients
        default: return k
        }
    }
    var entries: [(row: Int, col: Int, value: Double)] = []
    var rl: [Double] = []
    var ru: [Double] = []
    let anchor = (0..<n).map { xl[$0] + Double(rng.integer(in: 0...Int(xu[$0] - xl[$0]))) }
    for i in 0..<m {
        var activity = 0.0
        var any = false
        for j in 0..<n where rng.chance(0.7) {
            let a = coefficient()
            if a == 0 { continue }
            entries.append((i, j, a))
            activity += a * anchor[j]
            any = true
        }
        if !any {
            entries.append((i, 0, 1))
            activity += anchor[0]
        }
        let unit = kind == 1 ? 100_000.0 : 1
        let shift = Double(rng.integer(in: -2...3)) * unit + (kind == 4 ? 1 : 0)
        switch rng.integer(in: 0...3) {
        case 0: rl.append(-.infinity); ru.append(activity + shift)
        case 1: rl.append(activity - shift); ru.append(.infinity)
        case 2:   // an equality
            let side = activity + (rng.chance(0.3) ? shift : 0)
            rl.append(side); ru.append(side)
        default: rl.append(activity - Swift.abs(shift)); ru.append(activity + Swift.abs(shift) + Double(rng.integer(in: 0...2)) * unit)
        }
    }
    let c: [Double]
    switch kind {
    case 5: c = [Double](repeating: Double(rng.integer(in: 0...1)), count: n)                // ties
    case 6: c = (0..<n).map { _ in Double(rng.integer(in: -9...9)) * 10_000 }                 // large costs
    default: c = (0..<n).map { _ in Double(rng.integer(in: -9...9)) }
    }
    let maximize = rng.chance(0.5)
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: maximize ? c.map { -$0 } : c,
        sense: maximize ? .maximize : .minimize, xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: (0..<n).map { Int32($0) })
}

/// Whether `x` is an integer point of `lp` within 1e-6 (relative to the row's activity).
private func admits(_ x: [Double], _ lp: CompiledLP) -> Bool {
    for j in 0..<lp.n {
        if Swift.abs(x[j] - x[j].rounded()) > 1e-6 || x[j] < lp.xl[j] - 1e-6 || x[j] > lp.xu[j] + 1e-6 { return false }
    }
    let activity = lp.rowActivity(x)
    for i in 0..<lp.m {
        let tolerance = 1e-6 * Swift.max(1, Swift.abs(activity[i]))
        if activity[i] < lp.rl[i] - tolerance || activity[i] > lp.ru[i] + tolerance { return false }
    }
    return true
}

/// The gap `.optimal` allows (`Tolerances`, README risk 10): max(1e-6, 1e-4 · max(1, |objective|)).
private func slack(_ objective: Double) -> Double { Swift.max(1e-6, 1e-4 * Swift.max(1, Swift.abs(objective))) }

private enum ReviewModels {
    /// A binary knapsack with whole weights and values, maximizing.
    static func knapsack(_ n: Int) -> CompiledLP {
        let weights = (0..<n).map { Double(3 + ($0 * 7) % 11) }
        let values = (0..<n).map { Double(5 + ($0 * 5) % 13) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: n, (0..<n).map { (row: 0, col: $0, value: weights[$0]) }),
            c: values.map { -$0 }, sense: .maximize, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            rl: [-.infinity], ru: [(weights.reduce(0, +) / 2).rounded(.down)], integerColumns: (0..<n).map { Int32($0) })
    }
}

// MARK: - Findings

@Suite(.serialized) struct ReviewAUT01FindingTests {
    /// Critical. `x + y = 5 − 4e-9` over x, y in 0...5, max x + 2y: the oracle
    /// (`IntegerEnumeration`, allowance 5e-9) and `BranchAndBound` alone (the old default, and
    /// `Automatic` at one thread) answer `.optimal` 10 at (0, 5). CP-SAT reads the side exactly:
    /// 4e-9 is beyond its snap of 1e-9 (`CPModel.boundSnap`), so the row becomes x + y ≤ 4 and
    /// x + y ≥ 5, and CP-SAT proves the model infeasible at load. `Automatic()` with 2 threads
    /// answered `.infeasible` in 20 of 20 runs, with 8 threads in 20 of 20 (side 5 − 2e-9: 20
    /// of 20 and 17 of 20). The same row as `≤`: CP-SAT answers `.optimal` 8 (x + y ≤ 4), and
    /// `Automatic()` with 8 threads gave 8 in 19 of 20 runs, 10 in 1. On 200 random rows with a
    /// side 1e-10 to 9e-10 (relative) off a whole activity, CP-SAT said `.infeasible` on 24
    /// models that branch and bound solved and the oracle finds feasible.
    @Test func automaticAnswersARowWithinTheFeasibilityToleranceAsBranchAndBoundDid() async throws {
        let equality = nearIntegerSide(5 - 4e-9, equality: true)
        let lessEqual = nearIntegerSide(5 - 4e-9, equality: false)
        // The reference: the oracle and branch and bound alone.
        #expect(IntegerEnumeration.optimum(of: equality)?.objective == 10)
        let search = try await BranchAndBound(engine: Simplex(.primal)).solve(equality, context: context(threads: 1))
        #expect(search.status == .optimal && search.objectiveValue == 10, "branch and bound alone: \(search.status)")
        // CP-SAT alone, deterministic: the cause.
        let cpsat = try await CPSAT(deterministic: true).solve(equality, context: context(threads: 1))
        #expect(cpsat.status == .optimal && cpsat.objectiveValue == 10, "CPSAT alone: \(cpsat.status)")
        // What a caller of the default strategy gets.
        for threads in [2, 8] {
            var answers: [String] = []
            for _ in 0..<5 {
                for model in [equality, lessEqual] {
                    let analysis = try await Automatic().solve(model, context: context(threads: threads))
                    if analysis.status != .optimal || analysis.objectiveValue != 10 {
                        answers.append("\(analysis.status) \(analysis.objectiveValue.map { "\($0)" } ?? "-")")
                    }
                }
            }
            #expect(answers.isEmpty, "Automatic, \(threads) threads, 10 runs: \(answers)")
        }
    }

    /// High. max x over one integer column in [1e10, 1e10 + 100]: `BranchAndBound()` (the old
    /// default) answers the bound, 1e10 + 100; `CPSAT()` alone answers `.optimal` 1e10 + 1, 99
    /// below, within its relative gap 1e-4 · 1e10 = 1e6 (its `bound` is the optimum). With
    /// `Automatic()` that answer wins the race: 20 of 20 runs at 2 threads and 19 of 20 at 8
    /// gave 1e10 + 1 (the existing `LargeIntegerBoundsTests.anOptimalPointStaysInsideLargeIntegerBounds`
    /// is red for this). From 1e6 on (allowed gap 100) at 2 threads in every run; with a row
    /// (x + y ≤ 2·low + 150) 50 below at 8 threads in 20 of 20 runs from 1e6 on; minimizing
    /// over a box is exact (the first incumbent is the bound). The answer is within the
    /// documented gap (README risk 10), so not wrong by the contract; it is the exact optimum
    /// the old default gave, lost, and `Automatic` has no gap to tighten.
    @Test func automaticGivesTheOptimumOfALargeIntegerBoxAsBranchAndBoundDid() async throws {
        let model = largeBox(low: 1e10, maximize: true)
        let cpsat = try await CPSAT(deterministic: true).solve(model, context: context(threads: 1))
        #expect(cpsat.objectiveValue == 1e10 + 100, "CPSAT alone: \(cpsat.status) \(String(describing: cpsat.objectiveValue))")
        for threads in [2, 8] {
            var answers: [Double] = []
            for _ in 0..<10 {
                let analysis = try await Automatic().solve(model, context: context(threads: threads))
                #expect(analysis.status == .optimal)
                if let value = analysis.objectiveValue, value != 1e10 + 100 { answers.append(value - 1e10) }
            }
            #expect(answers.isEmpty, "Automatic, \(threads) threads, 10 runs, above 1e10: \(answers)")
        }
    }

    /// Medium (rule L1). `Automatic.choice(for:)` loads the model as CP-SAT does before the
    /// solve starts: outside the time limit, before `.started`, not cancellable; with one
    /// thread only to decide the warning. Measured (debug) on 600,000 nonzeros: the choice
    /// 1.41 s; one thread, limit 0.1 s: `Automatic` 3.66 s against 2.45 s for branch and bound
    /// alone; two threads 4.17 s; cancelled after 0.05 s: 3.80 s against 2.46 s; first event
    /// after 1.38 s. This test: the same 600,000 nonzeros with a first column that has no whole
    /// value; the numbers are in its messages (a run at 800,000: the choice 2.36 s, first
    /// event after 2.34 s, `Automatic` 4.15 s against 1.90 s for branch and bound alone,
    /// cancelled after 0.05 s: 4.02 s). That branch and bound alone overruns a limit of 0.1 s
    /// on this model is older than the group and not this finding: the test asks only that
    /// `Automatic` add no more than the latency bound to it.
    @Test func theLoadOfTheChoiceIsInsideTheLimitAndCancellable() async throws {
        let model = largeEmptyDomainModel(rows: 100, columns: 6_000)
        var start = seconds()
        let alone = try await BranchAndBound(engine: Simplex(.primal)).solve(model, context: context(threads: 1, timeLimit: 0.1))
        let aloneSeconds = seconds() - start
        var limited = context(threads: 1, timeLimit: 0.1)
        let log = EventLog()
        limited.progress = { log.record($0) }
        start = seconds()
        let automatic = try await Automatic().solve(model, context: limited)
        let automaticSeconds = seconds() - start
        #expect(
            automaticSeconds <= aloneSeconds + latencyBound,
            "limit 0.1 s, one thread: Automatic \(automaticSeconds) s (\(automatic.status)), branch and bound alone \(aloneSeconds) s (\(alone.status)), first event (after the choice's load) after \(log.firstEventAfter ?? -1) s")
        let cancelled = await LivenessHarness.cancellationLatency(Automatic(), problem: model, context: context(threads: 1, timeLimit: nil), after: 0.05)
        #expect(
            cancelled.finishedFirst || cancelled.latency <= aloneSeconds + latencyBound,
            "cancelled 0.05 s in: returned after \(cancelled.latency) s (\(cancelled.status)); branch and bound alone takes \(aloneSeconds) s")
    }

    /// Medium (a caller in the package). The MIPLIB runner records the engine's counters by
    /// unwrapping `Automatic`'s analysis to `BranchAndBoundAnalysis`, and its comment says
    /// "the wrapper says which engine ran (`engine`)". With the portfolio (the sweep's
    /// default of 2 threads) the analysis is a `PortfolioAnalysis` and `engine` names the
    /// portfolio: the records of `Automatic()` lose the node and LP counters, the root bounds
    /// and the incumbents by source even when branch and bound won, and nothing records which
    /// member answered (`PortfolioAnalysis.winner`). Red while the sentence stands and the
    /// runner does not read the portfolio's analysis.
    @Test func theRunnerRecordsWhatThePortfolioRan() throws {
        let runner = try text(of: "Scripts/miplib/Sources/Runner/main.swift")
        let readsThePortfolio = runner.contains("PortfolioAnalysis")
        let sentenceStands = runner.contains("the wrapper says which engine ran")
        #expect(
            readsThePortfolio || !sentenceStands,
            "Scripts/miplib/Sources/Runner/main.swift:118 and addCounters do not look into a PortfolioAnalysis")
    }

    /// Low (wording, the group's design). Specification v0.2 §9.4: "`Portfolio` ... picks its
    /// answer without regard to which finished first". `Portfolio` returns the first
    /// conclusive result by arrival (`Portfolio.swift`, its type comment and `winnerPosition`);
    /// only among inconclusive results is the order of arrival ignored. The race is what makes
    /// the two findings above depend on the run.
    @Test func theDesignSaysThatThePortfolioTakesTheFirstConclusion() throws {
        let specification = try text(of: "SPECIFICATION-v0.2.md")
        let sentenceStands = specification.contains("picks its answer\nwithout regard to which finished first")
        #expect(!sentenceStands, "SPECIFICATION-v0.2.md §9.4 (line 3192)")
    }

    /// Low (a counter). `CPSAT(deterministic: true)` promises "identical results and identical
    /// event sequences across runs" (§10.3, rule C9), but the number of conflicts depends on
    /// the clock. The store raises the stop flag when the gap closes, and the worker sees it at
    /// the next check of its gate, whose stride follows the time the ticks took
    /// (`WorkGate.check`). Minimizing x over [0, 100] counts 1 conflict, the one that ends the
    /// proof, without a listener, and 0 with one that takes 5 ms an event; `enigma` of MIPLIB 3
    /// counts 321 or 322 from run to run. Status, objective and point are the same. Found
    /// beside the repair of the first two findings, and the same before it.
    @Test func aDeterministicRunCountsTheSameWithASlowListener() async throws {
        let model = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 0, cols: 1, []), c: [1], xl: [0], xu: [100], rl: [], ru: [], integerColumns: [0])
        var conflicts: [Int] = []
        for run in 0..<10 {
            var listening = context(threads: 1)
            if run >= 5 { listening.progress = { _ in Thread.sleep(forTimeInterval: 0.005) } }
            let analysis = try await CPSAT(deterministic: true).solve(model, context: listening)
            #expect(analysis.status == .optimal && analysis.objectiveValue == 0, "run \(run): \(analysis.status)")
            conflicts.append(analysis.conflicts)
        }
        #expect(Set(conflicts).count == 1, "conflicts of ten runs, the last five with the listener: \(conflicts)")
    }

    /// Medium (one model, two answers). Branch and bound alone with two workers or more, on
    /// 37.3x + 37.3y = 186.5 − 1e-6 over 0...5, maximizing x + 2y: "optimal 10", and in about 1
    /// solve of 100 "feasible(stoppedBy: searchExhausted) 9" with a warning that a better point
    /// worth about 10 is known. (0, 5) and (1, 4) miss the row by the same 1e-6: the final check
    /// passes both and the rule for incumbents neither. The leaf of (0, 5) has the bound
    /// 10 − 5e-8. When the other leaf is done first its 9 is the incumbent, the next objective
    /// worth having is 10, and the leaf is closed by its bound. The second search
    /// (`BranchAndBound.nothingBetterPassesTheFinalCheck`) then finds the point worth 10, names it in the
    /// warning and drops it. With one worker the better leaf comes first. `Automatic()` has
    /// both answers too, since it gives such a model to branch and bound alone, and
    /// `AutomaticBesideBranchAndBoundFindingTests` is red when it meets the second.
    @Test func branchAndBoundAloneHasOneAnswerOnASideReadInTwoWays() async throws {
        let side = 186.5 - 1e-6
        let model = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 37.3), (row: 0, col: 1, value: 37.3)]),
            c: [-1, -2], sense: .maximize, xl: [0, 0], xu: [5, 5], rl: [side], ru: [side], integerColumns: [0, 1])
        var seen: Set<String> = []
        var runs = 0
        while runs < 1500, seen.count < 2 {
            let analysis = try await BranchAndBound(engine: Simplex(.primal)).solve(model, context: context(threads: 2))
            seen.insert("\(analysis.status) \(analysis.objectiveValue ?? .nan)")
            runs += 1
        }
        #expect(seen == ["optimal 10.0"], "after \(runs) solves: \(seen.sorted())")
    }

    /// Medium, in the default, made by the repair of `AutomaticBesideBranchAndBoundFindingTests`.
    /// 0.1x + 0.1y = 10000 − 1e-5 over 0...200000 has no whole point; HiGHS 1.16.1 says so, with its
    /// presolve and without. The side can be read in two ways (the final check allows 0.01 there), so
    /// `Automatic()` gives the model to branch and bound alone, which had no answer after 60 s at 8
    /// threads. CP-SAT proves it in milliseconds, and until then the portfolio did. The guard is wider
    /// than what the search does: on 4,000 random rows with such a side branch and bound took a
    /// point beyond it in 401, each within 1e-7 · max |a| + 2.2e-12 · |side|. A narrower guard
    /// takes a proof.
    ///
    /// (The session, 2026-12-24: that form, branch and bound alone where a side can be read in two
    /// ways, was built by the second pass on the facade and is NOT in the checkout, because of
    /// this test and of the one before it; specification v0.2 §13.17 item 62 (k). Here the test is
    /// a guard for the next form and is green: the portfolio answers.)
    @Test func anEquationWithoutAWholePointKeepsItsAnswerWhereTheSideIsReadInTwoWays() async throws {
        let side = 10_000 - 1e-5
        let model = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 0.1), (row: 0, col: 1, value: 0.1)]),
            c: [-1, -2], sense: .maximize, xl: [0, 0], xu: [200_000, 200_000], rl: [side], ru: [side], integerColumns: [0, 1])
        #expect(try await CPSAT().solve(model, context: context(threads: 2, timeLimit: 2)).status == .infeasible)
        let analysis = try await Automatic().solve(model, context: context(threads: 2, timeLimit: 2))
        #expect(analysis.status == .infeasible, "\(analysis.engine): \(analysis.status)")
    }

    /// High, in the default, older than the repairs of the first two findings: a model in whole
    /// numbers with two answers. Over 0...4, 8x + 2y + 3z under 70000005x + 80000002y + 50000005z
    /// ≤ 330000024 is at most 32: by enumeration, for CP-SAT, and for HiGHS 1.16.1 with its presolve
    /// and without. Branch and bound says "optimal 35" with (4, 0, 1), one over the side: a node LP
    /// holds a row in the row's own scale, and 1e-7 of the largest coefficient is 8 units; the
    /// final check allows 330. The race of the two members decides: 35 in 12 of 20 solves at 2
    /// threads. Of 158 random models with coefficients of 10⁷ to 10⁹ 36 had two answers, of 146
    /// with smaller ones none. The side is whole, so the repairs of the sides do not see it.
    @Test func automaticHasOneAnswerOnARowOfLargeWholeNumbers() async throws {
        let row = [70_000_005.0, 80_000_002, 50_000_005]
        let model = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 3, (0..<3).map { (row: 0, col: $0, value: row[$0]) }),
            c: [-8, -2, -3], sense: .maximize, xl: [0, 0, 0], xu: [4, 4, 4], rl: [-.infinity], ru: [330_000_024],
            integerColumns: [0, 1, 2])
        var seen: Set<String> = []
        var runs = 0
        while runs < 300, seen.count < 2 {
            let analysis = try await Automatic().solve(model, context: context(threads: 2))
            seen.insert("\(analysis.status) \(analysis.objectiveValue ?? .nan)")
            runs += 1
        }
        #expect(seen == ["optimal 32.0"], "after \(runs) solves: \(seen.sorted())")
    }
}

// MARK: - Confirmations

@Suite struct ReviewAUT01ConfirmationTests {
    /// Judge-first 1 on ordinary integer data: 560 seeded models (small, large coefficients,
    /// quarters, two decimals, even coefficients, ties, large costs; feasible and infeasible;
    /// equality rows) against the enumeration oracle. `Automatic()` with 2 and 8 threads
    /// answers `.optimal` only within the gap of the optimum, `.infeasible` only on an empty
    /// model, with admitted points; where branch and bound alone was `.optimal` it is
    /// `.optimal`. (The review's wider run: 4,150 models, 4 solvers each, no exception; the
    /// near-integer sides of the first finding excepted.)
    @Test func theDefaultAgreesWithTheOracleOnOrdinaryIntegerData() async throws {
        var wrong: [String] = []
        var models = 0
        for kind in 0...6 {
            for seed in UInt64(0)..<80 {
                let lp = smallIntegerModel(seed: seed, kind: kind)
                guard let points = IntegerEnumeration.feasiblePoints(of: lp) else { continue }
                models += 1
                let best = IntegerEnumeration.optimum(of: lp)?.objective
                #expect(CPSAT.accepts(lp))
                let alone = try await BranchAndBound(engine: Simplex(.primal)).solve(lp, context: context(threads: 2))
                for threads in [2, 8] {
                    let tag = "kind \(kind) seed \(seed) \(threads) threads"
                    let analysis = try await Automatic().solve(lp, context: context(threads: threads))
                    if analysis.engine != portfolioName { wrong.append("\(tag): \(analysis.engine)") }
                    if let x = analysis.primal, !admits(x, lp) { wrong.append("\(tag): \(x) not admitted") }
                    switch analysis.status {
                    case .optimal:
                        if let best, let value = analysis.objectiveValue {
                            if Swift.abs(value - best) > slack(value) { wrong.append("\(tag): optimal \(value), optimum \(best)") }
                        } else {
                            wrong.append("\(tag): optimal on an infeasible model")
                        }
                    case .infeasible:
                        if !points.isEmpty { wrong.append("\(tag): infeasible, \(points.count) points") }
                    default:
                        wrong.append("\(tag): \(analysis.status)")
                    }
                    if alone.status == .optimal && analysis.status != .optimal { wrong.append("\(tag): \(analysis.status), alone optimal") }
                }
            }
        }
        #expect(models == 560)
        #expect(wrong.isEmpty, "\(wrong.prefix(10))")
    }

    /// Judge-first 2: a model with an integer and a continuous column, an integer model CP-SAT
    /// refuses and an LP run as the strategy the old choice named, at 1, 2 and 8 threads: the
    /// same engine name, the same analysis type, status and objective, and no warning of the
    /// portfolio.
    @Test func whatMustNotChangeDoesNot() async throws {
        var models: [(String, CompiledLP)] = []
        for seed in UInt64(1)...6 {
            models.append(("mixed \(seed)", InstanceGenerator.randomMILP(rows: 5, columns: 12, seed: seed, integerFraction: 0.5)))
            models.append(("refused \(seed)", InstanceGenerator.randomMILP(rows: 5, columns: 12, seed: seed, integralData: false)))
            models.append(("lp \(seed)", InstanceGenerator.randomMILP(rows: 5, columns: 12, seed: seed, integerFraction: 0)))
        }
        for (name, model) in models {
            #expect(!CPSAT.accepts(model), "\(name) is accepted")
            for threads in [1, 2, 8] {
                let analysis = try await Automatic().solve(model, context: context(threads: threads))
                #expect(!analysis.warnings.contains(oneThreadWarning), "\(name), \(threads)")
                if model.hasIntegerColumns {
                    #expect(Automatic.choice(for: model) == .branchAndBound, "\(name)")
                    let direct = try await BranchAndBound(engine: Simplex(.primal)).solve(model, context: context(threads: threads))
                    #expect(analysis.engine == searchName, "\(name), \(threads): \(analysis.engine)")
                    #expect(analysis.unwrap(as: BranchAndBoundAnalysis<SimplexAnalysis>.self) != nil, "\(name), \(threads)")
                    #expect(analysis.status == direct.status, "\(name), \(threads): \(analysis.status), \(direct.status)")
                    if let a = analysis.objectiveValue, let b = direct.objectiveValue {
                        #expect(Swift.abs(a - b) <= slack(b), "\(name), \(threads): \(a), \(b)")
                    }
                } else {
                    #expect(Automatic.choice(for: model) == .dualSimplex, "\(name)")
                    let direct = try await Simplex(.dual).solve(model, context: context(threads: threads))
                    #expect(analysis.engine == "Simplex(.dual)", "\(name), \(threads): \(analysis.engine)")
                    #expect(analysis.unwrap(as: SimplexAnalysis.self) != nil, "\(name), \(threads)")
                    #expect(analysis.status == direct.status && analysis.objectiveValue == direct.objectiveValue, "\(name), \(threads)")
                }
            }
        }
    }

    /// Judge-first 2, one thread: on accepted integer models the run is the search the old
    /// choice ran, field by field (nodes, LP iterations, incumbents, the cut summary with the
    /// default cuts, gap, point), and the warning is the only addition. Kills the mutant of
    /// `Automatic.adding` that rebuilds the analysis without the search's cut summary, which
    /// the group's tests let pass (they compare status, objective, warnings and the type).
    @Test func oneThreadIsTheOldSearchFieldByField() async throws {
        var models: [(String, CompiledLP)] = [("knapsack 30", ReviewModels.knapsack(30))]
        for seed in UInt64(1)...6 {
            models.append(("random \(seed)", InstanceGenerator.randomMILP(rows: 5, columns: 15, seed: seed)))
        }
        for (name, model) in models {
            #expect(Automatic.choice(for: model) == .integerPortfolio, "\(name)")
            let one = context(threads: 1)
            let alone = try await BranchAndBound(engine: Simplex(.primal), cuts: .default).solve(model, context: one)
            let automatic = try await Automatic(cuts: .default).solve(model, context: one)
            let search = try #require(automatic.unwrap(as: BranchAndBoundAnalysis<SimplexAnalysis>.self), "\(name)")
            #expect(automatic.engine == searchName)
            #expect(automatic.warnings == [oneThreadWarning] + alone.warnings, "\(name)")
            #expect(search.status == alone.status && search.objectiveValue == alone.objectiveValue && search.primal == alone.primal, "\(name)")
            #expect(search.nodesProcessed == alone.nodesProcessed && search.lpIterations == alone.lpIterations, "\(name): \(search.nodesProcessed), \(alone.nodesProcessed)")
            #expect(search.incumbents == alone.incumbents && search.incumbentHistory.count == alone.incumbentHistory.count, "\(name)")
            #expect(search.gap == alone.gap, "\(name)")
            #expect(search.cuts.rounds == alone.cuts.rounds && search.cuts.kept == alone.cuts.kept && search.cuts.applied == alone.cuts.applied, "\(name): cuts \(search.cuts.rounds), \(alone.cuts.rounds)")
            #expect(search.cuts.rootBoundBefore == alone.cuts.rootBoundBefore && search.cuts.rootBoundAfter == alone.cuts.rootBoundAfter, "\(name)")
        }
        // The default cuts do run on the knapsack, so the comparison above sees them.
        let knapsack = try await Automatic(cuts: .default).solve(ReviewModels.knapsack(30), context: context(threads: 1))
        #expect((knapsack.unwrap(as: BranchAndBoundAnalysis<SimplexAnalysis>.self)?.cuts.rounds ?? 0) > 0)
    }

    /// The cuts of `Automatic(cuts:)` reach the search inside the portfolio that `solve` runs,
    /// not only the `integerPortfolio` property the group's test inspects. A memory budget of
    /// 1 KB stops CP-SAT at once (`.memoryBudget`), so branch and bound is the winner (10 of
    /// 10 runs) and its analysis is the portfolio's `base`. Kills the mutant in which `solve`
    /// builds `Portfolio([BranchAndBound(engine: Simplex(.primal)), CPSAT()])` without the cuts:
    /// the engine names are the same, and the group's tests let it pass.
    @Test func theCutsReachTheSearchOfThePortfolioThatRuns() async throws {
        for cuts in [Cuts.default, Cuts.none] {
            var budget = context(threads: 2)
            budget.memoryBudgetBytes = 1 << 10
            let analysis = try await Automatic(cuts: cuts).solve(ReviewModels.knapsack(30), context: budget)
            #expect(analysis.engine == portfolioName)
            let portfolio = try #require(analysis.unwrap(as: PortfolioAnalysis.self))
            #expect(portfolio.winner == searchName, "\(portfolio.winner): \(portfolio.others)")
            let search = try #require(portfolio.base.unwrap(as: BranchAndBoundAnalysis<SimplexAnalysis>.self))
            #expect((search.cuts.rounds > 0) == (cuts == .default), "\(cuts): \(search.cuts.rounds) rounds")
            // What the type's comment says of the winner: the search's own analysis and basis.
            #expect(analysis.finalBasis != nil)
        }
    }

    /// Judge-first 6: with the portfolio a listener sees `.started` once, first, with the
    /// portfolio's name, `.finished` once, last, with the analysis's status, and incumbents
    /// none of which is better than the optimum (so none comes from a point the model does not
    /// admit).
    @Test func thePortfolioReportsOneStartOneFinishAndAdmittedIncumbents() async throws {
        let models: [(String, CompiledLP)] = [
            ("knapsack 10", ReviewModels.knapsack(10)),
            ("random 3", InstanceGenerator.randomMILP(rows: 5, columns: 15, seed: 3)),
            ("random 7", InstanceGenerator.randomMILP(rows: 4, columns: 12, seed: 7)),
            ("small 11", smallIntegerModel(seed: 11, kind: 0)),
            ("small 12", smallIntegerModel(seed: 12, kind: 1)),
        ]
        for (name, model) in models {
            let optimum = IntegerEnumeration.optimum(of: model)?.objective
            for threads in [2, 8] {
                var listening = context(threads: threads)
                let log = EventLog()
                listening.progress = { log.record($0) }
                let analysis = try await Automatic().solve(model, context: listening)
                let events = log.events
                let tag = "\(name), \(threads) threads"
                if case .started(let engine, _, _, _)? = events.first {
                    #expect(engine == portfolioName, "\(tag): \(engine)")
                } else {
                    Issue.record("\(tag): the first event is not .started")
                }
                #expect(events.filter { if case .started = $0 { return true } else { return false } }.count == 1, "\(tag)")
                #expect(events.filter(\.isFinished).count == 1, "\(tag)")
                if case .finished(let status, _)? = events.last {
                    #expect(status == analysis.status, "\(tag)")
                } else {
                    Issue.record("\(tag): the last event is not .finished")
                }
                if let optimum {
                    for case .newIncumbent(let objective, _, let source) in events {
                        let better = model.sense == .maximize ? objective > optimum + 1e-9 : objective < optimum - 1e-9
                        #expect(!better, "\(tag): incumbent \(objective) from \(source), optimum \(optimum)")
                    }
                }
            }
        }
    }

    /// Open choice 1. The replacing model `2x − 2y = 1` is a fair test of
    /// `automaticProvesWhatCPSATProves`: within the row's 2 s branch and bound alone does not
    /// prove it, CP-SAT alone does, and `Automatic()` with 2 threads answers `.infeasible`
    /// with CP-SAT the winner. (At 0.5 s CP-SAT missed it once, in a run of the whole target
    /// beside this file's 800,000-nonzero test: 0.07 s alone is not a margin under load.) And the row's model fails for the reason the
    /// author gives: the same 40 binaries with the two rounded rows written out (Σx ≤ 20 and
    /// Σx ≥ 21) are proved infeasible at once, because the LP propagator relaxes rows as given
    /// (`LPRelaxation.swift`, `rl`/`ru` of the problem), where `2·Σx = 41` has the point
    /// x = 41/80 and two separate rows do not.
    @Test func theRowThreeModelsAreWhatTheAuthorSays() async throws {
        let parity = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 2.0), (row: 0, col: 1, value: -2.0)]),
            c: [0, 0], xl: [0, 0], xu: [100_000, 100_000], rl: [1], ru: [1], integerColumns: [0, 1])
        let alone = try await BranchAndBound(engine: Simplex(.primal)).solve(parity, context: context(threads: 2, timeLimit: 2))
        #expect(alone.status != .infeasible, "branch and bound alone: \(alone.status)")
        let cpsat = try await CPSAT().solve(parity, context: context(threads: 2, timeLimit: 2))
        #expect(cpsat.status == .infeasible)
        let automatic = try await Automatic().solve(parity, context: context(threads: 2, timeLimit: 2))
        #expect(automatic.status == .infeasible)
        #expect(automatic.unwrap(as: PortfolioAnalysis.self)?.winner == "CPSAT")

        let n = 40
        let rounded = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: n, (0..<n).flatMap { [(row: 0, col: $0, value: 1.0), (row: 1, col: $0, value: 1.0)] }),
            c: [Double](repeating: 0, count: n), xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            rl: [-.infinity, 21], ru: [20, .infinity], integerColumns: (0..<n).map { Int32($0) })
        let written = try await CPSAT().solve(rounded, context: context(threads: 2, timeLimit: 2))
        #expect(written.status == .infeasible, "\(written.status) after \(written.conflicts) conflicts")
    }
}
