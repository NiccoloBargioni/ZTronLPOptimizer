from fractions import Fraction as F
def slack(coefs, cols, rhs, x):
    a=0.0
    for c,j in zip(coefs,cols): a += c*x[j]
    return rhs-a
def frac(v): return abs(v-round(v)) if v==v and abs(v)!=float('inf') else None
print("t1", slack([1,1],[2,4],1.4,[0.4,0.5,0.9,2,0.5]), slack([1,1],[0,4],0.9,[0.4,0.5,0.9,2,0.5]))
print("t2 lower row2", slack([-1,-1],[2,3],-1.4,[0.4,0.5,0.9,0.5]), slack([-1,-1],[0,3],-0.9,[0.4,0.5,0.9,0.5]))
for v in [1.4,0.4,0.400000003,0.9,0.5]:
    d=frac(v); print(v, repr(d), repr(d/1e-9), round(d/1e-9))
print(repr(1.4-1), F(1.4-1), 1.4-1<0.4)
print("tight", slack([1],[0],0.5,[0.5-8e-7]), slack([1],[0],0.5,[0.5-2e-6]), slack([1],[0],1000.5,[1000.5-5e-4]),1e-6*1000.5, slack([1],[0],1000.5,[1000.5-2e-3]))
print("frac", frac(2+5e-7), frac(2+2e-6), frac(3-2e-6))
print("boundary", slack([1],[0],0.0,[-1e-6]) == 1e-6*max(1,0), frac(1e-6)==1e-6)
# inf
x=[float('inf'),0.5,0.25,0.25]
print("inf", slack([1,1,1],[0,1,3],1.75,x), slack([1,1,1],[0,1,3],1.75,[-float('inf'),0.5,.25,.25]))
# python round is banker's; Swift .rounded() is half away from zero; check halves
print(frac(0.5), frac(2.5), frac(-0.5))
