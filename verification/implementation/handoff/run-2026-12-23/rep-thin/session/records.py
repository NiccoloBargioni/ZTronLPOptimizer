import re, shutil, subprocess, textwrap, glob, os
R='/Users/admin/Documents/ZTronLPOptimizer'; H=R+'/verification/implementation/handoff/run-2026-12-23'
V='/private/tmp/claude-501/s/973375732238/scratchpad'; N='/private/tmp/claude-501/s/149215044765/scratchpad'
M='/Users/admin/.claude/projects/-Users-admin-Documents-ZTronLPOptimizer/memory'
now=subprocess.run(['date','-u','+%H:%M'],capture_output=True,text=True).stdout.strip()
def has(folder,name):
    return any(name in open(f,errors='replace').read() for f in glob.glob(folder+'/whole-*-names.txt'))
ill='theLargerIllConditionedSearchesHoldNoFalseCutoff'
ill_now, ill_before = has(H+'/rep-thin/prove',ill), has(H+'/rep-row16/prove',ill)
ill_text = ('it is in none of the session\'s whole lists, of before or of now, so the lists do not run it' if not (ill_now or ill_before)
            else 'in the session\'s lists it is %s before and %s now' % ('red' if ill_before else 'not red', 'red' if ill_now else 'not red'))
head = ('115. **A fall thinner than the measure of an optimum sees (row 11 of the open high findings): repaired and proven. '
 'Behind an optimal answer whose reduced costs leave room for a fall a ray is looked for, and "unbounded" is said only with a ray '
 'that holds with no tolerance** (pass `rep-thin`, brief `rep-thin.md`; Opus 5.6 at max effort, 22:48 UTC on 2026-12-25 to 00:24 UTC '
 'on 2026-12-26; its kit, 8 files, 4 of them sources, is kept in `rep-thin/pass/kit/`; proven by the session 00:27 to 01:09 UTC, in '
 'the checkout since 01:11 UTC on 2026-12-26; papers `handoff/run-2026-12-23/rep-thin/`; Lean `verification/lean/FallBound.lean`, '
 'commit 90884ddf).')
