#!/usr/bin/env python3
"""Step PRE-14.6: the finding test of G5 (a wording) passes again without G5 being repaired,
because rule P7 merges the two inequalities its model was rewritten into. A comment says so.
usage: g5-comment.py <package root> check|write"""
import sys
from pathlib import Path
edits = [
    ("Tests/ZTronLPSimplexTests/SlackColumnsReviewFindingTests.swift",
     '''    /// is back (measured: both methods, "…along a column that is in no row…").
    @Test(arguments: [Simplex.Method.dual, .primal])
''',
     '''    /// is back (measured: both methods, "…along a column that is in no row…").
    ///
    /// Since step PRE-14.6 (2026-12-14) this test passes again, and G5 is still not
    /// repaired: rule P7, now among the default rules, makes one equation of the two
    /// inequalities, rule P6 takes u as on the model as filed, and the wording is not
    /// reached. No model that reaches it under the default rules has been built since;
    /// the finding itself is in `SlackColumnsReviewGapTests`, unchanged.
    @Test(arguments: [Simplex.Method.dual, .primal])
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
