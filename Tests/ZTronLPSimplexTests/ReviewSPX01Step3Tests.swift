import Darwin
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// Review of step SPX-01.3: the buffers of the dual loop and its rejected rows belong to the
// engine. The group's own tests set the flags by hand; here the loop sets them, through a
// factorization that disagrees with itself.

/// What a `DisagreeingBasis` does and has done. A class, because `ftran` and `btran` do not
/// mutate the factorization. One engine on one task holds it.
private final class DisagreementScript: @unchecked Sendable {
    /// Whether the next entering column of the pivot row of position r is to come out wrong.
    var disagrees: (Int) -> Bool = { _ in false }
    /// Called at each disagreement.
    var whenItDisagrees: () -> Void = {}
    /// The positions whose entering column came out wrong, in order.
    var disagreements: [Int] = []
    /// The position whose pivot row was asked for last, until the next forward solve.
    fileprivate var pivotRow: Int? = nil
}

/// A dense LU basis on which a fresh factorization can disagree with itself: the dual loop
/// solves backward with a unit vector for its pivot row and then forward for the entering
/// column; while no update has followed the factorization, the script can have the second
/// solve come out 1 too large at the pivot. The loop then sets the row aside (`rejectRow`).
/// The costs of the LPs below are never one 1 among zeros, so no other backward solve is
/// taken for a pivot row.
private struct DisagreeingBasis: BasisFactorization {
    var inner = DenseLUBasis()
    let script: DisagreementScript

    mutating func refactor(basic: [Int32], lp: CompiledLP) throws(NumericalError) { try inner.refactor(basic: basic, lp: lp) }
    func ftran(_ rhs: inout [Double]) {
        inner.ftran(&rhs)
        guard let r = script.pivotRow else { return }
        script.pivotRow = nil
        if inner.updatesSinceRefactor == 0, script.disagrees(r) {
            script.disagreements.append(r)
            rhs[r] += 1
            script.whenItDisagrees()
        }
    }
    func btran(_ rhs: inout [Double]) {
        script.pivotRow = nil
        if let r = rhs.firstIndex(of: 1), !rhs.indices.contains(where: { $0 != r && rhs[$0] != 0 }) { script.pivotRow = r }
        inner.btran(&rhs)
    }
    mutating func update(alpha: [Double], leaving r: Int) throws(NumericalError) { try inner.update(alpha: alpha, leaving: r) }
    var updatesSinceRefactor: Int { inner.updatesSinceRefactor }
    var needsRefactor: Bool { inner.needsRefactor }
    func conditionEstimate() -> Double? { inner.conditionEstimate() }
}

/// minimize Σ c_k x_k, x ≥ 0, with row k: x_k ≥ rows − k (or `sides[k]`), costs 1.5, 1.75, …
/// From the all-logical basis the dual loop takes the rows in their order, one pivot each:
/// column k for the logical n + k.
private func ladder(_ sides: [Double], upper: Double = .infinity) -> CompiledLP {
    let m = sides.count
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: m, (0..<m).map { (row: $0, col: $0, value: 1.0) }),
        c: (0..<m).map { 1.5 + 0.25 * Double($0) }, xl: [Double](repeating: 0, count: m),
        xu: [Double](repeating: upper, count: m), rl: sides, ru: [Double](repeating: .infinity, count: m))
}

/// The trace hash of the pivots that bring in column k for the logical of row k, in `order`.
private func ladderHash(_ order: [Int], rows m: Int) -> UInt64 {
    order.reduce(0) { SimplexEngine.foldPivot($0, entering: $1, leaving: m + $1) }
}

private func engine(on lp: CompiledLP, _ script: DisagreementScript) -> SimplexEngine {
    SimplexEngine(
        lp: Scaler.scale(lp.relaxed(), mode: .none), strategy: DualLoopTests.strategy(.dual, scaling: .none),
        factorization: DisagreeingBasis(script: script))
}

