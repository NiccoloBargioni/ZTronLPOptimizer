#!/usr/bin/env python3 -I
"""Four older tests that pinned "the column stays at its bound" (the reading built earlier
on 2026-12-14), brought up to date with the reading of HiGHS for a column that is not fixed:
the column takes the row's value, and a second row of the column sees that value.
Found by the whole suite on the scratch copy (`whole-suite-scratch-row-against-a-bound.*`);
what HiGHS answers on their models: `highs/between/run-neighbours.py`.

Each edit replaces one block, from a first line through a last line, both found once.
Usage: python3 -I test-edits-5.py <package root> check|write
"""
import os
import sys

ROOT, MODE = sys.argv[1], sys.argv[2]
assert MODE in ("check", "write")
EDITS = []


def block(path, first, last, new):
    EDITS.append((path, first, last, new))


P = "Tests/ZTronLPCoreTests/PresolveTests.swift"

block(P, "    /// 1 + eps/2. Since 2026-12-14 the row is judged with x1 at its bound 1\n",
      "    /// fixed at 1, inside its bounds, where it is not.\n",
      '''    /// 1 + eps/2. Since 2026-12-14 the gap is read in x1's units (`singletonRows()`,
    /// `RowAgainstABoundTests`; the reading of HiGHS): beyond the tolerance the run ends
    /// there (1e-7 is beyond it, by the rounding of `1 + 1e-7`); within it x1 takes the
    /// row's value 1 + eps, the equation then asks x0 for −r·eps, below its bound 0 by more
    /// than the tolerance, and the run ends there. HiGHS 1.16.1 answers "infeasible" on the
    /// model for eps from 1e-9 to 2e-7, with and without its presolve. (For some hours of
    /// 2026-12-14 x1 stayed at its bound 1 where eps was within the tolerance, and the
    /// answer was "solved".)
''')

block(P, "    /// the collapse (x0 + x3 = 0.95). Since 2026-12-14 the row `x1 ≥ 1 + eps` is judged with\n",
      "    /// does.\n",
      '''    /// the collapse (x0 + x3 = 0.95). Since 2026-12-14 the gap of the row `x1 ≥ 1 + eps` is
    /// read in x1's units (the reading of HiGHS): within the tolerance x1 takes the row's
    /// value 1 + eps, outside what P6 read, the promise does not hold, and the first run is
    /// withdrawn, as before that day.
''')

block(P, "    /// (b) The check itself, on a workspace after its passes with the default rules. On the\n",
      "        #expect(pre.statistics.fired(.freeColumnSingletons) == 1 && !pre.columnOrigin.contains(0))\n    }\n",
      '''    /// (b) The check itself, on a workspace after its passes with the default rules. With
    /// eps beyond the tolerance (1e-7) the passes end with a halt on both models, before
    /// any promise is asked. With eps within it (5e-8, 1e-8) x1 takes the row's value
    /// 1 + eps, and the equation then asks x0 for a value below its bound 0 by r·eps, more
    /// than the tolerance. On the first model that is a halt in the same passes. On the
    /// second P6 has taken x0 a pass before x1 moves: the passes end without a halt, x1 is
    /// outside what P6 read and the check answers false; the run is made again and ends
    /// "infeasible". HiGHS 1.16.1 answers "infeasible" on each of them, with and without
    /// its presolve; so do all seven solves here (`RowAgainstABoundEngineTests`). (For
    /// some hours of 2026-12-14 x1 stayed at its bound 1 with eps within the tolerance,
    /// the promise held and the answer was "solved".) The answer false is also tested on a
    /// model that stays feasible (`aRowWithinTheToleranceOfItsBoundWithdrawsTheFirstRun`,
    /// below) and where a merge of P8 moves the row-mate (`PRE16FindingTests`,
    /// `ReviewPRE16Step2FindingTests`). And the check answers true where the bounds of the
    /// row-mate shrink after the column was taken and stay inside what was read: the
    /// column stays removed and the firing of P6 is in the result.
    @Test func thePromiseOfAnImpliedFreeColumnIsAskedOverTheFinalBounds() throws {
        for eps in [1e-7, 5e-8, 1e-8] {
            let (same, later) = (Self.crossedInTheSamePass(eps: eps), Self.crossedInALaterPass(eps: eps))
            let sameHalted = Self.freeRun(same, options: Presolve.Options()) == nil
            #expect(sameHalted, "eps \\(eps)")
            if let run = Self.freeRun(later, options: Presolve.Options()) {
                #expect(eps < 1e-7, "eps \\(eps)")
                #expect(Self.freeSteps(run.steps).map { $0[0] } == [0] && !run.workspace.impliedFreePromisesHold(), "eps \\(eps)")
            } else {
                #expect(eps == 1e-7, "eps \\(eps)")
            }
            #expect(Self.isInfeasible(Presolve.run(same)) && Self.isInfeasible(Presolve.run(later)), "eps \\(eps)")
        }
        let (_, steps, workspace) = try #require(Self.freeRun(Self.shrunkAfterwards(), options: Presolve.Options()))
        #expect(Self.freeSteps(steps) == [[0, 0, 1, 1, 4]])
        #expect(workspace.xl[1] == 1 && workspace.xu[1] == 4)
        #expect(workspace.impliedFreePromisesHold())
        let pre = Presolve.run(Self.shrunkAfterwards())
        #expect(pre.statistics.fired(.freeColumnSingletons) == 1 && !pre.columnOrigin.contains(0))
    }
''')

