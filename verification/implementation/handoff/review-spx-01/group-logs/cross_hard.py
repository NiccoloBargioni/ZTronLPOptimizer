import sys,re,struct,collections
def load(path):
    d=collections.defaultdict(dict)
    for line in open(path):
        if line.startswith("  "): continue
        p=line.split()
        kind,seed,cfg,status=p[0],p[1],p[2],p[3]
        rec={"status":status}
        for tok in p[4:]:
            m=re.match(r"([a-zA-Z]+?)(-?[0-9.]+(?:e[-+]?[0-9]+)?|inf|nan|-)$",tok)
            if m: rec[m.group(1)]=m.group(2)
        o=p[4][1:]
        rec["obj"]=None if o=="-" else struct.unpack(">d",bytes.fromhex(o.rjust(16,"0")))[0]
        d[(kind,seed)][cfg]=rec
    return d
def cross(d,label):
    bad=0
    for k in sorted(d):
        opt={c:r["obj"] for c,r in d[k].items() if r["status"]=="optimal" and r["obj"] is not None}
        if len(opt)>=2:
            lo,hi=min(opt.values()),max(opt.values())
            if hi-lo>2e-4*max(1,abs(hi)):
                bad+=1; print(label,"optimal answers disagree",k,{c:round(v,6) for c,v in opt.items()},{c:(r.get("false"),r.get("beyond"),r.get("incumbent")) for c,r in d[k].items()})
        # an optimal answer worse than a feasible incumbent elsewhere
        feas={c:r["obj"] for c,r in d[k].items() if r["obj"] is not None}
        for c,v in opt.items():
            for c2,v2 in feas.items():
                if v2 < v-2e-4*max(1,abs(v)) and c2 not in opt:
                    bad+=1; print(label,"optimal",k,c,round(v,6),"but",c2,d[k][c2]["status"],"holds",round(v2,6), "incumbent miss",d[k][c2].get("incumbent"))
    print(label,"models",len(d),"disagreements",bad)
    inc=[(k,c,float(r["incumbent"])) for k in d for c,r in d[k].items() if r.get("incumbent") not in (None,"-1.0") and float(r["incumbent"])>1e-6]
    print(label,"incumbents missing a row or integrality beyond 1e-6:",len(inc),sorted(inc,key=lambda t:-t[2])[:6])
if __name__=="__main__":
    a=load(sys.argv[1]); cross(a,"A")
    if len(sys.argv)>2:
        b=load(sys.argv[2]); cross(b,"B")
        diff=collections.Counter(); ex=[]
        for k in a:
            for c in a[k]:
                ra,rb=a[k][c],b[k].get(c)
                if rb is None: continue
                diff["searches"]+=1
                if ra["status"]!=rb["status"]: diff["status"]+=1; ex.append((k,c,ra["status"],ra["obj"],rb["status"],rb["obj"]))
                elif ra["obj"]!=rb["obj"]:
                    diff["objbits"]+=1
                    if ra["obj"] is not None and rb["obj"] is not None and abs(ra["obj"]-rb["obj"])>1e-6*max(1,abs(ra["obj"])): diff["obj>1e-6"]+=1; ex.append((k,c,ra["status"],ra["obj"],rb["status"],rb["obj"]))
                for f in ["n","i","cutoffs","false","beyond","beyondIntegral","nodes"]:
                    diff[f+"A"]+=int(ra.get(f,0)); diff[f+"B"]+=int(rb.get(f,0))
                if ra.get("n")!=rb.get("n") or ra.get("i")!=rb.get("i"): diff["nodes or iterations differ"]+=1
        print(dict(diff))
        for e in ex[:40]: print("  ",e)
