from fractions import Fraction as F
tot=h=r=0
for x in range(5):
  for a in range(17):
    for b in range(17):
      t1=F(a,8);t2=F(b,8);tot+=1
      row=2*x+3*t1-4*t2<=5; rel=2*x-4*t2<=5
      if row: h+=1; assert rel
      elif rel: r+=1
print(tot,h,r,h/tot*1000,r/tot*1000)
# tolerance example
x=1; xc=-F(1,10**9)  # admitted with bound tol 1e-9
print("base",1+10**9*xc<=F(1,2),"relaxed",x<=F(1,2))
