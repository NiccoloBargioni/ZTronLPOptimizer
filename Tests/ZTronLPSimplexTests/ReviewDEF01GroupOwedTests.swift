// Three findings of the group review of DEF-01 (specification v0.2 §13.1, §13.17 item 84) that
// the review left without a test: M3, L4 and L5. Bare failing tests, red on purpose; nothing
// here is repaired. Target: ZTronLPSimplexTests.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

@Suite struct ReviewDEF01GroupOwedFindingTests {
    typealias G = ReviewDEF01Group

    /// The specification as it stands at the package root, or where the review read it, its
    /// lines joined by one space; "" where neither file is there.
    static func specification() -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let places = [root.appendingPathComponent("SPECIFICATION-v0.2.md").path, "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"]
        for place in places {
            guard let text = try? String(contentsOfFile: place, encoding: .utf8) else { continue }
            return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        return ""
    }

    /// M3, medium. §4.2 says of `supportcase35` "The relaxation's optimum is −76,800", and that
    /// the code without a second run "answers correctly". The relaxation is unbounded: HiGHS
    /// 1.16.1 says so three ways (simplex with and without presolve, interior point; −76,800 is
    /// where its simplex stopped), and the code answers unbounded with a ray in whole numbers.
    @Test func theSpecificationSaysThatTheRelaxationOfSupportcase35IsUnbounded() {
        let text = Self.specification()
        #expect(text.contains("### 4.2 The unscaled re-solve may only improve an answer"), "the specification was not read")
        #expect(!text.contains("The relaxation's optimum is −76,800"), "§4.2 gives an unbounded problem an optimum")
    }

    /// The instances of `ReviewDEF01GroupConfirmationTests.theHookAtEveryStepKind`.
    static func instance(_ seed: Int, milp: Bool) -> PlantedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + seed % 9, columns: 20 + seed % 13, seed: 90_000 + UInt64(seed), options: options)
        let rows = InstanceGenerator.planted(base, rows: 6, seed: 91_000 + UInt64(seed), kinds: PlantedRowKind.allCases)
        return InstanceGenerator.planted(
            rows, columns: 14, seed: 92_000 + UInt64(seed), kinds: milp ? PlantedColumnKind.plantable : PlantedColumnKind.everyKind)
    }

    /// L4, low. The fault hook of row DEF-01.5 turns the dual that a step restores, and for
    /// seven kinds of step there is none (`Presolve.restoredDualRow(of:)` is nil): a wrong
    /// postsolve of those kinds, a wrong value of a column above all, cannot be planted, and
    /// nothing shows that the solve would see it. On the review's 40 instances 422 of 931 steps.
    @Test func theHookHasAFaultAtEveryStepKind() {
        var steps: [String: Int] = [:]
        var without: [String: Int] = [:]
        for seed in 0..<40 {
            for step in Presolve.run(Self.instance(seed, milp: false).lp, tolerances: .default, mode: .full).steps {
                steps[G.kind(step), default: 0] += 1
                if Presolve.restoredDualRow(of: step) == nil { without[G.kind(step), default: 0] += 1 }
            }
        }
        let all = steps.values.reduce(0, +), none = without.values.reduce(0, +)
        #expect(all > 0)
        #expect(without.isEmpty, "no fault at \(none) of \(all) steps, of the kinds \(without.sorted { $0.key < $1.key })")
    }

    /// L5, low. Under the `.presolve` audit a faulty step of the postsolve is named (row
    /// DEF-01.8), and not where the presolve records a doubleton equation: such a run keeps no
    /// snapshots, and the fault is solved away without a word, as without the audit. On 12
    /// instances under the `.milp` rules with such a step, the first turned dual that the plain
    /// solve sees and repairs.
    @Test func theReplayNamesTheFaultyStepBesideADoubletonEquation() async throws {
        var context = SolveContext()
        context.audit = [.presolve]
        var tried = 0, named = 0, repaired = 0
        for seed in 0..<40 where tried < 12 {
            let lp = Self.instance(seed, milp: true).lp
            var strategy = Simplex(.dual)
            strategy.presolveOptions.rules = .milp
            let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: strategy.presolveOptions)
            guard pre.steps.contains(where: { G.kind($0) == "doubleton" }), try await strategy.solve(lp).postsolveRepairs == 0
            else { continue }
            for k in 0..<pre.stepCount where Presolve.restoredDualRow(of: pre.steps[k]) != nil {
                strategy.presolveOptions.postsolveFault = .flipDual(step: k)
                guard try await strategy.solve(lp).postsolveRepairs == 1 else { continue }
                let audited = try await strategy.solve(lp, context: context)
                tried += 1
                if case .numericalFailure(let text) = audited.status, text.contains("presolve audit"), text.contains("step \(k) of") {
                    named += 1
                }
                repaired += audited.postsolveRepairs
                break
            }
        }
        #expect(tried == 12, "\(tried) faults")
        #expect(named == tried, "a step is named on \(named) of \(tried) faults; \(repaired) are solved again without a name")
    }
}
