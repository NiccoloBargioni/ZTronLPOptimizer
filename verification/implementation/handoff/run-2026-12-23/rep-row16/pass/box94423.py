"""Model 94423, the reduced problem that the run hands to the engine, over exact fractions: which x3 do the two rows and the box
of x4 admit, and does the box of x3 hold one of them? Working box (S/base and the kit) and box as computed (the one-line change)."""
from fractions import Fraction as F
import math
st=lambda v:F(v); ty=lambda v:F(repr(v))
U,Sd=23310000000.1125,15540000005.625
boxes={'working ends':(0.37493324279785156,0.3749974568684896,7770000000.0,7770000000.000501),
       'ends as computed':(0.3749333699544271,0.3749974568684896,7770000000.0,7770000000.0005)}
for rname,N in (('typed',ty),('stored',st)):
    a,b,c,d=N(0.3),N(3.0),N(15.0),N(2.0); u,s=N(U),N(Sd)
    # x4 = (s - c x3)/d ; a x3 + b x4 <= u  ->  x3 >= (b s/d - u)/(b c/d - a)
    low=(b*s/d-u)/(b*c/d-a)
    print('numbers as',rname+': the rows ask for x3 >= %.12f'%float(low))
    for name,(l3,u3,l4,u4) in boxes.items():
        lo=max(low,F(l3),(s-d*F(u4))/c); hi=min(F(u3),(s-d*F(l4))/c)
        print('   %-17s x3 in [%.13f, %.13f]: %s by %.3g in x3; row 0 then misses by %.3g = %.1f units in the last place of its side'%(
            name,float(lo),float(hi),'a point, with room' if lo<=hi else 'NO POINT,',abs(float(hi-lo)),max(0,float((lo-hi)*(b*c/d-a))),max(0,float((lo-hi)*(b*c/d-a)))/math.ulp(U)))
    x=(F(0.3749974568684896),F(7770000000.000005))
    print('   the point of the working box misses row 0 by %.3g and the equation by %.3g; it is inside the box as computed: %s'%(
        max(0,float(a*x[0]+b*x[1]-u)),float(abs(c*x[0]+d*x[1]-s)),boxes['ends as computed'][0]<=float(x[0])<=boxes['ends as computed'][1] and x[1]<=F(7770000000.0005)))
print('known to, in the units of the rows, over the tolerance 1e-7: x3 lower %.0f, x3 upper %.0f, x4 upper %.0f'%(1.2902153863334727e-06*15/1e-7,5.086263020842585e-05*15/1e-7,5.861918131515228e-06*3/1e-7))