parts = [
 '(a) **What was wrong.** An answer is optimal where no reduced cost has the wrong sign by more than a tolerance that grows with the '
 'terms of the cost. min −19.5·x1 + (19.5 − 3·2⁻²²)·x2 + x3 with x1 = x2, 1e8·x2 + x3 >= 0 and x >= 0 falls by 7.15e-7 for each unit '
 'along (1, 1, 0), beside terms of 39, for which the measure allows 3.9e-6: the solve without presolve answered "optimal" 0, where '
 'HiGHS 1.16.1 answers "unbounded" (`CertifiedPostsolveRepairFindingTests/withoutPresolveAFallNoEngineSeesIsNoOptimum`, both methods). '
 'The default search gave a whole model that falls by 4.47e-8 for each unit "optimal" with the bound −4.47e-5, beside the whole point '
 '(65537, 65537, 65537, 65537, 65536), which meets every row exactly and has −2.9e-3 '
 '(`ThinFallSearchFindingTests/aModelThatFallsForEverIsNotGivenABound`, entry 1; entries 8 and 16 were green).',
 '(b) **What was built.** `Simplex.unlessItFallsForEver` (`Simplex+UnboundedClaims.swift`), the last step of both ends of a simplex '
 'solve (`Simplex.swift`). Where the answer is optimal, the problem arrived without scale factors, the checker accepts its point and '
 'the reduced costs leave room for a fall past the floor (`Simplex.mayFall`: the sum of what the wrong signs on sides that nothing '
 'stops can take off, taken up to 3 times, each time with the one before, and once more without 8 units of roundoff on a column\'s '
 'terms), the primal method runs from the answer\'s basis on the problem of the rays (every bound and side that is there at 0), not '
 'scaled, for at most 25 pivots. The answer becomes "unbounded", with its own point, the ray and a warning, only where that run ends '
 'unbounded and its ray holds in whole numbers with no tolerance (`CompiledLP.wholeRay(near:)`) and falls by more than the floor for '
 'each unit of its largest entry. In every other case the answer is as it was, with the iterations of the run counted. The floor of a '
 'solve is the dual tolerance: a fall within it stays an optimum, as HiGHS has it. At the root of the search (`BranchAndBound.swift`), '
 'where the whole relaxation was solved again as given and ended optimal, the same look runs with no floor; an unbounded root with '
 'integer columns goes to the search for one point, as before (§9.5). Three constants in `SimplexConstants`: `fallBoundPasses` 3, '
 '`fallRounding` 8, `rayIterations` 25. No public declaration is new.',
 '(c) **Proven by the session.** Every changed source line read. Three mutants, each built and asked the kit\'s filter. The look '
 'taken out of the solves: the first finding, `theFallOfThePairIsFoundBehindTheOptimalEnd`, '
 '`aMaximizationThatRisesForEverIsNoOptimumEither` and `mostThinFallsAreFound` red again. The look taken out of the search\'s root: '
 'the second finding, `theLoopIsUnboundedWithAPointAndARay` and `nothingIsCalledUnboundedWithoutARayThatHolds` red again. The floor '
 'of a solve at 0: `aFallWithinTheToleranceIsStillAnOptimum` and `aSolveKeepsTheAnswerThatTheSearchDoesNot` red. No name that had to '
 'be red was green. The whole lists against those of item 114: Core 123, InteriorPoint 15, CPSAT 3, Integration 2, pins 1, Numerics '
 '27, the same names; Simplex 93 → 93 (gone: the finding; new: the test of (e) 1); search target 311 → 313 (gone: the finding and a '
 'name that flips; new: the tests of (d) and (e) 2, `theObservedEngineIsTheSearchOfSimplexItself`, green alone, and the name of (g) '
 '1); Optimizer 16 → 17 (the session\'s test of item 114, added after those lists). At the apply: 8 files, the checkout and the '
 'release runner built, the filter\'s red names those of the lane, the integration list new only by `columnIsTheDefaultReading` (item '
 '113), lint 91 lines as before. `FallBound.lean` compiled by the session with the 4.36.0 binary without a warning or an error.',
 '(d) **A test that was green is red, and is left as it is.** `SearchRepair4Tests/withoutAProvedRayNothingIsCalledUnbounded` ends by '
 'asking "optimal" of the loop with entry 1, the model of the second finding, whose test forbids it: one of the two is red whatever '
 'is built. The pass left it unedited and wrote the corrected twin '
 '`ThinFallSearchRepairTests/nothingIsCalledUnboundedWithoutARayThatHolds`. The old one stays red until the owner has had this.',
 '(e) **Left open, each medium by the pass\'s grade.** 1. `ThinFallLeftFindingTests/aFallPastTheToleranceIsNoOptimum`, red: of 141 '
 'answers that were optimal beside a fall past the tolerance (200 seeded models, both methods, with presolve and without) 15 keep '
 'their "optimal", because the run among the rays ends by its own tolerance or its 25 pivots; the family test `mostThinFallsAreFound` '
 'pins 4, 4, 4 and 3 wrong optima where there were 36, 37, 34 and 34. 2. '
 '`ThinFallLeftSearchFindingTests/aSearchWithInteriorPointNodesGivesNoBoundEither`, red: a search whose nodes the interior point '
 'solves still gives the bound; its answers carry no reduced costs for the look. 3. Without a test: the interior point alone answers '
 'the first model unbounded with presolve and "optimal" 0 without, and the second "optimal" −4.47e-8 both ways (the pass\'s '
 '`probe8.log`).',
 '(f) **For the owner.** 1. The repair of the second finding goes beyond HiGHS. HiGHS 1.16.1 answers that model "Optimal −4.47e-8", '
 'as an LP and as a MIP, in all 6 runs of the pass, so the brief\'s "unbounded on both models" was wrong for it. The search now '
 'answers "unbounded" with a point and a ray, and a solve of the same numbers as an LP keeps "optimal" '
 '(`aSolveKeepsTheAnswerThatTheSearchDoesNot`). Mixed models with a column that nothing stops and a cost of −1e-9 or −5e-8 move the '
 'same way: "optimal" 0 before, "unbounded" now, HiGHS "Optimal 0". The search\'s floor is one argument (`byMoreThan: 0` in '
 '`BranchAndBound.swift`); with the dual tolerance there the second finding is red again and the answers are HiGHS\'s. Taken as built '
 'by the session, by the brief and by the rule that a high finding is repaired; the owner\'s to overrule. 2. Cost, the pass\'s '
 'measurement, not taken again by the session: 0.20 % of the solve time on 2,000 seeded LPs by four configurations in debug; 0.35 % '
 'on 665 of them with optimized modules, where the primal method alone is over the brief\'s 1 % (2.1 % with presolve, 1.2 % without, '
 'on solves of 0.3 to 0.7 ms); netlib at most 0.065 %, with no ray looked for. 3. The pass\'s runs, not taken again: the statuses and '
 'objectives of 8,000 seeded solves with an optimum are the same to the last bit; two pinned lists of searches (2,640 and 48) are the '
 'same line for line; `supportcase35` without presolve by the primal method was "optimal" −76,800 and is "unbounded" with a whole ray '
 'of 5 entries.',
 '(g) **Names outside the kit.** 1. `SearchRepairTests/searchesWithAnUnresolvedLeafAgree` is new in the search target\'s list and red '
 'alone, with the kit in the lane and without it in the checkout (twice, 20 issues each: the runs with two threads do not give the '
 'status and objective of the deterministic run). It was green in the lists of item 114, taken on the same sources. It is not this '
 'kit\'s; not traced, not graded. 2. The pass names `theLargerIllConditionedSearchesHoldNoFalseCutoff` as red on its base too (a '
 'pinned digest that an item applied after 2026-12-24 10:16 UTC moved; 0 false cutoffs): ' + ill_text + '. It names three more that '
 'flip under load (`theReviewersTwoModelsUnderEachRepair`, `aDeterministicSearchIsTheSameEachTimeInOneProcess`, '
 '`thePrimalSearchHoldsNoIncumbentBelowTheOptimum`). 3. A lapse that the pass reports: a measurement of its own ran for about 35 s '
 'after it had released the build lock at 23:47:03 UTC.',
]
w=lambda t,first: textwrap.fill(t,width=92,initial_indent=first,subsequent_indent='    ',break_long_words=False,break_on_hyphens=False)
item = w(head,'') + '\n' + '\n'.join(w(p,'    ') for p in parts) + '\n'
open(V+'/thin/spec-item-115.md','w').write(item)
# 1. specification
spec=R+'/SPECIFICATION-v0.2.md'; shutil.copy(spec,V+'/thin/SPECIFICATION-before-115.md')
s=open(spec).read(); anchor='## Appendix A'; assert s.count('\n'+anchor)==1 and '\n115. **' not in s
i=s.index('\n'+anchor)+1; s=s[:i]+item+'\n'+s[i:]; open(spec,'w').write(s)
print('spec: item 115 at line', s[:s.index('\n115. **')+1].count('\n')+1, '; Appendix A at line', s[:s.index('\n'+anchor)+1].count('\n')+1, ';', item.count('\n'), 'lines')
# 2. inventory
inv=H+'/open-high-findings.md'; shutil.copy(inv,V+'/thin/open-high-findings-before-115.md')
L=open(inv).read().split('\n'); k=[j for j,l in enumerate(L) if re.match(r'\|\s*11\s*\|',l)]; assert len(k)==1
L[k[0]]=('| 11 | A fall thinner than the optimality measure sees | `presolve: false`; the search | '
 '`CertifiedPostsolveRepairFindingTests/withoutPresolveAFallNoEngineSeesIsNoOptimum`, '
 '`ThinFallSearchFindingTests/aModelThatFallsForEverIsNotGivenABound`: green, unedited, since the kit | '
 '**REPAIRED AND PROVEN, in the checkout since 01:11 UTC on 12-26 (§13.17 item 115; kit `rep-thin/pass/kit/`, 8 files; Lean '
 '`FallBound.lean`, commit 90884ddf).** Behind an optimal answer whose reduced costs leave room for a fall a ray is looked for (at '
 'most 25 pivots); "unbounded" only with a ray that holds in whole numbers. Three mutants red where they had to be. **Left:** an older '
 'test that was green is red (`withoutAProvedRayNothingIsCalledUnbounded`, the model of the second finding; corrected twin in the '
 'kit); two medium findings with failing tests (15 of 141 thin optima kept; interior point nodes); the search goes beyond HiGHS on '
 'the second finding (HiGHS: optimal −4.47e-8), one argument turns it back, the owner\'s to overrule. |')
