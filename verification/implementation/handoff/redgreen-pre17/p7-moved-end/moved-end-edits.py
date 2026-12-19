#!/usr/bin/env python3
"""Rule P7: a moved end keeps the rounding number of the removed row's own end.

usage: moved-end-edits.py <package root> check|write [engine-test|rule]

  engine-test  the model and the test added to DuplicateRowsCrossedEndsEngineTests.swift
               (applied first, to see the test red on the rule as it was)
  rule         the rule, and the tests that call or pin what is changed
Every old text must be found exactly `count` times, or nothing is written.
"""
import re, sys
from pathlib import Path

RULE = "Sources/ZTronLPCore/Model/PresolveRules+DuplicateRows.swift"
ENGINE = "Tests/ZTronLPBranchAndBoundTests/DuplicateRowsCrossedEndsEngineTests.swift"

engine_test = [
    (ENGINE,
     '''    static let all = [gapUnderAFarEnd, ratio1000, ratio1000Swapped, equalScaleBeyond, equalScaleWithin, chain, softEnd]
''',
     '''    /// Two equalities a gap of 9e-8 apart: rule P7 moves the second row's end onto the
    /// first's. HiGHS with its presolve answers x = 1, y = 0.
    static let movedEnd = Model(
        name: "x+y = 1, x+y = 1+9e-8", rows: [[1, 1], [1, 1]], rl: [1, 1 + 9e-8], ru: [1, 1 + 9e-8], c: [1, 1],
        xl: [0, 0], xu: [inf, inf], answer: "optimal")

    static let all = [gapUnderAFarEnd, ratio1000, ratio1000Swapped, equalScaleBeyond, equalScaleWithin, chain, softEnd, movedEnd]
''', 1),
    (ENGINE,
     '''    /// The branch and bound on the model with an integer column beside it.
''',
     '''    /// `x + y = 1` with `x + y = 1 + 9e-8`: every solve's point is within the feasibility
    /// tolerance of both rows. (With rule P7 among the default rules and the amount of a
    /// move written into the end's rounding number, the three solves with presolve came
    /// back at x + y = 1 − 9e-8, the second row missed by 1.8e-7:
    /// `DuplicateRowsMovedEndTests` in the Core tests.)
    @Test func aMovedEndComesBackWithinTheToleranceOfBothRows() async throws {
        let lp = Models.lp(Models.movedEnd, integer: false)
        for answer in try await Models.linearAnswers(Models.movedEnd) {
            #expect(answer.status == "optimal", "\\(answer.solve): \\(answer.status)")
            guard let point = answer.point else { continue }
            #expect(lp.maxViolation(at: point).rows <= 1e-7, "\\(answer.solve): \\(point)")
        }
    }

    /// The branch and bound on the model with an integer column beside it.
''', 1),
]

