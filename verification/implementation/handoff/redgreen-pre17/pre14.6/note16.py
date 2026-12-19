#!/usr/bin/env python3
"""Step PRE-14.6: the note `PRE16NoteTests.thePointOutsideItsBoundsByRuleSet` measured the
point of the default rules. With rule P7 among them the point is another one, within the
same tolerance: both measurements are kept. Edited by the session.
usage: note16.py <package root> check|write"""
import sys
from pathlib import Path
edits = [
    ("Tests/ZTronLPCoreTests/PRE16NoteTests.swift",
     '''    /// (`ReviewPRE16Step2FindingTests`) is red again.
    @Test func thePointOutsideItsBoundsByRuleSet() {
''',
     '''    /// (`ReviewPRE16Step2FindingTests`) is red again.
    ///
    /// Since step PRE-14.6 (2026-12-14, rule P7 among the default rules): once the slack x2
    /// has left its row and x3 is fixed, `x1 ≤ 1` and `x1 ≥ 1 + 1e-8` are two rows of one
    /// column, multiples of one another, in the pass that made them; rule P7, at the end
    /// of that pass, takes them before the singleton-row rule of the next pass does, and
    /// keeps the first row's end. With the default rules, with and without P8, the answer
    /// is "solved" at x = (0, 1, 0, 0): no bound is missed, and the last row by 1e-8. The
    /// point above is what the default rules without P7 still answer.
    @Test func thePointOutsideItsBoundsByRuleSet() {
''', 1),
    ("Tests/ZTronLPCoreTests/PRE16NoteTests.swift",
     '''        let defaults = Presolve.Options.Rules.all
        for rules in [defaults.subtracting([.duplicateColumns]), defaults.union([.duplicateColumns])] {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            #expect(pre.outcome == .solved, "rules \\(rules.rawValue): \\(pre.outcome)")
            guard pre.outcome == .solved else { continue }
            let x = pre.expandPrimal([])
            let violation = lp.maxViolation(at: x)
            #expect(x[1] == 1 + 1e-8 && x[2] == 0, "rules \\(rules.rawValue): \\(x)")
            #expect(violation.bounds <= 1.0000001e-8 && violation.rows <= 1.0000001e-8, "rules \\(rules.rawValue): \\(violation)")
        }
''',
     '''        // The default rules as they were before rule P7 joined them (PRE-14.6).
        let defaults = Presolve.Options.Rules.all.subtracting([.duplicateRows])
        for rules in [defaults.subtracting([.duplicateColumns]), defaults.union([.duplicateColumns])] {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            #expect(pre.outcome == .solved, "rules \\(rules.rawValue): \\(pre.outcome)")
            guard pre.outcome == .solved else { continue }
            let x = pre.expandPrimal([])
            let violation = lp.maxViolation(at: x)
            #expect(x[1] == 1 + 1e-8 && x[2] == 0, "rules \\(rules.rawValue): \\(x)")
            #expect(violation.bounds <= 1.0000001e-8 && violation.rows <= 1.0000001e-8, "rules \\(rules.rawValue): \\(violation)")
        }
        // The default rules since PRE-14.6, with and without P8.
        let withDuplicateRows = Presolve.Options.Rules.all
        #expect(withDuplicateRows.contains(.duplicateRows))
        for rules in [withDuplicateRows.subtracting([.duplicateColumns]), withDuplicateRows] {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            #expect(pre.outcome == .solved, "rules \\(rules.rawValue): \\(pre.outcome)")
            guard pre.outcome == .solved else { continue }
            let x = pre.expandPrimal([])
            let violation = lp.maxViolation(at: x)
            #expect(x == [0, 1, 0, 0], "rules \\(rules.rawValue): \\(x)")
            #expect(violation.bounds == 0 && violation.rows <= 1.0000001e-8, "rules \\(rules.rawValue): \\(violation)")
        }
''', 1),
]
root, mode = Path(sys.argv[1]), sys.argv[2]
texts = {}
for path, old, new, count in edits:
    text = texts.get(path) or (root / path).read_text()
    if text.count(old) != count: sys.exit(f"{path}: found {text.count(old)} times, expected {count}:\n{old[:120]}")
    texts[path] = text.replace(old, new)
if mode == "write":
    for path, text in texts.items(): (root / path).write_text(text)
print(f"{len(edits)} edits in {len(texts)} files, {mode}")
