#!/usr/bin/env python3
"""What the closing review of group CUT-22 found, settled in the tests and the handbook.

    python3 -I settle-review.py <package root> [--check]

No line under Sources/ or Scripts/ is touched. Each old text must occur exactly once; with
--check nothing is written. A file that is absent under the root (the handbook in a scratch
copy) is passed over and named.
"""
import os
import sys

MIR_TESTS = "Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift"
GAPS = "Tests/ZTronLPBranchAndBoundTests/MIRCutTests+ReviewGaps.swift"
FINDINGS = "Tests/ZTronLPBranchAndBoundTests/MIRCutReviewFindingTests.swift"
RUNNER_TESTS = "Tests/ZTronLPIntegrationTests/RunnerCutsFindingTests.swift"
HANDBOOK = "HANDBOOK.md"

EDITS = []  # (file, old, new)

# ---------------------------------------------------------------------------- finding 5
EDITS.append((MIR_TESTS, r'''                    if label == "mir on" && Self.modelsTheSearchWithMIRMisses.contains(name) {
                        leftOut += 1
                        continue
                    }
''', r'''                    if label == "mir on" && Self.modelsTheSearchWithMIRMisses.contains(name) {
                        // The closing review, finding 5: a model that is left out is still
                        // held to what was measured on it, so that a search that came to
                        // report something worse there would fail here: it gives up, or it
                        // ends optimal within 2e-6 of the oracle.
                        leftOut += 1
                        if case .numericalFailure = run.status { continue }
                        #expect(run.status == .optimal, "\(name), \(label): \(run.status)")
                        #expect(
                            abs((run.objectiveValue ?? .nan) - reference.objective) <= 2e-6,
                            "\(name), \(label): the search \(String(describing: run.objectiveValue)), the oracle \(reference.objective)")
                        continue
                    }
'''))

