import sys
sys.path.insert(0, '/private/tmp/claude-501/s/600476338267/scratchpad/review/group/scratch')
from mir import *
# worked example
r = ([[0,1.9,False,inf],[1,2.25,False,inf]], [[2,1.0,('L',)]], 3.75)
print(mir_row(r, 1.0))
print(mir_row(([[0,1.9,False,inf]],[],3.99),1.0))
# fixed charge
lp = dict(xl=[0,0,0,0,0,0], xu=[inf,inf,inf,1,1,1], int=[False]*3+[True]*3)
vubs = {0:(3,2.0),1:(4,2.0),2:(5,2.0)}
x = [5/3]*3+[5/6]*3
print(mir_cut(([0,1,2],[-1.0,-1.0,-1.0],-5.0), x, lp, vubs))
# slack back
lp = dict(xl=[0,0,0], xu=[inf,1,3], int=[False,True,True])
print(mir_cut(([0,2],[1.0,2.0],4.5),[1.5,0.5,1.5],lp,{0:(1,3.0)}))
# binary rounded downward
lp = dict(xl=[0,0,0], xu=[inf,inf,1], int=[False,False,True])
row=([], [[0,0.1,('V',2,0.1)],[1,0.4,('V',2,0.6)]], 1.0)
c = cut_of(row, lp); print(c, c[1][2]==down(-0.25))
