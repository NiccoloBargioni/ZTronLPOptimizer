import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Rule C9 across thread counts (findings A4-06, B4-06): `deterministic: true` is one search,
/// with one result and one event sequence, whatever `SolveContext.threads` says.
@Suite struct DeterminismAcrossThreadsTests {
    /// Everything a run reports, bit for bit, as labelled lines; only the clock is left out.
    static func fingerprint<E: NodeLPStrategy>(
        _ strategy: BranchAndBound<E>, _ lp: CompiledLP, threads: Int
    ) async throws -> [String] {
        var context = SolveContext()
        context.threads = threads
        let stream = context.makeEventStream()
        let analysis = try await strategy.solve(lp, context: context)
        var events: [String] = []
        for await event in stream {
            if case .finished(let status, _) = event { events.append("finished \(status)") } else { events.append("\(event)") }
        }
        func bits(_ value: Double?) -> String { value.map { String($0.bitPattern, radix: 16) } ?? "nil" }
        let primal = (analysis.primal ?? []).map { bits($0) }
        let incumbents = analysis.incumbentHistory.map { bits($0.objective) + " node \($0.node) \($0.source)" }
        return [
            "status \(analysis.status)", "objective \(bits(analysis.objectiveValue))", "bound \(bits(analysis.bound))",
            "gap \(bits(analysis.gap))", "nodes \(analysis.nodesProcessed)", "open nodes \(analysis.nodesOpen)",
            "LP iterations \(analysis.lpIterations)", "primal \(primal)", "incumbent history \(incumbents)",
            "events \(events)",
        ]
    }

    /// Runs the search at each thread count; returns what differs from the first run.
    static func differences<E: NodeLPStrategy>(
        _ strategy: BranchAndBound<E>, _ lp: CompiledLP, threads: [Int], _ label: String
    ) async throws -> [String] {
        let first = try await fingerprint(strategy, lp, threads: threads[0])
        #expect(first[0] == "status optimal", "\(label): \(first[0])")
        var found: [String] = []
        for count in threads.dropFirst() {
            let other = try await fingerprint(strategy, lp, threads: count)
            for (a, b) in zip(first, other) where a != b {
                found.append("\(label), threads \(threads[0]) and \(count): \(a.prefix(60)) | \(b.prefix(60))")
            }
        }
        return found
    }

    /// The instance of `twentyRunsAreIdentical`.
    static let binary = InstanceGenerator.randomMILP(rows: 10, columns: 40, seed: 9, upper: 1)
    /// Mixed, with fractional data: its incumbents come from node LPs and carry their rounding.
    static let mixed = InstanceGenerator.randomMILP(
        rows: 8, columns: 30, seed: 5, integerFraction: 0.5, upper: 3, integralData: false)

    @Test func theSearchIsTheSameAtEveryThreadCount() async throws {
        var found = try await Self.differences(
            BranchAndBound(deterministic: true, seed: 7), Self.binary, threads: [1, 2, 8], "primal, binary")
        found += try await Self.differences(
            BranchAndBound(engine: Simplex(.dual), deterministic: true), Self.binary, threads: [1, 4], "dual, binary")
        found += try await Self.differences(
            BranchAndBound(deterministic: true, seed: 7), Self.mixed, threads: [1, 4], "primal, mixed")
        withKnownIssue("A4-06, B4-06: with one thread the probes run on the worker's engine, with more on fresh ones") {
            #expect(found.isEmpty, "\(found)")
        }
    }

    /// Controls: without probes on other engines the search never depended on the thread count.
    @Test func withoutPrivateProbesTheSearchWasAlwaysTheSame() async throws {
        var found = try await Self.differences(
            BranchAndBound(branching: .mostFractional, deterministic: true), Self.mixed, threads: [1, 4], "most fractional")
        // Three candidates are below the four from which probes go to other engines.
        found += try await Self.differences(
            BranchAndBound(branching: .strong(candidates: 3), deterministic: true), Self.mixed, threads: [1, 4], "strong(3)")
        #expect(found.isEmpty, "\(found)")
    }
}