# ------------------------------------------------- the review's models, and the green half
APPEND_MIR_TESTS = r'''
// MARK: - CUT-22: the closing review of the group

extension MIRCutTests {
    /// A lot-sizing model of four periods as the closing review of group CUT-22 generated them
    /// (`verification/implementation/handoff/review-cut22/scratch/probe.py`, kind 2), read
    /// from the same MPS text, so that rows and columns are in the runner's order: production
    /// `P_t ≤ capacity·Y_t` with `Y_t` binary, stock `S_t ≥ 0`, the balance
    /// `P_t + S_{t−1} − S_t = demand_t`, the cost minimized.
    static func reviewLotSizing(
        capacity: Double, demand: [Double], production: [Double], stock: [Double], setup: [Double]
    ) throws -> CompiledLP {
        var text = "NAME          P\nROWS\n N  OBJ\n"
        for t in 0..<4 { text += " E  R\(2 * t)\n L  R\(2 * t + 1)\n" }
        text += "COLUMNS\n"
        for t in 0..<4 {
            text += "    P\(t)        OBJ       \(production[t])\n"
            text += "    P\(t)        R\(2 * t)        1.0\n    P\(t)        R\(2 * t + 1)        1.0\n"
            text += "    S\(t)        OBJ       \(stock[t])\n    S\(t)        R\(2 * t)        -1.0\n"
            if t < 3 { text += "    S\(t)        R\(2 * t + 2)        1.0\n" }
            text += "    M1        'MARKER'                 'INTORG'\n"
            text += "    Y\(t)        OBJ       \(setup[t])\n    Y\(t)        R\(2 * t + 1)        \(-capacity)\n"
            text += "    M2        'MARKER'                 'INTEND'\n"
        }
        text += "RHS\n"
        for t in 0..<4 { text += "    RHS       R\(2 * t)        \(demand[t])\n    RHS       R\(2 * t + 1)        0.0\n" }
        text += "BOUNDS\n"
        for t in 0..<4 { text += " UP BND       Y\(t)        1.0\n" }
        text += "ENDATA\n"
        return try MPSFormat.read(text)
    }

    /// The model of the review's finding 1 (its seed 1283): the optimum is 63.9373.
    static func reviewLotSizing1283() throws -> CompiledLP {
        try reviewLotSizing(
            capacity: 11.5, demand: [5.7, 5.92, 1.85, 5.12], production: [1.07, 0.58, 1.5, 1.41],
            stock: [0.3, 0.72, 0.13, 0.37], setup: [28.96, 14.62, 5.99, 8.73])
    }

    /// A model on which the search with `mir` alone gives up (the review's seed 50): the
    /// optimum is 85.001.
    static func reviewLotSizing50() throws -> CompiledLP {
        try reviewLotSizing(
            capacity: 10.85, demand: [2.78, 1.55, 7.91, 8.91], production: [1.05, 1.65, 0.84, 1.02],
            stock: [0.9, 0.4, 0.6, 0.19], setup: [22.31, 18.46, 28.26, 13.69])
    }

    /// The closing review, finding 1, the half that holds: on its lot-sizing model the search
    /// ends at the optimum of the oracle without cuts and with every choice of families but
    /// the two that have `gomory` and `mir` together (those are
    /// `MIRCutReviewFindingTests.theSearchWithGomoryAndMIREnds`). And the second model is
    /// solved without cuts and with the default ones.
    @Test func theReviewsLotSizingModelsAreSolvedByTheOtherSettings() async throws {
        let lp = try Self.reviewLotSizing1283()
        let reference = try #require(try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP))
        #expect(abs(reference.objective - 63.9373) <= 1e-9, "\(reference.objective)")
        let settings: [(String, Cuts)] = [
            ("none", .none), ("gomory", Cuts(gomory: true, knapsackCover: false, mir: false)),
            ("cover", Cuts(gomory: false, knapsackCover: true, mir: false)), ("mir", Self.onlyMIR),
            ("gomory, cover", .default), ("cover, mir", Cuts(gomory: false, knapsackCover: true, mir: true)),
        ]
        for (label, cuts) in settings {
            let run = try await BranchAndBound(cuts: cuts).solve(lp)
            #expect(run.status == .optimal, "\(label): \(run.status)")
            #expect(abs((run.objectiveValue ?? .nan) - reference.objective) <= 1e-5, "\(label): \(String(describing: run.objectiveValue))")
            #expect(run.nodesProcessed <= 31, "\(label): \(run.nodesProcessed) nodes")
        }
        let second = try Self.reviewLotSizing50()
        let optimum = try #require(try await IntegerEnumeration.mixedOptimum(of: second, lp: Self.solveLP))
        #expect(abs(optimum.objective - 85.001) <= 1e-9, "\(optimum.objective)")
        for (label, cuts) in [("none", Cuts.none), ("gomory, cover", Cuts.default)] {
            let run = try await BranchAndBound(cuts: cuts).solve(second)
            #expect(run.status == .optimal, "\(label): \(run.status)")
            #expect(abs((run.objectiveValue ?? .nan) - optimum.objective) <= 1e-5, "\(label): \(String(describing: run.objectiveValue))")
        }
    }
}
'''

# ---------------------------------------------------------------------------- finding 6
EDITS.append((GAPS, r'''    /// is of the family `.mir` alone. On this model the point of the root gives no cut.)
''', r'''    /// is of the family `.mir` alone. On this model the point of the root gives no cut, which
    /// the last line asserts since the closing review of CUT-22, finding 6.)
'''))
EDITS.append((GAPS, r'''        #expect(on.cuts.gomoryRowsRefused.isEmpty && on.cuts.seconds > 0)
    }

    /// Finding 5: a binary that one variable bound reaches, and nothing else, has a product
''', r'''        #expect(on.cuts.gomoryRowsRefused.isEmpty && on.cuts.seconds > 0)
        #expect(on.cuts.separated.isEmpty && on.cuts.applied.isEmpty, "\(on.cuts.separated), \(on.cuts.applied)")
    }

    /// Finding 5: a binary that one variable bound reaches, and nothing else, has a product
'''))

