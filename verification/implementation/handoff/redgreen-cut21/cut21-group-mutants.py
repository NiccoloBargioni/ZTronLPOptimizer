#!/usr/bin/env python3
"""group-mutants.py [name part ...]: each test gap that the closing review of group CUT-21 found,
shown by the change to the source (the mutant) that the tests before it let pass and the new
test fails on. Runs in the scratch copy of the package only (never the checkout): one mutant at
a time in MIRCuts.swift, the whole suite MIRCutTests, the file put back. Writes
group-mutants.tsv: the mutant, the tests that fail on it, whether the tests there were before
the closing review pass, the new test."""
import subprocess, sys, re
P = '/private/tmp/claude-501/s/522799068946/scratchpad/pkg/'
assert not P.startswith('/Users/'), 'the checkout is not for mutants'
SRC = P + 'Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift'
OUT = '/private/tmp/claude-501/s/522799068946/scratchpad/settle/group-mutants.tsv'
NEW = {'aResidueOfUnknownSignIsPaidAtTheLargerBound', 'aResidueThatIsNoDoubleIsPaidAtItsFarEnd', 'theFlagsHandedInAreTheOnesRead',
       'aStoredZeroIsNoEntryOfThePartner', 'amongEqualRowsTheLowerOneAlsoOutOfOrder', 'aMultiplierThatDoesNotCancelLeavesTheRestToABound',
       'aProductTooSmallToCertifyIsStoredOnASideThoughExact'}
BOTH = 'price = Tableau.sumUpward(price, Tableau.productUpward(max(-below, above), max(abs(lower), abs(upper))))'
M = [
 ('finding 3: the smaller of the two bounds pays for a residue of unknown sign', 'aResidueOfUnknownSignIsPaidAtTheLargerBound',
  BOTH, BOTH.replace('max(abs(lower), abs(upper))', 'min(abs(lower), abs(upper))')),
 ('finding 3: the upper bound alone pays for a residue of unknown sign', 'aResidueOfUnknownSignIsPaidAtTheLargerBound',
  BOTH, BOTH.replace('max(abs(lower), abs(upper))', 'abs(upper)')),
 ('finding 3: the lower bound alone pays for a residue of unknown sign', 'aResidueOfUnknownSignIsPaidAtTheLargerBound',
  BOTH, BOTH.replace('max(abs(lower), abs(upper))', 'abs(lower)')),
 ('finding 3: the upper end alone for the size of a residue of unknown sign', 'aResidueOfUnknownSignIsPaidAtTheLargerBound',
  BOTH, BOTH.replace('max(-below, above)', 'above')),
 ('finding 4: the near end of a residue above 0', 'aResidueThatIsNoDoubleIsPaidAtItsFarEnd',
  'price = Tableau.sumUpward(price, Tableau.productUpward(above, max(0, -lower)))', 'price = Tableau.sumUpward(price, Tableau.productUpward(below, max(0, -lower)))'),
 ('finding 4: the near end of a residue below 0', 'aResidueThatIsNoDoubleIsPaidAtItsFarEnd',
  'price = Tableau.sumUpward(price, Tableau.productUpward(-below, max(0, upper)))', 'price = Tableau.sumUpward(price, Tableau.productUpward(-above, max(0, upper)))'),
 ('finding 5: the flags handed in ignored for the problem\'s own', 'theFlagsHandedInAreTheOnesRead',
  '        let flags = integer ?? lp.integerMask()\n        var cuts: [Cut] = []', '        let flags = lp.integerMask()\n        var cuts: [Cut] = []'),
 ('finding 5: the problem\'s flags handed to mirCut', 'theFlagsHandedInAreTheOnesRead',
  'if let cut = mirCut(base: base, x: x, lp: lp, vubs: vubs, integer: flags), cut.violation(at: x) > minViolation {',
  'if let cut = mirCut(base: base, x: x, lp: lp, vubs: vubs, integer: nil), cut.violation(at: x) > minViolation {'),
 ('finding 5: the problem\'s flags handed to columnToCancel', 'theFlagsHandedInAreTheOnesRead',
  'let column = columnToCancel(base, x: x, lp: lp, integer: flags),', 'let column = columnToCancel(base, x: x, lp: lp, integer: nil),'),
 ('finding 6: every stored entry of a row counted', 'aStoredZeroIsNoEntryOfThePartner',
  'let entries = side.columns.count', 'let entries = lp.aT.colStart[i + 1] - lp.aT.colStart[i]'),
 ('finding 6: among equal counts the row met first', 'amongEqualRowsTheLowerOneAlsoOutOfOrder',
  'if let held = best, (held.entries, held.row) <= (entries, i) { continue }', 'if let held = best, held.entries <= entries { continue }'),
]
original = open(SRC).read()
only = sys.argv[1:]
rows = []
try:
    for name, test, old, new in M:
        if only and not any(o in name for o in only): continue
        assert original.count(old) == 1, (name, original.count(old))
        open(SRC, 'w').write(original.replace(old, new))
        run = subprocess.run(['swift', 'test', '--filter', r'ZTronLPBranchAndBoundTests\.MIRCutTests'], cwd=P, capture_output=True, text=True)
        text = re.sub(r'\x1b\[[0-9;]*m', '', run.stdout + run.stderr)
        if 'Test run with' not in text:
            rows.append((name, 'NO TEST RUN (did not build, or the process stopped)', '', test)); print(name, 'NO TEST RUN', text[-900:]); continue
        failed = sorted(set(re.findall(r'^✘ Test (\w+)\(\) failed', text, re.M)))
        own = [t for t in failed if t not in NEW]
        rows.append((name, ', '.join(failed) or 'none', 'the tests before the closing review pass' if not own else 'the tests before the closing review fail: ' + ', '.join(own),
                     'killed by ' + test if test in failed else 'NOT killed by ' + test))
        print(rows[-1], flush=True)
finally:
    open(SRC, 'w').write(original)
with open(OUT, 'a' if only else 'w') as f:
    if not only: f.write('mutant (one change in MIRCuts.swift, scratch copy)\ttests of MIRCutTests that fail on it\tthe tests before the closing review\tthe new test\n')
    for r in rows: f.write('\t'.join(r) + '\n')
print('written', OUT, len(rows))
