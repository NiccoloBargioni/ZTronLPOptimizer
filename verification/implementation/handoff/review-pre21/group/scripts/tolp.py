import sys
inf=float('inf'); nan=float('nan')
d={}
for line in open(sys.argv[1]):
    if line.startswith('DUMP '):
        n,_,v=line[5:].partition(' = ')
        try: d[n.strip()]=eval(v.replace('.optimal','optimal'))
        except: pass
name=sys.argv[2]; m=d[name]; out=open(sys.argv[3],'w')
def term(v,j): return ('+ ' if v>=0 else '- ')+repr(abs(v))+' x'+str(j)
out.write('Minimize\n obj: '+' '.join(term(v,j) for j,v in enumerate(m['c']) if v!=0)+'\nSubject To\n')
for i,row in enumerate(m['rows']):
    lhs=' '.join(term(v,j) for j,v in row)
    if m['rl'][i]==m['ru'][i]: out.write(f' r{i}: {lhs} = {repr(m["rl"][i])}\n')
    else:
        if m['rl'][i]!=-inf: out.write(f' r{i}a: {lhs} >= {repr(m["rl"][i])}\n')
        if m['ru'][i]!=inf: out.write(f' r{i}b: {lhs} <= {repr(m["ru"][i])}\n')
out.write('Bounds\n')
for j,(l,u) in enumerate(zip(m['xl'],m['xu'])):
    L='-inf' if l==-inf else repr(l); U='+inf' if u==inf else repr(u)
    out.write(f' {L} <= x{j} <= {U}\n')
if m['int']:
    out.write('General\n '+' '.join('x'+str(j) for j in m['int'])+'\n')
out.write('End\n')