# ------------------------------------------------------------- findings 1 and 4, item 48
EDITS.append((FINDINGS, r'''// `handoff/review-cut21/report.md` (the closing reviews of the groups).
''', r'''// `handoff/review-cut21/report.md` (the closing reviews of the groups), and
// `handoff/review-cut22/report.md` (the review of group CUT-22).
'''))
EDITS.append((FINDINGS, r'''import Testing
import ZTronLPCore
import ZTronLPSimplex
''', r'''import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
'''))
EDITS.append((FINDINGS, r'''        #expect(abs(objective - reference.objective) <= 1e-6, "\(objective), the oracle \(reference.objective)")
    }
}
''', r'''        #expect(abs(objective - reference.objective) <= 1e-6, "\(objective), the oracle \(reference.objective)")
    }

    // MARK: Group CUT-22: the review of the group (Opus 5.5 · high, 2026-12-19)

    /// Finding 1 (high; §13.17, item 52 (b)). With `gomory` and `mir` on together the search
    /// does not end on a lot-sizing model of four binaries, which the search without cuts
    /// solves in 5 nodes and each family alone in at most 3: it runs to its time limit and
    /// ends `.feasible` with the incumbent 69.9273, where the optimum is 63.9373. Measured
    /// with the release runner in 3 s: 195,976 nodes, 26 LP iterations in all, 2 nodes open;
    /// the bound it reports, 63.93729769, is below the optimum, so nothing wrong is claimed.
    /// A tree over four binaries has at most 31 nodes: nodes are processed again and again
    /// without an LP being solved. The cause is not settled. With the cover cuts added
    /// (every family on) it is the same. The limit of 2 s is what this test costs while it
    /// fails.
    @Test func theSearchWithGomoryAndMIREnds() async throws {
        let lp = try MIRCutTests.reviewLotSizing1283()
        let reference = try #require(try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP))
        var context = SolveContext()
        context.timeLimit = 2
        let settings: [(String, Cuts)] = [
            ("gomory, mir", Cuts(gomory: true, knapsackCover: false, mir: true)),
            ("gomory, cover, mir", Cuts(gomory: true, knapsackCover: true, mir: true)),
        ]
        for (label, cuts) in settings {
            let run = try await BranchAndBound(cuts: cuts).solve(lp, context: context)
            #expect(run.status == .optimal, "\(label): \(run.status) after \(run.nodesProcessed) nodes")
            #expect(run.nodesProcessed <= 31, "\(label): \(run.nodesProcessed) nodes on four binaries")
            #expect(
                abs((run.objectiveValue ?? .nan) - reference.objective) <= 1e-5,
                "\(label): \(String(describing: run.objectiveValue)), the oracle \(reference.objective)")
        }
    }

    /// What the review measured beside its findings (high by the rubric; §13.17, item 48 with
    /// the family `.mir`, and item 52 (c)): the search with `mir` alone gives up on lot-sizing
    /// models too, the kind of model the cuts are for, 4 of about 490 in the reviewer's probe.
    /// On this one (its seed 50) it ends `.numericalFailure` at the node Y = (1, 0, 1, 0),
    /// where without cuts and with the default cuts it is optimal at 85.001.
    @Test func theSearchWithMIRAloneLosesNoAnswerOnALotSizingModel() async throws {
        let lp = try MIRCutTests.reviewLotSizing50()
        let reference = try #require(try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP))
        let on = try await BranchAndBound(cuts: MIRCutTests.onlyMIR).solve(lp)
        #expect(on.status == .optimal, "\(on.status)")
        #expect(
            abs((on.objectiveValue ?? .nan) - reference.objective) <= 1e-5,
            "\(String(describing: on.objectiveValue)), the oracle \(reference.objective)")
    }

    /// Finding 4 (low; §13.17, item 52 (e)). `CutSummary.separated` counts what the separators
    /// returned, before the pool drops a cut it holds already. The separator of the
    /// mixed-integer rounding cuts returns one cut once for every start row that leads to it
    /// (on the fixed-charge model the cover `y₁ + y₂ + y₃ ≥ 3` three times), so the count of
    /// the family is above the number of cuts found, and a panel that reads it overstates.
    /// What should hold, either by counting after the pool or by a separator that returns a
    /// cut once: one round counts each cut once.
    @Test func aCutFoundTwiceIsSeparatedOnce() async throws {
        let lp = MIRCutTests.fixedChargeModel()
        var context = SolveContext()
        context.threads = 1
        let relaxation = try await Self.simplex.solve(lp, context: context)
        let x = try #require(relaxation.primal)
        let objective = try #require(relaxation.objectiveValue)
        let options = Cuts(gomory: false, knapsackCover: false, mir: true, maxRounds: 1)
        let found = MIRCuts.mirCuts(lp: lp, x: x, limit: options.maxCutsPerRound, minEfficacy: options.minEfficacy)
        var distinct: [Cut] = []
        for cut in found where !distinct.contains(where: { MIRCutTests.same($0, cut) }) { distinct.append(cut) }
        try #require(!distinct.isEmpty && found.count > distinct.count, "\(found.count) cuts, \(distinct.count) distinct")
        var gate = WorkGate(deadline: .none)
        let result = try await CutLoop.runCutLoop(
            lp: lp, x: x, basis: relaxation.basis, objective: objective, options: options, tolerances: Tolerances(),
            context: context, keepingSlackCuts: true, gate: &gate)
        #expect(result.summary.rounds == 1)
        #expect(
            result.summary.separated[.mir] == distinct.count,
            "\(String(describing: result.summary.separated[.mir])) counted, \(distinct.count) distinct cuts of \(found.count) returned")
    }
}
'''))