block(P, "    /// (c) The model on which the first run was withdrawn until 2026-12-14 (then named\n",
      "        #expect(lp.objective(at: full) == 2e6 + 0.5, \"\\(full)\")\n    }\n",
      '''    /// (c) The model on which the first run is withdrawn. With eps = 1e-7, as it was met,
    /// the row `x1 ≥ 1 + eps` asks x1 for the stored numbers' 1.0000000028e-7 more than its
    /// bound, beyond the tolerance: "infeasible". With eps = 5e-8 the gap is within the
    /// tolerance and x1 takes the row's value (the reading of HiGHS for a column that is
    /// not fixed, 2026-12-14): x1 is outside what P6 read, the promise of x0 does not hold,
    /// the first run is withdrawn, and the second keeps x0. One row and two columns are
    /// left, `x0 + x3 = r + 1 − r·x1`, about 0.95. The point with x0 = 0 comes back with
    /// x1 above its bound by eps and every row held to rounding; it is the point HiGHS
    /// 1.16.1 returns, with and without its presolve (x3 = 0.95). (For some hours of
    /// 2026-12-14 x1 stayed at its bound 1, no run was withdrawn, and the point was x3 = 1
    /// with row 1 missed by eps; this test was then named
    /// `aRowThatAsksForMoreThanItsBoundNoLongerWithdrawsTheFirstRun`.)
    @Test func aRowWithinTheToleranceOfItsBoundWithdrawsTheFirstRun() throws {
        #expect((6 + 1e-7) - 6 > 1e-7)
        #expect(Self.isInfeasible(Presolve.run(Self.withdrawnAndFeasible())))

        let lp = Self.withdrawnAndFeasible(eps: 5e-8)
        let asked = (6 + 5e-8) - 5
        #expect(asked - 1 > 0 && asked - 1 <= 5e-8)
        let (_, steps, first) = try #require(Self.freeRun(lp, options: Presolve.Options()))
        #expect(Self.freeSteps(steps).map { $0[0] } == [0] && !first.impliedFreePromisesHold())
        #expect(first.xl[1] == asked && first.xu[1] == asked)

        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced, "\\(pre.outcome)")
        #expect(pre.statistics.fired(.freeColumnSingletons) == 0 && pre.columnOrigin == [0, 3], "\\(pre.columnOrigin)")
        #expect(pre.reduced.m == 1 && pre.reduced.rl == pre.reduced.ru, "\\(pre.reduced.rl) \\(pre.reduced.ru)")
        guard pre.outcome == .reduced, pre.columnOrigin == [0, 3], pre.reduced.m == 1 else { return }
        let full = pre.expandPrimal([0, pre.reduced.rl[0]])
        let violation = lp.maxViolation(at: full)
        #expect(violation.bounds > 0 && violation.bounds <= 5e-8 && violation.rows <= 1e-9, "\\(full): \\(violation)")
        #expect(full[1] == asked && full[2] == 5 && Swift.abs(full[3] - 0.95) <= 1e-9, "\\(full)")
    }
''')

N = "Tests/ZTronLPCoreTests/PRE16NoteTests.swift"

block(N, "    /// Since 2026-12-14 (the rule on a row that asks its column for a value outside the\n",
      "            #expect(violation.bounds == 0 && violation.rows <= 1.0000001e-8, \"rules \\(rules.rawValue): \\(violation)\")\n        }\n    }\n",
      '''    /// For some hours of 2026-12-14 the row `x1 − x3 ≥ 1 + 1e-8` was judged with x1 at its
    /// bound 1: x1 did not leave its bounds, x_f = 0, and every one of the four rule sets
    /// answered "solved". Since the reading of HiGHS for a column that is not fixed (later
    /// that day, `RowAgainstABoundTests`) x1 takes the row's value 1 + 1e-8, outside the
    /// box P6 read. With the rules of the review, with and without P8, the promise is
    /// called broken (the walk reads a merge step since step PRE-16.6), the run is made
    /// again, and the bounds of f cross by 1e-4: "infeasible". With the default rules, with
    /// and without P8, the answer is "solved": x1 = 1 + 1e-8, a bound and a row missed by
    /// 1e-8 and no more. HiGHS 1.16.1 on this model: "infeasible" with its presolve
    /// (x_f = −1e-4 after its postsolve), "optimal" without. The finding test
    /// (`ReviewPRE16Step2FindingTests`) is red again.
    @Test func thePointOutsideItsBoundsByRuleSet() {
        let inf = Double.infinity
        let lp = denseLP(
            rows: [[1, 1, 0, 0], [3, 3, 0, 0], [0, 1, 1e-4, 0], [0, 1, 0, -1]],
            rl: [1, -inf, 1, 1 + 1e-8], ru: [inf, 20, 1, inf],
            c: [1, 1, 0, 1], xl: [0, 0, 0, 0], xu: [1, 1, 1e4, inf])
        let reviewed = Presolve.Options.Rules.v01.union([.dominatedColumns, .freeColumnSingletons, .duplicateColumns])
        for rules in [reviewed, reviewed.subtracting([.duplicateColumns])] {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            if case .infeasible = pre.outcome { continue }
            Issue.record("rules \\(rules.rawValue): \\(pre.outcome)")
        }
        let defaults = Presolve.Options.Rules.all
        for rules in [defaults.subtracting([.duplicateColumns]), defaults.union([.duplicateColumns])] {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            #expect(pre.outcome == .solved, "rules \\(rules.rawValue): \\(pre.outcome)")
            guard pre.outcome == .solved else { continue }
            let x = pre.expandPrimal([])
            let violation = lp.maxViolation(at: x)
            #expect(x[1] == 1 + 1e-8 && x[2] == 0, "rules \\(rules.rawValue): \\(x)")
            #expect(violation.bounds <= 1.0000001e-8 && violation.rows <= 1.0000001e-8, "rules \\(rules.rawValue): \\(violation)")
        }
    }
''')

