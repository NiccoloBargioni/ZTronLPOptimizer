import math
inf=math.inf; nan=math.nan
def make(mut):
    def divisors(coefs, uppers, vals):
        def elig(p):
            v,u,c=vals[p],uppers[p],coefs[p]
            lo = v>=0 if mut=='le_lower' else v>0
            hi = v<=u if mut=='le_upper' else v<u
            ok = lo and hi
            if mut!='no_zero': ok = ok and c!=0
            if mut!='no_finite': ok = ok and math.isfinite(c)
            return ok
        el=[p for p in range(len(coefs)) if elig(p)]
        if mut=='asc': el.sort(key=lambda p:(vals[p],p))
        elif mut=='tie_desc': el.sort(key=lambda p:(-vals[p],-p))
        else: el.sort(key=lambda p:(-vals[p],p))
        cap={'cap5':5,'cap7':7}.get(mut,6)
        found=[]
        for p in el:
            c=coefs[p] if mut=='noabs' else abs(coefs[p])
            def near(d):
                if mut=='abs_tol': return abs(c-d)<=1e-9
                if mut=='min_rel': return abs(c-d)<=1e-9*min(c,d)
                if mut=='no_tol': return c==d
                return abs(c-d)<=1e-9*max(c,d)
            hit=[i for i,d in enumerate(found) if near(d)]
            if hit:
                if mut=='last': found[hit[0]]=c
                continue
            found.append(c)
            if len(found)==cap: break
        return found
    return divisors
def eq(a,b):
    return len(a)==len(b) and all((x==y) for x,y in zip(a,b))
def tests(d):
    fails=[]
    def chk(name,got,exp):
        if not eq(got,exp): fails.append(name)
    chk('nine',d([3,-7,1,9,4,2,8,6,5],[10]*9,[0.5,4.5,2.5,1.5,8.5,6.5,3.5,7.5,5.5]),[4,6,2,5,7,8])
    six=[2,3,2,-3,5,7]; up=[4,4,4,4,4,1]
    chk('six',d(six,up,[1,2,3,0.5,0,1]),[2,3])
    chk('six2',d(six,up,[1,2,3,0.5,3.5,0.25]),[5,2,3,7])
    chk('w1',d([2,3,5,7],[4]*4,[1e-12,0,4,4-1e-12]),[7,2])
    chk('w2',d([2,3,5,7],[4]*4,[4.5,-0.5,nan,2]),[7])
    chk('w3',d([2,3,5],[inf]*3,[1e6,0,0.5]),[2,5])
    chk('w4',d([0,inf,nan,-inf,6],[4]*5,[1,2,3,1.5,0.5]),[6])
    chk('w5',d([2,3,5],[4]*3,[1.5]*3),[2,3,5])
    chk('w6',d([2],[-1],[0.5]),[])
    u=lambda n:[10]*n
    chk('o1',d([1,1+5e-10,1+4e-9],u(3),[3,2,1]),[1,1+4e-9])
    chk('o2',d([1,1+5e-10,1+4e-9],u(3),[2,3,1]),[1+5e-10,1+4e-9])
    chk('o3',d([1000,-(1000+5e-7),1000+4e-6],u(3),[3,2,1]),[1000,1000+4e-6])
    m,e=1+0.8e-9,1+1.6e-9
    chk('o4',d([1,m,e],u(3),[3,1,2]),[1,e])
    chk('o5',d([1,m,e],u(3),[2,3,1]),[m])
    return fails
for mut in ['none','asc','tie_desc','cap5','cap7','abs_tol','min_rel','no_tol','le_lower','le_upper','last','noabs','no_zero','no_finite']:
    print(mut, tests(make(mut)))
