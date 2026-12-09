from fractions import Fraction as F
INF = None
A = [[1,1,0,0,0],[0,1,2,0,0],[0,0,1,-1,0],[0,0,0,1,1],[0,0,0,0,1]]
c = [3,-2,5,1,-1]
rl = [INF,3,INF,-2,4]; ru = [INF,INF,7,9,4]
xl = [INF,2,INF,-4,5]; xu = [INF,INF,3,6,5]
lo = xl + rl; hi = xu + ru
FREE = 1000
def kind(j):
    return {(False,False):'free',(True,False):'lower',(False,True):'upper',(True,True):'boxed'}[(lo[j] is not None, hi[j] is not None)]
def box(k):
    return {'free':(-FREE,FREE),'lower':(0,1),'upper':(-1,0),'boxed':(0,0)}[k]
def infeas(k,d):
    return {'free':abs(d),'lower':max(-d,0),'upper':max(d,0),'boxed':0}[k]
def weight(k): return FREE if k=='free' else 1
def place(k,d):
    l,u = box(k)
    if l==0 and u==0: return 0
    return l if d>=0 else u
n=m=5
def solve_upper_T(c):  # A^T y = c ; A unit upper triangular -> A^T lower triangular
    y=[F(0)]*m
    for j in range(n):
        s = sum(F(A[i][j])*y[i] for i in range(j))
        y[j] = (F(c[j]) - s)/F(A[j][j])
    return y
def solve_upper(b):  # A x = b, A upper triangular
    x=[F(0)]*n
    for i in reversed(range(m)):
        s = sum(F(A[i][j])*x[j] for j in range(i+1,n))
        x[i] = (F(b[i]) - s)/F(A[i][i])
    return x
for structural in (False, True):
    if not structural:
        y=[F(0)]*m
        d=[F(c[j]) for j in range(n)] + [F(0)]*m  # logicals basic
    else:
        y=solve_upper_T(c)
        d=[F(0)]*n + [y[i] for i in range(m)]     # d_{n+i} = 0 - (-1)*y_i = y_i
    w = sum(weight(kind(j))*infeas(kind(j),d[j]) for j in range(n+m))
    xv=[None]*(n+m)
    if not structural:
        for j in range(n): xv[j]=F(place(kind(j),d[j]))
        for i in range(m): xv[n+i]=sum(F(A[i][j])*xv[j] for j in range(n))
    else:
        for i in range(m): xv[n+i]=F(place(kind(n+i),d[n+i]))
        xs=solve_upper([xv[n+i] for i in range(m)])
        for j in range(n): xv[j]=xs[j]
    obj = sum(F(c[j])*xv[j] for j in range(n))
    print('structural' if structural else 'all-logical', 'y=',[str(v) for v in y], 'weighted=',w,'objective=',obj, 'x=',[str(v) for v in xv])
