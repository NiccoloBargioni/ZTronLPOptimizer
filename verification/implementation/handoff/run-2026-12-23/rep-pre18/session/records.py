import sys, shutil, subprocess, textwrap, os
R='/Users/admin/Documents/ZTronLPOptimizer'; H=R+'/verification/implementation/handoff/run-2026-12-23'
V='/private/tmp/claude-501/s/973375732238/scratchpad'; N='/private/tmp/claude-501/s/149215044765/scratchpad'
M='/Users/admin/.claude/projects/-Users-admin-Documents-ZTronLPOptimizer/memory'
applied, apply_note, usage = sys.argv[1], sys.argv[2], sys.argv[3]
now=subprocess.run(['date','-u','+%H:%M'],capture_output=True,text=True).stdout.strip()
for name, lemma in (('SideRounding.lean','moved_certificate_proves'),('FallBound.lean','the_fall_is_at_most')):
    print(name, lemma, 'found' if lemma in open(R+'/verification/lean/'+name).read() else 'NOT FOUND')

head = ('116. **A mapped certificate that passes is solved again (row 13 of the open high findings, group PRE-18): repaired and '
 'proven. A claim of the presolved problem that its certificate, mapped back, proves on the problem as given beyond the tolerances '
 'is the answer, and nothing is solved again** (pass `rep-pre18`, brief `rep-pre18.md`; Opus 5.6 at max effort, 01:22 to 02:44 UTC '
 'on 2026-12-26; its kit, 5 files, 2 of them sources, is kept in `rep-pre18/pass/kit/`; proven by the session 02:50 to 03:22 UTC, '
 'in the checkout since ' + applied + ' UTC on 2026-12-26; papers `handoff/run-2026-12-23/rep-pre18/`; no new mathematics and no '
 'Lean file: the comments cite `moved_certificate_proves` in `SideRounding.lean` and `the_fall_is_at_most` in `FallBound.lean`, '
 'both there).')