# ---------------------------------------------------------------------------- finding 2
EDITS.append((RUNNER_TESTS, r'''        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }
}
''', r'''        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    /// A knapsack of six binaries as an MPS file in a new directory of its own: maximize
    /// `12x₁ + 11x₂ + 9x₃ + 8x₄ + 7x₅ + 5x₆` (written as a minimum) with
    /// `8x₁ + 7x₂ + 6x₃ + 5x₄ + 4x₅ + 3x₆ ≤ 17`. Each of the seven choices of cut families
    /// leaves the root on a bound of its own. The caller removes the directory.
    static func knapsackFile() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("runner-model-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("knapsack.mps")
        let text = """
            NAME          KNAPSACK
            ROWS
             N  COST
             L  WEIGHT
            COLUMNS
                MARKER    'MARKER'  'INTORG'
                X1        COST      -12.0   WEIGHT    8.0
                X2        COST      -11.0   WEIGHT    7.0
                X3        COST      -9.0   WEIGHT    6.0
                X4        COST      -8.0   WEIGHT    5.0
                X5        COST      -7.0   WEIGHT    4.0
                X6        COST      -5.0   WEIGHT    3.0
                MARKER    'MARKER'  'INTEND'
            RHS
                RHS       WEIGHT    17.0
            BOUNDS
             UP BND       X1        1.0
             UP BND       X2        1.0
             UP BND       X3        1.0
             UP BND       X4        1.0
             UP BND       X5        1.0
             UP BND       X6        1.0
            ENDATA

            """
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }
}
'''))
EDITS.append((RUNNER_TESTS, r'''        let lp = try PanelRunner.run(["Simplex(.dual)"], cuts: "mir", model: model).records
        #expect(lp.count == 1 && lp.first?["rootBoundBefore"] == nil && lp.first?["rootBoundAfter"] == nil)
    }
}
''', r'''        let lp = try PanelRunner.run(["Simplex(.dual)"], cuts: "mir", model: model).records
        #expect(lp.count == 1 && lp.first?["rootBoundBefore"] == nil && lp.first?["rootBoundAfter"] == nil)
    }

    /// The review of group CUT-22, finding 2 (a test gap): each name of a list turns on its own
    /// family and no other. The record does not name the families that ran, so the root bounds
    /// of the runner are compared with those of the library, called here with the families
    /// that the list names: on a knapsack on which each of the seven choices of families
    /// leaves the root on a bound of its own, which the test checks first. Mutants of
    /// `cutsOptions` that the tests before let pass: `mir` read as `gomory`
    /// (`theRootBoundsAreRecorded` takes any bound within 1e-8 of 3, which Gomory cuts reach
    /// too), and `cover` passed over (on the fixed-charge model the covers find nothing).
    @Test func eachNameTurnsOnItsOwnFamily() async throws {
        let model = try PanelRunner.knapsackFile()
        defer { try? FileManager.default.removeItem(at: model.deletingLastPathComponent()) }
        let lp = try MPSFormat.read(contentsOf: model)
        let lists: [(String, Cuts)] = [
            ("gomory", Cuts(gomory: true, knapsackCover: false, mir: false)),
            ("cover", Cuts(gomory: false, knapsackCover: true, mir: false)),
            ("mir", Cuts(gomory: false, knapsackCover: false, mir: true)),
            ("gomory,cover", Cuts(gomory: true, knapsackCover: true, mir: false)),
            ("cover,mir", Cuts(gomory: false, knapsackCover: true, mir: true)),
            ("mir,gomory", Cuts(gomory: true, knapsackCover: false, mir: true)),
            ("gomory,cover,mir", Cuts(gomory: true, knapsackCover: true, mir: true)),
        ]
        var bounds: [Double] = []
        for (value, cuts) in lists {
            let here = try await BranchAndBound(cuts: cuts).solve(lp).cuts
            let after = try #require(here.rootBoundAfter, "\(value): no round here")
            bounds.append(after)
            let record = try #require(try PanelRunner.run(["BranchAndBound()"], cuts: value, model: model).records.first)
            #expect(record["rootBoundBefore"] as? Double == here.rootBoundBefore, "\(value): \(String(describing: record["rootBoundBefore"]))")
            #expect(
                record["rootBoundAfter"] as? Double == after,
                "\(value): the runner \(String(describing: record["rootBoundAfter"])), the library \(after)")
        }
        #expect(Set(bounds).count == lists.count, "the lists do not all differ here: \(bounds)")
        let on = try #require(try PanelRunner.run(["BranchAndBound()"], cuts: "on", model: model).records.first)
        #expect(on["rootBoundAfter"] as? Double == bounds[3], "on is gomory,cover: \(String(describing: on["rootBoundAfter"]))")
    }
}
'''))