rule = [
    (RULE,
     '''    /// - `record`, the removed row's own rounding number of that bound, over `|ratio|`;
    /// - `moved`, what the end was moved by onto the kept row's end where the ends crossed.
    ///
    /// Each part that is not 0 and each sum is rounded up, so the result is not below the
    /// sum of the three. 0 where all three are (λ = 2 and exact bounds add nothing); `+∞`
''',
     '''    /// - `record`, the removed row's own rounding number of that bound, over `|ratio|`.
    ///
    /// Each part that is not 0 and each sum is rounded up, so the result is not below the
    /// sum of the two. 0 where both are (λ = 2 and exact bounds add nothing); `+∞`
''', 1),
    (RULE,
     '''    /// whose remainder the fused product may round by more than the amount added.
    static func mergedEndRounding(bound: Double, ratio: Double, record: Double, moved: Double) -> Double {
''',
     '''    /// whose remainder the fused product may round by more than the amount added.
    ///
    /// An end that was moved onto the kept row's end where the ends crossed gets this
    /// number too, and the amount of the move is not added to it: the moved end lies
    /// outside the removed row's own end, so the removed row implies it with the rounding
    /// of its own end (`moved_lower_end_is_implied`, `moved_upper_end_is_implied` in
    /// `DuplicateRowsMovedEnd.lean`). Until 2026-12-14 the move was added, and a rule that
    /// reads an end outward by its rounding number read it a second gap further out:
    /// `x + y = 1` with `x + y = 1 + 9e-8` came back at 1 − 9e-8, the second row missed
    /// by 1.8e-7 (`the_move_as_a_rounding_number_doubles_the_gap`).
    static func mergedEndRounding(bound: Double, ratio: Double, record: Double) -> Double {
''', 1),
    (RULE,
     '''        add(record / Swift.abs(ratio))
        add(moved)
''',
     '''        add(record / Swift.abs(ratio))
''', 1),
    (RULE, ''', moved: 0)''', ''')''', 2),
    (RULE, ''', moved: gap)''', ''')''', 2),
    (RULE,
     '''            // 4. The merge.
''',
     '''            // 4. The merge. An end that was moved keeps the rounding number of the removed
            // row's own end, as one that was not: the move took it outward.
''', 1),
    (RULE,
     '''    ///      (`moved_lower_pos` and its three siblings). The wide tolerance of a verdict
''',
     '''    ///      (`moved_lower_pos` and its three siblings), and the moved end carries the
    ///      rounding number of the removed row's own end, not the gap
    ///      (`mergedEndRounding`). The wide tolerance of a verdict
''', 1),
    ("Tests/ZTronLPCoreTests/PRE14FindingTests.swift",
     '''PresolveWorkspace.mergedEndRounding(bound: bound, ratio: ratio, record: 0, moved: 0)''',
     '''PresolveWorkspace.mergedEndRounding(bound: bound, ratio: ratio, record: 0)''', 1),
    ("Tests/ZTronLPCoreTests/DuplicateRowsMovedEndTests.swift",
     '''PresolveWorkspace.mergedEndRounding(bound: tripled, ratio: 3, record: 0, moved: 0)''',
     '''PresolveWorkspace.mergedEndRounding(bound: tripled, ratio: 3, record: 0)''', 1),
    ("Tests/ZTronLPCoreTests/PresolveTests.swift",
     '''            // What was moved, 2⁻⁵⁶, and the rounding of the quotient, a third of that
            // (fl(0.3)/3 lies 2⁻⁵⁶/3 below the double it rounds to), each rounded up.
            #expect(
                workspace.rlRounding[0] >= 0x1p-56 && workspace.rlRounding[0] <= 0x1p-55 && workspace.ruRounding[0] == 0,
''',
     '''            // The rounding of the quotient, a third of 2⁻⁵⁶ (fl(0.3)/3 lies 2⁻⁵⁶/3 below the
            // double it rounds to), rounded up. What was moved, 2⁻⁵⁶, is not added: the moved
            // end lies outside the removed row's own (`DuplicateRowsMovedEndTests`; until
            // 2026-12-14 it was added, and this line asked for a number of at least 2⁻⁵⁶).
            #expect(
                workspace.rlRounding[0] > 0 && workspace.rlRounding[0] < 0x1p-56 && workspace.ruRounding[0] == 0,
''', 1),
]

def main():
    if len(sys.argv) < 3 or sys.argv[2] not in ("check", "write"):
        sys.exit(__doc__)
    root, mode = Path(sys.argv[1]), sys.argv[2]
    which = sys.argv[3] if len(sys.argv) > 3 else "rule"
    edits = {"engine-test": engine_test, "rule": rule}[which]
    texts = {}
    for path, old, new, count in edits:
        text = texts.get(path) or (root / path).read_text()
        found = text.count(old)
        if found != count:
            sys.exit(f"{path}: found {found} times, expected {count}:\n{old[:160]}")
        texts[path] = text.replace(old, new)
    if mode == "write":
        for path, text in texts.items():
            (root / path).write_text(text)
    print(f"{which}: {len(edits)} edits in {len(texts)} files, {'written' if mode == 'write' else 'every text found, nothing written'}")

main()
