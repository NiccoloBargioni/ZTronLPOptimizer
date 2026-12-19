import sys, math
sys.path.insert(0, sys.argv[3])
from check import parse_inst, parse_res, fr
from fractions import Fraction as F
from collections import Counter
insts=[parse_inst(l) for l in open(sys.argv[1])]; ress=[parse_res(l) for l in open(sys.argv[2])]
def ordinary(x): return x==0 or (math.isfinite(x) and 1e-10<abs(x)<1e10)
def ref(inst, upper, relaxed):
    n=inst['n']; lo,up=inst['lo'],inst['up']; ints=inst['ints']
    side=inst['ru'] if upper else inst['rl']
    if not math.isfinite(side): return 'side'
    cap=fr(side)*(1 if upper else -1); items=[]
    for j,v in inst['ent']:
        a=v if upper else -v
        if a==0: continue
        if not math.isfinite(a): return 'inf coef'
        l,u=lo[j],up[j]
        if relaxed:
            isbin = ints[j] and math.isfinite(l) and math.isfinite(u) and math.ceil(l)==0 and math.floor(u)==1
        else:
            if math.isnan(l) or math.isnan(u): return 'nan'
            isbin = ints[j] and l==0 and u==1
        if isbin:
            if a>0: items.append(a)
            else: items.append(-a); cap+=fr(-a)
        else:
            b = l if a>0 else u
            if relaxed and ints[j] and math.isfinite(b): b = math.ceil(b) if a>0 else math.floor(b)
            if math.isnan(b) or not math.isfinite(b): return 'unbounded/nan read'
            cap-=fr(a)*fr(b)
    if not items: return 'nobin'
    if cap<0: return 'neg'
    if sum(fr(w) for w in items)<=cap: return 'fit'
    return 'ok'
c=Counter()
for inst,r in zip(insts,ress):
    for upper,res in zip([True,False],r):
        if res is None:
            strict=ref(inst,upper,False); rel=ref(inst,upper,True)
            if rel=='ok':
                c['nil but relaxed reading has a cover; strict reason='+strict]+=1
                if strict=='ok':
                    vals=[inst['rl'],inst['ru']]+[v for _,v in inst['ent']]+inst['lo']+inst['up']
                    c['  of which rounding-lost; all data ordinary=%s'%all(ordinary(x) or math.isinf(x) for x in vals)]+=1
for k,v in sorted(c.items()): print(v,k)
for inst,r in zip(insts,ress):
    for upper,res in zip([True,False],r):
        if res is None and ref(inst,upper,False)=='ok':
            vals=[inst['rl'],inst['ru']]+[v for _,v in inst['ent']]+inst['lo']+inst['up']
            if all(ordinary(x) or math.isinf(x) for x in vals): print('ORD', upper, inst)