# ---------------------------------------------------------------------------- finding 3
EDITS.append((HANDBOOK, r'''and `a1c1s1` stopped at its root in both runs. The two runs of 15 s each''',
              r'''and `a1c1s1` stopped at its root in both runs. On `a1c1s1` both records have one node and the whole limit (15.35 s and 15.14 s), and its relaxation alone takes 2.5 s, so the bound "after" on that instance is most likely the bound of the rounds that fit in the limit and not of a cut loop that had ended; the record has no count of rounds, so this is read from the times and is not measured, and the two percentages of `a1c1s1` compare how far each run came in 15 s (found by the review of the group). The two runs of 15 s each'''))


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    root = sys.argv[1]
    check = "--check" in sys.argv
    texts = {}
    missing = set()
    for path, old, new in EDITS:
        full = os.path.join(root, path)
        if path in missing:
            continue
        if path not in texts:
            if not os.path.exists(full):
                print("absent, passed over:", path)
                missing.add(path)
                continue
            texts[path] = open(full, encoding="utf-8").read()
        count = texts[path].count(old)
        if count != 1:
            print(f"{count} occurrences in {path} of: {old[:80]!r}")
            return 1
        texts[path] = texts[path].replace(old, new)
    marker = "// MARK: - CUT-22: the closing review of the group"
    if marker in texts[MIR_TESTS]:
        print("the review's section is in", MIR_TESTS, "already")
        return 1
    texts[MIR_TESTS] = texts[MIR_TESTS].rstrip("\n") + "\n" + APPEND_MIR_TESTS
    if check:
        print("every text found once in", len(texts), "files; nothing written")
        return 0
    for path, text in texts.items():
        open(os.path.join(root, path), "w", encoding="utf-8").write(text)
        print("written:", path)
    return 0


if __name__ == "__main__":
    sys.exit(main())