parts = [
 '(a) **What was wrong.** `Simplex.certificateSolve(after:reducedStatus:)` reads the rules that presolve used and the status of the '
 'reduced run and never the ray, and its two callers (`Simplex.solveReduced`, `InteriorPoint.certifiedOnTheOriginal`) solved the '
 'problem as given again whenever it answered. Measured by the pass on its base: 162 of the finding\'s 1,200 random solves and 81 '
 'of 600 with the interior point were made twice, and every solve of the planted models (1,000 of 1,000 with each method). Under a '
 'time limit the second solve could end `noSolution(.timeLimit)` where the first run held a checked claim '
 '(`ReviewPRE18MappedCertificateFindingTests/aMappedCertificateThatPassesIsNotSolvedAgain`).',
 '(b) **What was built.** `Simplex.mappedCertificate(of:by:presolve:on:)` (`Simplex.swift`) measures the claim of the reduced '
 'problem, mapped back, on the problem as given, and says one of three things. `fails`: no ray, or one that does not pass the '
 'engine\'s own checks; solved again, as before. `passes`: it passes the checks that a claim of the second solve itself gets, with '
 'their tolerances (`farkasCheck` and `reducedClaimIsWithinRounding` for "infeasible"; `rayCheck` at the dual feasibility tolerance '
 'from a point that the engine\'s rule and the checker accept for "unbounded"); solved again, but a second solve that ends '
 '`noSolution` no longer takes the claim away: the claim is the answer then, with the counts of both runs and the new warning '
 '`mappedClaimStandsWarning`. `proves`: not solved again. An "infeasible" proves where its certificate still holds with every side '
 'and bound moved out by the larger of the checker\'s 1e-6 and 10 times the feasibility tolerance, of the largest of 1, the bound '
 'and the terms at the run\'s point, and leaves out nothing but rounding. An "unbounded" proves where a ray holds with no tolerance '
 '(`CompiledLP.wholeRay(near:)` or `hasRayWithNoTolerance`) and the objective falls along it by more than 1e-6 of the sizes of its '
 'costs and entries. Where presolve recorded a column that improves forever and that column\'s ray is not proved, the run\'s own '
 'ray is tried. Nothing `proves` for a problem that arrived with scale factors or for a caller whose tolerance is as wide as the '
 'checker\'s. The interior point asks the same function of its crossover\'s record (`InteriorPoint.swift`). Every claim still goes '
 'through the later steps of a solve, the one of item 115 among them, which acts on "optimal" only. No public declaration is new; '
 'the text of `certificateSolveWarning` changed after the words that tests look for.',
 '(c) **Why the check is stricter than the brief asked.** The brief\'s words were that a certificate that passes the engine\'s own '
 'check is the answer. Measured by the pass before it built anything: that moves optima. Both models of '
 '`ReviewPRE14GroupMergedScaleFindingTests` go from "optimal" to "infeasible" with each engine, and of 6,000 models with nearly '
 'parallel rows 9 (dual), 14 (primal) and 14 (interior point) optima do, and 147 of the interior point\'s become "unbounded". Two '
 'other candidates moved 10 answers each and stayed out. The session\'s arithmetic on the first merged-scale model, by hand and '
 'not by a run: 300 times its second row against its third leaves 1.5e-8·x0 − 1.1e-16·x2 <= −9e-8 with x0 >= 0 and x2 <= 10, so '
 'the model has no point on the numbers as stored and has its optimum only within the tolerances; "infeasible" and "optimal" are '
 'each right in one of the two readings there.',
 '(d) **Proven by the session.** Every changed source line read; no high finding of the kit\'s own seen. Three mutants, each with '
 'both engines changed, built and asked the kit\'s filter. Every claim solved again: the finding, '
 '`theFindingsRandomModelsKeepTheirAnswersWithoutASecondSolve`, both `…PlantIsCertifiedByItsMappedRay`, '
 '`aProvedClaimIsOneSolveForItsCaller`, `aProvedClaimIsNotLostToATimeLimit`, `thePlantsAreCertifiedByTheirMappedRays` and '
 '`modelsTypedInDecimalsAreProvedUnboundedInOneSolve` red again. Every claim that passes taken for the answer (the brief\'s literal '
 'check): `aCertificateWithinTheTolerancesTakesNoOptimum` of both targets, `aStoppedSecondSolveWithAPointKeepsItsAnswer` and '
 '`aThinFallStillGetsTheSecondSolve` red, and the three `…WithItsDefaultPresolveFindsThePoint` tests of the merged-scale models '
 'with them. A stopped second solve takes the claim away: `aClaimThatPassesStandsWhereTheSecondSolveIsStopped`, '
 '`aClaimThatPassesStandsWhereTheDeadlineStopsTheSecondSolve`, `anInfeasibleThatPassesStandsWhereTheSecondSolveIsStopped` and '
 '`aClaimThatStandsKeepsTheEventsOfItsRun` red. No name that had to be red was green. The kit\'s filter: 13 red names, each '
 'expected (the 4 of (f), 7 of (e), and 2 older findings). `theNearlyParallelModelsKeepTheirAnswersAndProofs`, whose pin of 134 '
 'second solves the pass could not run in a build, is green. The whole lists against those of item 115: Core 123, Optimizer 17, '
 'CPSAT 3, Integration 2, pins 1, Numerics 27, the same names; Simplex 93 → 99 (gone: the finding and '
 '`aWarmStartThatDoesNotFitIsWarnedOnce`; new: 2 of (f) and 6 of (e)); InteriorPoint 15 → 17 (gone: '
 '`theSecondSolvesRecordHoldsEachWarningOnce`; new: 2 of (f) and 1 of (e)); search target 313 → 316 (gone: four names that flip, '
 '`searchesWithAnUnresolvedLeafAgree` among them; new: 5 of (e) and two clock tests of feasibility jump, which the kit does not '
 'touch: `aDeadlineEndsTheRun`, a finding test in the list of names that flip, red alone at a load of 9, and '
 '`aDeadlineReturnsTheCandidatesFoundSoFar`, green alone). ' + apply_note,
 '(e) **Twelve tests that were green are red, and are left as they are.** Each pins the second solve, its warning or its counts on '
 'a model that is proved in one solve now; none is edited, and the kit has a green twin for each. '
 '`PresolveCertificateTests/anInfeasibleReducedProblemIsCertifiedOnTheOriginal` and '
 '`/anUnboundedReducedProblemIsCertifiedOnTheOriginal`, `InteriorPointPresolveCertificateTests/theInteriorPointCertifiesOnTheOriginal`, '
 '`ReviewPRE18SimplexConfirmationTests/theSecondSolveAndItsCaller` and '
 '`ReviewDEF00GroupConfirmationTests/theSolveWithoutPresolveReportsAnEventOnce` want the warning of the second solve; '
 '`ReviewPRE18SimplexConfirmationTests/theDefaultSolveAgreesWithTheSolveWithoutPresolve` counts 162 second solves where there are '
 '0; `ReviewPRE18SimplexGapTests/theCertificateSolveKeepsTheDeadline` wants `noSolution(.timeLimit)`, the loss that the finding '
 'names; `UnboundedByAToleranceRayFamiliesTests/modelsTypedInDecimalsAreProvedUnbounded` pins iterations (3,826 → 3,187 dual, 3,134 '
 '→ 2,201 primal) and whole-number rays (274 and 286 → 374 and 375), `/largerModelsTypedInDecimalsAreProvedUnboundedToo` wants at '
 'most 3 whole-number rays where there are 6, and `/noUnboundedAnswerIsWithoutAProofAndWithoutAWord`, '
 '`LeftOutColumnsFamiliesTests/noModelThatTheStepReachesIsCalledInfeasible` and '
 '`UnboundedPointFamiliesTests/theFurtherModelsHaveAProvedAnswerOrSayThatTheyHaveNone` pin how often later steps run, which one or '
 'two models need less. For the last five the pass compared 5,124 default solves one by one: no status and no objective moved and '
 'no claim lost its proof. They stay red until the owner has had this.',
 '(f) **Left open, each with a failing test.** Two low findings turned green without being repaired, because their models are '
 'solved once now (`aWarmStartThatDoesNotFitIsWarnedOnce`, `theSecondSolvesRecordHoldsEachWarningOnce`); two more stay red and no '
 'longer reach a second solve on their own models. Four bare failing tests hold the four on a model that is still solved twice: '
 '`MappedCertificateOpenFindingTests/aWarmStartThatDoesNotFitIsWarnedOnceInASecondSolve` (low), '
 '`/aStopInTheSetUpOfASecondSolveKeepsTheEventsOfTheFirst` (low), '
 '`InteriorPointMappedCertificateOpenFindingTests/aSecondSolvesRecordHoldsEachWarningOnce` (low) and '
 '`/aSecondSolveKeepsTheTimeLimitOfTheFirst` (medium: the interior point\'s second solve starts a time limit of its own; an answer '
 'after 1.13 s under a limit of 1 s).',
 '(g) **The pass\'s numbers, not taken again by the session.** Base against kit, answer by answer: 237,206 solves, 100,916 of them '
 '"optimal", none moved. Second solves: the finding\'s random models 81 → 0 with each method, 3,000 further random models 420 → 0, '
 'the plants 1,000 → 0 (interior point 400 → 0), models typed in decimals 2,273 → 12, 10 and 12, nearly parallel rows on 20,000 '
 'seeds 3,019 → 1,793 (dual); the two merged-scale models keep theirs. 24 statuses changed, none from "optimal", each checked by '
 'the pass in exact arithmetic on the numbers as stored. Interior point, "infeasible" to "unbounded" on five models that are '
 'unbounded as stored: wrong before, right now. Interior point, a numerical failure to a claim that is right on two. Interior '
 'point, `noSolution` to "infeasible" by a claim that stands on five: none has a point as stored, but three (seeds 4445, 15347, '
 '15704) have an optimum once the sides are moved by 1e-7, and on 15347 both simplex methods say "optimal"; the answer\'s warning '
 'says that the claim is not shown to hold beyond the tolerances. Thin models, `noSolution` or a failure to "unbounded" on 12 solves '
 'of 11 models: 3 are unbounded as stored, 8 miss a point by at most 4e-12. Time, debug build, medians of 8 rounds: the plants '
 '1.170 → 0.812 s (dual), 0.989 → 0.721 s (primal), 3.115 → 1.714 s (interior point); random models 0.181 → 0.171 s (dual). The '
 'check itself takes 0.3 to 5 % of one solve, and is paid beside the second solve where a claim only passes.',
 '(h) **Decided without the owner, and the owner\'s to overrule.** 1. The stricter check of (c), by the pass; taken by the session. '
 '2. A claim that only passes stands where the second solve ends without an answer, which is what the brief asked. So the two '
 'merged-scale models and one other answer "infeasible" with a warning when they are stopped in the second solve and "optimal" when '
 'they are not (pinned green in `anInfeasibleThatPassesStandsWhereTheSecondSolveIsStopped`). The session does not grade this a '
 'finding against the kit: "infeasible" is right on the numbers as stored, and before the kit the answer there was `noSolution`. '
 'One guard in each engine turns it back (the third mutant). 3. A second solve that is stopped with a point in hand keeps its '
 'answer, also over an "unbounded" that passes. 4. §7.5 says that the problem is solved again whenever a rule beyond v0.1 fired '
 'and the reduced problem ended with a claim; it is to be read with this item: where the mapped claim is not proved on the problem '
 'as given beyond the tolerances. The sentence of §7.5 is not edited, and the comment in `PresolveRules+DominatedColumns.swift`, '
 'lines 65 to 67, is dated by this and not changed. 5. Not checked by anyone: release builds, MIPLIB models, claims on models '
 'beyond 291 columns. That no optimum lies beyond the margin of an "infeasible" that proves is measured (0 of 100,916) and not '
 'proved.',
]
item = textwrap.fill(head, width=92, subsequent_indent='    ') + '\n\n' + '\n\n'.join(
    textwrap.fill(p, width=92, initial_indent='    ', subsequent_indent='    ') for p in parts) + '\n\n'
