import json, sys, itertools, math
INF=float('inf')
for line in open(sys.argv[1]):
    d=json.loads(line)
    rows=[[float(v) for v in r] for r in d["rows"]]; rl=[float(v) for v in d["rl"]]; ru=[float(v) for v in d["ru"]]
    xl=[float(v) for v in d["xl"]]; xu=[float(v) for v in d["xu"]]; ints=d["int"]; n=len(xl)
    if len(ints)!=n or not d["cuts"]: continue
    for vals in itertools.product(*[range(math.ceil(xl[j]-1e-9),math.floor(xu[j]+1e-9)+1) for j in range(n)]):
        ok=True
        for i,r in enumerate(rows):
            act=0.0;mag=0.0
            for j in range(n):
                t=r[j]*vals[j]; act+=t; mag+=abs(t)
            if rl[i]!=-INF and rl[i]-act> 1e-9*max(1,mag,abs(rl[i])): ok=False
            if ru[i]!=INF and act-ru[i]> 1e-9*max(1,mag,abs(ru[i])): ok=False
        if not ok: continue
        for c in d["cuts"]:
            v=float(c["lower"])-sum(float(a)*vals[j] for j,a in zip(c["cols"],c["coef"]))
            if v>0: print(d["inst"],d["tag"],"point",vals,"cut",c,"rows",d["rows"],"rl",d["rl"],"ru",d["ru"],"xl",d["xl"],"xu",d["xu"])
