# records-106.py (2026-12-25): the records of §13.17 item 106 into the checkout's documents, by exact
# replacement; nothing is written if a place is not found exactly once or a placeholder is left.
import io, sys
R = '/Users/admin/Documents/ZTronLPOptimizer/'
item = io.open('/private/tmp/claude-501/s/509051758066/scratchpad/pre15L/spec-item-106.md', encoding='utf-8').read().rstrip('\n')
assert '«' not in item, 'a placeholder is left in the item: ' + item[item.index('«'):item.index('«') + 30]
spec = R + 'SPECIFICATION-v0.2.md'
notes = R + 'verification/implementation/NOTES.md'
EDITS = [
(spec,
'''    the two finding tests and of the parity test inside whole runs, which the owner may
    want read again; the 18 models that are slower; the limits are chosen numbers.

## Appendix A — Public declarations added
''',
'''    the two finding tests and of the parity test inside whole runs, which the owner may
    want read again; the 18 models that are slower; the limits are chosen numbers.

''' + item + '''

## Appendix A — Public declarations added
'''),
(spec,
'''*The switch (built Dec 14, 2026, on the owner's word: "as built stays the default").*
`Presolve.Options.nearDuplicateColumns` chooses among the three readings of §13.17
item 35: `.accepted` (every pair of the detection, no residual computed: the rule as this
section first had it), `.acceptedInsideRange` (points 1 and 2 above; the default) and
`.left` (point 1 alone: a rounded multiple is fixed, any other pair is left). Read by
rule P8 only, in `duplicateColumns()`; options that do not name it behave as before. The
merge of group PRE-16 reads the same switch. Tests: `PRE15SwitchTests`.
''',
'''*The switch (built Dec 14, 2026, on the owner's word: "as built stays the default"; the
default turned on Dec 25, 2026, by the session while the owner was away: §13.17 item 106).*
`Presolve.Options.nearDuplicateColumns` chooses among the three readings of §13.17
item 35: `.accepted` (every pair of the detection, no residual computed: the rule as this
section first had it), `.acceptedInsideRange` (points 1 and 2 above; the default until
Dec 25, 2026) and `.left` (point 1 alone: a rounded multiple is fixed, any other pair is
left; **the default since Dec 25, 2026**: options that do not name the switch leave a near
multiple to the engine). Read by rule P8 only, in `duplicateColumns()`. The merge of group
PRE-16 reads the same switch. The two high findings of the closing review are in what the
first two readings do with a near multiple; since the turn they are findings of those
readings alone, and no engine of the package asks for either. Tests: `PRE15SwitchTests`,
`DefaultLeavesNearMultiplesTests`.
'''),
(spec,
'''    real models: the sweep. The far-out rounded multiple is fixed under every reading.
    Still open: which reading stays.
''',
'''    real models: the sweep. The far-out rounded multiple is fixed under every reading.
    Still open: which reading stays. **Dec 25, 2026: `.left` is the default (item 106; by
    the session while the owner was away, under the rule that a high finding is repaired
    and proven; the two other readings stay behind the switch with their failing tests,
    and one line turns the default back).**
'''),
(spec,
'''    and the pass, against its rules, ran `rm -rf` on five scratch folders that it had made
    itself and stopped one of its own waiting programs by the pattern of its command line
    (its own account; nothing outside those folders was touched).
''',
'''    and the pass, against its rules, ran `rm -rf` on five scratch folders that it had made
    itself and stopped one of its own waiting programs by the pattern of its command line
    (its own account; nothing outside those folders was touched). **Dec 25, 2026: the
    session measured the first way itself and took it (item 106), although it loses
    answers that hold, which the sentence above rules out; item 106 (d) has the numbers
    and the reasons. The second pass was not started.**
'''),
(notes,
'''- Three readings of "which pairs of duplicate columns does P8 act on": `.accepted` (every
  pair of the detection; no residual is computed), `.acceptedInsideRange` (the default: a
  rounded multiple, or a near multiple whose fixed column's range keeps every row inside
  its removal tolerance), `.left` (a rounded multiple only).
''',
'''- Three readings of "which pairs of duplicate columns does P8 act on": `.accepted` (every
  pair of the detection; no residual is computed), `.acceptedInsideRange` (the default
  until 2026-12-25: a rounded multiple, or a near multiple whose fixed column's range keeps
  every row inside its removal tolerance), `.left` (a rounded multiple only; **the default
  since 2026-12-25**, specification §13.17 item 106).
- Since the turn a test that asks what a reading does names the reading, and a test that
  pins a number of the default pins the other reading's number beside it. The engines hold
  their presolve options at package level, so only a caller of `Presolve.run` gets another
  reading than the default.
'''),
(notes,
'''- Tests: `PRE15SwitchTests` (green). The red tests of `PRE15FindingTests` and
  `ReviewPRE15GroupFindingTests` run on the default reading and are unchanged.
''',
'''- Tests: `PRE15SwitchTests` (green), `DefaultLeavesNearMultiplesTests` (the seeded family
  that tells the readings apart, and what the default does not merge on healthy input).
  The red tests of the closing review's findings name the readings whose findings they are
  since 2026-12-25; the review's test of finding A is not edited and is green on the
  default. The far-out multiple of `PRE15FindingTests` is red under every reading.
'''),
(notes,
'''`|c_k − fl(λ·c_j)| ≤ 4·2⁻⁵³·max`, or under the default reading within
`dualFeasibility·min(1, |λ|)`); a merged range exists;''',
'''`|c_k − fl(λ·c_j)| ≤ 4·2⁻⁵³·max`, or under the reading `.acceptedInsideRange`, the default
until 2026-12-25, within `dualFeasibility·min(1, |λ|)`); a merged range exists;'''),
]
texts = {}
for path, old, new in EDITS:
    s = texts.get(path) or io.open(path, encoding='utf-8').read()
    n = s.count(old)
    if n != 1:
        sys.exit('not written: a place occurs %d times in %s: %r' % (n, path, old[:70]))
    texts[path] = s.replace(old, new)
if '--check' in sys.argv:
    print('all', len(EDITS), 'places found once; nothing written'); sys.exit(0)
for path, s in texts.items():
    io.open(path, 'w', encoding='utf-8').write(s)
print(len(EDITS), 'edits written to', len(texts), 'files')
