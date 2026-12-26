// Review of step DEF-01.5 (specification v0.2 §13.1): the fault hook `.flipDual(step:)`.
// Target: ZTronLPSimplexTests. Findings are bare failing tests, confirmations are green.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

private let noBound = Double.infinity

private func dense(
    c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double],
    sense: ObjectiveSense = .minimize
) -> CompiledLP {
    var t: [(row: Int, col: Int, value: Double)] = []
    for (i, r) in rows.enumerated() { for (j, v) in r.enumerated() where v != 0 { t.append((row: i, col: j, value: v)) } }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, t), c: c, sense: sense, xl: xl, xu: xu, rl: rl, ru: ru)
}

/// The recorded steps (private to `Presolve`), read through the mirror.
private func steps(of pre: Presolve) -> [Presolve.Step] {
    for child in Mirror(reflecting: pre).children where child.label == "steps" {
        return child.value as? [Presolve.Step] ?? []
    }
    return []
}

private func kind(_ step: Presolve.Step) -> String { Mirror(reflecting: step).children.first?.label ?? "?" }

/// The duals of the reduced problem in the minimization form.
private func reducedDuals(_ pre: Presolve, _ sense: ObjectiveSense) async throws -> [Double] {
    if pre.reduced.m == 0 && pre.reduced.n == 0 { return [] }
    let flip: Double = sense == .maximize ? -1 : 1
    let answer = try await Simplex(.dual, presolve: false).solve(pre.reduced)
    return (answer.dual ?? []).map { flip * $0 }
}

private func moved(_ a: [Double], _ b: [Double]) -> Double {
    zip(a, b).map { Swift.abs($0 - $1) }.max() ?? 0
}

/// The kinds of the steps `aFlippedDualIsRepaired` puts its fault on: its own choice, step
/// for step (the largest move over 1e-6, the first 30 instances that count).
private func kindsTheRowsTestTurns() async throws -> [String: Int] {
    var kinds: [String: Int] = [:]
    var counted = 0
    for member in PresolveRoundTripTests.plantedFamily(count: 60).members where counted < 30 {
        let lp = member.planted.lp
        let clean = try await Simplex(.dual).solve(lp)
        guard clean.status == .optimal, clean.postsolveChecks == 1 else { continue }
        let pre = Presolve.run(lp, tolerances: .default, mode: .full)
        let y = try await reducedDuals(pre, lp.sense)
        let expanded = pre.expandDual(y)
        var best = -1
        var largest = 1e-6
        for k in 0..<pre.stepCount {
            var faulty = pre
            faulty.postsolveFault = .flipDual(step: k)
            let size = moved(expanded, faulty.expandDual(y))
            if size > largest { (best, largest) = (k, size) }
        }
        guard best >= 0 else { continue }
        counted += 1
        kinds[kind(steps(of: pre)[best]), default: 0] += 1
    }
    return kinds
}

@Suite struct ReviewDEF01Step5FindingTests {
    /// Finding 1. "Step 0 of every instance of the planted family is a fixed column" (the
    /// comment of `aFlippedDualIsRepaired`; "step 0, a fixed column" in the comment of
    /// `theHookTurnsOnlyTheDualOfItsStep`; the author's report and open choice 4).
    @Test func stepZeroOfEveryPlantedInstanceIsAFixedColumn() {
        var kinds: [String: Int] = [:]
        for member in PresolveRoundTripTests.plantedFamily(count: 60).members {
            let pre = Presolve.run(member.planted.lp, tolerances: .default, mode: .full)
            kinds[steps(of: pre).first.map(kind) ?? "no step", default: 0] += 1
        }
        #expect(kinds == ["fixedColumn": 60], "step 0 is \(kinds)")
    }

    /// Finding 2. The row's test proves the hook and the repair for every rule of the default
    /// presolve that restores a dual other than 0: singleton rows, forcing rows, free column
    /// singletons, duplicate rows. It takes the step that moves the duals most, whatever rule
    /// that is, and asserts nothing about which rules it reached.
    @Test func theRowsTestTurnsADualOfEveryDefaultRuleThatRestoresOne() async throws {
        let kinds = try await kindsTheRowsTestTurns()
        print("REVIEW DEF-01.5: aFlippedDualIsRepaired turns \(kinds)")
        for name in ["singletonRow", "forcingRow", "freeColumnSingleton", "duplicateRow"] {
            #expect((kinds[name] ?? 0) > 0, "no instance of the row's test turns a dual of a \(name) step: \(kinds)")
        }
    }

