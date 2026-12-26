// Findings of the review of group CUT-18 (2026-12-18, Opus 5.5 · medium;
// `verification/implementation/handoff/review-cut15-18/report.md`, findings 1, 2 and 6) on the
// verdict of the benchmark section `mip-cuts` (`CutsVerdict` in `Sources/ZTronLPBenchmarks`).
// Each test states what should hold and fails on the code as it stands: red on purpose.

import Testing
import ZTronLPOptimizer
@testable import ZTronLPBenchmarks

@Suite struct CutsVerdictFindingTests {
    static func row(
        _ name: String, offNodes: Int = 100, onNodes: Int = 40, off: Double = 1, on: Double = 0.9,
        onStatus: SolveStatus = .optimal
    ) -> CutsRow {
        CutsRow(
            name: name, optimum: 1, off: .optimal, on: onStatus, offNodes: offNodes, onNodes: onNodes, offSeconds: off,
            onSeconds: on, summary: .empty)
    }

    /// Ten instances that pass every rule of §11 by a wide margin.
    static func passing() -> [CutsRow] { (0..<10).map { row("i\($0)") } }

    /// The ten rows built here pass: the tests below change one thing each. Green.
    @Test func tenRowsThatMeetEveryRulePass() {
        #expect(CutsVerdict(Self.passing()).passes)
    }

    /// Finding 2 (medium). A run of 0.010 s that takes 0.013 s with cuts is timer noise, not a
    /// slowdown: the guard `max(off, 1e-3)` lets it read as 1.3×, over the 1.25× of §11, and a
    /// verdict that every other figure passes fails on it. Below some floor (the panel's
    /// `compare.py` uses 1 s) a ratio should not count.
    @Test func timerNoiseOnAFastInstanceIsNotASlowdown() {
        var rows = Self.passing()
        rows[0] = Self.row("p0033", off: 0.010, on: 0.013)
        #expect(CutsVerdict(rows).passes, "worst slowdown \(CutsVerdict(rows).worstSlowdown)")
    }

    /// Finding 6 (low). "Nodes at most half" is a figure of the runs that ended optimal; an
    /// instance whose run with cuts failed after few nodes should not count among the halved.
    @Test func aFailedRunIsNotCountedAsHalved() {
        var rows = (0..<10).map { Self.row("i\($0)", onNodes: 90) }
        rows[0] = Self.row("egout", offNodes: 5558, onNodes: 280, onStatus: .numericalFailure("node"))
        #expect(CutsVerdict(rows).halved == 0, "halved \(CutsVerdict(rows).halved)")
    }

    /// Finding 1 (medium). "Every instance optimal" is judged by the status alone: a row carries
    /// no objective, so a run that ends `.optimal` at a wrong value counts as optimal. The row
    /// should carry the objective of the run with cuts, to be compared with `optimum`.
    @Test func aRowCarriesTheObjectiveOfTheRunWithCuts() {
        let labels = Mirror(reflecting: Self.row("p0033")).children.compactMap(\.label)
        #expect(labels.contains { $0.lowercased().contains("objective") }, "fields \(labels)")
    }
}
