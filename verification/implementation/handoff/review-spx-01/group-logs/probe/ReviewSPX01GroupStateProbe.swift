import Darwin
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// MARK: - A run after a run

enum ReviewSPX01GroupState {
    typealias F = ReviewSPX01GroupFamily

    /// How a run is ended before its answer.
    enum Ending: String, CaseIterable, Sendable {
        /// An iteration limit of a third of the iterations of the whole run.
        case earlyLimit
        /// An iteration limit of two thirds.
        case lateLimit
        /// A stop flag raised by the kernel at its scan in the middle (a cancellation).
        case cancellation
        /// Three residual checks in a row made to fail (`faults.failingResidualChecks`).
        case failure
    }

    static func record(_ o: SimplexOutcome, _ engine: inout SimplexEngine) -> F.Record {
        let hash = engine.pivotTraceHash
        engine.pivotTraceHash = 0
        return F.Record(
            status: F.name(o.status), iterations: o.iterations, phase1: o.phase1Iterations, factorizations: o.refactorizations,
            objective: o.objective.bitPattern, point: F.fold(o.x), hash: hash)
    }

    static func engine(_ lp: CompiledLP, kernel: ReviewSPX01GroupScans?) -> SimplexEngine {
        var context = SolveContext()
        if let kernel {
            context.metal = .forced
            context.accelerator = ReviewSPX01GroupKernel(scans: kernel)
        }
        return F.strategy(.primal, scaling: .geometricEquilibration).makeEngine(for: lp, context: context)
    }

    static func gate(_ flag: StopFlag? = nil) -> WorkGate {
        var gate = WorkGate(deadline: .none, checkEvery: 1)
        gate.stopFlag = flag
        return gate
    }

    /// One bound of a column moved to where a branch on the point `x` would put it.
    static func branch(_ lp: CompiledLP, _ x: [Double], _ rng: inout SeededGenerator) -> BoundChange {
        let j = rng.integer(in: 0...(lp.n - 1))
        var (lo, up) = (lp.xl[j], lp.xu[j])
        if rng.chance(0.5) { up = Swift.max(lo, (x[j] - 0.5).rounded(.down)) } else { lo = Swift.min(up, (x[j] + 0.5).rounded(.up)) }
        if lo == -.infinity && up == .infinity { up = x[j].rounded(.down) }
        return BoundChange(column: Int32(j), lower: lo, upper: up)
    }

    struct Tally {
        var compared = 0
        var endedInTheMiddle = 0
        var differing: [String] = []
        var statuses: [String: Int] = [:]
    }

