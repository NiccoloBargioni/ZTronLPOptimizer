#!/usr/bin/env python3 -I
"""The one older test that pinned the merge test of a near multiple as it was (E within the
removal tolerance), brought up to date with the rule as repaired (twice E), and the comment
of its neighbour. Usage: python3 -I test-edits.py <package root>"""
import sys
path = sys.argv[1] + "/Tests/ZTronLPCoreTests/PresolveTests.swift"
s = open(path).read()
edits = [
('''    /// rounded multiple (the second residual is 9e-11, 4e5 rounding units). On [0, 2000]²
    /// E = 1.8e-7 is above the removal tolerance 1e-7: both rows stay. On [0, 1000]²
    /// E = 9e-8: the second row is merged into the first.
    @Test func aNearMultipleIsMergedOnlyInsideItsBox() {
        let tau = Tolerances.default.primalFeasibility
        for (side, mergedExpected) in [(2000.0, false), (1000.0, true)] {
''', '''    /// rounded multiple (the second residual is 9e-11, 4e5 rounding units). On [0, 2000]²
    /// E = 1.8e-7 is above the removal tolerance 1e-7: both rows stay. On [0, 1000]²
    /// E = 9e-8: merged until 2026-12-14, and left since, because the merge test asks for
    /// twice E within the tolerance (the ends a near multiple gives are moved out by E, and
    /// a point of the merged row is then within 2·E of the removed one:
    /// `DuplicateRowsCrossedEndsTests`). On [0, 500]² E = 4.5e-8: the second row is merged
    /// into the first.
    @Test func aNearMultipleIsMergedOnlyInsideItsBox() {
        let tau = Tolerances.default.primalFeasibility
        for (side, mergedExpected) in [(2000.0, false), (1000.0, false), (500.0, true)] {
'''),
('''            #expect((residuals.deviation <= tau) == mergedExpected, "side \\(side): E = \\(residuals.deviation)")
''', '''            #expect((2 * residuals.deviation <= tau) == mergedExpected, "side \\(side): E = \\(residuals.deviation)")
'''),
('''    /// and inside tolerance + E/|λ| = 1.0009e-4. The pair is left alone: not merged, not
    /// infeasible. Why: the point (0.9998e-4, 1000) is in the box, misses the kept row by
    /// less than that tolerance and satisfies the removed row (asserted).
''', '''    /// and inside tolerance + E/|λ| = 1.0009e-4. The pair is left alone: not merged, not
    /// infeasible. Why: the point (0.9998e-4, 1000) is in the box, misses the kept row by
    /// less than that tolerance and satisfies the removed row (asserted). Since 2026-12-14
    /// the pair is left by the merge test already (twice E is 1.8e-7, above the removal
    /// tolerance); what the test asserts is unchanged.
'''),
]
for old, new in edits:
    if s.count(old) != 1: sys.exit(f"an old text occurs {s.count(old)} times:\n{old[:160]}")
for old, new in edits: s = s.replace(old, new)
open(path, "w").write(s)
print(len(edits), "edits written to", path)
