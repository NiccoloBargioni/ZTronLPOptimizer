"""fam.py <log>: the family's result lines. son = search behind .reduce with dual nodes, sonp = with primal nodes, soff/soffp = the default."""
import sys,collections
def load(p):
    d={}
    for l in open(p,errors='replace'):
        if l.startswith('@@R '):
            f=dict(x.split('=',1) for x in l.split()[1:] if '=' in x); s=int(f['seed']); r={'fam':int(f['fam']),'fired':f['fired']}
            for k in('son','soff','sonp','soffp','xon','xdef','xno','aut','roff','ron'):
                if k in f:
                    a=f[k].split(','); r[k]=(a[0],float(a[1]),float(a[2]),float(a[3]))
            r['bad']=f.get('bad',''); d[s]=r
    return d
if __name__=='__main__':
    d=load(sys.argv[1]); print(len(d),'models')
    for a,b in(('son','soff'),('sonp','soffp')):
        c=collections.Counter(); lst=collections.defaultdict(list)
        for s,r in sorted(d.items()):
            if a not in r: continue
            x,y=r[a],r[b]; k=(x[0],y[0]); 
            if x[0]==y[0]=='optimal':
                rel=abs(x[1]-y[1])/max(1,abs(y[1])); k=k+(('same' if rel<=1e-9 else 'off 1e-9..1e-6' if rel<=1e-6 else 'off more'),)
            c[k]+=1
            if x[0]!=y[0] or (len(k)>2 and k[2]=='off more'): lst[k].append(s)
        print(a,'against',b)
        for k,v in c.most_common(): print('   ',v,k,lst.get(k,[])[:40])
