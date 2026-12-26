# compare.py <base log> <kit log>: the answers one by one
import sys
from collections import Counter, defaultdict
def read(p):
    d={}
    for line in open(p):
        f=line.split()
        if len(f)!=11: continue
        d[(f[0],f[1],f[2])]=f[3:]
    return d
a,b=read(sys.argv[1]),read(sys.argv[2])
if set(a)!=set(b): print("  DIFFERENT MODELS", len(a), len(b), sorted(set(a)^set(b))[:5])
keys=[k for k in a if k in b]
groups=defaultdict(list)
for k in keys: groups[(k[0],k[2])].append(k)
for g,ks in sorted(groups.items()):
    st=Counter(); moved=defaultdict(list); values=[]; again=[0,0]; secs=[0.0,0.0]; sub=[0.0,0.0]; same=0; bad=[]
    for k in ks:
        x,y=a[k],b[k]
        again[0]+=int(x[2]); again[1]+=int(y[2]); secs[0]+=float(x[7]); secs[1]+=float(y[7])
        if int(x[2]): sub[0]+=float(x[7]); sub[1]+=float(y[7])
        def word(f): return f[0]+(" (not proved)" if f[3]=="open" else "")+(" (beyond the check)" if f[0]=="optimal" and f[5]=="out" else "")
        st[word(x)]+=1
        if word(x)!=word(y): moved[word(x)+" -> "+word(y)].append(k[1])
        elif x[0]=="optimal" and x[1]!=y[1]: values.append((k[1],x[1],y[1]))
        if x[:6]==y[:6] : same+=1
        if y[4] in ("NOT-CERTIFIED",) or (y[4]=="no-ray" and x[4]!="no-ray"): bad.append((k[1],y[4],x[4]))
    print(f"{g[0]} {g[1]}: {len(ks)} solves, today {dict(st)}; solved again {again[0]} -> {again[1]}; {secs[0]:.3f} -> {secs[1]:.3f} s (those solved again today {sub[0]:.3f} -> {sub[1]:.3f} s)")
    for m,l in sorted(moved.items()): print(f"    MOVED {m}: {len(l)} {l[:14]}")
    if values: print("    OBJECTIVE CHANGED", len(values), values[:5])
    if bad: print("    WITHOUT PROOF", len(bad), bad[:8])