text='\n'.join(L).rstrip('\n')+('\n\n**Row 11 was rewritten at the apply of the kit of pass `rep-thin` (01:11 UTC on 2026-12-26; §13.17 item 115; written '+now+' UTC).** '
 'No new row: the two findings that the pass left are medium and have their failing tests. Next in the queue: `rep-pre18.md` (row 13), `rep-def01h2.md` (row 9), '
 '`rep-cuts.md` (row 14), briefs for rows 20 and 21, the pin bisect, the paused TRE-03 group review, then the spec rows from DEF-13.1.\n')
open(inv,'w').write(text); print('inventory: row 11 rewritten')
# 3. hand-off
ho=R+'/verification/implementation/HANDOFF.md'; shutil.copy(ho,V+'/thin/HANDOFF-before-115.md')
L=open(ho).read().split('\n'); k=[j for j,l in enumerate(L) if 'THE NEWEST PARAGRAPH' in l]; assert len(k)==1, k
L[k[0]]=L[k[0]].replace(' (THE NEWEST PARAGRAPH)','',1)
para=('**Added '+now+' UTC, 2026-12-26 (THE NEWEST PARAGRAPH): the kit of pass `rep-thin` (row 11) is in the checkout since 01:11 UTC, proven; §13.17 item 115; '
 '`verification/lean/FallBound.lean` committed alone as 90884ddf; nothing pushed. NO TASK IS RUNNING; lane = checkout.** In order: the pass handed back at 00:24 UTC '
 '(Fable week 87 %); papers to `H/rep-thin/pass/` (its kit in `pass/kit/`); every source line read; the Lean file compiled clean; `zsh W/tools/prove-kit.sh V/thin/prove.cfg` '
 '00:27 to 01:09 UTC (three mutants, each red where it had to be; the lists are in `H/rep-thin/prove`, which is the BEFORE folder of the next proof); '
 '`zsh V/tools/apply-kit.sh V/thin/prove.cfg` 01:10 to 01:17 UTC (integration new only by `columnIsTheDefaultReading`, known). The session\'s files of this cycle are '
 'copied to `H/rep-thin/session/` (`prove.cfg`, mutants, `prove.out`, `apply.out`, `spec-item-115.md`, copies of before). **Told to the owner once, in the message of '
 'that hour (do not ask again unless taken up):** item 115 (d), an older green test is red on purpose (`withoutAProvedRayNothingIsCalledUnbounded`); (f) 1, the search '
 'goes beyond HiGHS on the second finding, and one argument (`byMoreThan: 0` in `BranchAndBound.swift`) turns it back; (e), two medium findings left with failing tests; '
 '(g) 1, `searchesWithAnUnresolvedLeafAgree` is red alone without the kit too, not traced. **Queue, one task at a time:** `rep-pre18.md` (row 13), `rep-def01h2.md` '
 '(row 9), `rep-cuts.md` (row 14), briefs for rows 20 and 21, the pin bisect, the paused TRE-03 group review (a new agent from `grp-tre03/STATE-paused.md`), then the '
 'spec rows from DEF-13.1 (`python3 -I Scripts/step.py status`). A pass is started as the paragraph of 22:46 UTC says, with `rep-thin/prove` as the lists folder. '
 '**Usage:** Fable week 89 % at 01:19 UTC on 12-26 (87 % at the hand-back: this cycle of audit, proof, apply and records cost about 3 points on a context of 100k to '
 '190k tokens, after a compaction), all models 73 %; both reset 2026-12-31 02:00 UTC. Pause at 95 %; no audit is begun at 93 % or more.')
