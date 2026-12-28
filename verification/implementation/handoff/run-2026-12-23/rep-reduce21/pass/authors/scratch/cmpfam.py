"""cmpfam.py <before> <after>: every answer of the family's result lines, one against the other. The names: soff, soffp the
default search with dual and with primal nodes; son, sonp behind presolve .reduce; the others are the other runs of the test."""
import sys,collections
sys.path.insert(0,'/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/scratch')
from fam import load
a,b=load(sys.argv[1]),load(sys.argv[2])
print(len(a),len(b),'models')
fields=('soff','soffp','xon','xdef','xno','aut','roff','ron','son','sonp')
for f in fields:
    n=same=0; c=collections.Counter(); lst=collections.defaultdict(list)
    for s in sorted(a):
        if f not in a[s] or s not in b or f not in b[s]: continue
        x,y=a[s][f],b[s][f]; n+=1
        if x[:2]==y[:2] or (x[0]==y[0] and x[1]!=x[1] and y[1]!=y[1]): same+=1; continue
        if x[0]!=y[0]: k=(x[0],'->',y[0])
        else:
            d=abs(x[1]-y[1]); r=d/max(1,abs(x[1]),abs(y[1]))
            k=(x[0],'moved by more than 1e-6' if r>1e-6 else 'moved by 1e-9..1e-6' if r>1e-9 else 'moved by less than 1e-9')
        c[k]+=1; lst[k].append(s)
    print(f,n,'answers,',same,'the same number for number')
    for k,v in c.most_common():
        print('    ',v,' '.join(k),lst[k][:30] if v<=60 else '')
        if len(sys.argv)>3 and ('->' in k or 'moved by more than 1e-6' in k):
            for s in lst[k][:60]: print('          ',s,a[s][f],'->',b[s][f],'default',b[s].get('soffp' if f=='sonp' else 'soff'))
