import sys,re,collections,struct
def f(h): return struct.unpack(">d",bytes.fromhex(h.rjust(16,"0")))[0]
def load(path,nkey):
    d={}
    for line in open(path):
        p=line.split()
        d[tuple(p[:nkey])]=p[nkey:]
    return d
a=load(sys.argv[1],4); b=load(sys.argv[2],4)
t=collections.defaultdict(collections.Counter); ex=[]
for k in a:
    ra,rb=a[k],b[k]
    c=t[(k[0],k[1])]
    c["runs"]+=1; c["A_"+ra[0]]+=1; c["B_"+rb[0]]+=1
    ia=int(ra[1][1:]); ib=int(rb[1][1:]); c["itA"]+=ia; c["itB"]+=ib
    if ra[0]!=rb[0]: c["status"]+=1; ex.append((k,ra[:4],rb[:4]))
    elif ra[0]=="optimal":
        oa=[x for x in ra if x.startswith("o")][0][1:]; ob=[x for x in rb if x.startswith("o")][0][1:]
        if oa!=ob:
            c["objbits"]+=1
            rel=abs(f(oa)-f(ob))/max(1,abs(f(oa)))
            if rel>1e-6: c["obj>1e-6"]+=1; ex.append((k,f(oa),f(ob),rel))
    if ia!=ib: c["iters"]+=1
    ba_=" ".join(ra).count("BEYOND"); bb_=" ".join(rb).count("BEYOND")
    c["beyondA"]+=ba_; c["beyondB"]+=bb_
    if ba_!=bb_: ex.append((k,"BEYOND",ra[-3:],rb[-3:]))
tot=collections.defaultdict(collections.Counter)
for k in sorted(t):
    print(k[0],k[1],dict(t[k]))
    for x in t[k]: tot[k[0]][x]+=t[k][x]
for k in tot: print("TOTAL",k,dict(tot[k]))
print("examples",len(ex))
for e in ex[:int(sys.argv[3]) if len(sys.argv)>3 else 12]: print("  ",e)
