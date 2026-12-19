#!/usr/bin/env python3
"""settle_tests.py check|write [root]: the tests of the settlement of the five step reviews of
CUT-20: the green tests that close test gaps (appended to MIRCutTests+ReviewGaps.swift) and the
open findings as failing tests (appended to MIRCutReviewFindingTests.swift), and the two files'
headers brought up to date."""
import sys
mode = sys.argv[1]
R = (sys.argv[2] if len(sys.argv) > 2 else '/Users/admin/Documents/ZTronLPOptimizer').rstrip('/') + '/'
S = '/private/tmp/claude-501/s/600476338267/scratchpad/settle/'
T = 'Tests/ZTronLPBranchAndBoundTests/'
JOBS = [
    (T + 'MIRCutTests+ReviewGaps.swift', S + 'gaps.swift', 'theSmallestNegativeCoefficientStays', [
        ("""// Tests that close the gaps which the reviews of group CUT-19 found in `MIRCutTests`: places
// where the code was right and no test would have failed had it been wrong. Each test names
// the review's finding and the change to the source (the mutant) that it fails on; the runs
// against those mutants are in `verification/implementation/handoff/redgreen-cut19/`.
""", """// Tests that close the gaps which the reviews of groups CUT-19 and CUT-20 found in
// `MIRCutTests`: places where the code was right and no test would have failed had it been
// wrong. Each test names the review's finding and the change to the source (the mutant) that it
// fails on; the runs against those mutants are in
// `verification/implementation/handoff/redgreen-cut19/` and `handoff/redgreen-cut20/`.
""")]),
    (T + 'MIRCutReviewFindingTests.swift', S + 'findings.swift', 'aPointAdmittedWithAToleranceIsNotCutOffByMoreThanThat', [
        ("""// Open findings of the reviews of group CUT-19 (specification v0.2 §6.10: the mixed enumeration
// oracle, the base inequalities, the bound substitution). Each test states what should hold and
""", """// Open findings of the reviews of groups CUT-19 and CUT-20 (specification v0.2 §6.10: the mixed
// enumeration oracle, the base inequalities, the bound substitution; the rounding, the divisors,
// the complementation, the cut). Each test states what should hold and
"""),
        ("""// Reports: `verification/implementation/handoff/review-cut19.*/report.md` (one a step) and
// `handoff/review-cut19/report.md` (the closing review of the group).
""", """// Reports: `verification/implementation/handoff/review-cut19.*/report.md` and
// `handoff/review-cut20.*/report.md` (one a step), `handoff/review-cut19/report.md` and
// `handoff/review-cut20/report.md` (the closing reviews of the groups).
""")]),
]
problems, out = [], {}
for path, fragment, marker, edits in JOBS:
    s = open(R + path).read()
    if marker in s: problems.append(f'{path} already holds {marker}')
    for old, new in edits:
        if s.count(old) != 1: problems.append(f'{path}: {s.count(old)} matches: {old[:60]}')
        s = s.replace(old, new)
    if not s.endswith('    }\n}\n'): problems.append(f'{path} does not end as expected')
    out[path] = s[:-2] + open(fragment).read() + '}\n'
if problems: sys.exit('nothing written:\n  ' + '\n  '.join(problems))
if mode == 'write':
    for path, s in out.items(): open(R + path, 'w').write(s)
print(mode, ':', len(out), 'files')
