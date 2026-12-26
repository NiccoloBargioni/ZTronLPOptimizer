// Review of step UNB-01.4 (the fields of the answer `.unbounded` of a search whose root
// relaxation is unbounded; specification v0.2 §9.5), by the step's reviewer, 2026-12-22.
// Report: the review's `step4/report.md`.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

/// What the review of UNB-01.4 shares between its two suites.
enum ReviewUNB01Step4 {
    /// The package's root, from this file's place in `Tests/ZTronLPBranchAndBoundTests`.
    static var packageRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    /// The doc comments and code of a source file as one line: `///` and `//` dropped, every
    /// run of white space one space, so that a sentence broken over lines reads whole.
    static func flattened(_ relativePath: String) throws -> String {
        let text = try String(contentsOf: packageRoot.appendingPathComponent(relativePath), encoding: .utf8)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            var trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("///") {
                trimmed.removeFirst(3)
            } else if trimmed.hasPrefix("//") {
                trimmed.removeFirst(2)
            }
            return trimmed
        }
        return lines.joined(separator: " ").split(whereSeparator: { $0 == " " }).joined(separator: " ")
    }

    /// The group's first model maximized, with a constant: max z + 7.25 over x + y = 1, x, y
    /// binary, z ≥ 0 integer in no row. Stored in the minimization form, as `CompiledLP` keeps
    /// it (`c` and `c0` negated).
    static let maximizedWithAConstant: CompiledLP = {
        let lp = denseMIP(
            c: [0, 0, 1], rows: [[1, 1, 0]], rl: [1], ru: [1], xu: [1, 1, .infinity], integer: [0, 1, 2],
            sense: .maximize)
        return CompiledLP(
            a: lp.a, c: lp.c, c0: -7.25, sense: .maximize, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru,
            integerColumns: lp.integerColumns)
    }()

    /// `ray` scaled so that its largest entry is 1, with the entries of integer columns taken
    /// to the nearest integer where they are within 1e-9 of it; `nil` where one is not.
    static func integerStep(_ ray: [Double], on lp: CompiledLP) -> [Double]? {
        let largest = ray.map { Swift.abs($0) }.max() ?? 0
        guard largest > 0, largest.isFinite else { return nil }
        var step = ray.map { $0 / largest }
        for j in lp.integerColumns.map(Int.init) {
            let nearest = step[j].rounded()
            guard Swift.abs(step[j] - nearest) <= 1e-9 else { return nil }
            step[j] = nearest
        }
        return step
    }
}