L[k[0]+1:k[0]+1]=['',para]; open(ho,'w').write('\n'.join(L)); print('handoff: newest markers', '\n'.join(L).count('THE NEWEST PARAGRAPH'), 'at line', k[0]+3)
# 4. ledger
open(N+'/ledger.md','a').write('- 2026-12-26 '+now+' UTC: kit of pass rep-thin (row 11) proven (prove-kit 00:27 to 01:09 UTC, mutants A, B, C red where they had to be) and applied (01:10 to 01:17 UTC, in the checkout since 01:11); §13.17 item 115 written; row 11 of the inventory rewritten; FallBound.lean committed alone as 90884ddf; nothing pushed; lane = checkout; no task running; Fable week 89 % at 01:19 UTC, all models 73 %.\n')
# 5. memory
mf=M+'/unattended-run-2026-12-23.md'; m=open(mf).read(); c=m.count('(THE NEWEST)'); m=m.replace(' (THE NEWEST)','')
m=m.rstrip('\n')+('\n\n**State at '+now+' UTC on 2026-12-26 (THE NEWEST).** Row 11 repaired, proven and in the checkout since 01:11 UTC (item 115; `FallBound.lean` committed as 90884ddf); '
 'no task running; lane = checkout; HANDOFF.md paragraph "Added '+now+' UTC, 2026-12-26". Told to the owner once in the message of that hour (do not ask again unless taken up): the older test '
 '`withoutAProvedRayNothingIsCalledUnbounded` is red on purpose (the model of the finding); the search\'s "unbounded" on a fall under the dual tolerance goes beyond HiGHS, and one argument '
 '(`byMoreThan: 0` in `BranchAndBound.swift`) turns it back: taken alone, the owner\'s to overrule; two medium findings left red; `searchesWithAnUnresolvedLeafAgree` red alone without the kit too, not traced. '
 'Fable week 89 % at 01:19 UTC, all models 73 %. **Learned:** right after a compaction a whole cycle of audit, proof, apply and records cost about 3 points of the Fable week (5 to 10 on a full context): '
 'check the context in `get_usage` and prefer to audit early in a context. Name the files in a grep over a folder of logs: a `*` there printed 1.8 MB.\n')
open(mf,'w').write(m); print('memory: old newest markers removed', c)
ix=M+'/MEMORY.md'; t=open(ix).read()
reps=[('"Added 22:47 UTC, 2026-12-25"','"Added '+now+' UTC, 2026-12-26"'),('items 100 to 114 in the checkout','items 100 to 115 in the checkout'),
 ('rows 5 and 16 repaired on 12-25','rows 5, 16 and 11 repaired by 12-26'),
 ('the one running task is the repair pass `rep-thin` (row 11, back by 00:51 UTC on 12-26), then rows 13, 9, 14','no task running; next the repair passes for rows 13, 9, 14'),
 ('Fable week 82 % at 22:47 UTC on 12-25','Fable week 89 % at 01:19 UTC on 12-26')]
for a,b in reps:
    print('index:', t.count(a), 'x', a[:40]); t=t.replace(a,b)
open(ix,'w').write(t)
print([l for l in t.split('\n') if 'unattended-run-2026-12-23' in l][0][150:620])
