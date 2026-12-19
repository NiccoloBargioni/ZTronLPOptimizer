#!/usr/bin/env python3 -I
"""The two tests of `CrossedBoundsRuleTests` that pinned the reading built on 2026-12-14
(a row against a bound judged in the row's units at the end of the bounds), brought up to
date with the reading of HiGHS for a column that is not fixed.

Usage: python3 -I test-edits-4.py <package root> check|write
"""
import os
import sys

ROOT, MODE = sys.argv[1], sys.argv[2]
assert MODE in ("check", "write")
EDITS = []


def edit(path, old, new):
    EDITS.append((path, old, new))


T = "Tests/ZTronLPCoreTests/CrossedBoundsRuleTests.swift"

edit(T, '''// as an absolute number, leaves no value (`CompiledLP.boundsCross`); and a row with one
// column that asks for a value outside the column's bounds is judged in its own units,
// with the column at the end of its bounds nearest to the row (`singletonRows()`), by the
// check of a row with no column left.
''', '''// as an absolute number, leaves no value (`CompiledLP.boundsCross`); and a row with one
// column that asks for a value outside the column's bounds is judged, where the column is
// fixed, in its own units with the column at its value, by the check of a row with no
// column left (`singletonRows()`), and, where the column is not fixed, in the column's
// units (the same pick, made later the same day: `RowAgainstABoundTests`).
''')

edit(T, '''    /// A row against a bound of the model: `0.7·z ≥ 7e8` with z ≤ 1e9 asks for
    /// z ≥ 1e9 + 1.19e-7, one unit in the last place above the bound. HiGHS: "optimal".
    /// The column is fixed at its bound, where the row holds.
''', '''    /// A row against a bound of the model: `0.7·z ≥ 7e8` with z ≤ 1e9 asks for
    /// z ≥ 1e9 + 1.19e-7, one unit in the last place above the bound. HiGHS: "optimal".
    /// The column is fixed at its bound, where the row holds: the gap is more than the
    /// tolerance and within the rounding floor (`RowAgainstABoundTests`).
''')

edit(T, '''    /// A column fixed at the end of its bounds by a row that asked for more: the working
    /// bounds do not cross, the row is removed with the bound it tightened, and where the
    /// rows stay (mode `.boundsOnly`) a second pass over the same row changes nothing.
    @Test func theColumnIsFixedInsideItsBounds() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [1, Self.inf], rl: [1 + 5e-8, 0], ru: [Self.inf, Self.inf])
        var full = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: .all))
        let fullReason = full.singletonRows()
        #expect(fullReason == nil && full.xl[0] == 1 && full.xu[0] == 1 && !full.rowActive[0])
        var kept = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly, options: .init(rules: .all))
        let keptReason = kept.singletonRows()
        #expect(keptReason == nil && kept.xl[0] == 1 && kept.xu[0] == 1 && kept.rowActive[0])
        kept.changed = false
        let again = kept.singletonRows()
        #expect(again == nil && kept.xl[0] == 1 && kept.xu[0] == 1 && !kept.changed)
''', '''    /// A column that is not fixed and a row that asked for 5e-8 more than its bound: the
    /// column takes the row's value, the working bounds do not cross, the row is removed
    /// with the bound it made, and where the rows stay (mode `.boundsOnly`) a second pass
    /// over the same row changes nothing. (Until the reading of HiGHS for such a row, of
    /// 2026-12-14, the column was fixed at its own bound, 1, and the test was named
    /// `theColumnIsFixedInsideItsBounds`.)
    @Test func aColumnThatIsNotFixedTakesTheRowsValue() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [1, Self.inf], rl: [1 + 5e-8, 0], ru: [Self.inf, Self.inf])
        let value = 1 + 5e-8
        var full = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: .all))
        let fullReason = full.singletonRows()
        #expect(fullReason == nil && full.xl[0] == value && full.xu[0] == value && !full.rowActive[0])
        var kept = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly, options: .init(rules: .all))
        let keptReason = kept.singletonRows()
        #expect(keptReason == nil && kept.xl[0] == value && kept.xu[0] == value && kept.rowActive[0])
        kept.changed = false
        let again = kept.singletonRows()
        #expect(again == nil && kept.xl[0] == value && kept.xu[0] == value && !kept.changed)
''')