open(V+'/pre18/spec-item-116.md','w').write(item)

# the specification
sp=R+'/SPECIFICATION-v0.2.md'; shutil.copy(sp, V+'/pre18/SPECIFICATION-before-116.md')
t=open(sp).read(); a='## Appendix A'; assert t.count('\n'+a)==1 and '\n116. ' not in t
t=t.replace('\n'+a, '\n'+item+a); open(sp,'w').write(t)

# the inventory
inv=H+'/open-high-findings.md'; shutil.copy(inv, V+'/pre18/open-high-findings-before-116.md')
lines=open(inv).read().split('\n'); k=[i for i,l in enumerate(lines) if l.startswith('| 13 |')]; assert len(k)==1
lines[k[0]] = ('| 13 | A mapped certificate that passes is solved again (PRE-18) | default LP solve; time only | '
 '`ReviewPRE18MappedCertificateFindingTests/aMappedCertificateThatPassesIsNotSolvedAgain`: green, unedited, since the kit | '
 '**REPAIRED AND PROVEN, in the checkout since ' + applied + ' UTC on 12-26 (§13.17 item 116; kit `rep-pre18/pass/kit/`, 5 files; no '
 'Lean file, no new mathematics).** A claim of the presolved problem whose mapped certificate holds beyond the tolerances is the '
 'answer and is not solved again; one that only passes is solved again and stands if that solve ends without an answer. Three '
 'mutants red where they had to be. **Left:** 12 older tests that were green are red (they pin the second solve, its warning or its '
 'counts; twins in the kit); four failing tests for open findings on a model still solved twice (1 medium, 3 low); the answer of two '
 'merged-scale models depends on whether the second solve is stopped (item 116 (h) 2); §7.5\'s sentence not edited |')
