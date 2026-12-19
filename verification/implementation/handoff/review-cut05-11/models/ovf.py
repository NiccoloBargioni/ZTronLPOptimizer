import random, math, subprocess, sys
sys.argv=['x','11','1']
src=open('fuzz.py').read().split('N=int(')[0]
exec(src)
def rb2():
    return R.choice([1e308,-1e308,1.7e308,-1.7e308,1e200,-1e200,1e154,3.0,-2.5,0.0])
def re2():
    return R.choice([1e300,-1e300,1e154,1e-300,1.0,-1.0,1e308])
bad=0;from collections import Counter;cnt=Counter();worst=0
insts=[]
for _ in range(40000):
    inst=list(instance())
    n,m,st,lo,up,fl,x,dense,ents=inst
    for j in range(n+m):
        if R.random()<0.5:
            a,b=sorted([rb2(),rb2()]); lo[j]=a; up[j]=b
    ents=[(c,re2() if R.random()<0.5 else e, l, R.choice([er,1e300,1e308,er])) for (c,e,l,er) in ents]
    inst[8]=ents
    insts.append(tuple(inst))
res=subprocess.run(['./harness'],input='\n'.join(line(i) for i in insts)+'\n',capture_output=True,text=True).stdout.splitlines()
for inst,out in zip(insts,res):
    try:
        r=check(inst,out)
    except OverflowError:
        cnt["OVF"]+=1
        if cnt["OVF"]<4: print("OVF", out[:400]); print(line(inst)[:500])
        continue
    if r[0]=='fail': cnt[out.split('(')[0]]+=1; continue
    cnt['OK']+=1; worst=max(worst,r[2])
    if r[1]:
        bad+=1
        if bad<5: print(r[1], out[:300])
print(cnt,worst,bad)
