# the counts of a baseline folder: per configuration, and the lost programs by status
import glob,sys,collections
d=sys.argv[1]
rows=[]
for f in glob.glob(d+'/baseline-*.txt'):
    for l in open(f):
        p=l.split()
        if len(p)<12: continue
        rows.append(p)
def dec(s): return [0,2,4,6,8][(s//5)%5]
def fam(s): return 'item95' if s<4500 else 'finding'
print(len(rows),'solves')
tab=collections.defaultdict(lambda:[0,0,0,0.0,0,0.0,0])
for p in rows:
    s=int(p[0]); key=(fam(s),p[1],p[2])
    t=tab[key]; t[0]+=1
    ok=p[3]=='optimal'
    off=float(p[8]) if ok else None
    if not ok: t[1]+=1
    elif not off<=1e-6: t[2]+=1
    t[3]+=float(p[11]); t[4]+=int(p[5])
    if int(p[5])>5000: t[5]+=float(p[11]); t[6]+=1
print('family method presolve: solves, lost, optimal and off, seconds, iterations; of these solves above 5000 iterations: number, seconds')
for k in sorted(tab):
    t=tab[k]; print(k,t[0],t[1],t[2],'%.0f s'%t[3],t[4],'|',t[6],'%.0f s'%t[5])
tot=[sum(tab[k][i] for k in tab) for i in range(7)]
print('all',tot[0],tot[1],tot[2],'%.0f s'%tot[3],tot[4],'|',tot[6],'%.0f s'%tot[5])
# the 19: by the parity of the seed, default solve, finding's seeds
lost=[p for p in rows if p[2]=='P' and p[3]!='optimal' and int(p[0])>=5000 and ((int(p[0])%2==0)==(p[1]=='dual'))]
print('the finding\'s count (parity, default solve):',len(lost),sorted(int(p[0]) for p in lost))
st=collections.Counter()
for p in rows:
    if p[3]!='optimal': st[(p[1],p[2],p[3])]+=1
for k,v in sorted(st.items()): print(v,k)
pm=collections.defaultdict(dict)
for p in rows: pm[(int(p[0]),p[1])][p[2]]=p
a=sum(1 for k,v in pm.items() if v['P'][3]!='optimal' and v['N'][3]=='optimal')
b=sum(1 for k,v in pm.items() if v['P'][3]!='optimal' and v['N'][3]!='optimal')
c=sum(1 for k,v in pm.items() if v['P'][3]=='optimal' and v['N'][3]!='optimal')
print('default lost, plain right:',a,'; both lost:',b,'; plain lost only:',c)