text='\n'.join(lines).rstrip('\n')+('\n\n**Row 13 was rewritten at the apply of the kit of pass `rep-pre18` (' + applied + ' UTC on 2026-12-26; '
 '§13.17 item 116; written ' + now + ' UTC).** No new row. Next in the queue: `rep-def01h2.md` (row 9), `rep-cuts.md` (row 14), briefs '
 'for rows 20 and 21, the pin bisect, the paused TRE-03 group review, then the spec rows from DEF-13.1. **The run is stopped for '
 'the usage limit (Fable week ' + usage + ' %) until the reset on 2026-12-31 02:00 UTC or the owner\'s word.**\n')
open(inv,'w').write(text)

# the hand-off
hp=R+'/verification/implementation/HANDOFF.md'; shutil.copy(hp, V+'/pre18/HANDOFF-before-116.md')
t=open(hp).read(); mk='THE NEWEST PARAGRAPH'; assert t.count(mk)==1
i=t.index(mk); j=t.find('\n\n',i)
old=t[:j].replace('Added 03:05 UTC, 2026-12-26:','Added 02:50 UTC, 2026-12-26:').replace('The proof runs since 03:03 UTC','The proof ran from 02:50 to 03:22 UTC')
old=old.replace(mk,'older; superseded by the paragraph after it')
new=('\n\n**Added ' + now + ' UTC, 2026-12-26 (' + mk + '): row 13 is repaired, proven and in the checkout since ' + applied + ' UTC '
 '(§13.17 item 116). THE RUN IS STOPPED FOR THE USAGE LIMIT: Fable week ' + usage + ' %, reset 2026-12-31 02:00 UTC. No task is '
 'running; lane = checkout; nothing was committed for this item (no Lean file) and nothing is pushed.** Papers: '
 '`handoff/run-2026-12-23/rep-pre18/{pass,prove,apply,session}`; the lists of `rep-pre18/prove` are the BEFORE folder of the next '
 'proof. Proof: three mutants (`V/pre18/mutants`, copies in `rep-pre18/session`), every "must be red" line empty; the kit\'s filter '
 '13 red names, all expected; lists: Simplex 93 → 99, InteriorPoint 15 → 17, search target 313 → 316, the others the same names. '
 '**To tell the owner once (told in the session\'s message of this hour; do not ask again unless taken up):** (1) 12 tests that '
 'were green are red, unedited, each with a twin (item 116 (e)); (2) the check that skips the second solve is stricter than the '
 'brief\'s words, because the literal check moves optima to "infeasible"; (3) a claim that only passes stands when the second solve '
 'ends without an answer, so two merged-scale models answer "infeasible" with a warning when stopped there and "optimal" when not; '
 '(4) four failing tests for open findings (1 medium: the interior point\'s second solve starts its own time limit); (5) §7.5\'s '
 'sentence and a comment in `PresolveRules+DominatedColumns.swift` (lines 65 to 67) are dated and not edited; (6) release builds, '
 'MIPLIB and models beyond 291 columns were not run for this repair. **On restart (after the reset or on the owner\'s word):** read '
 'the usage; `zsh V/tools/start-pass.sh rep-def01h2 N/briefs/rep-def01h2.md <lock> 125 rep-pre18/prove` (row 9), patch the start '
 'message (the "taken at" time; the "Red on purpose" paragraph with items 108 to 116 and the four names of item 116 (f)), one Opus '
 '5.6 agent at max effort; then `rep-cuts.md` (row 14), briefs for rows 20 and 21, the pin bisect, the paused TRE-03 group review '
 '(a new agent from `grp-tre03/STATE-paused.md`), then the spec rows from DEF-13.1. One task at a time. Names that flip seen '
 'today: `searchesWithAnUnresolvedLeafAgree` was red alone four times and is not red in the whole list of 03:04 UTC, so it still '
 'flips; `aDeadlineEndsTheRun` red alone at a load of 9.')
