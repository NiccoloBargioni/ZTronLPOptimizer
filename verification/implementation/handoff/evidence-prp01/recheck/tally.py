import sys
rows=[l.rstrip('\n').split('\t') for l in open('/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/evidence-prp01/mutation/results3.tsv')]
EQUIV={'M90','M97','M101','M201','M222','M250','M251','M255','M256'}
SUSPECT={'absoluteTermIsAddedLast','rowTestAllowanceCarriesTheAbsoluteTerm'}
k=s=e=t=bf=0; surv=[]; onlysus=[]; timeouts=[]; buildfail=[]
for f in rows:
    m=f[0]
    if m=='M00': continue
    d=dict(x.split('=',1) for x in ' '.join(f[1:]).replace('\t',' ').split(' ') if '=' in x)
    failed={x.rstrip('()') for x in d.get('failed','').split(';') if x and not x.startswith('NOXML')}
    if d['build_exit']!='0': bf+=1; buildfail.append(m); continue
    te=d['test_exit']
    if te in ('124','137'): t+=1; timeouts.append(m); continue
    if te=='0':
        if m in EQUIV: e+=1
        else: s+=1; surv.append(m)
        continue
    k+=1
    if failed and failed<=SUSPECT: onlysus.append((m,sorted(failed)))
print('mutants',len([r for r in rows if r[0]!='M00']),'killed(test fail)',k,'build-fail',bf,buildfail,'timeout',t,timeouts,'equiv-survive',e,'survive',s,surv)
print('killed only by the two suspect tests:',onlysus)
eq_killed=[f[0] for f in rows if f[0] in EQUIV and 'test_exit=0' not in f]
print('listed-equivalent but killed:',eq_killed)
