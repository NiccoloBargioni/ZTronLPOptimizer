import sys, itertools; sys.path.insert(0, '.')
from model import *
# compound mutant killer search: one or two terms, dyadic data
found=0
for a1 in [1,1.5,2,3,4]:
  for rhs in [x/16 for x in range(1,80)]:
    for x1 in [x/16 for x in range(1,48)]:
      a=[a1];u=[3];xi=[x1]
      c=best(a,u,[],rhs,xi,[]); m=best(a,u,[],rhs,xi,[],'compound')
      if (c is None)!=(m is None) or (c and m and c[1]!=m[1]):
        print('compound killer', a, rhs, xi, c and (c[1],c[0],c[2]), m and (m[1],m[0],m[2])); found+=1
      if found>2: break
    if found>2: break
  if found>2: break
