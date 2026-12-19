#!/usr/bin/env python3
"""Step PRE-14.6, three tests of the simplex target whose premise was that the default
presolve leaves a pair of duplicate rows alone. Outside the author's filter; found by the
whole-suite rehearsal; edited by the session.

usage: simplex-pins.py <package root> check|write
"""
import sys
from pathlib import Path

edits = [
    ("Tests/ZTronLPSimplexTests/UnboundedObjectiveTests.swift",
     '''        // The same column, plus y + z ≥ 5 and y + z ≤ 4: no point at all. Neither row is one
        // the presolve decides (y + z ranges over [0, 30]), so the reduced problem still holds
        // them, with the record of x beside it: the engine must answer for the rows.
        let lp = Self.improvesForever(extraRows: [[0, 1, 1], [0, 1, 1]], rl: [5, -inf], ru: [inf, 4])
        let pre = Presolve.run(lp, options: Self.withDominatedColumns)
        #expect(pre.unboundedColumn == 0 && pre.outcome == .reduced && pre.rowOrigin == [0, 1, 2])
        #expect(Presolve.run(lp).unboundedColumn == 0)    // PRE-09.6: by default too
''',
     '''        // The same column, plus y + z ≥ 5 and y + z ≤ 4: no point at all. Without rule P7
        // neither row is one the presolve decides (y + z ranges over [0, 30]), so the reduced
        // problem still holds them, with the record of x beside it: the engine must answer
        // for the rows.
        let lp = Self.improvesForever(extraRows: [[0, 1, 1], [0, 1, 1]], rl: [5, -inf], ru: [inf, 4])
        let beforeDuplicateRows = Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateRows))
        let pre = Presolve.run(lp, options: beforeDuplicateRows)
        #expect(pre.unboundedColumn == 0 && pre.outcome == .reduced && pre.rowOrigin == [0, 1, 2])
        // Since PRE-14.6 the default rules hold rule P7, which decides the two rows itself:
        // they are multiples of one another and their ranges do not meet. With presolve the
        // engine's answer below is then the presolve's.
        var decidedByTheRule = false
        if case .infeasible(let reason) = Presolve.run(lp).outcome { decidedByTheRule = reason.contains("multiples of one another") }
        #expect(decidedByTheRule, "\\(Presolve.run(lp).outcome)")
''', 1),
    ("Tests/ZTronLPSimplexTests/UnboundedClaimTests.swift",
     '''        #expect(pre.reduced.n == 2 && pre.reduced.m == 2)
''',
     '''        // (Since PRE-14.6 the two rows, x − y ≤ 1 and −x + y ≤ 2, are one range row: rule P7.
        // Before it the reduced problem had both.)
        #expect(pre.reduced.n == 2 && pre.reduced.m == 1)
''', 1),
    ("Tests/ZTronLPSimplexTests/RoundingFloorWarningTests.swift",
     '''        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.names.rows == ["balance", "echo", "tie", "sum"], "\\(pre.reduced.names.rows)")
''',
     '''        // (The default rules as they were when the finding was met, before rule P7 joined
        // them in PRE-14.6: `balance` and `echo` are multiples of one another and P7 makes
        // one row of them. What the default rules leave now is the last line of this test.)
        let pre = Presolve.run(lp, options: Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateRows)))
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.names.rows == ["balance", "echo", "tie", "sum"], "\\(pre.reduced.names.rows)")
''', 1),
    ("Tests/ZTronLPSimplexTests/RoundingFloorWarningTests.swift",
     '''        #expect(Self.numbers(in: text).contains(floor), "the floor of balance on the problem as given; \\(text)")
    }

    /// Finding 6: an answer of "infeasible" carries no violation by default, and so no
''',
     '''        #expect(Self.numbers(in: text).contains(floor), "the floor of balance on the problem as given; \\(text)")
        // The engine's own presolve, the default rules with P7 (PRE-14.6): `echo` is merged
        // into `balance`, and the answer above is the same.
        #expect(Presolve.run(lp).reduced.names.rows == ["balance", "tie", "sum"], "\\(Presolve.run(lp).reduced.names.rows)")
    }

    /// Finding 6: an answer of "infeasible" carries no violation by default, and so no
''', 1),
]

def main():
    if len(sys.argv) != 3 or sys.argv[2] not in ("check", "write"):
        sys.exit(__doc__)
    root, mode = Path(sys.argv[1]), sys.argv[2]
    texts = {}
    for path, old, new, count in edits:
        text = texts.get(path) or (root / path).read_text()
        if text.count(old) != count:
            sys.exit(f"{path}: found {text.count(old)} times, expected {count}:\\n{old[:160]}")
        texts[path] = text.replace(old, new)
    if mode == "write":
        for path, text in texts.items():
            (root / path).write_text(text)
    print(f"{len(edits)} edits in {len(texts)} files, {'written' if mode == 'write' else 'every text found, nothing written'}")

main()
