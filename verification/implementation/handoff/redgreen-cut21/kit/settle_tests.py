#!/usr/bin/env python3
"""settle_tests.py check|write [root]: the tests of the settlement of the five step reviews of
CUT-21: the green tests that close test gaps (appended to MIRCutTests+ReviewGaps.swift) and the
open findings as failing tests (appended to MIRCutReviewFindingTests.swift), and the two files'
headers brought up to date. root defaults to the checkout; the scratch copy is given to rehearse."""
import sys, os
mode = sys.argv[1]
R = (sys.argv[2] if len(sys.argv) > 2 else '/Users/admin/Documents/ZTronLPOptimizer').rstrip('/') + '/'
S = os.path.dirname(os.path.abspath(__file__)) + '/'
T = 'Tests/ZTronLPBranchAndBoundTests/'
JOBS = [
    (T + 'MIRCutTests+ReviewGaps.swift', S + 'gaps.swift', 'theToleranceOfASideBelowZeroReadsItsSize', [
        ("""// Tests that close the gaps which the reviews of groups CUT-19 and CUT-20 found in
// `MIRCutTests`: places where the code was right and no test would have failed had it been
// wrong. Each test names the review's finding and the change to the source (the mutant) that it
// fails on; the runs against those mutants are in
// `verification/implementation/handoff/redgreen-cut19/` and `handoff/redgreen-cut20/`.
""", """// Tests that close the gaps which the reviews of groups CUT-19, CUT-20 and CUT-21 found in
// `MIRCutTests`: places where the code was right and no test would have failed had it been
// wrong. Each test names the review's finding and the change to the source (the mutant) that it
// fails on; the runs against those mutants are in
// `verification/implementation/handoff/redgreen-cut19/`, `handoff/redgreen-cut20/` and
// `handoff/redgreen-cut21/`.
""")]),
    (T + 'MIRCutReviewFindingTests.swift', S + 'findings.swift', 'aTightRowWithLargeTermsIsAStartRow', [
        ("""// Open findings of the reviews of groups CUT-19 and CUT-20 (specification v0.2 §6.10: the mixed
// enumeration oracle, the base inequalities, the bound substitution; the rounding, the divisors,
// the complementation, the cut). Each test states what should hold and
""", """// Open findings of the reviews of groups CUT-19, CUT-20 and CUT-21 (specification v0.2 §6.10:
// the mixed enumeration oracle, the base inequalities, the bound substitution; the rounding, the
// divisors, the complementation, the cut; the aggregation of rows). Each test states what should
// hold and
"""),
        ("""// Reports: `verification/implementation/handoff/review-cut19.*/report.md` and
// `handoff/review-cut20.*/report.md` (one a step), `handoff/review-cut19/report.md` and
// `handoff/review-cut20/report.md` (the closing reviews of the groups).
""", """// Reports: `verification/implementation/handoff/review-cut19.*/report.md`,
// `handoff/review-cut20.*/report.md` and `handoff/review-cut21.*/report.md` (one a step),
// `handoff/review-cut19/report.md`, `handoff/review-cut20/report.md` and
// `handoff/review-cut21/report.md` (the closing reviews of the groups).
""")]),
]
ok = True
for path, block, first, headers in JOBS:
    text = open(R + path).read()
    add = open(block).read()
    if first in text:
        print(path, ': already holds', first); ok = False; continue
    for old, new in headers:
        if text.count(old) != 1:
            print(path, ': header found', text.count(old), 'times:', old[:60]); ok = False
        text = text.replace(old, new)
    if not text.endswith('}\n'):
        print(path, ': does not end with a closing brace'); ok = False
    text = text[:-2] + add.rstrip('\n') + '\n}\n'
    print(path, ':', add.count('@Test func'), 'tests,', len(add.splitlines()), 'lines', '(written)' if mode == 'write' and ok else '')
    if mode == 'write' and ok: open(R + path, 'w').write(text)
sys.exit(0 if ok else 1)