R = "Tests/ZTronLPCoreTests/ReviewPRE16Step2FindingTests.swift"

block(R, "    /// Since 2026-12-14 a singleton row that asks its column for a value outside the\n",
      "            #expect(violation.bounds == 0 && violation.rows <= 1.0000001e-8, \"\\(violation)\")\n        }\n    }\n",
      '''    /// For some hours of 2026-12-14 a singleton row that asked its column for a value
    /// outside the column's bounds fixed it at the end of the bounds: x_k stayed at 1,
    /// inside the box P6 read, x_f came back at 0, and this test (then named
    /// `aPromiseOverTheRemovedColumnHoldsSinceTheColumnStaysInsideItsBounds`) was green.
    ///
    /// Since the reading of HiGHS for a column that is not fixed (later that day,
    /// `RowAgainstABoundTests`) x_k takes the row's value 1 + 1e-8 again, outside the box
    /// P6 read. The walk reads a merge step since step PRE-16.6 and calls the promise
    /// broken, which it is; the run is made again, and it ends "infeasible": the bounds of
    /// x_f cross by 1e-4. The model has a point that misses one row by 1e-8 and nothing
    /// else (x_k = 1, the others 0), and with the default rules the answer is "solved"
    /// (`PRE16NoteTests.thePointOutsideItsBoundsByRuleSet`). HiGHS 1.16.1: "infeasible"
    /// with its presolve, "optimal" without. Open: red on the code as it stands.
    @Test func aBrokenPromiseOverTheRemovedColumnDoesNotMakeTheModelInfeasible() {
        let problem = Self.lp(
            rows: [[1, 1, 0, 0], [3, 3, 0, 0], [0, 1, 1e-4, 0], [0, 1, 0, -1]],
            rl: [1, -Self.inf, 1, 1 + 1e-8], ru: [Self.inf, 20, 1, Self.inf],
            c: [1, 1, 0, 1], xl: [0, 0, 0, 0], xu: [1, 1, 1e4, Self.inf])
        let options = Presolve.Options(
            rules: Presolve.Options.Rules.v01.union([.dominatedColumns, .freeColumnSingletons, .duplicateColumns]))
        var workspace = PresolveWorkspace(problem, tolerances: .default, mode: .full, options: options)
        #expect(workspace.runPasses(stop: { false }) == nil)
        let merged = workspace.steps.contains { if case .mergedColumn = $0 { true } else { false } }
        let taken = workspace.steps.contains { if case .freeColumnSingleton = $0 { true } else { false } }
        #expect(merged && taken, "steps \\(workspace.steps)")
        let pre = Presolve.run(problem, options: options)
        #expect(pre.outcome == .solved, "\\(pre.outcome)")
        if pre.outcome == .solved {
            let violation = problem.maxViolation(at: pre.expandPrimal([]))
            #expect(violation.bounds <= 1.0000001e-8 && violation.rows <= 1.0000001e-8, "\\(violation)")
        }
    }
''')

status = 0
texts = {}
for path, first, last, new in EDITS:
    full = os.path.join(ROOT, path)
    text = texts.get(full)
    if text is None:
        with open(full) as f:
            text = f.read()
    count = text.count(first)
    end = text.find(last, text.find(first)) if count == 1 else -1
    ok = count == 1 and end >= 0
    print(f"{'ok ' if ok else 'BAD'} {count} match(es) of the first line, last line {'found' if end >= 0 else 'not found'}: {path}: {first.strip()[:60]}")
    if not ok:
        status = 1
        continue
    start = text.find(first)
    texts[full] = text[:start] + new + text[end + len(last):]
if status:
    sys.exit("a block was not found: nothing written")
if MODE == "write":
    for full, text in texts.items():
        with open(full, "w") as f:
            f.write(text)
    print(f"written: {len(texts)} file(s), {len(EDITS)} edit(s)")
else:
    print(f"check only: {len(EDITS)} edit(s) in {len(texts)} file(s), nothing written")
