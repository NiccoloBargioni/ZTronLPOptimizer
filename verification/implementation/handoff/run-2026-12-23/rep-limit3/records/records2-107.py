#!/usr/bin/env python3
# records2-107.py <alone sentence file> <clock HH:MM>: HANDOFF, ledger and memory for §13.17 item 107.
import sys
R = '/Users/admin/Documents/ZTronLPOptimizer/'
MEM = '/Users/admin/.claude/projects/-Users-admin-Documents-ZTronLPOptimizer/memory/'
LEDGER = '/private/tmp/claude-501/s/149215044765/scratchpad/ledger.md'
alone, now = open(sys.argv[1]).read().strip(), sys.argv[2]

# 1. HANDOFF: a paragraph after the one of 08:03 UTC
p = R + 'verification/implementation/HANDOFF.md'
L = open(p).read().split('\n')
i = next(k for k, l in enumerate(L) if l.startswith('**Added 08:03 UTC, 2026-12-25 (the same block)'))
j = i
while j < len(L) and L[j].strip() != '':
    j += 1
note = '''**Added ''' + now + ''' UTC, 2026-12-25 (the same block): KIT `REP-3b` IS IN THE CHECKOUT SINCE 08:43 UTC,
PROVEN, AND RECORDED AS §13.17 ITEM 107** (model 399 and 12 of the 29 nearly parallel models have the optimum of
exact arithmetic; `Simplex.pastTheCertificate`). Proof `handoff/run-2026-12-23/rep-limit3/prove/` (`compare.txt`:
eight of twelve whole lists the same names, every moved name a finding or green alone), apply
`rep-limit3/apply/` (the kit's filter and the integration target have the lane's names; lint 91 lines before
and after). ''' + alone + ''' `verification/lean/LeftOutColumns.lean` is committed
(12fe9eda, that file alone). Row 6 of `open-high-findings.md` says so, and **row 17 is new: the point that comes
with an "unbounded" of the default LP solve (models 330, 756), graded high by the session.**
**NEXT, ONE TASK: the same agent (a14dd3c3f55266113, Opus 5.6 at max) is resumed with SendMessage for
`N/briefs/rep-limit3c.md`** (piece A, kit `REP-3c`: the same step after the failure "no dual ray proves it",
with the bare red test of the 17 models that are left; piece B, kit `REP-3d`: row 17). Its folder is
`N/rep-limit3c` (base = the checkout after the apply), its start message `N/briefs/start-rep-limit3c.txt`, made
by `zsh W/limit3/start-3c.sh 08:43`; the hand-back time is in that message. When it is back: read each kit's
source diff against `N/rep-limit3c/base`, then `zsh W/tools/prove-kit.sh <config>` and
`zsh W/tools/apply-kit.sh <config>` for each (configs modelled on `W/limit3/prove.cfg`; `BEFORE` is then
`handoff/run-2026-12-23/rep-limit3/prove`; a kit whose new file needs constants takes only the calling file
back for its mutant). After it, one at a time: `rep-pre08d.md`, `rep-tre01f.md`, the session's own kit for row
16 (`zsh W/row16/measure.sh` first), `rep-thin.md`, `rep-pre18.md`, `rep-def01h2.md`, `rep-cuts.md`.
**To tell the owner once (item 107 (i) and (h)):** the grades of the two findings met beside the repair; the
order (the second part of this pass before the forcing rows); where the answer stays "infeasible, not proved"
252 of 366 such solves have a point (a switch for a status of its own is offered, not built); the package has
an optimum on 13 models where HiGHS with presolve says "Infeasible".'''
L[j:j] = ['', note]
open(p, 'w').write('\n'.join(L))

# 2. the ledger
open(LEDGER, 'a').write(
    '- 2026-12-25 ' + now + ' UTC. **rep-limit3 (model 399, the wrong "infeasible" of nearly parallel models): kit REP-3b '
    'IN THE CHECKOUT since 08:43 UTC, §13.17 item 107.** The pass handed back at 07:52 (49 minutes before its time); '
    'source read line by line by the session; Lean compiled 07:57 and committed (12fe9eda); `prove-kit.sh` 07:59 to '
    '08:42 (mutant = the two calls out: 7 names red that have to be; kit: 4 red, all on purpose; twelve lists, '
    '`rep-limit3/prove/compare.txt`); `apply-kit.sh` 08:42 to 08:50 (filter and integration as in the lane, lint 91 '
    '= 91). ' + alone + ' New row 17 of the inventory (the point of an "unbounded" answer, high by the '
    'session). Two general scripts used for the first time and working: `W/tools/prove-kit.sh`, '
    '`W/tools/apply-kit.sh`. Next: the same agent resumed for `briefs/rep-limit3c.md`.\n')

# 3. memory
def replace_once(path, old, new):
    s = open(path).read()
    assert s.count(old) == 1, (path, s.count(old), old[:50])
    open(path, 'w').write(s.replace(old, new))

open(MEM + 'unattended-run-2026-12-23.md', 'a').write(
    '\n**State at ' + now + ' UTC on 2026-12-25 (the newest).** Item 107 is closed: kit `REP-3b` of the pass '
    '`rep-limit3.md` (model 399 and 12 of the 29 nearly parallel models; `Simplex.pastTheCertificate`) is in the '
    'checkout since 08:43 UTC, proven (`handoff/run-2026-12-23/rep-limit3/`), Lean committed (12fe9eda). The '
    'general scripts `W/tools/prove-kit.sh <config>` and `W/tools/apply-kit.sh <config>` work (config pattern: '
    '`W/limit3/prove.cfg`; W is the scratchpad of session 509051758066). Next, the one task: agent '
    'a14dd3c3f55266113 resumed with SendMessage for `N/briefs/rep-limit3c.md` (piece A: the step after the failure '
    '"no dual ray proves it", measured 75 -> 10 and 72 -> 11 failures on the near multiples; piece B: row 17 of the '
    'inventory, the point of an "unbounded" answer, graded high by me). Then `rep-pre08d.md`, `rep-tre01f.md`, my '
    'own kit for row 16, `rep-thin.md`, `rep-pre18.md`, `rep-def01h2.md`, `rep-cuts.md`. To tell the owner once: '
    'item 107 (h) and (i). Usage at 08:00 UTC: Fable week 70 %, all models 44 %, reset 18:00 UTC; my own reading '
    'is what costs, so long work goes to the Opus passes.\n')
replace_once(MEM + 'MEMORY.md',
    '(block of 20:17 UTC on 12-24, last paragraph "Added 06:33 UTC, 2026-12-25": items 100 to 106 in the checkout and proven; next, one at a time: `rep-limit3.md`, `rep-pre08d.md`, `rep-tre01f.md`)',
    '(block of 20:17 UTC on 12-24, last paragraph "Added ' + now + ' UTC, 2026-12-25": items 100 to 107 in the checkout and proven; next, one at a time: `rep-limit3c.md` (the same agent resumed), `rep-pre08d.md`, `rep-tre01f.md`)')
open(MEM + 'flipping-tests-under-load.md', 'a').write(
    '\nSeen on 2026-12-25 in the proof of item 107 (load 20 to 39), each green alone: '
    '`propagationChangesNoAnswerOnTheReviewsFamily` (search target; each search has a 20 s limit: 97.9 s inside the '
    'list, 0.83 s alone) and `aTimerKeepsTickingWhileEveryCoreSolves` (liveness target). In the checkout\'s '
    'integration target all six corpus tests with the 240 s limit are red inside the list at a load of 23, every '
    'time; they are asked alone after an apply.\n')
print('HANDOFF, ledger and three memory files written')
