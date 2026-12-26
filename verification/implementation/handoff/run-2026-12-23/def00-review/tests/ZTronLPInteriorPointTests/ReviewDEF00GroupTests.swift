import Foundation
import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPInteriorPoint

// Review of group DEF-00 (specification v0.2 §13.0): the interior point's crossover engine.

private func reviewDEF00InteriorSource() throws -> [String] {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    let file = root.appendingPathComponent("Sources/ZTronLPInteriorPoint/InteriorPoint.swift")
    return try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
        .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
}

@Suite struct ReviewDEF00GroupFindingTests {
    /// `runCrossover` runs a `SimplexEngine` of its own and postsolves its outcome with
    /// `Simplex.postsolved…`, which reads `outcome.defenses`: the engine's log has to be put
    /// there, as `Simplex.solveReduced` does. The strategy has no hook that reaches this engine
    /// (`crossoverSimplex` is built afresh), so the test reads the source; the same was run with
    /// every engine planted (`G/tests/probe`): no event in the answer.
    @Test func theCrossoverEnginesLogReachesTheAnalysis() throws {
        let lines = try reviewDEF00InteriorSource()
        let start = try #require(lines.firstIndex { $0.contains("func runCrossover(") })
        let body = lines[start...].prefix { $0 != "}" }
        #expect(body.contains { $0.contains("engine.run(") })
        #expect(body.contains { $0.contains("defenseLog") }, "the log of the crossover's engine is not read")
    }

    /// The solve again without presolve carries the warnings of the first one (`inherited`);
    /// it has to carry its events as well.
    @Test func theSolveWithoutPresolveInheritsTheEvents() throws {
        let calls = try reviewDEF00InteriorSource().filter { $0.contains("withoutPresolve: true") }
        #expect(calls.count == 3)
        for call in calls { #expect(call.contains("defenses"), "\(call.trimmingCharacters(in: .whitespaces))") }
    }
}

@Suite struct ReviewDEF00GroupConfirmationTests {
    /// The record made of a stopped crossover's keeps the events it holds.
    @Test func theAnswerForAStoppedCrossoverKeepsTheEvents() {
        let events = [DefenseEvent(kind: .fillFallback, detail: "a")]
        let record = SolveRecord(status: .feasible(stoppedBy: .timeLimit), objectiveValue: 1, primal: [1], defenses: events)
        let answer = InteriorPoint.answer(forCrossover: record)
        #expect(answer.record.status == .noSolution(stoppedBy: .timeLimit))
        #expect(answer.record.defenses == events)
        let analysis = InteriorPointAnalysis(
            base: answer.record, iterations: 0, finalMu: 0, primalResidual: 0, dualResidual: 0, crossover: nil)
        #expect(analysis.defenses == events)
    }

    @Test func aCleanInteriorPointReportsNone() async throws {
        let analysis = try await InteriorPoint().solve(try NetlibFixtures.load("afiro"))
        #expect(analysis.status == .optimal)
        #expect(analysis.defenses.isEmpty)
    }
}
