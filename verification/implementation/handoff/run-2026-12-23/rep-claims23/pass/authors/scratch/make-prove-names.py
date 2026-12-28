# writes S/authors/mutants/prove-names.zsh from the logs in which the names were seen red
import subprocess,os,sys
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23'
def names(log):
    r=subprocess.run(['zsh','/private/tmp/claude-501/s/523035753280/scratchpad/run/tools/names.sh',log],capture_output=True,text=True)
    return {x for x in r.stdout.split('\n') if x.strip()}
always=names(S+'/logs/own-5.log')
M=[('fix-out',['fix-out.log'],'the fix taken out: Simplex.swift as it was, nothing is held against a proof (what the tests name stays declared)'),
 ('after-a-proof',['build-3-mutant-after-a-proof.log'],'further runs are asked after a proved optimum of the run without scaling too'),
 ('without-the-checker',['build-3-mutant-without-the-checker.log'],'an optimum is proved by its duals alone, whatever its point misses'),
 ('without-the-duals',['build-3-mutant-without-the-duals.log'],'an optimum is proved by a point that the checker accepts, whatever its duals say'),
 ('scaled-claim',['build-3-mutant-scaled-claim.log'],'an "infeasible" is held against further runs where the scaled run had not ended optimal; and a claim that\n#                        stands is asked again after its own step (`claim == nil` out)'),
 ('no-warning',['build-3-mutant-no-warning.log'],'neither of the two warnings is written'),
 ('any-proof',['build-3-mutant-any-proof.log'],'an optimum is replaced by whatever is proved beside it, however near the two are'),
 ('claim-unasked',['build-3-mutant-claim-unasked.log'],'an "infeasible" is replaced by whatever is proved beside it: its certificate is not asked'),
 ('floors-and-sides',['build-3-mutant-no-floors.log','build-3-mutant-stored-sides.log','build-4-mutant-identity-too.log'],'a proved optimum below the floor of the duals counts; the certificate is read with the sides as they are\n#                        stored; and the step after a presolve by the rules of v0.1 is asked of the identity presolve instead')]
# names that no build has shown red: their tests are newer than the last build with switches
UNSEEN={'scaled-claim':['aClaimOfThePresolvedProblemThatStandsIsAskedOnce()'],
        'floors-and-sides':['aClaimAfterThePresolveOfV01IsHeldAgainstAProofToo(s:method:isWithinRounding:)'],
        'fix-out':['aClaimOfThePresolvedProblemThatStandsIsAskedOnce()','aClaimAfterThePresolveOfV01IsHeldAgainstAProofToo(s:method:isWithinRounding:)']}
OLD={'aClaimAfterThePresolveOfV01IsHeldAgainstAProofToo()'}   # the name that this test had until build 4
F='ProofBesideAnAnswerTests|ProvedAnswersTests|LostAnswersFindingTests|ClaimOfTheScaledRunFindingTests|SecondSolveLostAnswerFindingTests'
seen={}
for n,logs,_ in M:
    red=set()
    for l in logs:
        p=S+'/logs/'+l
        if not os.path.exists(p): print('MISSING',l); continue
        red|=names(p)
    seen[n]=red-always-OLD
    if not seen[n]: print('NOT SEEN RED',n)
out=[]
out.append('# The names that have to be red under each change (one folder each beside this file, the kit with the files of its folder over it), as a test')
out.append('# list prints them. Seen red on 2026-12-28 by the pass: fix-out in its proof build, the folder as it is; the others in builds 3 and 4, in which')
out.append('# every change stood behind a switch at its place in the real source files (S/logs/build-3-mutant-<name>.log, build-4-mutant-<name>.log), but')
out.append('# for these names, which no build has shown red, because their tests are newer than the last build with switches:')
out.append('#   aClaimOfThePresolvedProblemThatStandsIsAskedOnce()  under scaled-claim (its second change) and fix-out')
out.append('#   aClaimAfterThePresolveOfV01IsHeldAgainstAProofToo(s:method:isWithinRounding:)  under floors-and-sides (its third change) and fix-out')
out.append('# The filter that asks all of them:')
out.append("F='%s'"%F)
out.append('# Red with the kit too, and so in no list below:')
out.append('#   onlyAnOptimumOfTheSolveWithoutPresolveIsTaken(s:method:)      its case 24773 pins the "infeasible" of row 23 (the twin with the right')
out.append('#                                                                 answer is theSolveWithoutPresolveThatIsAskedLastAnswers24773())')
out.append('#   aHealthyProgramIsNotCalledInfeasibleByItsScaledRun(s:method:) a bare failing test of the kit')
out.append('#   aHealthyProgramIsNotLostToAnUnboundedClaimThatNoRayProves(s:method:), theRunWithoutScalingDoesNotGoInACircleToItsLimit(),')
out.append('#   anOptimumThatNoPointIsWorthIsReplacedOnTheMixedModelToo()     the bare failing tests of item 119 (e) 3 to 5')
out.append('# The changes:')
for n,_,t in M: out.append('#   %-20s %s'%(n,t))
out.append('MUTANTS=('+' '.join(n for n,_,_ in M)+')')
for n,_,_ in M:
    out.append('MUTANT_FILES[%s]=%s/authors/mutants/%s'%(n,S,n))
    out.append('MUTANT_NAMES[%s]="%s"'%(n,' '.join(sorted(seen[n]|set(UNSEEN.get(n,[]))))))
open(S+'/authors/mutants/prove-names.zsh','w').write('\n'.join(out)+'\n')
for n in seen: print(n,len(seen[n]),sorted(seen[n]))