t=old+new+t[j:]; open(hp,'w').write(t); print('handoff markers', t.count(mk))

# ledger
open(N+'/ledger.md','a').write('\n- ' + now + ' UTC 2026-12-26: correction of the line before: the pass handed back 02:44, the proof ran 02:50 to 03:22 UTC '
 '(not 03:03). Kit of rep-pre18 (row 13) proven (3 mutants clean; Simplex 93->99, InteriorPoint 15->17, bb 313->316, others same) '
 'and applied, in the checkout since ' + applied + ' UTC; item 116 written; no Lean file, nothing committed; Fable week ' + usage +
 ' %, all models 75 %; RUN STOPPED for the usage limit until 2026-12-31 02:00 UTC or the owner\'s word. Next: rep-def01h2 (row 9).\n')

# memory
mp=M+'/unattended-run-2026-12-23.md'; t=open(mp).read(); assert t.count('(THE NEWEST)')==1
t=t.replace('(THE NEWEST)','(older)').rstrip('\n')+('\n\n**State at ' + now + ' UTC on 2026-12-26 (THE NEWEST).** Row 13 repaired, proven '
 'and in the checkout since ' + applied + ' UTC (item 116; pass `rep-pre18`; 2 sources, no Lean file, nothing committed). **The run is '
 'STOPPED for the usage limit: Fable week ' + usage + ' %, all models 75 %, both reset 2026-12-31 02:00 UTC.** No task running; lane = '
 'checkout. Restart from the HANDOFF paragraph "Added ' + now + ' UTC, 2026-12-26": next `rep-def01h2.md` (row 9) with BEFORE = '
 '`rep-pre18/prove`, then rows 14, 20, 21. Told the owner once in the message of that hour (do not ask again unless taken up): 12 '
 'green tests turned red, unedited, with twins; the check is stricter than the brief; a claim that only passes stands when the '
 'second solve is stopped (answer of two merged-scale models depends on the stop); four open-finding tests; §7.5 not edited. An '
 'offer was made once: start the Opus pass for row 9 before the reset, to be audited after it. `searchesWithAnUnresolvedLeafAgree` '
 'still flips (not red in the whole list of 03:04 UTC). What this cycle cost: Fable week 89 → ' + usage + ' % (context 106k → about '
 '220k tokens); a proof read with `grep -v "recorded an issue"` is the cheap way to read `prove.out`.\n')
