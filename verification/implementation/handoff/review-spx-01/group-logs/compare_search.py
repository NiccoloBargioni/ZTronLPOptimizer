import sys,re,collections,struct
def f(h): return None if h=="-" else struct.unpack(">d",bytes.fromhex(h.rjust(16,"0")))[0]
def load(path):
    d={}; listed={}
    for line in open(path):
        p=line.split()
        if p[2]=="listed": listed[(p[0],p[1])]=None if p[3]=="-" else float(p[3]); continue
        d[tuple(p[:4])]=dict(status=p[4],o=p[5][1:],n=int(p[-2][1:]),i=int(p[-1][1:]))
    return d,listed
a,la=load(sys.argv[1]); b,lb=load(sys.argv[2])
t=collections.defaultdict(collections.Counter); ex=[]
for k in a:
    ra,rb=a[k],b[k]
    for key in [(k[2],k[3]),("all","")]:
        c=t[key]
        c["searches"]+=1; c["nA"]+=ra["n"]; c["nB"]+=rb["n"]; c["iA"]+=ra["i"]; c["iB"]+=rb["i"]
        if ra["status"]!=rb["status"]: c["status"]+=1
        elif ra["o"]!=rb["o"]:
            c["objbits"]+=1
            if abs(f(ra["o"])-f(rb["o"]))>1e-6*max(1,abs(f(ra["o"]))): c["obj>1e-6"]+=1
        if ra["n"]!=rb["n"]: c["nodes differ"]+=1
        if ra["i"]!=rb["i"]: c["iterations differ"]+=1
    if ra["status"]!=rb["status"] or (ra["o"]!=rb["o"] and abs(f(ra["o"])-f(rb["o"]))>1e-6*max(1,abs(f(ra["o"])))): ex.append((k,ra,rb))
for k in sorted(t): print(k,dict(t[k]))
print("differences in status or objective:",len(ex))
for e in ex[:20]: print("  ",e)
for name,d,l in (("A",a,la),("B",b,lb)):
    if not l: continue
    wrong=0; n=0; st=collections.Counter()
    for k,r in d.items():
        want=l.get((k[0],k[1])); n+=1; st[r["status"]]+=1
        got=f(r["o"])
        if want is None:
            if r["status"]!="infeasible": wrong+=1; print("  ",name,k,r,"listed none")
        elif r["status"]!="optimal" or got is None or abs(got-want)>1e-6*max(1,abs(want))+1e-4*max(1,abs(want)):
            wrong+=1; print("  ",name,k,r,"listed",want)
    print(name,"against the listed optimum:",n,"searches,",wrong,"off (gap 1e-4 allowed);",dict(st), "models with a list",len(l),"without a point",sum(1 for v in l.values() if v is None))
