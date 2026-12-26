import sys,re,collections
def summ(path):
    t=collections.defaultdict(lambda: collections.Counter())
    notes=[]
    for line in open(path):
        if line.startswith("  "):
            notes.append(line.strip()); continue
        p=line.split()
        kind,seed,method=p[0],p[1],p[2]
        # status may contain spaces? name(status) like feasible(searchExhausted) no spaces
        status=p[3]
        d={}
        for tok in p[4:]:
            m=re.match(r"([a-zA-Z]+)([-0-9.e+]+|inf|nan)$",tok)
            if m: d[m.group(1)]=m.group(2)
        k=(kind,method)
        c=t[k]
        c["models"]+=1
        c["st_"+status]+=1
        for f in ["nodes","cutoffs","false","optimal","beyond","beyondIntegral","limits","infeasible","falseInfeasible","falseInfeasibleBelow"]:
            c[f]+=int(d.get(f,0))
        c["n"]+=int(d.get("n",0)); c["i"]+=int(d.get("i",0))
        c["missmax"]=max(c.get("missmax",0),float(d.get("miss",0)))
        c["shortmax"]=max(c.get("shortmax",0),float(d.get("short",0)))
    return t,notes
t,notes=summ(sys.argv[1])
tot=collections.Counter()
for k in sorted(t):
    c=t[k]
    st=" ".join(f"{a[3:]}={b}" for a,b in c.items() if a.startswith("st_"))
    print(f"{k[0]:12s} {k[1]:7s} models {c['models']:3d} [{st}] searchnodes {c['n']:6d} lpit {c['i']:7d} nodeLPs {c['nodes']:6d} cutoffs {c['cutoffs']:5d} false {c['false']:3d} short {c['shortmax']:.3g} optimal {c['optimal']:6d} beyond {c['beyond']:3d} beyondInt {c['beyondIntegral']:3d} missmax {c['missmax']:.3g} limits {c['limits']} infeasible {c['infeasible']} falseInf {c['falseInfeasible']} belowCutoff {c['falseInfeasibleBelow']}")
    for f in ["models","n","i","nodes","cutoffs","false","optimal","beyond","beyondIntegral","limits","infeasible","falseInfeasible","falseInfeasibleBelow"]: tot[f]+=c[f]
print("TOTAL",dict(tot))
print("notes",len(notes))
for n in notes[:8]: print("  ",n[:260])
