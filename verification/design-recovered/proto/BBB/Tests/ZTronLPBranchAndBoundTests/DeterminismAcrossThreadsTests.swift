import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Rule C9 across thread counts: `deterministic: true` is one search, with one result and one
/// event sequence, whatever `SolveContext.threads` says.
@Suite struct DeterminismAcrossThreadsTests {
    /// Everything a run reports, bit for bit; only the clock is left out.
    struct Record: Equatable {
        var status: SolveStatus
        var objective: UInt64?
        var bound: UInt64?
        var gap: UInt64?
        var nodesProcessed: Int
        var nodesOpen: Int
        var lpIterations: Int
        var primal: [UInt64]
        var incumbents: [String]
        var events: [SolverEvent]

        /// The fields in which two records differ, for the failure message.
        func differences(from other: Record) -> [String] {
            var names: [String] = []
            if status != other.status { names.append("status") }
            if objective != other.objective { names.append("objective") }
            if bound != other.bound { names.append("bound") }
            if gap != other.gap { names.append("gap") }
            if nodesProcessed != other.nodesProcessed { names.append("nodes \(nodesProcessed)/\(other.nodesProcessed)") }
            if nodesOpen != other.nodesOpen { names.append("open nodes") }
            if lpIterations != other.lpIterations { names.append("LP iterations \(lpIterations)/\(other.lpIterations)") }
            if primal != other.primal { names.append("primal") }
            if incumbents != other.incumbents { names.append("incumbent history") }
            if events != other.events { names.append("events") }
            return names
        }
    }

    static func record<E: NodeLPStrategy>(
        _ strategy: BranchAndBound<E>, _ lp: CompiledLP, threads: Int
    ) async throws -> Record {
        var context = SolveContext()
        context.threads = threads
        let recorder = EventRecorder(context: context)
        let analysis = try await strategy.solve(lp, context: recorder.context)
        let events = await recorder.finish().map { event -> SolverEvent in
            if case .finished(let status, _) = event { return .finished(status: status, seconds: 0) }
            return event
        }
        return Record(
            status: analysis.status, objective: analysis.objectiveValue?.bitPattern, bound: analysis.bound?.bitPattern,
            gap: analysis.gap?.bitPattern, nodesProcessed: analysis.nodesProcessed, nodesOpen: analysis.nodesOpen,
            lpIterations: analysis.lpIterations, primal: (analysis.primal ?? []).map(\.bitPattern),
            incumbents: analysis.incumbentHistory.map { "\($0.objective.bitPattern) at node \($0.node) by \($0.source)" },
            events: events)
    }

    /// Runs the search at each thread count and expects every run to equal the first.
    static func expectOneSearch<E: NodeLPStrategy>(
        _ strategy: BranchAndBound<E>, _ lp: CompiledLP, threads: [Int], _ label: String
    ) async throws {
        let first = try await record(strategy, lp, threads: threads[0])
        #expect(first.status == .optimal, "\(label): \(first.status)")
        for count in threads.dropFirst() {
            let other = try await record(strategy, lp, threads: count)
            #expect(
                other == first,
                "\(label): threads \(count) and threads \(threads[0]) differ in \(other.differences(from: first))")
        }
    }

    /// The instance of `twentyRunsAreIdentical`.
    static let binary = InstanceGenerator.randomMILP(rows: 10, columns: 40, seed: 9, upper: 1)
    /// Mixed, with fractional data: its incumbents come from node LPs and carry their rounding.
    static let mixed = InstanceGenerator.randomMILP(
        rows: 8, columns: 30, seed: 5, integerFraction: 0.5, upper: 3, integralData: false)

    @Test func theDefaultSearchIsTheSameAtEveryThreadCount() async throws {
        try await Self.expectOneSearch(
            BranchAndBound(deterministic: true, seed: 7), Self.binary, threads: [1, 2, 8], "primal, binary")
        try await Self.expectOneSearch(
            BranchAndBound(deterministic: true, seed: 7), Self.mixed, threads: [1, 4], "primal, mixed")
    }

    @Test func everyNodeEngineIsTheSameAtEveryThreadCount() async throws {
        try await Self.expectOneSearch(
            BranchAndBound(engine: Simplex(.dual), deterministic: true), Self.binary, threads: [1, 4], "dual")
        try await Self.expectOneSearch(
            BranchAndBound(engine: InteriorPoint(), deterministic: true), Self.binary, threads: [1, 4], "interior point")
    }

    @Test func strongBranchingIsTheSameAtEveryThreadCount() async throws {
        try await Self.expectOneSearch(
            BranchAndBound(branching: .strong(candidates: 8), deterministic: true), Self.mixed, threads: [1, 4],
            "strong(8)")
    }

    /// Control: a search without strong-branching probes never depended on the thread count.
    @Test func withoutProbesTheSearchWasAlwaysTheSame() async throws {
        try await Self.expectOneSearch(
            BranchAndBound(branching: .mostFractional, deterministic: true), Self.mixed, threads: [1, 4],
            "most fractional")
        // Three candidates are below the four from which probes used to go to other tasks.
        try await Self.expectOneSearch(
            BranchAndBound(branching: .strong(candidates: 3), deterministic: true), Self.mixed, threads: [1, 4],
            "strong(3)")
    }
}