    /// Finding 3. The open finding of PRE-11 (`aCallerOfTheSimplexCanChooseHowAComputedCostIsReadAsZero`:
    /// a caller of the engines cannot set `Presolve.Options.zeroCost`) turned green because
    /// it looks for a stored property named "presolveOptions". The property this step added is
    /// `package`: a caller outside the package still cannot. Read off the source, because a
    /// test inside the package sees `package` and `public` alike.
    @Test func aCallerOutsideThePackageCanSetThePresolveOptions() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPSimplex/Simplex.swift"), encoding: .utf8)
        let lines = source.split(separator: "\n").filter { $0.contains("var presolveOptions") || $0.contains("var zeroCost") }
        #expect(lines.contains { $0.contains("public ") }, "declared: \(lines)")
    }
}

@Suite struct ReviewDEF01Step5ConfirmationTests {
    /// Step 0 of the planted family turns no dual (the author's reason not to put the hook
    /// there), only a step with a row in `restoredDualRow` turns one, and every kind of step
    /// that should, does: the counts under the default rules and with doubleton equations.
    @Test func whichStepsOfTheFamilyTurnADual() async throws {
        for (label, rules) in [("all", Presolve.Options.Rules.all), ("milp", .milp)] {
            var recorded: [String: Int] = [:]
            var turning: [String: Int] = [:]
            for member in PresolveRoundTripTests.plantedFamily(count: 60).members {
                let lp = member.planted.lp
                let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: .init(rules: rules))
                guard pre.outcome == .reduced || pre.outcome == .solved, pre.unboundedColumn == nil else { continue }
                let y = try await reducedDuals(pre, lp.sense)
                guard y.count == pre.reduced.m else { continue }
                let expanded = pre.expandDual(y)
                let all = steps(of: pre)
                #expect(all.count == pre.stepCount)
                for (k, step) in all.enumerated() {
                    recorded[kind(step), default: 0] += 1
                    var faulty = pre
                    faulty.postsolveFault = .flipDual(step: k)
                    let turned = faulty.expandDual(y)
                    if turned != expanded {
                        turning[kind(step), default: 0] += 1
                        #expect(Presolve.restoredDualRow(of: step) != nil, "seed \(member.seed), step \(k)")
                        #expect(label == "milp" || k > 0, "seed \(member.seed): step 0, \(kind(step)), turned a dual")
                    }
                }
            }
            print("REVIEW DEF-01.5 [\(label)]: recorded \(recorded); turning \(turning)")
            var expected: Set = ["singletonRow", "forcingRow", "freeColumnSingleton", "duplicateRow"]
            if label == "milp" { expected.insert("doubleton") }
            #expect(Set(turning.keys) == expected)
        }
    }

    /// The row as written, "the hook on step 0 of 30 planted instances that have a dual
    /// postsolve", can be met: with free column singletons as the only rule step 0 restores a
    /// dual, and the turned one is seen and repaired, on 59 of the 60 instances.
    @Test func theHookOnStepZeroIsRepairedWithFreeColumnSingletonsAlone() async throws {
        let sets: [(String, Presolve.Options.Rules)] = [
            ("freeColumnSingletons", [.freeColumnSingletons])
        ]
        for (label, rules) in sets {
            var repaired = 0
            var seen = 0
            for member in PresolveRoundTripTests.plantedFamily(count: 60).members {
                let lp = member.planted.lp
                var strategy = Simplex(.dual)
                strategy.presolveOptions.rules = rules
                let clean = try await strategy.solve(lp)
                guard clean.status == .optimal else { continue }
                #expect(clean.defenses.isEmpty && clean.postsolveRepairs == 0, "\(label), seed \(member.seed), no fault")
                strategy.presolveOptions.postsolveFault = .flipDual(step: 0)
                let answer = try await strategy.solve(lp)
                guard answer.postsolveViolation != nil else { continue }
                seen += 1
                #expect(answer.status == .optimal, "\(label), seed \(member.seed)")
                #expect(answer.defenses.map(\.kind) == [.postsolveRepaired], "\(label), seed \(member.seed)")
                #expect(Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) == nil)
                let expected = clean.objectiveValue ?? .nan
                #expect(Swift.abs((answer.objectiveValue ?? .nan) - expected) <= 1e-9 * Swift.max(1, Swift.abs(expected)))
                repaired += 1
            }
            print("REVIEW DEF-01.5: step 0 under [\(label)]: seen \(seen), repaired \(repaired) of 60")
            #expect(repaired >= 30)
        }
    }

    /// The definition of the hook, against a walk that ends at its step: undoing the steps
    /// from k on, the fault negates the entry of the row step k restores, exactly, and moves
    /// no other entry (default rules: no doubleton equation waits). 20 instances, every step.
    @Test func theHookNegatesOneEntryWhenItsStepIsUndone() async throws {
        var checked: [String: Int] = [:]
        for member in PresolveRoundTripTests.plantedFamily(count: 20).members {
            let lp = member.planted.lp
            var options = Presolve.Options()
            options.keepsSnapshots = true
            let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: options)
            guard let snapshots = pre.snapshots, pre.unboundedColumn == nil else { continue }
            let y = try await reducedDuals(pre, lp.sense)
            guard y.count == pre.reduced.m else { continue }
            for (k, step) in steps(of: pre).enumerated() {
                let state = snapshots[k]
                let whole = CompiledLP(
                    a: lp.a, c: state.c, c0: state.c0, sense: lp.sense, xl: state.xl, xu: state.xu, rl: state.rl,
                    ru: state.ru, integerColumns: lp.integerColumns)
                var faulty = pre
                faulty.postsolveFault = .flipDual(step: k)
                let plain = pre.tail(fromStep: k, of: whole, columnActive: state.columnActive, rowActive: state.rowActive)
                let turned = faulty.tail(fromStep: k, of: whole, columnActive: state.columnActive, rowActive: state.rowActive)
                var expected = plain.expandDual(y)
                if let row = Presolve.restoredDualRow(of: step), expected[row] != 0 {
                    expected[row] = -expected[row]
                    checked[kind(step), default: 0] += 1
                }
                #expect(turned.expandDual(y) == expected, "seed \(member.seed), step \(k), \(kind(step))")
            }
        }
        print("REVIEW DEF-01.5: negated on the last undone step \(checked)")
        #expect(!checked.isEmpty)
    }

    /// Every step that turns a dual, on 8 instances, both methods: the solve is repaired
    /// exactly where the measure finds the turned duals wrong, is returned as it is where they
    /// are optimal too, and what comes back holds and has the clean objective.
    @Test func everyTurnedDualIsRepairedOrHolds() async throws {
        var repaired: [String: Int] = [:]
        var held: [String: Int] = [:]
        var pivots = 0
        for member in PresolveRoundTripTests.plantedFamily(count: 8).members {
            let lp = member.planted.lp
            for method in [Simplex.Method.dual, .primal] {
                let clean = try await Simplex(method).solve(lp)
                guard clean.status == .optimal, clean.postsolveChecks == 1, let cleanDual = clean.dual else { continue }
                let pre = Presolve.run(lp, tolerances: .default, mode: .full)
                for (k, step) in steps(of: pre).enumerated() where Presolve.restoredDualRow(of: step) != nil {
                    var strategy = Simplex(method)
                    strategy.presolveOptions.postsolveFault = .flipDual(step: k)
                    let answer = try await strategy.solve(lp)
                    let name = "seed \(member.seed), \(method), step \(k) \(kind(step))"
                    #expect(answer.status == .optimal, "\(name): \(answer.status)")
                    #expect(Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) == nil, "\(name)")
                    let expected = clean.objectiveValue ?? .nan
                    #expect(
                        Swift.abs((answer.objectiveValue ?? .nan) - expected) <= 1e-9 * Swift.max(1, Swift.abs(expected)),
                        "\(name)")
                    if answer.postsolveViolation != nil {
                        #expect(answer.postsolveRepairs == 1 && answer.defenses.map(\.kind) == [.postsolveRepaired], "\(name)")
                        repaired[kind(step), default: 0] += 1
                        pivots = Swift.max(pivots, answer.iterations - clean.iterations)
                    } else {
                        #expect(answer.postsolveRepairs == 0 && answer.defenses.isEmpty, "\(name)")
                        if answer.dual != cleanDual { held[kind(step), default: 0] += 1 }
                    }
                }
            }
        }
        print("REVIEW DEF-01.5: repaired \(repaired), turned and still optimal \(held), most pivots of a repair \(pivots)")
        #expect(!repaired.isEmpty)
    }

    /// Presolve solves the model alone: a singleton row, a forcing row, a free column
    /// singleton; minimized and maximized (the costs are the minimization form's either way);
    /// both methods. The turned dual is −y by hand.
    @Test func modelsPresolveSolvesAloneAreRepaired() async throws {
        let models: [(String, CompiledLP, Double)] = [
            ("singletonRow", dense(c: [1], rows: [[2]], rl: [4], ru: [noBound], xl: [0], xu: [10]), 0.5),
            ("singletonRow", dense(c: [1], rows: [[2]], rl: [4], ru: [noBound], xl: [0], xu: [10], sense: .maximize), 0.5),
            ("forcingRow", dense(c: [-1, -2], rows: [[1, 1]], rl: [-noBound], ru: [0], xl: [0, 0], xu: [5, 5]), -2),
            ("freeColumnSingleton", dense(c: [2, 1], rows: [[1, 1]], rl: [5], ru: [5], xl: [0, -noBound], xu: [3, noBound]), 1),
        ]
        for (name, lp, dual) in models {
            let pre = Presolve.run(lp)
            #expect(pre.outcome == .solved, "\(name)")
            let clean = pre.expandDual([])
            #expect(clean == [dual], "\(name): \(clean)")
            guard let k = steps(of: pre).firstIndex(where: { kind($0) == name }) else {
                Issue.record("\(name): recorded \(steps(of: pre).map(kind))")
                continue
            }
            var faulty = pre
            faulty.postsolveFault = .flipDual(step: k)
            #expect(faulty.expandDual([]) == [-dual], "\(name)")
            for method in [Simplex.Method.dual, .primal] {
                var strategy = Simplex(method)
                strategy.presolveOptions.postsolveFault = .flipDual(step: k)
                let answer = try await strategy.solve(lp)
                let reference = try await Simplex(method).solve(lp)
                #expect(answer.status == .optimal && answer.postsolveRepairs == 1, "\(name) \(method): \(answer.status)")
                #expect(answer.objectiveValue == reference.objectiveValue && answer.dual == reference.dual, "\(name) \(method)")
                #expect(answer.defenses.count == 1 && reference.defenses.isEmpty, "\(name) \(method)")
            }
        }
    }

    /// A duplicate pair whose removed row supplied the end: its dual is turned; where the
    /// kept row supplied it, the removed row has the dual 0 and nothing is turned.
    @Test func theRemovedRowOfADuplicatePairIsTurned() async throws {
        for bound in [6.0, 3.0] {
            let lp = dense(
                c: [1, 2], rows: [[1, 1], [2, 2]], rl: [2, bound], ru: [noBound, noBound], xl: [0, 0], xu: [10, 10])
            let pre = Presolve.run(lp, options: .init(rules: [.duplicateRows]))
            #expect(steps(of: pre).map(kind) == ["duplicateRow"] && pre.reduced.m == 1)
            var faulty = pre
            faulty.postsolveFault = .flipDual(step: 0)
            #expect(pre.expandDual([1]) == (bound == 6 ? [0, 0.5] : [1, 0]), "\(pre.expandDual([1]))")
            #expect(faulty.expandDual([1]) == (bound == 6 ? [0, -0.5] : [1, 0]), "\(faulty.expandDual([1]))")
            var strategy = Simplex(.dual)
            strategy.presolveOptions = .init(rules: [.duplicateRows])
            strategy.presolveOptions.postsolveFault = .flipDual(step: 0)
            let answer = try await strategy.solve(lp)
            #expect(answer.status == .optimal && answer.objectiveValue == bound / (bound == 6 ? 2 : 1.5))
            #expect(answer.postsolveRepairs == (bound == 6 ? 1 : 0), "\(bound)")
            #expect(Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) == nil, "\(bound)")
        }
    }

    /// Two doubleton equations, x + y = 4 and x − w = 1, cost x + 2y + 2w, optimum 7 at (1, 3, 0).
    ///
    /// Without a third row y leaves by the first equation and x by the second, whose dual is
    /// −1. Turned to 1, it is read when the first step is undone: x then leans on the end y
    /// supplied, and the second formula gives the first equation the dual 0 for 2.
    ///
    /// With the row y + 2w + v ≤ 50 (it does not bind) x leaves by the first equation, whose
    /// waiting dual, 1 less the second's, was 2 before the walk: turned to 1, the second has to
    /// be followed by the first, 0 (`doubletons.wrote` in the hook).
    @Test(arguments: [false, true]) func aTurnedDoubletonDualIsReadByTheEarlierStep(waiting: Bool) async throws {
        let lp = waiting
            ? dense(
                c: [1, 2, 2, 1], rows: [[1, 1, 0, 0], [1, 0, -1, 0], [0, 1, 2, 1]], rl: [4, 1, -noBound],
                ru: [4, 1, 50], xl: [0, 0, 0, 0], xu: [10, 10, 10, 10])
            : dense(
                c: [1, 2, 2], rows: [[1, 1, 0], [1, 0, -1]], rl: [4, 1], ru: [4, 1], xl: [0, 0, 0], xu: [10, 10, 10])
        let options = Presolve.Options(rules: [.doubletonEquations])
        let pre = Presolve.run(lp, options: options)
        #expect(steps(of: pre).map(kind) == ["doubleton", "doubleton"])
        let zeros = [Double](repeating: 0, count: pre.reduced.m)
        #expect(zeros.count == (waiting ? 1 : 0))
        #expect(pre.expandDual(zeros) == [2, -1] + zeros, "\(pre.expandDual(zeros))")
        var second = pre
        second.postsolveFault = .flipDual(step: 1)
        #expect(second.expandDual(zeros) == [0, 1] + zeros, "\(second.expandDual(zeros))")
        var first = pre
        first.postsolveFault = .flipDual(step: 0)
        #expect(first.expandDual(zeros) == [-2, -1] + zeros, "\(first.expandDual(zeros))")
        for k in 0...1 {
            var strategy = Simplex(.dual)
            strategy.presolveOptions = options
            let clean = try await strategy.solve(lp)
            #expect(clean.status == .optimal && clean.defenses.isEmpty && clean.objectiveValue == 7)
            strategy.presolveOptions.postsolveFault = .flipDual(step: k)
            let answer = try await strategy.solve(lp)
            #expect(answer.status == .optimal && answer.postsolveRepairs == 1 && answer.objectiveValue == 7, "step \(k)")
            #expect(Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) == nil, "step \(k)")
        }
    }

    /// The edge of the tolerance: min c·x, x ≥ 2, 0 ≤ x. Turned, the reduced cost of x is
    /// 2c off its bound: 8e-8 is within 1e-7 and returned, 1.2e-7 is caught.
    @Test func aTurnedDualWithinTheToleranceIsReturned() async throws {
        for (cost, caught) in [(4e-8, false), (6e-8, true)] {
            let lp = dense(c: [cost], rows: [[1]], rl: [2], ru: [noBound], xl: [0], xu: [10])
            let pre = Presolve.run(lp)
            guard let k = steps(of: pre).firstIndex(where: { kind($0) == "singletonRow" }) else {
                Issue.record("no singleton row")
                continue
            }
            var strategy = Simplex(.dual)
            strategy.presolveOptions.postsolveFault = .flipDual(step: k)
            let answer = try await strategy.solve(lp)
            #expect(answer.status == .optimal && (answer.postsolveRepairs == 1) == caught, "\(cost): \(String(describing: answer.postsolveViolation))")
            #expect(answer.dual == [caught ? cost : -cost], "\(cost): \(String(describing: answer.dual))")
        }
    }

    /// A dual ray is never turned: an infeasible model whose certificate leans on a singleton
    /// row presolve removed, the hook on each of its steps.
    @Test func theCertificateOfAnInfeasibleModelIsNotTurned() async throws {
        let lp = dense(
            c: [1, 1], rows: [[1, -1], [-1, 2], [1, 0]], rl: [1, 1, -noBound], ru: [noBound, noBound, 2], xl: [0, 0], xu: [10, 10])
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced && pre.stepCount >= 1, "\(pre.outcome)")
        let clean = try await Simplex(.dual).solve(lp)
        #expect(clean.status == .infeasible && (clean.dualRay?[2] ?? 0) != 0, "\(String(describing: clean.dualRay))")
        for k in 0..<pre.stepCount {
            var strategy = Simplex(.dual)
            strategy.presolveOptions.postsolveFault = .flipDual(step: k)
            let answer = try await strategy.solve(lp)
            #expect(answer.status == .infeasible && answer.dualRay == clean.dualRay && answer.defenses.isEmpty, "step \(k)")
        }
    }

    /// Not step 5's lines (step 3 measures nothing there, and says so): a problem that comes
    /// with scale factors of its own goes through presolve and postsolve unmeasured, so the
    /// turned dual is returned as it is. Shown with factors of 1.
    @Test func aProblemWithItsOwnScaleFactorsIsNotMeasured() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 2)]), c: [1], xl: [0], xu: [10], rl: [4],
            ru: [noBound], scaling: Scaling(rows: [1], columns: [1]))
        guard let k = steps(of: Presolve.run(lp)).firstIndex(where: { kind($0) == "singletonRow" }) else {
            Issue.record("no singleton row")
            return
        }
        var strategy = Simplex(.dual)
        strategy.presolveOptions.postsolveFault = .flipDual(step: k)
        let answer = try await strategy.solve(lp)
        #expect(answer.status == .optimal && answer.postsolveChecks == 0 && answer.dual == [-0.5], "\(String(describing: answer.dual))")
    }

    /// The basis expansion is not touched, an index no step has turns nothing, a solve without
    /// presolve has no fault, a run told to stop returns nothing.
    @Test func whatTheHookLeavesAlone() async throws {
        for member in PresolveRoundTripTests.plantedFamily(count: 5).members {
            let lp = member.planted.lp
            let pre = Presolve.run(lp, tolerances: .default, mode: .full)
            guard pre.unboundedColumn == nil else { continue }
            let reduced = try await Simplex(.dual, presolve: false).solve(pre.reduced)
            let y = try await reducedDuals(pre, lp.sense)
            let basis = pre.expandBasis(reduced.basis, duals: y, primal: reduced.primal ?? [])
            for k in [-1, pre.stepCount, 1_000_000] {
                var faulty = pre
                faulty.postsolveFault = .flipDual(step: k)
                #expect(faulty.expandDual(y) == pre.expandDual(y), "step \(k)")
            }
            for k in 0..<pre.stepCount {
                var faulty = pre
                faulty.postsolveFault = .flipDual(step: k)
                #expect(faulty.expandBasis(reduced.basis, duals: y, primal: reduced.primal ?? []) == basis, "step \(k)")
            }
            var off = Simplex(.dual, presolve: false)
            off.presolveOptions.postsolveFault = .flipDual(step: 1)
            let answer = try await off.solve(lp)
            #expect(answer.status == .optimal && answer.postsolveChecks == 0 && answer.defenses.isEmpty)
            var asked = Presolve.Options()
            asked.postsolveFault = .flipDual(step: 1)
            #expect(Presolve.run(lp, options: asked, stop: { true }) == nil)
        }
    }

    /// The hook in a solve that starts from a basis and in one that starts as a node.
    @Test func aWarmStartedSolveIsRepairedToo() async throws {
        let lp = dense(c: [1, 1], rows: [[2, 0], [1, 1]], rl: [4, 3], ru: [noBound, noBound], xl: [0, 0], xu: [10, 10])
        let clean = try await Simplex(.dual).solve(lp)
        for start in [WarmStart.basis(clean.basis), .incremental(parent: clean.basis, changes: [])] {
            var context = SolveContext()
            context.warmStart = start
            var turned = 0
            for k in 0..<Presolve.run(lp).stepCount {
                var strategy = Simplex(.dual)
                strategy.presolveOptions.postsolveFault = .flipDual(step: k)
                let answer = try await strategy.solve(lp, context: context)
                #expect(answer.status == .optimal && answer.objectiveValue == clean.objectiveValue, "step \(k)")
                #expect(Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) == nil, "step \(k)")
                turned += answer.postsolveRepairs
            }
            print("REVIEW DEF-01.5: warm start, \(turned) repaired")
            #expect(turned >= 1)
        }
    }
}
