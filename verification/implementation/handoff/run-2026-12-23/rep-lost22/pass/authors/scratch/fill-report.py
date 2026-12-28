# joins the parts of the report; the bb lines come from logs/hold10.out
import re,os
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-lost22/'
a=open(S+'authors/scratch/report-part1.md').read() if os.path.exists(S+'authors/scratch/report-part1.md') else open(S+'authors/report.md').read()
open(S+'authors/scratch/report-part1.md','w').write(a)
b=open(S+'authors/scratch/report-part2.md').read(); c=open(S+'authors/scratch/report-part3.md').read()
red=lambda n: open(S+f'logs/mutants/{n}-names.txt').read().split('\n')[:-1] if os.path.exists(S+f'logs/mutants/{n}-names.txt') else ['(not run yet)']
fix=red('fix-out')
c=c.replace('FIXOUT','''8 names are red: the finding's test, `aHealthyAnswerIsNotLostToTheRunWithoutScaling(s:method:)`,
   `aProgramThatTheSolveWithoutPresolveAnswersIsAnswered(s:method:)` and five of the six re-read pins (the sixth asks for "at most" and stays green).
   The other tests of `ProvedAnswersTests` stay green there, for they ask the new functions themselves; each of them is red under a mutant of
   point 3 (`anAnswerOfTheRunWithoutScalingIsLeftAsItIs(s:method:)`, the healthy input, is green with the fix out by nature).''')
assert len(fix)==8,fix
rows=''
for n in ('unproved','status','claim-of-run','answer-of-run','limit-of-run','limit-of-solve','scale-factors','claim-without-presolve','audit','claim-of-solve','own-step'):
    rows+=f'   - `{n}`: red '+', '.join(f'`{x}`' for x in red(n))+'\n'
c=c.replace('MUTANTS\n',rows)
bb=open(S+'logs/hold10.out',errors='replace').read()
lines=[l for l in bb.split('\n') if re.match(r'bb\d:|   gone:',l)]
c=c.replace('one for\neach of the 10 mutants','one for\neach of the 12 mutants')
done=sum(1 for l in lines if l.startswith('bb'))
h=open(S+'logs/hold11.out',errors='replace').read() if os.path.exists(S+'logs/hold11.out') else ''
m=[l for l in h.split('\n') if l.startswith('Integration:')]; g=[l for l in h.split('\n') if l.startswith('   gone:')]
integration='The integration target with the corpus tests (S/logs/whole-Integration-final.log): '+m[0].replace('\ufffd','').strip()+(g[0].strip() and ' '+g[0].strip())+'\n' if m else ''
b=b.replace('BBLISTS\n','The branch-and-bound target in its six parts, on the kit (S/logs/whole-bb<k>-after.log), against the lists of the session:\n'+''.join('    '+l.replace('\ufffd','').strip()+'\n' for l in lines)
  +'No name is new. The two that are gone are on the start message\'s list of names that flip with the clock or the load.\n'+integration if done else '')
open(S+'authors/report.md','w').write(a.rstrip('\n')+'\n\n'+b.strip('\n')+'\n'+c)
print(done,len((a+b+c).split('\n')),'lines')
