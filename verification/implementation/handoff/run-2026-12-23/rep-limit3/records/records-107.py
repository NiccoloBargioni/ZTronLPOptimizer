#!/usr/bin/env python3
# records-107.py [--check] <apply time HH:MM> <apply sentence file>: the records of §13.17 item 107.
# Every place has to be found exactly once, or nothing is written.
import sys
R = '/Users/admin/Documents/ZTronLPOptimizer/'
W = '/private/tmp/claude-501/s/509051758066/scratchpad/limit3/'
check = '--check' in sys.argv
args = [a for a in sys.argv[1:] if a != '--check']
when, sentence = args[0], open(args[1]).read().strip()
item = open(W + 'spec-item-107.md').read().rstrip('\n')
assert item.count('@@APPLY@@') == 1
item = item.replace('@@APPLY@@', sentence)
assert '@@' not in item

SPEC = R + 'SPECIFICATION-v0.2.md'
INV = R + 'verification/implementation/handoff/run-2026-12-23/open-high-findings.md'
edits = [
    (SPEC, '## Appendix A — Public declarations added\n', item + '\n\n## Appendix A — Public declarations added\n'),
    (SPEC, 'on the moved sides and that answer stands |',
     'on the moved sides and that answer stands; since 2026-12-25 `Simplex.solve` goes on once past a ray that '
     'certifies only with a column left out (§4.3, last point; §13.17 item 107) |'),
    (SPEC, '\n### 4.4 Checked dual bounds\n', '''- *Added 2026-12-25 (§13.17 item 107): the run past a certificate that leaves a column out.*
  `CompiledLP.farkasCheck` leaves out the multiplier of a column that leans on a bound the
  column does not have where it is small beside the largest one. Such a ray proves that the
  columns it left out make up its whole value at every point: how far out a point has to
  be, and not that there is none (`verification/lean/LeftOutColumns.lean`). Where that
  multiplier is more than `leftOutShare` = 1e-12 of the sizes of its own terms and the
  bounds that the rows show do not complete the proof, `Simplex.pastTheCertificate` makes
  one dual run from the basis of the claim with feasibility and pivot tolerances of
  `pastCertificateTolerance` = 1e-9, at most 500 iterations, under the same deadline. Its
  answer is taken where it is optimal or unbounded at a basis that holds with no tolerance
  (the basic values and the duals by corrections summed in twice the working precision:
  `mostCorrections` = 12, `correctionFloor` = 2⁻⁶⁰, `correctionRounding` = 2⁻⁹⁶), or
  infeasible by a certificate that leaves out nothing above that share. In every other
  case the answer is as it was, with a warning that the claim is not proved; no status
  becomes a failure. The search and the interior point do not take this step (§13.17 item
  107 (g)).

### 4.4 Checked dual bounds
'''),
    (INV, '**brief `N/briefs/rep-limit3.md`, not started; it can start now that `REP-2` is in.**',
     '**REPAIRED AND PROVEN, in the checkout since ' + when + ' UTC on 12-25** (§13.17 item 107; kit '
     '`rep-limit3/kits/REP-3b`, proof `rep-limit3/prove/`, Lean `verification/lean/LeftOutColumns.lean`): both '
     'finding tests green and unedited; model 399 and 12 of the 29 have the optimum of exact arithmetic. 17 of '
     'the 29 stay "infeasible" (medium: HiGHS with presolve makes the same call on 16 and says "Unbounded" on 474); '
     'the bare red test that names them is owed (`N/briefs/rep-limit3c.md`, piece A).'),
    (INV, '\n| 16 | The same class behind `presolve: .reduce` |', None),
]
texts = {}
for path, old, new in edits:
    s = texts.setdefault(path, open(path).read())
    n = s.count(old)
    if n != 1:
        print('NOT ONCE (%d): %r in %s' % (n, old[:60], path)); sys.exit(1)
    if new is None:
        # a new row after row 16: find the end of that row's line
        i = s.index(old) + 1
        j = s.index('\n', i)
        row = ('| 17 | The point that comes with an "unbounded" of the LP solve | default LP solve | '
               '`UnboundedAnswerPointFindingTests/anUnboundedAnswerHasAPointThatTheCheckerAccepts` (models 330 and 756 '
               'of the nearly parallel rows: "unbounded" at a point that misses the checker\'s limit 1.09 and 5.95 '
               'times, without a warning; exact arithmetic and HiGHS say "infeasible"; the checker accepts points of '
               'both, the nearest at 0.82 and 0.92 of its allowance) | **open; high by the session\'s grade** (met by '
               'the pass of item 107 and older than its kit: §13.17 item 107 (g) (1); the same defect on an optimum '
               'was high, items 99 and 102). **Repair: `N/briefs/rep-limit3c.md`, piece B, the next pass in lane 2** |')
        s = s[:j + 1] + row + '\n' + s[j + 1:]
    else:
        s = s.replace(old, new)
    texts[path] = s
if check:
    print('all %d places found once; nothing written' % len(edits)); sys.exit(0)
for path, s in texts.items():
    open(path, 'w').write(s)
print('%d edits written to %d files' % (len(edits), len(texts)))
