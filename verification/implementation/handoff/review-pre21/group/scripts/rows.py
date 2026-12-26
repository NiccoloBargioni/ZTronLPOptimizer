import sys
from fractions import Fraction as F
inf=float('inf'); nan=float('nan')
d={}
for line in open(sys.argv[1]):
    if line.startswith('DUMP '):
        n,_,v=line[5:].partition(' = ')
        try: d[n.strip()]=eval(v.replace('.optimal','optimal'))
        except: pass
for name in sys.argv[2:]:
    m=d[name]; x=d[name+'_anchor'] if name+'_bb' not in d or not d[name+'_bb']['withoutX'] else d[name+'_bb']['withoutX']
    print(name, 'xl', m['xl'], 'xu', m['xu'])
    for i,row in enumerate(m['rows']):
        act=sum(F(v)*F(x[j]) for j,v in row)
        print('  row',i,[(j,'%.3e'%v) for j,v in row],'rl',m['rl'][i],'ru',m['ru'][i],'miss', float(max(F(m['rl'][i])-act if m['rl'][i]!=-inf else 0, act-F(m['ru'][i]) if m['ru'][i]!=inf else 0, 0)))
