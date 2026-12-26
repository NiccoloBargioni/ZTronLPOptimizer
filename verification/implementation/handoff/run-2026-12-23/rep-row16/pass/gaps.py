import sys
for p in sys.argv[1:]:
    last={}; big=[]; n=0
    for l in open(p,errors='replace'):
        if l.startswith('@@R seed='):
            n+=1
            s=int(l.split('seed=',1)[1].split()[0]); part=s//5100
            if part in last and n-last[part][1]>3000: big.append((n-last[part][1],last[part][0],s,last[part][1],n))
            last[part]=(s,n)
    print(p.split('/')[-1],n,sorted(big,reverse=True)[:8])
