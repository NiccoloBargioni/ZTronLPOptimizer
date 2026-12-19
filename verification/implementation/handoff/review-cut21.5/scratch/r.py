from fractions import Fraction as F
import math
m_near=1/3
m_up = m_near if F(m_near)>=F(1,3) else math.nextafter(m_near,1)
m_dn = m_near if F(m_near)<=F(1,3) else math.nextafter(m_near,0)
print("up",F(m_up)-F(1,3)>0, "c_x2 up case", F(-1)+F(m_up)*3, float(F(-1)+F(m_up)*3))
print("dn case 1-3m", F(1)-3*F(m_dn), float(F(1)-3*F(m_dn)))
# threshold boundary
x=2+5e-7; print("near viol", x-2, (x-2)>1e-6, (x-2)>=1e-6)
x=1e-6; print("exact 1e-6 viol at z*=1e-6:", (-0.0)-(-1*x), (0.0-(-1*x))==1e-6)
