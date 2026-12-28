# the places of a sample: how many by kind, and what the further runs say where the run without scaling returned a claim or an unproved optimum
import glob,sys,re,collections
d=sys.argv[1]; tol=1e-6
rows=[l.split() for f in sorted(glob.glob(d+'/places-*.txt')) for l in open(f) if l.strip()]
print(d.split('/')[-1],len(rows),'places')
tab=collections.Counter((r[2],r[3]) for r in rows); print(' by kind',dict(tab))
st=collections.Counter((r[2],r[3],[x for x in r if x.startswith('second=')][0][7:].split(':')[0]) for r in rows); print(' second run ended',dict(st))
def runs(r):
    out=[]
    for x in r:
        m=re.match(r'R(\d)=(.*)',x)
        if m:
            p=m.group(2).split('/')[0].split(':'); out.append((int(m.group(1)),p[0],p[1],int(p[2]) if p[2].isdigit() else -1,float(p[3]) if len(p)>3 else float('nan'),x))
    return out
def get(r,k): return [x for x in r if x.startswith(k+'=')][0][len(k)+1:].split(':')
wrongun=0
for kind in ('claim','unproved'):
    K=[r for r in rows if r[3]==kind]
    n=0; right=0; best=collections.Counter(); its=0; apart=[]; none=[]
    for r in K:
        sec=get(r,'second'); off=float(sec[3]) if sec[0]=='optimal' else float('nan')
        ok=off<=tol; right+=ok
        rr=runs(r); first=next((q for q in rr if q[1]=='optimal' and 'h' in q[2]),None)
        its+=sum(q[3] for q in rr[:(first[0] if first else 4)])
        if first: best[first[0]]+=1
        else: none.append((r[0],r[1],r[2],off))
        if kind=='claim' or not ok or (first and abs(first[4])>1e-9):
            print('  ',kind,' '.join(r[:3]),'second',':'.join(sec),'first run',':'.join(get(r,'first')),'| proved by run',first[0] if first else None,'off',first[4] if first else None,'t' if first and 't' in first[2] else '','|',' '.join(x for x in r if x.startswith(('proof=','none-passes=','leaves-out=','miss='))))
            if first and kind=='claim': print('      ',first[5])
    print(' ',kind,len(K),'right (within 1e-6)',right,'; proved by run',dict(best),'none proved',len(none),none[:12],'; iterations of the further runs',its)