/// One run of the dual method with no refinement pass (an iteration limit leaves it out), and
/// the hash of its own pivots.
private func dualRun(
    _ engine: inout SimplexEngine, _ start: WarmStart = .none, cutoff: Double? = nil, limit: Int = 10_000,
    stop: StopFlag? = nil
) async throws -> (outcome: SimplexOutcome, hash: UInt64) {
    var gate = WorkGate(deadline: .none, checkEvery: 1)
    gate.stopFlag = stop
    engine.pivotTraceHash = 0
    let outcome = try await engine.run(method: .dual, warmStart: start, cutoff: cutoff, iterationLimit: limit, gate: &gate)
    return (outcome, engine.pivotTraceHash)
}

/// The flags set, by position.
private func flagged(_ engine: borrowing SimplexEngine) -> [Int] {
    let flags = engine.rejectedRows
    return flags.indices.filter { flags[$0] }
}

// MARK: - Counting allocations of one size

/// Requests to malloc of exactly `countedSize` bytes since it was set. The hook allocates
/// nothing. Written by whatever thread allocates; a size nothing else asks for is counted by
/// one thread.
private nonisolated(unsafe) var countedSize = 0
private nonisolated(unsafe) var countedRequests = 0

private typealias MallocLogger = @convention(c) (UInt32, UInt, UInt, UInt, UInt, UInt32) -> Void

private func mallocLoggerSlot() -> UnsafeMutablePointer<MallocLogger?>? {
    dlsym(UnsafeMutableRawPointer(bitPattern: -2), "malloc_logger")?.assumingMemoryBound(to: MallocLogger?.self)
}

/// Counts the malloc requests of `size` bytes from now on, through the hook of the system's
/// allocator (`malloc_logger`), until `stopCounting`. An array of k elements of stride s asks
/// for 32 + k·s bytes.
private func startCounting(requestsOfSize size: Int) {
    countedSize = size
    countedRequests = 0
    mallocLoggerSlot()?.pointee = { type, _, bytes, _, _, _ in
        // Bit 1: an allocation; bit 3: the first argument is the zone, the second the size.
        if type & 2 != 0, type & 8 != 0, Int(bytes) == countedSize { countedRequests += 1 }
    }
}

private func stopCounting() -> Int {
    mallocLoggerSlot()?.pointee = nil
    return countedRequests
}

@Suite(.serialized) struct ReviewSPX01Step3FindingTests {
    /// "Owned by the engine so that an iteration allocates nothing once they have grown"
    /// (`SimplexEngine.candidateBuffer`). An iteration allocates three arrays of m numbers: in
    /// the update of the dual steepest-edge weights three calls read an array of the engine and
    /// write it (`Vec.multiply(work, tau, into: &tau)`, `Vec.multiply(work, work, into: &work)`,
    /// `Vec.clip(dse, …, into: &dse)`), and each copies it. Counted: the requests for the bytes
    /// of an array of m doubles in two runs of one engine, of 10 and of 40 pivots. The
    /// difference is what 30 pivots ask for.
    @Test func anIterationOfTheDualLoopAllocatesNoArrayOfMNumbers() async throws {
        let m = 331
        var engine = engine(on: ladder((0..<m).map { Double(2 * m - $0) }), DisagreementScript())
        _ = try await dualRun(&engine)
        var counts: [Int] = []
        for limit in [10, 40] {
            startCounting(requestsOfSize: m * MemoryLayout<Double>.stride + 32)
            let run = try await dualRun(&engine, limit: limit)
            counts.append(stopCounting())
            #expect(run.outcome.iterations == limit)
        }
        #expect(counts[1] - counts[0] == 0, "30 pivots asked for \(counts[1] - counts[0]) arrays of \(m) numbers (\(counts))")
    }