    /// A whole run from the all-logical basis on an engine whose run before it was ended in
    /// the middle, against the same run on a new engine.
    static func coldRunsAfterAnEndedRun(_ family: String, seeds: Range<Int>, _ tally: inout Tally) async throws {
        for seed in seeds {
            let lp = F.lp(family, seed)
            for kernel in [false, true] {
                var fresh = engine(lp, kernel: kernel ? ReviewSPX01GroupScans() : nil)
                var g = gate()
                let whole = try await fresh.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &g)
                let expected = record(whole, &fresh)
                for ending in Ending.allCases {
                    if ending == .cancellation, !kernel { continue }
                    if ending == .failure { continue }  // A cold run's first check is at iteration 0.
                    let scans = ReviewSPX01GroupScans(stopAt: Swift.max(2, whole.iterations / 2))
                    var kept = engine(lp, kernel: kernel ? scans : nil)
                    var limit: Int? = nil
                    var g1 = gate(ending == .cancellation ? scans.flag : nil)
                    if ending == .earlyLimit { limit = Swift.max(1, whole.iterations / 3) }
                    if ending == .lateLimit { limit = Swift.max(1, 2 * whole.iterations / 3) }
                    let first = try await kept.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: limit, gate: &g1)
                    tally.statuses["\(ending.rawValue) \(F.name(first.status))", default: 0] += 1
                    if first.iterations > 0, first.iterations < whole.iterations { tally.endedInTheMiddle += 1 }
                    _ = record(first, &kept)
                    var g2 = gate()
                    // The kernel of the kept engine has raised its flag; the second run's gate does not hold it.
                    let second = try await kept.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &g2)
                    let got = record(second, &kept)
                    tally.compared += 1
                    if got != expected {
                        tally.differing.append("\(family) \(seed) \(kernel ? "kernel" : "plain") after \(ending.rawValue) at \(first.iterations): \(got) against \(expected)")
                    }
                }
                // A dual run ended by a cutoff, then the primal run.
                if case .optimal = whole.status {
                    var kept = engine(lp, kernel: kernel ? ReviewSPX01GroupScans() : nil)
                    var g1 = gate()
                    let cutoff = whole.objective - Swift.max(1e-3, 0.3 * abs(whole.objective))
                    let first = try await kept.run(method: .dual, warmStart: .none, cutoff: cutoff, iterationLimit: nil, gate: &g1)
                    tally.statuses["dual with a cutoff \(F.name(first.status))", default: 0] += 1
                    if first.iterations > 0 { tally.endedInTheMiddle += 1 }
                    _ = record(first, &kept)
                    var g2 = gate()
                    let second = try await kept.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &g2)
                    let got = record(second, &kept)
                    tally.compared += 1
                    if got != expected {
                        tally.differing.append("\(family) \(seed) \(kernel ? "kernel" : "plain") after a dual run ended by its cutoff: \(got) against \(expected)")
                    }
                }
            }
        }
    }

    /// A node from the root's basis on an engine whose node before it was ended in the middle,
    /// against the same node on an engine whose node before it ran to its answer. Compared
    /// where both engines had to load the root's basis for the second node (a cold start in
    /// both: the first node moved the basis in both).
    static func nodesAfterAnEndedNode(_ family: String, seeds: Range<Int>, _ tally: inout Tally) async throws {
        for seed in seeds {
            let lp = F.lp(family, seed)
            for kernel in [false, true] {
                var rng = SeededGenerator(seed: UInt64(seed) &* 77 &+ 5)
                let scansA = ReviewSPX01GroupScans()
                var a = engine(lp, kernel: kernel ? scansA : nil)
                var g = gate()
                let root = try await a.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &g)
                guard case .optimal = root.status else { continue }
                _ = record(root, &a)
                let rootScans = scansA.scans
                let x = [branch(lp, root.x, &rng)], y = [branch(lp, root.x, &rng)]
                let wholeX = try await a.run(
                    method: .primal, warmStart: .incremental(parent: root.basis, changes: x), cutoff: nil, iterationLimit: 3_000, gate: &g)
                _ = record(wholeX, &a)
                let nodeScans = scansA.scans - rootScans
                let coldA = a.coldStarts
                let afterWhole = try await a.run(
                    method: .primal, warmStart: .incremental(parent: root.basis, changes: y), cutoff: nil, iterationLimit: 3_000, gate: &g)
                let expected = record(afterWhole, &a)
                guard a.coldStarts == coldA + 1 else { continue }
                for ending in [Ending.earlyLimit, .cancellation, .failure] {
                    if ending == .cancellation, !kernel { continue }
                    let scansB = ReviewSPX01GroupScans(stopAt: ending == .cancellation ? rootScans + Swift.max(1, nodeScans / 2) : -1)
                    var b = engine(lp, kernel: kernel ? scansB : nil)
                    var g0 = gate()
                    let rootB = try await b.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &g0)
                    _ = record(rootB, &b)
                    var limit = 3_000
                    if ending == .earlyLimit { limit = Swift.max(1, wholeX.iterations / 2) }
                    if ending == .failure { b.faults.failingResidualChecks = 3 }
                    var g1 = gate(ending == .cancellation ? scansB.flag : nil)
                    let endedX = try await b.run(
                        method: .primal, warmStart: .incremental(parent: root.basis, changes: x), cutoff: nil, iterationLimit: limit, gate: &g1)
                    tally.statuses["\(ending.rawValue) \(F.name(endedX.status))", default: 0] += 1
                    b.faults.failingResidualChecks = 0
                    _ = record(endedX, &b)
                    let coldB = b.coldStarts
                    var g2 = gate()
                    let afterEnded = try await b.run(
                        method: .primal, warmStart: .incremental(parent: root.basis, changes: y), cutoff: nil, iterationLimit: 3_000, gate: &g2)
                    let got = record(afterEnded, &b)
                    guard b.coldStarts == coldB + 1 else { continue }
                    if F.name(endedX.status) != F.name(wholeX.status) || endedX.iterations != wholeX.iterations { tally.endedInTheMiddle += 1 }
                    tally.compared += 1
                    if got != expected {
                        tally.differing.append("\(family) \(seed) \(kernel ? "kernel" : "plain") node after \(ending.rawValue) (\(F.name(endedX.status)) at \(endedX.iterations) of \(wholeX.iterations)): \(got) against \(expected)")
                    }
                }
            }
        }
    }
}

@Suite(.serialized) struct ReviewSPX01GroupStateProbe {
    @Test func coldRuns() async throws {
        var tally = ReviewSPX01GroupState.Tally()
        for family in ["equalities", "wideBoxes", "constructed", "maybeInfeasible", "transport"] {
            try await ReviewSPX01GroupState.coldRunsAfterAnEndedRun(family, seeds: 0..<10, &tally)
        }
        print("STATE cold: compared \(tally.compared), first run ended in the middle \(tally.endedInTheMiddle), differing \(tally.differing.count); \(tally.statuses.sorted { $0.key < $1.key })")
        for d in tally.differing.prefix(12) { print("STATE cold differs: \(d)") }
    }

    @Test func nodes() async throws {
        var tally = ReviewSPX01GroupState.Tally()
        for family in ["equalities", "wideBoxes", "constructed", "maybeInfeasible", "transport"] {
            try await ReviewSPX01GroupState.nodesAfterAnEndedNode(family, seeds: 0..<10, &tally)
        }
        print("STATE nodes: compared \(tally.compared), first node ended differently \(tally.endedInTheMiddle), differing \(tally.differing.count); \(tally.statuses.sorted { $0.key < $1.key })")
        for d in tally.differing.prefix(12) { print("STATE nodes differs: \(d)") }
    }
}
