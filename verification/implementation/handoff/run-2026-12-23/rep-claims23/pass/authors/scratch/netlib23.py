# netlib23.py: the 13 netlib models of the fixtures, both methods, with and without presolve, before and after
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/logs/'
def load(f): return {tuple(l.split()[:3]):l.split() for l in open(f) if l.strip()}
B=load(S+'before/netlib.txt'); A=load(S+'after/netlib.txt'); print(len(B),len(A),'solves; statuses',{p[3] for p in B.values()},{p[3] for p in A.values()})
same=[k for k in B if A[k][3:7]==B[k][3:7] and A[k][9:11]==B[k][9:11]]
print('same status, objective, iterations, point and duals to the bit:',len(same),'others',[(k,B[k][3:7],A[k][3:7]) for k in B if k not in same])
print('iterations',sum(int(p[5]) for p in B.values()),sum(int(p[5]) for p in A.values()),'seconds %.1f %.1f'%(sum(float(p[11]) for p in B.values()),sum(float(p[11]) for p in A.values())),'letters',{p[12] for p in A.values()})