    /// "No ratio test allocates" (`runDual`, at the reservation): the sort of the breakpoints
    /// asks for a scratch array of half of them. One pivot with 2,003 breakpoints on an engine
    /// whose buffers have their room. SPX-01.5 takes the sort away; this test is about the
    /// state after SPX-01.3.
    @Test func aRatioTestAllocatesNoScratchForItsBreakpoints() async throws {
        let n = 2003
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: n, (0..<n).map { (row: 0, col: $0, value: 1.0) }),
            c: (0..<n).map { Double(($0 * 7919) % n + 2) }, xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: .infinity, count: n), rl: [1], ru: [.infinity])
        var engine = engine(on: lp, DisagreementScript())
        _ = try await dualRun(&engine)
        startCounting(requestsOfSize: n / 2 * MemoryLayout<DualCandidate>.stride + 32)
        let run = try await dualRun(&engine)
        let count = stopCounting()
        #expect(run.outcome.status == .optimal && run.outcome.iterations == 1)
        #expect(count == 0, "\(count) scratch arrays for \(n / 2) breakpoints in one ratio test")
    }
}

@Suite struct ReviewSPX01Step3ConfirmationTests {
    /// The loop's own rejection: position 0 has the largest violation and a fresh factorization
    /// disagrees on it, so row 1 pivots first; that pivot takes row 0 back, and row 0 is next.
    /// With the flags kept after the pivot it would come last.
    @Test func aRejectedRowComesBackAfterTheNextPivot() async throws {
        let script = DisagreementScript()
        script.disagrees = { $0 == 0 }
        var engine = engine(on: ladder([8, 7, 6, 5, 4, 3, 2, 1]), script)
        let run = try await dualRun(&engine)
        #expect(script.disagreements == [0], "\(script.disagreements)")
        #expect(run.outcome.status == .optimal && run.outcome.iterations == 8, "\(run.outcome.status), \(run.outcome.iterations)")
        #expect(run.hash == ladderHash([1, 0, 2, 3, 4, 5, 6, 7], rows: 8))
        #expect(flagged(engine).isEmpty && engine.rejectedList.isEmpty)
    }

    /// Every infeasible row rejected: the loop takes them all back, factors again and finds
    /// each of them choosable, instead of ending on the rows it set aside.
    @Test func whenEveryRowIsRejectedAllComeBack() async throws {
        let script = DisagreementScript()
        script.disagrees = { [unowned script] _ in script.disagreements.count < 8 }
        var engine = engine(on: ladder([8, 7, 6, 5, 4, 3, 2, 1]), script)
        let run = try await dualRun(&engine)
        #expect(script.disagreements == Array(0..<8), "\(script.disagreements)")
        #expect(run.outcome.status == .optimal && run.outcome.iterations == 8, "\(run.outcome.status), \(run.outcome.iterations)")
        #expect(run.hash == ladderHash(Array(0..<8), rows: 8))
        #expect(flagged(engine).isEmpty && engine.rejectedList.isEmpty)
    }

