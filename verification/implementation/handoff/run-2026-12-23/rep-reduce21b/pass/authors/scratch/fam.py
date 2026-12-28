"""fam.py: loads the family's result lines (@@R) and the .reduce-alone lines (@@Q)."""
import collections
def load(p):
    d={}
    for l in open(p,errors='replace'):
        if l.startswith('@@R '):
            f=dict(x.split('=',1) for x in l.split()[1:] if '=' in x); s=int(f['seed']); r={'fam':int(f['fam'])}
            for k in('son','soff','sonp','soffp','xon','xdef','xno','aut','roff','ron'):
                if k in f:
                    a=f[k].split(','); r[k]=(a[0],a[1],a[2],a[3])
            r['bad']=f.get('bad',''); d[s]=r
    return d
def loadq(p):
    d={}
    for l in open(p,errors='replace'):
        if l.startswith('@@Q '):
            f=dict(x.split('=',1) for x in l.split()[1:] if '=' in x); s=int(f['seed'])
            d[s]={k:tuple(f[k].split(',')) for k in ('dual','primal')}
    return d