/// The findings of the review of UNB-01.4: each test is red on the tree as it was reviewed.
@Suite struct ReviewUNB01Step4FindingTests {
    /// Finding 1 (medium): two doc comments the step wrote say more than the search does.
    /// `incumbentHistory`: "An answer `.unbounded` of a model with integer columns has one
    /// entry"; `lpIterations`: "Behind an unbounded root LP of a model with integer columns a
    /// search for one feasible point decides the answer". Under `presolve: .reduce` a model
    /// whose integer columns the presolve removes (here one, fixed at 2) is answered
    /// `.unbounded` by the root LP of the reduced linear program, with no point, no entry, no
    /// ray and no search for a point (the premises below, green); under `.reduce` with integer
    /// columns kept, and behind a ray that does not pass, no search runs either. Red: the two
    /// sentences stand (2 issues).
    @Test func twoDocSentencesClaimEveryUnboundedAnswerOfAnIntegerModel() async throws {
        let lp = ReviewMPR02GroupModels.unboundedBehindAFixedInteger
        #expect(lp.hasIntegerColumns)
        let reduced = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)
        #expect(reduced.status == .unbounded, "premise: \(reduced.status)")
        #expect(
            reduced.primal == nil && reduced.incumbentHistory.isEmpty && reduced.incumbents == 0
                && reduced.root.primalRay == nil,
            "premise: \(String(describing: reduced.primal)), \(reduced.incumbentHistory)")
        #expect(!reduced.warnings.contains(BranchAndBound<Simplex>.unboundedProofWarning), "premise: \(reduced.warnings)")
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(plain.status == .unbounded && plain.incumbentHistory.count == 1, "premise, .boundsOnly: \(plain.status)")

        let source = try ReviewUNB01Step4.flattened("Sources/ZTronLPBranchAndBound/BranchAndBound.swift")
        let historyClaim = source.contains("An answer `.unbounded` of a model with integer columns has one entry")
        let iterationsClaim = source.contains(
            "Behind an unbounded root LP of a model with integer columns a search for one feasible point decides the answer")
        #expect(
            !historyClaim,
            "the doc of `incumbentHistory` claims an entry for every answer `.unbounded` of a model with integer columns")
        #expect(
            !iterationsClaim,
            "the doc of `lpIterations` claims a search for a point behind every unbounded root LP of an integer model")
    }

    /// Finding 2 (low, the author's open choice 8): the work of the search for a point is
    /// reported nowhere. On the subset sum with a free column (deterministic) that search
    /// processes 45 nodes and 151 LP iterations (premise, green: the same run as
    /// `feasibilitySearch` makes it); the answer `.unbounded` reports 0 nodes and 0 LP
    /// iterations, and its `seconds` are the only trace. A runner's nodes per second reads 0
    /// for a run that searched. Red: 0 nodes and 0 iterations reported (1 issue).
    @Test func theWorkOfTheSearchForAPointIsReportedNowhere() async throws {
        let lp = UnboundedRelaxationTests.knapsackWithAFreeColumn(columns: 30, equality: true)
        var inner = BranchAndBound(deterministic: true)
        inner.stopAtFirstIncumbent = true
        let search = try await inner.solve(UnboundedRelaxationTests.zeroCost(lp))
        #expect(search.primal != nil && search.nodesProcessed > 1, "premise: \(search.nodesProcessed) nodes")
        let answer = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(answer.status == .unbounded, "premise: \(answer.status)")
        #expect(
            answer.nodesProcessed + answer.lpIterations > 0,
            "the search for a point took \(search.nodesProcessed) nodes and \(search.lpIterations) LP iterations; the answer reports \(answer.nodesProcessed) and \(answer.lpIterations)")
    }

    /// Finding 3 (low): the MIPLIB panel does not check the point of an answer `.unbounded`.
    /// Since UNB-01.4 that point is half of the proof, and the runner prints its violations
    /// (`violationBounds`, `violationRows`, `integrality` are written whenever `primal` is
    /// set), but `run-panel.py` tests them only under `optimal` and `feasible`
    /// (`bad_point = has_point and status.startswith(("optimal", "feasible"))`): an
    /// `unbounded` with a point outside 1e-5 is scored ✓ on a model the solu file lists as
    /// unbounded. Red: the line has no "unbounded" (1 issue).
    @Test func thePanelDoesNotCheckThePointOfAnUnboundedAnswer() throws {
        let url = ReviewUNB01Step4.packageRoot.appendingPathComponent("Scripts/miplib/run-panel.py")
        let text = try String(contentsOf: url, encoding: .utf8)
        let line = text.split(separator: "\n").first { $0.contains("bad_point = has_point and status.startswith(") }
        #expect(line != nil, "premise: the panel's test of a point")
        #expect(line?.contains("\"unbounded\"") == true, "\(String(describing: line))")
    }
}

