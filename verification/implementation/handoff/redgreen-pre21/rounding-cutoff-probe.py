# Does floor(v' + 1e-9) cut off an integer point that the row allows in exact arithmetic?
# Row: a*x + y <= ru, y >= yl, x integer. Exact implied bound on x: (ru - a_y*yl)/a with a_y = 1.
# The code: d = fl(ru - rest), q = fl(d / a), bound = floor(fl(q + 1e-9)).  rest = yl exactly (one term).
import math, random
from fractions import Fraction as F
random.seed(21)
def run(lo, hi, trials, snap):
    cut = 0; first = None
    for _ in range(trials):
        K = random.randrange(lo, hi)
        a = random.uniform(0.05, 20.0)
        yl = random.uniform(0.0, 1.0) * random.choice([1e-9, 1e-3, 1.0, 1e3])
        target = F(a) * K + F(yl)                  # the least ru that allows x = K with y = yl
        ru = float(target)
        while F(ru) < target: ru = math.nextafter(ru, math.inf)
        assert F(ru) >= target
        exact = (F(ru) - F(yl)) / F(a)             # >= K
        assert exact >= K
        q = (ru - yl) / a
        b = math.floor(q + snap(q))
        if b < K:
            cut += 1
            if first is None: first = (K, a, yl, ru, q, b, float(exact - K))
    return cut, first
abs9 = lambda q: 1e-9
pkg = lambda q: min(1e-9 * max(1.0, abs(q)), 1e-6)
for name, snap in (("row: + 1e-9", abs9), ("package's integerSnap (integrality 1e-6)", pkg), ("HiGHS-like: + 1e-6", lambda q: 1e-6)):
    print(name)
    for lo, hi in ((1, 1000), (10**4, 10**5), (10**6, 4*10**6), (10**7, 10**8), (10**8, 10**9), (10**9, 10**10), (10**11, 10**12)):
        cut, first = run(lo, hi, 20000, snap)
        print(f"  K in [{lo:.0e}, {hi:.0e}): cut off on {cut} of 20000", ("first: K=%d a=%r yl=%r ru=%r q=%r bound=%d" % first[:6]) if first else "")
