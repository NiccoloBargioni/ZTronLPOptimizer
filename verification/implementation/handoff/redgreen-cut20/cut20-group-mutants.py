#!/usr/bin/env python3
"""group-mutants.py: each test gap that the closing review of CUT-20 found, shown by the change
to the source (the mutant) that the tests before the review let pass and the new test fails on.
Runs in the scratch copy of the package only (never the checkout): one mutant at a time in
MIRCuts.swift (a mutant can be several changes), the whole suite MIRCutTests, the file put
back. Writes group-mutants.tsv."""
import subprocess, sys, re
P = '/private/tmp/claude-501/s/600476338267/scratchpad/pkg/'
assert not P.startswith('/Users/'), 'the checkout is not for mutants'
SRC = P + 'Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift'
OUT = '/private/tmp/claude-501/s/600476338267/scratchpad/settle/group-mutants.tsv'
NEW = {'theSideOfTheWayBackIsStoredUpward', 'mirCutsHoldAtEveryPointOfModelsWithVariableBounds', 'whatAPointOffItsBoundMissesTheCutBy',
       'mirAloneEntersTheLoopAndFindsNothing', 'aBinaryReachedByOneProductIsStoredDownward', 'theFlagsOfMirCutReachTheSubstitution',
       'anIntegerColumnGoesBackFromItsRoundedBound', 'aCutOfTheChainCleanedAsTheLoopWill'}
SIDE = ('            }\n        }\n        guard let rhs = storedUpward(high: high, low: low, error: error) else { return nil }\n        // By column; within a column in the order met.')
M = [
 ('finding 1: the side of the way back stored downward', 'theSideOfTheWayBackIsStoredUpward',
  [(SIDE, SIDE.replace('storedUpward', 'storedDownward'))]),
 ('finding 1: the side of the way back to nearest', 'theSideOfTheWayBackIsStoredUpward',
  [(SIDE, SIDE.replace('guard let rhs = storedUpward(high: high, low: low, error: error) else { return nil }',
                       'guard storedUpward(high: high, low: low, error: error) != nil else { return nil }\n        let rhs = high + low'))]),
 ('finding 5: a column with one product takes it to nearest, without the guard', 'aBinaryReachedByOneProductIsStoredDownward',
  [('            if end == p + 1, parts[order[p]].bound == nil {\n                coefficient = parts[order[p]].coefficient',
    '            if end == p + 1 {\n                coefficient = parts[order[p]].coefficient * (parts[order[p]].bound ?? 1)')]),
 ('finding 6: mirCut does not hand on its flags', 'theFlagsOfMirCutReachTheSubstitution',
  [('guard let continuous = substituteContinuous(base, x: x, lp: lp, vubs: vubs, integer: integer),',
    'guard let continuous = substituteContinuous(base, x: x, lp: lp, vubs: vubs, integer: nil),')]),
 ('finding 7: the bounds of an integer column not rounded outward, in the point and on the way back both', 'anIntegerColumnGoesBackFromItsRoundedBound',
  [('return term.complemented ? lp.xu[j].rounded(.up) - x[j] : x[j] - lp.xl[j].rounded(.down)', 'return term.complemented ? lp.xu[j] - x[j] : x[j] - lp.xl[j]'),
   ('Tableau.addProduct(-term.coefficient, lp.xu[j].rounded(.up), high: &high, low: &low, error: &error)', 'Tableau.addProduct(-term.coefficient, lp.xu[j], high: &high, low: &low, error: &error)'),
   ('Tableau.addProduct(term.coefficient, lp.xl[j].rounded(.down), high: &high, low: &low, error: &error)', 'Tableau.addProduct(term.coefficient, lp.xl[j], high: &high, low: &low, error: &error)')]),
 ('finding 2: the weight of a slack divided by δ only (an invalid cut where a distance is kept)', 'mirCutsHoldAtEveryPointOfModelsWithVariableBounds',
  [('Tableau.quotientUpward(Tableau.quotientUpward(term.weight, delta), restDownward)', 'Tableau.quotientUpward(term.weight, delta)')]),
]
original = open(SRC).read()
only = sys.argv[1:]
rows = []
try:
    for name, test, pairs in M:
        if only and not any(o in name for o in only): continue
        text = original
        for old, new in pairs:
            assert text.count(old) == 1, (name, old[:50], text.count(old))
            text = text.replace(old, new)
        open(SRC, 'w').write(text)
        run = subprocess.run(['swift', 'test', '--filter', r'ZTronLPBranchAndBoundTests\.MIRCutTests'], cwd=P, capture_output=True, text=True)
        out = re.sub(r'\x1b\[[0-9;]*m', '', run.stdout + run.stderr)
        if 'Test run with' not in out:
            rows.append((name, 'DID NOT BUILD', '', test)); print(name, 'DID NOT BUILD', out[-900:]); continue
        failed = sorted(set(re.findall(r'^✘ Test (\w+)\(\) failed', out, re.M)))
        own = [t for t in failed if t not in NEW]
        rows.append((name, ', '.join(failed) or 'none', 'the tests before the review pass' if not own else 'tests before the review fail: ' + ', '.join(own),
                     'killed by ' + test if test in failed else 'NOT killed by ' + test))
        print(rows[-1], flush=True)
finally:
    open(SRC, 'w').write(original)
with open(OUT, 'a' if only else 'w') as f:
    if not only: f.write('mutant (in MIRCuts.swift, scratch copy)\ttests of MIRCutTests that fail on it\tthe tests before the closing review\tthe new test\n')
    for r in rows: f.write('\t'.join(r) + '\n')
print('written', OUT, len(rows))
