#!/usr/bin/env python3
"""mutants.py: each test gap that a step review of CUT-20 found, shown by the change to the
source (the mutant) that the step's own tests let pass and the new test fails on. Runs in the
scratch copy of the package only (never the checkout): one mutant at a time in MIRCuts.swift,
the whole suite MIRCutTests, the file put back. Writes mutants.tsv: the mutant, the tests that
fail on it, whether the step's own tests (every test but the new ones) pass, the new test."""
import subprocess, sys, re
P = '/private/tmp/claude-501/s/600476338267/scratchpad/pkg/'
assert not P.startswith('/Users/'), 'the checkout is not for mutants'
SRC = P + 'Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift'
OUT = '/private/tmp/claude-501/s/600476338267/scratchpad/settle/mutants.tsv'
NEW = {'theDivisorToleranceIsRelativeToTheLarger', 'theSmallestNegativeCoefficientStays', 'eachRoundingOfTheRowIsOnItsOwnSide', 'aQuotientWhoseRemainderUnderflowsIsSteppedDown',
       'decimalSidesAtTheWindowsEndsAreMostlyRefused', 'theBestOfTheListIsDividedByTwoFourAndEight',
       'theSideOfATurnedRowIsAboveOneFusedRounding', 'aRiseWithinTheGainIsNotKept'}
M = [
 ('20.1 finding 4: a subnormal coefficient below 0 dropped', 'theSmallestNegativeCoefficientStays',
  'where !(term.coefficient >= 0) {', 'where !(term.coefficient >= -1e-310) {'),
 ('20.2 finding 1: f to nearest', 'eachRoundingOfTheRowIsOnItsOwnSide',
  'let f = Tableau.sumUpward(beta, -k)', 'let f = beta - k'),
 ('20.2 finding 1: f downward', 'eachRoundingOfTheRowIsOnItsOwnSide',
  'let f = Tableau.sumUpward(beta, -k)', 'let f = -Tableau.sumUpward(k, -beta)'),
 ('20.2 finding 1: the ratio to nearest', 'eachRoundingOfTheRowIsOnItsOwnSide',
  'let ratio = quotientDownward(signed: term.coefficient, delta)', 'let ratio = term.coefficient / delta'),
 ('20.2 finding 1: the excess upward', 'eachRoundingOfTheRowIsOnItsOwnSide',
  'let excess = -Tableau.sumUpward(f, -g)', 'let excess = Tableau.sumUpward(g, -f)'),
 ('20.2 finding 1: the share to nearest', 'eachRoundingOfTheRowIsOnItsOwnSide',
  'let share = quotientDownward(excess, restUpward)', 'let share = excess / restUpward'),
 ('20.2 finding 1: n + share to nearest', 'eachRoundingOfTheRowIsOnItsOwnSide',
  'coefficient = -Tableau.sumUpward(-n, -share)', 'coefficient = n + share'),
 ('20.2 finding 1: 1 - f downward in the share', 'eachRoundingOfTheRowIsOnItsOwnSide',
  'let share = quotientDownward(excess, restUpward)', 'let share = quotientDownward(excess, restDownward)'),
 ('20.2 finding 1: 1 - f upward in the weight', 'eachRoundingOfTheRowIsOnItsOwnSide',
  'Tableau.quotientUpward(Tableau.quotientUpward(term.weight, delta), restDownward)',
  'Tableau.quotientUpward(Tableau.quotientUpward(term.weight, delta), restUpward)'),
 ('20.2 finding 2: the uncertain quotient not stepped down', 'aQuotientWhoseRemainderUnderflowsIsSteppedDown',
  'return (x.addingProduct(-q, y) < 0 || uncertain) ? q.nextDown : q', '_ = uncertain; return x.addingProduct(-q, y) < 0 ? q.nextDown : q'),
 ('20.3 finding 4: the tolerance relative to the smaller', 'theDivisorToleranceIsRelativeToTheLarger',
  'divisorTolerance * max(', 'divisorTolerance * min('),
 ('20.4 finding 3: each part taken of the last holder', 'theBestOfTheListIsDividedByTwoFourAndEight',
  'guard let tried = rounding(first.delta / part), tried.efficacy > winner.efficacy else { continue }',
  'guard let tried = rounding(winner.delta / part), tried.efficacy > winner.efficacy else { continue }'),
 ('20.4 finding 3: the last divisor of the list divided', 'theBestOfTheListIsDividedByTwoFourAndEight',
  'guard let first = best else { return nil }\n        var winner = first',
  'guard let top = best, let lastDelta = divisors(r, at: point).last else { return nil }\n        let first = rounding(lastDelta) ?? top\n        var winner = top'),
 ('20.4 finding 3: the largest divisor of the list divided', 'theBestOfTheListIsDividedByTwoFourAndEight',
  'guard let first = best else { return nil }\n        var winner = first',
  'guard let top = best, let largest = divisors(r, at: point).max() else { return nil }\n        let first = rounding(largest) ?? top\n        var winner = top'),
 ('20.5 finding 3: the side by one fused rounding to nearest', 'theSideOfATurnedRowIsAboveOneFusedRounding',
  'Tableau.addProduct(-term.coefficient, term.upper, high: &high, low: &low, error: &error)\n        guard let rhs = storedUpward(high: high, low: low, error: error) else { return nil }',
  'Tableau.addProduct(-term.coefficient, term.upper, high: &high, low: &low, error: &error)\n        let fused = r.rhs.addingProduct(-term.coefficient, term.upper)\n        guard storedUpward(high: high, low: low, error: error) != nil, fused.isFinite else { return nil }\n        let rhs = fused'),
 ('20.5 finding 4: a change kept on any rise', 'aRiseWithinTheGainIsNotKept',
  'if (candidate?.efficacy ?? 0) > (best?.efficacy ?? 0) + complementationGain {', 'if (candidate?.efficacy ?? 0) > (best?.efficacy ?? 0) {'),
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
            rows.append((name, 'DID NOT BUILD', '', test)); print(name, 'DID NOT BUILD', text[-600:]); continue
        failed = sorted(set(re.findall(r'^✘ Test (\w+)\(\) failed', text, re.M)))
        own = [t for t in failed if t not in NEW]
        rows.append((name, ', '.join(failed) or 'none', 'the step\'s own tests pass' if not own else 'the step\'s own tests fail: ' + ', '.join(own),
                     'killed by ' + test if test in failed else 'NOT killed by ' + test))
        print(rows[-1], flush=True)
finally:
    open(SRC, 'w').write(original)
with open(OUT, 'a' if only else 'w') as f:
    if not only: f.write('mutant\ttests that fail\tthe tests before the review\tthe new test\n')
    for r in rows: f.write('\t'.join(r) + '\n')
print('written', OUT, len(rows))
