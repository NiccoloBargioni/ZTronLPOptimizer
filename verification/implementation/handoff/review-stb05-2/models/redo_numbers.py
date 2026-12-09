# Redo the numbers of the STB-05.2 tests exactly, on fiveKinds(c = (3, -2, 5, 1, -1)).
from fractions import Fraction as F
A = [[1,1,0,0,0],[0,1,2,0,0],[0,0,1,-1,0],[0,0,0,1,1],[0,0,0,0,1]]
c = [F(v) for v in (3,-2,5,1,-1)]
INF = None
xl = [INF, 2, INF, -4, 5]; xu = [INF, INF, 3, 6, 5]
rl = [INF, 3, INF, -2, 4]; ru = [INF, INF, 7, 9, 4]
kinds = ['free','lower','upper','boxed','fixed']
box = {'free':(-1000,1000),'lower':(0,1),'upper':(-1,0),'boxed':(0,0),'fixed':(0,0)}
def place(k, d):
    lo, hi = box[k]
    if lo == hi == 0: return F(0)
    return F(lo) if d >= 0 else F(hi)
def infeas(k, d):
    return {'free':1000*abs(d),'lower':max(-d,0),'upper':max(d,0)}.get(k, 0)
def raw(k, d):  # what restoreDualFeasibilityByFlipping reports: unweighted
    return {'free':abs(d),'lower':max(-d,0),'upper':max(d,0)}.get(k, 0)
def Ax(x): return [sum(F(A[i][j])*x[j] for j in range(5)) for i in range(5)]
def solveUpper(s):  # A x = s, A unit upper triangular
    x = [F(0)]*5
    for i in reversed(range(5)):
        x[i] = s[i] - sum(F(A[i][j])*x[j] for j in range(i+1,5))
    return x
def removal(k, d, lo, hi):  # status and value after removePhaseOneBounds
    if k == 'boxed': return ('atLower', F(lo)) if d >= 0 else ('atUpper', F(hi))
    if k == 'free': return ('free', F(0))
    if k == 'lower': return ('atLower', F(lo))
    if k == 'upper': return ('atUpper', F(hi))
    return ('fixed', F(lo))
# Slack basis: y = 0, d = c on the columns.
d = c
xN = [place(kinds[j], d[j]) for j in range(5)]
xB = Ax(xN)
print('slack: x_N in boxes', xN, 'x_B', xB, 'objective', sum(c[j]*xN[j] for j in range(5)),
      'weighted', sum(infeas(kinds[j], d[j]) for j in range(5)))
after = [removal(kinds[j], d[j], xl[j], xu[j]) for j in range(5)]
print('slack: after removal', after, 'remaining', max(raw(kinds[j], d[j]) for j in range(5)))
print('slack: recomputed x_B', Ax([v for _, v in after]))
# Structural basis: A^T y = c, d of logical i = y_i.
y = [F(0)]*5
for j in range(5):
    y[j] = c[j] - sum(F(A[i][j])*y[i] for i in range(j))
print('structural: y = d_logicals', y)
sN = [place(kinds[i], y[i]) for i in range(5)]
x = solveUpper(sN)
print('structural: s in boxes', sN, 'x_B', x, 'objective', sum(c[j]*x[j] for j in range(5)),
      'weighted', sum(infeas(kinds[i], y[i]) for i in range(5)))
after = [removal(kinds[i], y[i], rl[i], ru[i]) for i in range(5)]
print('structural: after removal', after, 'remaining', max(raw(kinds[i], y[i]) for i in range(5)),
      'x_B', solveUpper([v for _, v in after]))
