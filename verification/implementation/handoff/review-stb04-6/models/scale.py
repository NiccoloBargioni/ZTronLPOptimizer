import math,sys
def scale(A):
    m=len(A); n=len(A[0])
    rows=[1.0]*m; cols=[1.0]*n
    def ratio():
        vals=[abs(A[i][j])*rows[i]*cols[j] for i in range(m) for j in range(n) if A[i][j]!=0]
        return max(vals)/min(vals)
    prev=ratio()
    for _ in range(20):
        if prev<=1: break
        sr,sc=rows[:],cols[:]
        for i in range(m):
            vs=[abs(A[i][j])*cols[j] for j in range(n) if A[i][j]!=0]
            rows[i]=1/math.sqrt(min(vs)*max(vs))
        for j in range(n):
            vs=[abs(A[i][j])*rows[i] for i in range(m) if A[i][j]!=0]
            cols[j]=1/math.sqrt(min(vs)*max(vs))
        cur=ratio()
        if cur>=prev: rows,cols=sr,sc; break
        imp=(prev-cur)/prev; prev=cur
        if imp<0.1: break
    for i in range(m):
        rows[i]/=max(abs(A[i][j])*rows[i]*cols[j] for j in range(n))
    for j in range(n):
        cols[j]/=max(abs(A[i][j])*rows[i]*cols[j] for i in range(m))
    p2=lambda v: math.ldexp(1.0,int(round(math.log2(v))))
    rows=[p2(v) for v in rows]; cols=[p2(v) for v in cols]
    return [[A[i][j]*rows[i]*cols[j] for j in range(n)] for i in range(m)]
for order in (8,):
    A=[[1/(i+j+1) for j in range(order)] for i in range(order)]
    S=scale(A)
    G=sys.float_info.max
    mx=max(abs(v) for r in S for v in r)
    print('order',order,'max scaled entry',mx)
    over=[(i,j) for i in range(order) for j in range(order) if math.isinf(S[i][j]*G)]
    print('products that overflow:',len(over))
    for i in range(order):
        s=0.0
        for j in range(order): s+=S[i][j]*G
        print(i, 'row sum', s, 'row max', max(S[i]), 'row sum of entries', sum(S[i]))