edit(T, '''        // (2) A row against a bound of the model, with a large coefficient: `1e6·z ≥ 1e6 + 0.05`
        // with z ≤ 1. The row asks for z ≥ 1 + 5e-8. HiGHS: "optimal" (the bound missed by
        // 5e-8, within its tolerance). Here the bounds of the model are kept and the row is
        // judged at z = 1, where it is missed by 0.05: "infeasible".
        let against = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1e6), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [1, Self.inf], rl: [1e6 + 0.05, 0], ru: [Self.inf, Self.inf])
        #expect(Self.isInfeasible(Presolve.run(against)))
    }
''', '''        // (2) The same floor for a row against a bound that is not a fixed value:
        // `0.7·z ≥ 7e11` with z ≤ 1e12 asks for one unit in the last place more than the
        // bound and is feasible in intent (z = 1e12). Here: one value, the column at its
        // bound. HiGHS: "infeasible" with its presolve, "unknown" without. And
        // `z ≥ 1e9 + k units` with z ≤ 1e9: one value here for k up to four; HiGHS reads one
        // unit as one value and two or more as infeasible.
        func against(_ coefficient: Double, _ asked: Double, upper: Double) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, coefficient), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
                xl: [0, 0], xu: [upper, Self.inf], rl: [asked, 0], ru: [Self.inf, Self.inf])
        }
        #expect(7e11 / 0.7 > 1e12)
        #expect(Presolve.run(against(0.7, 7e11, upper: 1e12)).outcome == .solved)
        for units in [2.0, 4.0] {
            #expect(Presolve.run(against(1, 1e9 + units * (1e9).ulp, upper: 1e9)).outcome == .solved, "\\(units) units at 1e9")
        }

        // Until the reading of HiGHS for a row against a bound that is not a fixed value
        // (2026-12-14, the owner's word on findings F1 and F2 of the closing review of group
        // PRE-16) a third difference stood here: `1e6·z ≥ 1e6 + 0.05` with z ≤ 1 was
        // "infeasible", judged at z = 1 in the row's units, where HiGHS answers "optimal".
        // It is one value now, z = 1 + 5e-8, as in HiGHS.
        let large = Presolve.run(against(1e6, 1e6 + 0.05, upper: 1))
        #expect(large.outcome == .solved, "\\(large.outcome)")
        if large.outcome == .solved { #expect(large.expandPrimal([])[0] == (1e6 + 0.05) / 1e6) }
    }
''')

# The three finding files of the closing review of group PRE-16: which of their tests pass
# since this reading (F1's first test, F2, and the presolve's own test of the same model).
edit("Tests/ZTronLPInteriorPointTests/ReviewPRE16GroupInteriorPointFindingTests.swift", """// and both simplex methods answer "optimal". Findings as tests that fail on the code as it
// stands. Target: ZTronLPInteriorPointTests. Nothing is repaired.
""", """// and both simplex methods answer "optimal". Findings as tests that fail on the code as it
// stands. Target: ZTronLPInteriorPointTests. Nothing is repaired.
//
// Later the same day, on the owner's word ("Yes, make the same pick as HiGHS there too"), a
// row against a bound that is not a fixed value is read as HiGHS reads it, in the column's
// units: the first test below passes since (F1, its first half). The other two are open.
""")
edit("Tests/ZTronLPBranchAndBoundTests/ReviewPRE16GroupBranchAndBoundFindingTests.swift", """// model infeasible"), whatever the root problem answers. A finding as a test that fails on
// the code as it stands. Target: ZTronLPBranchAndBoundTests. Nothing is repaired.
""", """// model infeasible"), whatever the root problem answers. A finding as a test that fails on
// the code as it stands. Target: ZTronLPBranchAndBoundTests. Nothing is repaired.
//
// Later the same day, on the owner's word ("Yes, make the same pick as HiGHS there too"), a
// row against a bound that is not a fixed value is read as HiGHS reads it, in the column's
// units: the root presolve no longer calls this model infeasible, and the test passes
// since (F2). That the branch and bound takes its root presolve's word is as it was.
""")
edit("Tests/ZTronLPCoreTests/ReviewPRE16GroupCrossedBoundsFindingTests.swift", """// (`PresolveWorkspace.singletonRows()`, `singletonRowHolds`). Findings as tests that fail on
// the code as it stands. Target: ZTronLPCoreTests. Nothing is repaired.
""", """// (`PresolveWorkspace.singletonRows()`, `singletonRowHolds`). Findings as tests that fail on
// the code as it stands. Target: ZTronLPCoreTests. Nothing is repaired.
//
// Later the same day, on the owner's word ("Yes, make the same pick as HiGHS there too"), a
// row against a bound that is not a fixed value is read as HiGHS reads it, in the column's
// units: the second test below passes since. The first (F3, the order of two rows on one
// column, which HiGHS's presolve answers the same two ways) is open.
""")

status = 0
texts = {}
for path, old, new in EDITS:
    full = os.path.join(ROOT, path)
    text = texts.get(full)
    if text is None:
        with open(full) as f:
            text = f.read()
    count = text.count(old)
    print(f"{'ok ' if count == 1 else 'BAD'} {count} match(es): {path}: {old.strip().splitlines()[0][:70]}")
    if count != 1:
        status = 1
        continue
    texts[full] = text.replace(old, new)
if status:
    sys.exit("an anchor was not found once: nothing written")
if MODE == "write":
    for full, text in texts.items():
        with open(full, "w") as f:
            f.write(text)
    print(f"written: {len(texts)} file(s), {len(EDITS)} edit(s)")
else:
    print(f"check only: {len(EDITS)} edit(s) in {len(texts)} file(s), nothing written")
