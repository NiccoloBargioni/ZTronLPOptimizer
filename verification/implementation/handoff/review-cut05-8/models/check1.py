import sys; sys.path.insert(0, '.')
from port import *
# model with a solve that is off
rho = [1.0, -1e-12]
cols = [[(0,1.0)], [(1,1.0)], [(0,0.25)], [(0,1.0),(1,1e6)]]
rows = [[(0,1.0),(2,0.25),(3,1.0)], [(1,1.0),(3,1e6)]]
row = wholeRow(rho, cols, 2)
print(row)
print(row[0][3], (1-1e-6, float.fromhex('0x1.093970cep-55'), 0))
x3 = measuredDot(rho, cols[3])
print('A1 col3 exact miss', F(1) + F(rho[1])*F(1e6) - F(x3[0]) - F(x3[1]))
far = [2.0, -500000.0, 0.0, 0.5]
print('left far', leftSide(row, rows, far), exactLeft(row, rows, far))
without = ([t for t in row[0] if t[0] != 1], row[1])
print('without', leftSide(without, rows, far), float(exactLeft(without, rows, far)))
# underflow column
print('underflow', measuredDot([1e-300], [(0, 1e-300)]))
# normal-range cancel to exact zero with error>0
a = 1 + 2**-52
b = 2**-75 * (1 + 2**-52)
st = (0.0,0.0,0.0)
st = addProduct(a, a, st); st = addProduct(b, b, st); st = addProduct(-1.0, 1+2**-51, st)
tail = st[0] + st[1]
print('st', st, 'tail', tail)
r = measuredDot([a, b, -1.0, -1.0], [(0,a),(1,b),(2,1+2**-51),(3,st[0]+st[1])])
print('cancelled', r, 'exact', float(F(a)*F(a)+F(b)*F(b)-F(1+2**-51)-F(tail)))
