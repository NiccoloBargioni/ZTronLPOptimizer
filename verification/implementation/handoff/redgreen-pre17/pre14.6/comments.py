#!/usr/bin/env python3
"""Step PRE-14.6: three comments in tests that the step makes untrue (reported by its author).
usage: comments.py <package root> check|write"""
import sys
from pathlib import Path
edits = [
    ("Tests/ZTronLPBranchAndBoundTests/DuplicateRowsCrossedEndsEngineTests.swift",
     '''/// red on purpose, nothing here is repaired. With the default rules (rule P7 is not among
/// them) the branch and bound ends the chain model with a numerical failure ("a node LP
''',
     '''/// red on purpose, nothing here is repaired. With the default rules (rule P7 was not among
/// them then; it is since PRE-14.6, and the test is red as before) the branch and bound
/// ends the chain model with a numerical failure ("a node LP
''', 1),
    ("Tests/ZTronLPBranchAndBoundTests/DuplicateRowsCrossedEndsEngineTests.swift",
     '''/// answer at x + y = 9e-8. Rule P7 has no part in it (it is not among the default rules, and
/// as repaired it leaves this pair alone): it is the consequence written down on 2026-12-14
''',
     '''/// answer at x + y = 9e-8. Rule P7 has no part in it (as repaired it leaves this pair
/// alone, and the test was red before the rule joined the default rules in PRE-14.6): it
/// is the consequence written down on 2026-12-14
''', 1),
    ("Tests/ZTronLPCoreTests/PresolveTests.swift",
     '''    /// is then decided before the rule under test has anything to show. What the default
    /// rules answer on those models now is in `duplicateColumnsAreInTheDefaultRules`.
    private static let beforeDuplicateColumns = Presolve.Options(
''',
     '''    /// is then decided before the rule under test has anything to show. What the default
    /// rules answer on those models now is in `duplicateColumnsAreInTheDefaultRules`.
    /// (Since PRE-14.6 the set holds rule P7, the duplicate rows, which joined the default
    /// rules after P8: it is the default rules without P8.)
    private static let beforeDuplicateColumns = Presolve.Options(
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
