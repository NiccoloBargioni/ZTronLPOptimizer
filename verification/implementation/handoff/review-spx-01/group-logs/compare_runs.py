import sys,re,collections
def load(path):
    d={}
    for line in open(path):
        p=line.split()
        if len(p)<6: continue
        key=tuple(p[:4])
        rec=dict(status=p[4])
        for tok in p[5:]:
            m=re.match(r"([ipfoxh])([0-9a-f]+)$",tok)
            if m: rec[m.group(1)]=m.group(2)
        d[key]=rec
    return d
a=load(sys.argv[1]); b=load(sys.argv[2])
label=sys.argv[3] if len(sys.argv)>3 else ""
t=collections.defaultdict(collections.Counter)
ex=collections.defaultdict(list)
for k in a:
    if k not in b: t[(k[0],"missing")]["n"]+=1; continue
    ra,rb=a[k],b[k]
    grp=k[1]
    if len(sys.argv)>4 and sys.argv[4]=="byrun":
        grp="cold" if k[3] in ("0","7","8") else "hot"
    c=t[(k[0],grp)]
    c["runs"]+=1
    c["itA"]+=int(ra["i"]); c["itB"]+=int(rb["i"])
    if "f" in ra: c["fA"]+=int(ra["f"]); c["fB"]+=int(rb["f"])
    if ra["status"]!=rb["status"]: c["status"]+=1; ex["status"].append((k,ra,rb))
    elif ra["o"]!=rb["o"] and ra["status"]=="optimal":
        c["objbits"]+=1
        import struct
        fa=struct.unpack(">d",bytes.fromhex(ra["o"].rjust(16,"0")))[0]; fb=struct.unpack(">d",bytes.fromhex(rb["o"].rjust(16,"0")))[0]
        rel=abs(fa-fb)/max(1,abs(fa))
        if rel>1e-9: c["obj>1e-9"]+=1; ex["obj"].append((k,fa,fb,rel))
        if rel>1e-6: c["obj>1e-6"]+=1
    if ra["i"]!=rb["i"]: c["iters"]+=1
    if ra.get("x")!=rb.get("x"): c["point"]+=1
    if ra.get("p")!=rb.get("p"): c["phase1"]+=1
tot=collections.defaultdict(collections.Counter)
for k in sorted(t):
    c=t[k]; print(label,k[0],k[1],dict(c))
    for f in c: tot[k[0]][f]+=c[f]
for k in tot: print(label,"TOTAL",k,dict(tot[k]))
for kind in ex:
    print(kind,len(ex[kind]))
    for e in ex[kind][:10]: print("   ",e)