open(mp,'w').write(t)
ip=M+'/MEMORY.md'; t=open(ip).read(); ls=t.split('\n'); k=[i for i,l in enumerate(ls) if 'unattended-run-2026-12-23.md' in l]; assert len(k)==1
ls[k[0]]=('- [Unattended run 2026-12-23](unattended-run-2026-12-23.md) — owner away: all Fable xhigh steps first, then high; every finding a '
 'failing test; high and critical repaired right away; lower ones mine to decide; **STOPPED for the usage limit on 2026-12-26 (Fable '
 'week ' + usage + ' %, resets 2026-12-31 02:00 UTC)**; restart from the HANDOFF.md paragraph "Added ' + now + ' UTC, 2026-12-26": items 100 '
 'to 116 in the checkout and proven (rows 5, 16, 11 and 13 repaired by 12-26; open high rows 9, 14, 20, 21); no task running; next the '
 'repair pass `rep-def01h2` (row 9), then rows 14, 20, 21; one offer made once (start the row 9 pass before the reset); decisions taken '
 'alone listed in the note')
open(ip,'w').write('\n'.join(ls)); print('index', sum('unattended-run-2026-12-23.md' in l for l in ls), 'memory markers', open(mp).read().count('(THE NEWEST)'))
# copies for the papers
os.makedirs(H+'/rep-pre18/session', exist_ok=True)
for f in ('prove.cfg','prove.out','apply.out','spec-item-116.md','records.py'):
    shutil.copy(V+'/pre18/'+f, H+'/rep-pre18/session/'+f)
shutil.copytree(V+'/pre18/mutants', H+'/rep-pre18/session/mutants', dirs_exist_ok=True)
print('item lines', item.count('\n'), 'written', now)
