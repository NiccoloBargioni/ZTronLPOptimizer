"""test-edits-3.py <package root> check|write : the finding test of the review of PRE-16.2 whose
problem was built on a singleton row that crossed its column's bounds (the collapse). Since
2026-12-14 the column stays inside its bounds and the promise holds: the test says so."""
import pathlib, sys
root = pathlib.Path(sys.argv[1]); mode = sys.argv[2]
def edit(rel, pairs):
    p = root / rel; s = p.read_text(); bad = 0
    for old, new in pairs:
        n = s.count(old)
        if n != 1:
            print(f"{rel}: expected 1, found {n}: {old[:90]!r}"); bad += 1; continue
        s = s.replace(old, new)
    if bad: sys.exit(1)
    if mode == "write": p.write_text(s)
    print(f"{rel}: {len(pairs)} edits {'written' if mode == 'write' else 'checked'}")

edit("Tests/ZTronLPCoreTests/ReviewPRE16Step2FindingTests.swift", [
 ("    /// Direction 2: P6's row holds the removed column k only. P6 takes x_f in pass 1\n"
  "    /// (1e-4·x_f + x_k = 1, x_k in [0, 1], x_f in [0, 1e4]: implied). In pass 2 the\n"
  "    /// singleton row x_k ≥ 1 + 1e-8 (left by P4 fixing x_h) crosses x_k's bounds by noise,\n"
  "    /// they collapse to 1 + 5e-9, outside the box P6 read, and k merges into j. The postsolve\n"
  "    /// then gives x_f = (1 − x_k)/1e-4 = −5e-5, outside its bound 0 by 500 times τ = 1e-7.\n"
  "    /// The walk leaves k out of the row's sum and calls the promise kept.\n"
  "    @Test func aPromiseOverTheRemovedColumnIsNotCalledKept() {\n",
  "    /// Direction 2: P6's row holds the removed column k only. P6 takes x_f in pass 1\n"
  "    /// (1e-4·x_f + x_k = 1, x_k in [0, 1], x_f in [0, 1e4]: implied). As the finding was\n"
  "    /// met (this test was then named `aPromiseOverTheRemovedColumnIsNotCalledKept`, and\n"
  "    /// red): in pass 2 the singleton row x_k ≥ 1 + 1e-8 (left by P4 fixing x_h) crossed\n"
  "    /// x_k's bounds by noise, they collapsed to 1 + 5e-9, outside the box P6 read, and k\n"
  "    /// merged into j; the postsolve then gave x_f = (1 − x_k)/1e-4 = −5e-5, outside its\n"
  "    /// bound 0 by 500 times τ = 1e-7, and the walk left k out of the row's sum and called\n"
  "    /// the promise kept.\n"
  "    ///\n"
  "    /// Since 2026-12-14 a singleton row that asks its column for a value outside the\n"
  "    /// column's bounds fixes it at the end of the bounds (`singletonRows()`,\n"
  "    /// `CrossedBoundsRuleTests`): x_k is at 1, inside the box P6 read, x_f comes back at 0,\n"
  "    /// and the promise holds. The problem on which the walk's answer was wrong is gone; the\n"
  "    /// walk itself reads a merge step since the repair of step PRE-16.6.\n"
  "    @Test func aPromiseOverTheRemovedColumnHoldsSinceTheColumnStaysInsideItsBounds() {\n"),
 ("        // The value the postsolve gives x_f from its row, with x_k at its final (collapsed) bound.\n"
  "        let xk = workspace.xl[1]\n"
  "        let xf = (1 - xk) / 1e-4\n"
  "        #expect(xf < -1e-7, \"x_k \\(xk), x_f \\(xf)\")\n"
  "        #expect(!workspace.impliedFreePromisesHold(), \"x_k \\(xk) left the box P6 read; x_f comes back at \\(xf)\")\n",
  "        // The value the postsolve gives x_f from its row, with x_k at its final bound.\n"
  "        let xk = workspace.xl[1]\n"
  "        let xf = (1 - xk) / 1e-4\n"
  "        #expect(xk == 1 && workspace.xu[1] == 1 && xf == 0, \"x_k \\(xk), x_f \\(xf)\")\n"
  "        #expect(workspace.impliedFreePromisesHold(), \"x_k \\(xk) is inside the box P6 read; x_f comes back at \\(xf)\")\n"
  "        let pre = Presolve.run(problem, options: options)\n"
  "        #expect(pre.outcome == .solved, \"\\(pre.outcome)\")\n"
  "        if pre.outcome == .solved {\n"
  "            let violation = problem.maxViolation(at: pre.expandPrimal([]))\n"
  "            #expect(violation.bounds == 0 && violation.rows <= 1.0000001e-8, \"\\(violation)\")\n"
  "        }\n"),
])
