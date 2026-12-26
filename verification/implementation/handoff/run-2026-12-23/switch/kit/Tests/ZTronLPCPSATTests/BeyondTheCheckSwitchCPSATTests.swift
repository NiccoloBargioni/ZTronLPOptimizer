// The switch of 2026-12-24 for an optimum whose point the checker of specification v0.2 §13.4
// refuses (the owner: "Make it a switch, keep optimal with warning as default"; §13.17 item
// 103), on CP-SAT. No answer of CP-SAT is known whose point the checker refuses: it returns
// whole values that hold its own reading of the rows. What is shown here is the name on
// statuses and points made by hand, and that healthy solves answer the same either way.

import Foundation
import Testing
@testable import ZTronLPCPSAT
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite struct BeyondTheCheckSwitchCPSATTests {
    static let own = SolveStatus.feasible(stoppedBy: .pointBeyondTheCheck)

    /// x + y <= 3 over whole x, y in [0, 5].
    static let small = CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)]),
        c: [-1, -1], xl: [0, 0], xu: [5, 5], rl: [-.infinity], ru: [3], integerColumns: [0, 1])

    /// A status is renamed where it is ".optimal", the status of its own was asked for and the
    /// point is beyond the check by the simplex's measure; in no other case.
    @Test func aStatusIsRenamedByTheMeasureAlone() {
        let lp = Self.small
        let beyond: [Double] = [2, 2], within: [Double] = [2, 1]
        let limited = SolveStatus.feasible(stoppedBy: .timeLimit)
        #expect(CPSAT.named(.optimal, .statusOfItsOwn, at: beyond, on: lp) == Self.own)
        #expect(CPSAT.named(.optimal, .optimalWithWarning, at: beyond, on: lp) == .optimal)
        #expect(CPSAT.named(.optimal, .statusOfItsOwn, at: within, on: lp) == .optimal)
        #expect(CPSAT.named(.optimal, .statusOfItsOwn, at: nil, on: lp) == .optimal)
        #expect(CPSAT.named(limited, .statusOfItsOwn, at: beyond, on: lp) == limited)
        #expect(CPSAT.named(.infeasible, .statusOfItsOwn, at: nil, on: lp) == .infeasible)
        #expect(CPSAT.named(.noSolution(stoppedBy: .cancelled), .statusOfItsOwn, at: nil, on: lp) == .noSolution(stoppedBy: .cancelled))
    }

    /// No solve of CP-SAT is known that ends ".optimal" at a point beyond the check, so no
    /// behaviour shows that `run` gives its status the name: the test reads the lines. The
    /// status that the record has and the one that the listener hears are the named one.
    @Test func theSolveNamesTheStatusItReturnsAndReports() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("Sources/ZTronLPCPSAT/CPSAT.swift"), encoding: .utf8)
        let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(flat.contains("let named = Self.named(status, context.beyondTheCheck, at: primal, on: problem)"))
        #expect(flat.contains("let record = SolveRecord( status: named, objectiveValue: objectiveValue, bound: bound, primal: primal,"))
        #expect(flat.contains("await sink.finish(status: named, seconds: seconds)"))
        #expect(!flat.contains("sink.finish(status: status, seconds: seconds)"))
    }

    /// Healthy input, 20 seeded knapsack models in whole numbers on one thread: asked for a
    /// status of its own, CP-SAT answers ".optimal" as it does by default, with the same value
    /// and bound, and the listener hears ".optimal", once.
    @Test func aHealthySolveAnswersTheSameEitherWay() async throws {
        for seed in 0..<20 {
            let lp = InstanceGenerator.randomMILP(
                rows: 3 + seed % 4, columns: 8 + seed % 5, seed: UInt64(5_500 + seed), upper: 1 + seed % 3)
            var plain = SolveContext()
            plain.threads = 1
            plain.timeLimit = 60
            let usual = try await CPSAT().solve(lp, context: plain)
            var context = plain
            context.beyondTheCheck = .statusOfItsOwn
            let stream = context.makeEventStream()
            let asked = try await CPSAT().solve(lp, context: context)
            var heard: [SolveStatus] = []
            for await event in stream {
                if case .finished(let status, _) = event { heard.append(status) }
            }
            #expect(usual.status == .optimal && asked.status == .optimal, "\(seed): \(usual.status), asked \(asked.status)")
            #expect(heard == [.optimal], "\(seed): \(heard)")
            #expect(asked.objectiveValue == usual.objectiveValue && asked.bound == usual.bound, "\(seed)")
        }
    }
}
