#!/usr/bin/env python3
"""mutants.py [name part ...]: each test gap that a step review of CUT-21 found, shown by the
change to the source (the mutant) that the steps' own tests let pass and the new test fails on.
Runs in the scratch copy of the package only (never the checkout): one mutant at a time in
MIRCuts.swift, the whole suite MIRCutTests, the file put back. Writes mutants.tsv: the mutant,
the tests that fail on it, whether the tests there were before the review pass, the new test."""
import subprocess, sys, re
P = '/private/tmp/claude-501/s/522799068946/scratchpad/pkg/'
assert not P.startswith('/Users/'), 'the checkout is not for mutants'
SRC = P + 'Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift'
OUT = '/private/tmp/claude-501/s/522799068946/scratchpad/settle/mutants.tsv'
NEW = {'theToleranceOfASideBelowZeroReadsItsSize', 'aSlackOfExactlyTheToleranceIsTight', 'aDistanceOfExactlyTheToleranceIsNotFractional',
       'theColumnARowCountsByNeedNotBeItsFirst', 'anInfiniteValueIsReadAsTheSlackItGives', 'aDistanceOfExactlyTheToleranceIsNotBetweenTheBounds',
       'aMultiplierThatUnderflowsGivesNoPartner', 'aLowerBoundAboveZeroIsOwedNothing', 'theSideIsStoredNotBelowASumThatIsNoDouble',
       'aCutViolatedByExactlyTheThresholdIsNotReturned', 'theStartRowIsNotAddedToItself'}
M = [
 ('21.1 L1: the tolerance without the absolute value', 'theToleranceOfASideBelowZeroReadsItsSize',
  'slack(of: base, at: x) <= rowTightness * max(1, abs(base.rhs))', 'slack(of: base, at: x) <= rowTightness * max(1, base.rhs)'),
 ('21.1 L2: tight is strictly below the tolerance', 'aSlackOfExactlyTheToleranceIsTight',
  'slack(of: base, at: x) <= rowTightness * max(1, abs(base.rhs))', 'slack(of: base, at: x) < rowTightness * max(1, abs(base.rhs))'),
 ('21.1 L3: fractional from the tolerance on', 'aDistanceOfExactlyTheToleranceIsNotFractional',
  'guard most > minFractionality else { continue }', 'guard most >= minFractionality else { continue }'),
 ('21.1 L4: a row counted by its first fractional integer column', 'theColumnARowCountsByNeedNotBeItsFirst',
  'if let distance = fractionality(x[Int(column)]), distance > most { most = distance }',
  'if let distance = fractionality(x[Int(column)]), most == 0 { most = distance }'),
 ('21.1 L4: a row counted by its last integer column', 'theColumnARowCountsByNeedNotBeItsFirst',
  'if let distance = fractionality(x[Int(column)]), distance > most { most = distance }',
  'if let distance = fractionality(x[Int(column)]) { most = distance }'),
 ('21.2 L1: between from the distance on, below', 'aDistanceOfExactlyTheToleranceIsNotBetweenTheBounds',
  'guard below > boundDistance, above > boundDistance else { continue }', 'guard below >= boundDistance, above > boundDistance else { continue }'),
 ('21.2 L1: between from the distance on, above', 'aDistanceOfExactlyTheToleranceIsNotBetweenTheBounds',
  'guard below > boundDistance, above > boundDistance else { continue }', 'guard below > boundDistance, above >= boundDistance else { continue }'),
 ('21.3 L2: a multiplier of 0 kept', 'aMultiplierThatUnderflowsGivesNoPartner',
  'guard multiplier > 0, multiplier.isFinite else { continue }', 'guard multiplier.isFinite else { continue }'),
 ('21.3 L2: a coefficient of 0 in the base not refused', 'aMultiplierThatUnderflowsGivesNoPartner',
  'guard let own = coefficient(of: column, in: base), own != 0, own.isFinite else { return nil }\n        let j = Int(column)',
  'guard let own = coefficient(of: column, in: base), own.isFinite else { return nil }\n        let j = Int(column)'),
 ('21.3 L2: an infinite coefficient in the base not refused', 'aMultiplierThatUnderflowsGivesNoPartner',
  'guard let own = coefficient(of: column, in: base), own != 0, own.isFinite else { return nil }\n        let j = Int(column)',
  'guard let own = coefficient(of: column, in: base), own != 0 else { return nil }\n        let j = Int(column)'),
 ('21.3 L2: an entry that is not finite not refused', 'aMultiplierThatUnderflowsGivesNoPartner',
  'guard entry != 0, entry.isFinite, !used.contains(i) else { continue }', 'guard entry != 0, !used.contains(i) else { continue }'),
 ('21.4 M1: the price of a coefficient without max(0, .) on the lower bound', 'aLowerBoundAboveZeroIsOwedNothing',
  'price = Tableau.sumUpward(price, Tableau.productUpward(gap, max(0, -lower)))', 'price = Tableau.sumUpward(price, Tableau.productUpward(gap, -lower))'),
 ('21.4 M1: the price of a coefficient with the size of the lower bound', 'aLowerBoundAboveZeroIsOwedNothing',
  'price = Tableau.sumUpward(price, Tableau.productUpward(gap, max(0, -lower)))', 'price = Tableau.sumUpward(price, Tableau.productUpward(gap, abs(lower)))'),
 ('21.4 M2: the side stored to nearest', 'theSideIsStoredNotBelowASumThatIsNoDouble',
  'Tableau.addProduct(price, 1, high: &high, low: &low, error: &error)\n        guard let rhs = storedUpward(high: high, low: low, error: error) else { return nil }',
  'Tableau.addProduct(price, 1, high: &high, low: &low, error: &error)\n        guard storedUpward(high: high, low: low, error: error) != nil else { return nil }\n        let rhs = Tableau.renormalized(high: high, low: low, error: error).value'),
 ('21.5 L2: a cut returned from the threshold on', 'aCutViolatedByExactlyTheThresholdIsNotReturned',
  'cut.violation(at: x) > minViolation {', 'cut.violation(at: x) >= minViolation {'),
 ('21.5 L3: the start row not among the rows used', 'theStartRowIsNotAddedToItself',
  'var used: Set<Int> = [start.row]', 'var used: Set<Int> = []'),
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
        rows.append((name, ', '.join(failed) or 'none', 'the tests before the review pass' if not own else 'the tests before the review fail: ' + ', '.join(own),
                     'killed by ' + test if test in failed else 'NOT killed by ' + test))
        print(rows[-1], flush=True)
finally:
    open(SRC, 'w').write(original)
with open(OUT, 'a' if only else 'w') as f:
    if not only: f.write('mutant (one change in MIRCuts.swift, scratch copy)\ttests of MIRCutTests that fail on it\tthe tests before the review\tthe new test\n')
    for r in rows: f.write('\t'.join(r) + '\n')
print('written', OUT, len(rows))