/// What the review of UNB-01.4 checked and found sound that the group's tests do not pin, and
/// the tests that kill the mutants the group's tests let pass.
@Suite struct ReviewUNB01Step4ConfirmationTests {
    /// The point and the ray of the answer make the proof the warning names: along the root's
    /// ray, taken to integer steps on the integer columns, every point the incumbent rule
    /// admits on the problem as given, at an objective better by k·cᵀr, for k = 1, 10, 1000;
    /// on the suite's models with a point, with the primal and the dual simplex.
    @Test func thePointAndTheRayGiveEverBetterPoints() async throws {
        let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
        let models: [(String, CompiledLP)] = [
            ("first", UnboundedRelaxationTests.unbounded), ("band", UnboundedRelaxationTests.band),
            ("integer, unbounded", UnboundedRelaxationTests.integerUnbounded),
            ("continuous column", UnboundedRelaxationTests.continuousUnbounded),
            ("knapsack, maximized", UnboundedRelaxationTests.knapsackWithAFreeColumn(columns: 30)),
            ("maximized with a constant", ReviewUNB01Step4.maximizedWithAConstant),
        ]
        var checked = 0
        for (name, lp) in models {
            for strategy in [Simplex(.primal), Simplex(.dual)] {
                let answer = try await BranchAndBound(engine: strategy, deterministic: true).solve(lp)
                #expect(answer.status == .unbounded, "\(name): \(answer.status)")
                guard let point = answer.primal, let ray = answer.root.primalRay,
                      let step = ReviewUNB01Step4.integerStep(ray, on: lp)
                else {
                    Issue.record("\(name): point \(String(describing: answer.primal)), ray \(String(describing: answer.root.primalRay))")
                    continue
                }
                let start = lp.objective(at: point)
                for k in [1.0, 10, 1000] {
                    let further = zip(point, step).map { $0 + k * $1 }
                    #expect(IncumbentRule.admits(further, on: lp, feasibility: feasibility), "\(name): \(k) steps")
                    let better = lp.sense == .maximize ? lp.objective(at: further) > start : lp.objective(at: further) < start
                    #expect(better, "\(name): \(k) steps, \(lp.objective(at: further)) against \(start)")
                }
                checked += 1
            }
        }
        #expect(checked == 12, "\(checked) of 12")
    }

    /// The history's entry is in the model's own sense with its constant: on a maximized
    /// model with the constant 7.25 the entry and the event carry 7.25 + z at the point (the
    /// minimization form's value is −7.25 − z), and the answer has no objective. Every model
    /// of the group's tests has the constant 0: the constant in the entry is pinned here only.
    /// (The mutant that takes `internalObjective(at:)` for the entry is killed here and by the
    /// group's tests alike.)
    @Test func theEntryIsInTheModelsSenseWithItsConstant() async throws {
        let lp = ReviewUNB01Step4.maximizedWithAConstant
        let tap = EventTap()
        var context = SolveContext()
        context.progress = tap.callback
        let answer = try await BranchAndBound(deterministic: true).solve(lp, context: context)
        let events = await tap.finish()
        #expect(answer.status == .unbounded && answer.objectiveValue == nil && answer.bound == nil, "\(answer.status)")
        guard let point = answer.primal else {
            Issue.record("no point")
            return
        }
        let expected = 7.25 + point[2]
        #expect(answer.incumbentHistory.map(\.objective) == [expected], "\(answer.incumbentHistory)")
        var reported: [Double] = []
        for event in events {
            if case .newIncumbent(let objective, _, _) = event { reported.append(objective) }
        }
        #expect(reported == [expected], "\(reported)")
    }

    /// The entry's time is the search's: above 0 and at most the answer's seconds. Kills the
    /// mutant `seconds: 0` of the entry, which the group's tests let pass.
    @Test func theEntryIsTimedWithinTheAnswer() async throws {
        let answer = try await BranchAndBound(deterministic: true).solve(UnboundedRelaxationTests.unbounded)
        #expect(answer.status == .unbounded)
        let seconds = answer.incumbentHistory.first?.seconds ?? -1
        #expect(seconds > 0 && seconds <= answer.seconds, "entry at \(seconds) s, answer \(answer.seconds) s")
    }

    /// A model without integer columns keeps the answer of a linear program: `.unbounded`
    /// with no point, no entry, no event of an incumbent and not the proof's warning; none of
    /// the step's fields reaches it.
    @Test func aLinearProgramKeepsItsUnboundedAnswer() async throws {
        let lp = denseMIP(c: [-1, -1], rows: [[1, -1]], rl: [-1], ru: [1], integer: [])
        let tap = EventTap()
        var context = SolveContext()
        context.progress = tap.callback
        let answer = try await BranchAndBound(deterministic: true).solve(lp, context: context)
        let events = await tap.finish()
        #expect(answer.status == .unbounded, "\(answer.status)")
        #expect(answer.primal == nil && answer.incumbentHistory.isEmpty && answer.incumbents == 0, "\(answer.incumbentHistory)")
        #expect(!answer.warnings.contains(BranchAndBound<Simplex>.unboundedProofWarning), "\(answer.warnings)")
        #expect(!events.contains { if case .newIncumbent = $0 { true } else { false } }, "\(events)")
    }
}