    /// A run that fails with every row set aside leaves the flags up (they are the engine's
    /// now), each listed once, and the next run on the engine is the run of an engine that
    /// never had one: pivots, iterations and factorizations.
    @Test func aRunAfterAFailureWithEveryRowRejectedStartsClean() async throws {
        let script = DisagreementScript()
        script.disagrees = { _ in true }
        var kept = engine(on: ladder([8, 7, 6, 5, 4, 3, 2, 1]), script)
        let failed = try await dualRun(&kept)
        guard case .numericalFailure = failed.outcome.status else {
            Issue.record("expected a numerical failure, got \(failed.outcome.status)")
            return
        }
        #expect(script.disagreements.count == 13 * 8, "\(script.disagreements.count)")
        #expect(flagged(kept) == Array(0..<8) && kept.rejectedList == Array(0..<8), "\(kept.rejectedList)")
        script.disagrees = { _ in false }
        let after = try await dualRun(&kept)
        var clean = engine(on: ladder([8, 7, 6, 5, 4, 3, 2, 1]), DisagreementScript())
        let reference = try await dualRun(&clean)
        #expect(after.outcome.status == .optimal && after.hash == reference.hash)
        #expect(after.outcome.iterations == reference.outcome.iterations)
        #expect(
            after.outcome.refactorizations == reference.outcome.refactorizations,
            "\(after.outcome.refactorizations) factorizations, \(reference.outcome.refactorizations) on a clean engine")
    }

    /// A node that ends infeasible with a row set aside, then its sibling on the same engine:
    /// the way a search meets a flag of an earlier run. Node A fixes x_1 at 1, so row 1
    /// (x_1 ≥ 3) has no candidate; row 0, chosen before it, was rejected. In node B, a hot start
    /// from the same parent, row 0 has the largest violation and has to leave first. The
    /// group's test with all rows set aside cannot see this: without the clearing at the
    /// loop's entry the loop finds no row, takes all back, and makes the same pivots.
    @Test func aFlagLeftByAnInfeasibleNodeIsNotSeenByTheNextNode() async throws {
        let script = DisagreementScript()
        script.disagrees = { $0 == 0 }
        var kept = engine(on: ladder([4, 3, 1], upper: 10), script)
        let parent = kept.basis
        let a = try await dualRun(&kept, .incremental(parent: parent, changes: [BoundChange(column: 1, lower: 1, upper: 1)]))
        #expect(a.outcome.status == .infeasible && a.outcome.iterations == 0, "\(a.outcome.status)")
        #expect(flagged(kept) == [0] && kept.rejectedList == [0], "\(kept.rejectedList)")
        script.disagrees = { _ in false }
        let b = try await dualRun(&kept, .incremental(parent: parent, changes: [BoundChange(column: 1, lower: 1, upper: 10)]))
        #expect(kept.hotStarts == 1, "\(kept.hotStarts)")
        #expect(b.outcome.status == .optimal && b.outcome.iterations == 3)
        #expect(b.hash == ladderHash([0, 1, 2], rows: 3), "row 0 did not leave first")
        #expect(flagged(kept).isEmpty && kept.rejectedList.isEmpty)
    }

    /// The same after a run that was cancelled while a row was set aside.
    @Test func aFlagLeftByAStoppedRunIsNotSeenByTheNextRun() async throws {
        let script = DisagreementScript()
        let flag = StopFlag()
        script.disagrees = { $0 == 0 }
        script.whenItDisagrees = { flag.set() }
        var kept = engine(on: ladder([4, 3, 2]), script)
        let stopped = try await dualRun(&kept, stop: flag)
        #expect(stopped.outcome.status == .stopped(.cancelled) && stopped.outcome.iterations == 0, "\(stopped.outcome.status)")
        #expect(flagged(kept) == [0])
        script.disagrees = { _ in false }
        let next = try await dualRun(&kept)
        #expect(next.outcome.status == .optimal && next.hash == ladderHash([0, 1, 2], rows: 3))
    }

    /// Three engines on one sequence of 24 nodes over each of 12 random boxed LPs, each with
    /// the same disagreements: one is left as its runs leave it, one has its flags and buffers
    /// emptied before every run, one has every row set aside and false entries put in both
    /// buffers. The three make the same runs, to the bit; so nothing of the storage of one run
    /// is seen by the next. Nodes end optimal, infeasible, at a cutoff, at an iteration limit,
    /// and cancelled in the middle. After every run the list is the set of the flags, each
    /// once; and an "optimal" or "infeasible" is that of an engine of its own with an honest
    /// factorization.
    @Test func noRunSeesTheFlagsOrTheBuffersOfAnEarlierOne() async throws {
        var ends: [String: Int] = [:]
        var leftFlags = 0
        var rejections = 0
        var pivots = 0
        for seed in 1...12 as ClosedRange<UInt64> {
            let lp = InstanceGenerator.randomMILP(rows: 8 + Int(seed % 5), columns: 16 + Int(seed % 7), seed: 900 + seed, upper: 3)
            let n = lp.n
            let scripts = (0..<3).map { _ in DisagreementScript() }
            for script in scripts {
                script.disagrees = { [unowned script] r in (r + 3 * script.disagreements.count) % 4 < 2 }
            }
            var plain = engine(on: lp, scripts[0])
            var emptied = engine(on: lp, scripts[1])
            var littered = engine(on: lp, scripts[2])
            var rng = SeededGenerator(seed: seed)
            var parent = plain.basis
            var best = 0.0
            for node in 0..<24 {
                var changes: [BoundChange] = []
                if node > 0 {
                    for _ in 0..<rng.integer(in: 1...4) {
                        let low = Double(rng.integer(in: 0...3))
                        let high = Double(rng.integer(in: Int(low)...3))
                        changes.append(BoundChange(column: Int32(rng.integer(in: 0...(n - 1))), lower: low, upper: high))
                    }
                }
                let start = WarmStart.incremental(parent: parent, changes: changes)
                let cutoff: Double? = node % 5 == 4 ? best * 0.9 : nil
                let limit = node % 7 == 6 ? 2 : 10_000
                emptied.clearRejectedRows()
                emptied.candidateBuffer = []
                emptied.flipBuffer = []
                for r in 0..<lp.m { littered.rejectRow(r) }
                littered.candidateBuffer = (0..<5).map { DualCandidate(column: Int32($0), entry: 1e9, ratio: -1) }
                littered.flipBuffer = [0, 1, 2]
                // Every third node is cancelled at its first disagreement, with the flag up.
                let stops = (0..<3).map { _ in StopFlag() }
                for k in 0..<3 {
                    let stop = stops[k]
                    scripts[k].whenItDisagrees = node % 3 == 2 ? { stop.set() } : {}
                }
                let a = try await dualRun(&plain, start, cutoff: cutoff, limit: limit, stop: stops[0])
                let b = try await dualRun(&emptied, start, cutoff: cutoff, limit: limit, stop: stops[1])
                let c = try await dualRun(&littered, start, cutoff: cutoff, limit: limit, stop: stops[2])
                func same(_ o: SimplexOutcome, _ hash: UInt64) -> Bool {
                    o.status == a.outcome.status && hash == a.hash && o.iterations == a.outcome.iterations
                        && o.refactorizations == a.outcome.refactorizations && o.x == a.outcome.x && o.d == a.outcome.d
                }
                #expect(same(b.outcome, b.hash), "seed \(seed), node \(node): emptied before the run, another run")
                #expect(same(c.outcome, c.hash), "seed \(seed), node \(node): littered before the run, another run")
                let flags = flagged(plain)
                let listed = plain.rejectedList.map(Int.init)
                #expect(listed.sorted() == flags, "seed \(seed), node \(node): listed \(listed), flagged \(flags)")
                if !flags.isEmpty { leftFlags += 1 }
                ends["\(a.outcome.status)", default: 0] += 1
                pivots += a.outcome.iterations
                var own = engine(on: lp, DisagreementScript())
                let honest = try await dualRun(&own, start)
                if a.outcome.status == .optimal || a.outcome.status == .infeasible {
                    #expect(honest.outcome.status == a.outcome.status, "seed \(seed), node \(node): \(a.outcome.status), honest \(honest.outcome.status)")
                }
                if a.outcome.status == .optimal {
                    #expect(abs(honest.outcome.objective - a.outcome.objective) <= 1e-7 * (1 + abs(honest.outcome.objective)))
                    parent = a.outcome.basis
                    best = a.outcome.objective
                }
            }
            rejections += scripts[0].disagreements.count
            #expect(scripts[0].disagreements == scripts[1].disagreements && scripts[0].disagreements == scripts[2].disagreements)
        }
        let record: Comment = "ends \(ends), \(leftFlags) runs left a flag, \(rejections) rejections, \(pivots) pivots"
        print("SPX-01.3 review: \(record)")
        #expect(leftFlags > 10 && rejections > 50 && ends.count >= 4, record)
    }

    /// n is the bound of a pivot row's breakpoints, and it is reached: with one dense row and
    /// every column at its lower bound all n are candidates. The room of the loop's first entry
    /// (here a run of 0 iterations) is the room at the end, and after hot starts.
    @Test func roomForNHoldsARowInWhichEveryNonbasicColumnIsABreakpoint() async throws {
        let n = 700
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: n, (0..<n).map { (row: 0, col: $0, value: 1.0) }),
            c: (0..<n).map { Double(n - $0) }, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            rl: [Double(n) - 0.5], ru: [.infinity])
        var engine = DualLoopTests.strategy(.dual, scaling: .none).makeEngine(for: lp, context: SolveContext())
        _ = try await dualRun(&engine, limit: 0)
        let first = (engine.candidateBuffer.capacity, engine.flipBuffer.capacity)
        let run = try await dualRun(&engine)
        let last = (engine.candidateBuffer.capacity, engine.flipBuffer.capacity)
        #expect(run.outcome.status == .optimal && run.outcome.iterations == 1)
        // The long step passes every breakpoint but the last: n − 1 flips.
        #expect(engine.flipBuffer.count == n - 1, "\(engine.flipBuffer.count) flips")
        #expect(first.0 >= n && first.1 >= n && first == last, "\(first), \(last)")
    }

    /// The claim of row SPX-01.3 on one engine and on other instances than degen2, from the
    /// first entry of the loop on, and through a hot start with a bound changed.
    @Test(arguments: ["adlittle", "israel", "scagr7", "share2b", "stocfor1"])
    func theBuffersDoNotGrowAfterTheFirstEntry(_ name: String) async throws {
        let lp = try NetlibFixtures.load(name)
        var engine = DualLoopTests.strategy(.dual).makeEngine(for: lp, context: SolveContext())
        _ = try await dualRun(&engine, limit: 0)
        let first = (engine.candidateBuffer.capacity, engine.flipBuffer.capacity)
        let run = try await dualRun(&engine)
        #expect(run.outcome.status == .optimal && run.outcome.iterations > 50)
        if let j = (0..<lp.n).max(by: { run.outcome.x[$0] < run.outcome.x[$1] }) {
            let change = BoundChange(column: Int32(j), lower: lp.xl[j], upper: run.outcome.x[j] / 2)
            _ = try await dualRun(&engine, .incremental(parent: run.outcome.basis, changes: [change]))
        }
        let last = (engine.candidateBuffer.capacity, engine.flipBuffer.capacity)
        #expect(first.0 >= lp.n && first.1 >= lp.n && first == last, "\(name): \(first), \(last)")
    }

    /// The storage of the list is kept, and no row is listed twice however often it is set.
    @Test func theListNeverHoldsMoreThanTheRows() {
        var engine = engine(on: ladder([3, 2, 1]), DisagreementScript())
        for round in 0..<100 {
            for r in [2, 0, 2, 1, 0] { engine.rejectRow(r) }
            #expect(engine.rejectedList == [2, 0, 1] && flagged(engine) == [0, 1, 2], "round \(round)")
            engine.clearRejectedRows()
            #expect(engine.rejectedList.isEmpty && flagged(engine).isEmpty)
        }
        #expect(engine.rejectedRows.count == engine.m && engine.rejectedList.capacity < 16)
    }

    /// The fields of `DualCandidate`, read where the loop fills them: column, the oriented
    /// entry s·α_rj, and the ratio |d_j / α_rj|, 0 for a reduced cost on the wrong side.
    @Test func aCandidateHoldsTheColumnTheOrientedEntryAndTheRatio() {
        var engine = engine(on: ladder([3, 2, 1, 1]), DisagreementScript())
        engine.rowAlpha = [-2, 4, -8, 0, 0, 0, 0, 0]
        engine.d = [3, -6, -1, 5, 0, 0, 0, 0]
        engine.status[1] = .atUpper
        var rowMax = 0.0
        for j in 0..<8 { engine.considerDualCandidate(j, sign: -1, rowMax: &rowMax) }
        let held = engine.candidateBuffer.map { [Double($0.column), $0.entry, $0.ratio] }
        #expect(held == [[0, 2, 1.5], [1, -4, 1.5], [2, 8, 0]], "\(held)")
        #expect(rowMax == 8)
    }
}
