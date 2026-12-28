"""prove-names.py: writes S/authors/mutants/prove-names.zsh from the logs of the mutants."""
import subprocess
N='/private/tmp/claude-501/s/523035753280/scratchpad/run'; S=N+'/rep-reduce21b'
WHAT=[('fix-out','the fix taken out: the search returns its first run, no rule sets the note (what the tests name stays declared)'),
('note-never','the presolve never says that it worked with a coarse end'),
('note-always','the presolve always says so (the count of 493 pins it)'),
('after-a-limit',"a run that a limit of the caller ended is made again"),
('after-optimal','a run that ends "optimal" is made again'),
('lost-point','the point of the first run is lost to a second run without one'),
('worse-point','... to a second run with a worse one'),
('contradiction','a first point further below the second bound than two objectives of one answer may differ is called optimal'),
('as-reduced','the second run reduces again, not as with .boundsOnly')]
LOG={m:S+'/logs/build-3-mutant-%s.log'%m for m,_ in WHAT}; LOG['fix-out']=S+'/logs/proof-tests.log'
OUT={'aPointSearchThatALimitEndedIsNotMadeAgain()','theDefaultSearchFindsTheOnePointThroughPrimalNodes()'}
o=["# The names that have to be red under each change (one folder each beside this file, the kit with the files of its folder over it), as a test",
"# list prints them. Seen red on 2026-12-28: fix-out in the proof build, the others in build 3 of the pass, in which every change stood behind a",
"# switch at its place in the real source files (S/logs/build-3-mutant-<name>.log). The filter that asks all of them:",
"F='ReducedAnswersThatStay|ReducedEndsFinding|SecondReducedRunTests|CoarseEndNote|ReducedEndsParts'",
"# One name of the kit is red with every change and without, a bare failing test: theDefaultSearchFindsTheOnePointThroughPrimalNodes() of",
"# OnePointThroughPrimalNodesFindingTests.swift (the filter does not ask it). The changes:"]
o+=['#   %-15s %s'%x for x in WHAT]
o.append('MUTANTS=(%s)'%' '.join(m for m,_ in WHAT))
for m,_ in WHAT:
    try: names=[x for x in subprocess.run(['zsh',N+'/tools/names.sh',LOG[m]],capture_output=True,text=True).stdout.split('\n') if x and x not in OUT]
    except Exception: names=[]
    o.append('MUTANT_FILES[%s]=%s/authors/mutants/%s'%(m,S,m)); o.append('MUTANT_NAMES[%s]="%s"'%(m,' '.join(names)))
open(S+'/authors/mutants/prove-names.zsh','w').write('\n'.join(o)+'\n')
