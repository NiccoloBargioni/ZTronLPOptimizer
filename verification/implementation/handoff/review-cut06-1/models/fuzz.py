import random, struct, subprocess, math, sys
from fractions import Fraction as F
def h(x): return format(struct.unpack('<Q', struct.pack('<d', x))[0], 'x')
def d(s): return struct.unpack('<d', struct.pack('<Q', int(s, 16)))[0]
MAX = sys.float_info.max; TINY = 5e-324
R = random.Random(int(sys.argv[1]) if len(sys.argv) > 1 else 1)
def rmant(): return R.choice([1.0, 1.5, 1 + 2**-52, 2 - 2**-52, 1 + R.random(), 0.1/0.0625, 1.3333333333333333])
def rnum(lo=-1074, hi=1023):
    c = R.random()
    if c < 0.03: return R.choice([0.0, -0.0])
    if c < 0.06: return R.choice([TINY, 2*TINY, 3*TINY, 2.2250738585072014e-308, 2.225073858507201e-308]) * R.choice([1, -1])
    if c < 0.09: return R.choice([MAX, MAX/2, 2.0**1023, MAX*(1-2**-52)]) * R.choice([1,-1])
    e = R.randint(lo, hi)
    try: v = math.ldexp(rmant(), e)
    except OverflowError: v = MAX
    return v * R.choice([1, -1])
def pos(x): return abs(x)
def case():
    n = R.randint(1, 3); terms = []
    mode = R.random()
    k = R.randint(1, 7)
    for _ in range(k):
        col = R.randrange(n + 2)  # some logicals
        up = R.random() < 0.5
        if mode < 0.3:   # products straddling 2^-968
            a = R.randint(-1074, 0); b = -968 - a + R.randint(-3, 2)
            g = abs(math.ldexp(rmant(), a)) if a >= -1074 else TINY
            try: bd = math.ldexp(rmant(), b) * R.choice([1,-1])
            except OverflowError: bd = MAX
        elif mode < 0.45:  # near overflow
            g = abs(rnum(900, 1023)); bd = rnum(-5, 130)
        elif mode < 0.6:   # cancellation: repeat previous gamma on same column opposite side
            if terms and R.random() < 0.7:
                c0, g0, u0, b0 = terms[-1]; col, g, up, bd = c0, g0, not u0, b0 if R.random()<0.5 else b0*(1+2**-52)
            else:
                g = abs(rnum(-60, 60)); bd = rnum(-60, 60)
        elif mode < 0.75:  # mixed scales on one column
            col = 0; g = abs(rnum(-1074, 200)); bd = rnum(-200, 200)
        else:
            g = abs(rnum()); bd = rnum()
        terms.append((col, g, up, bd))
    return n, terms
def check(n, terms, out):
    cs, ce, c, cerr = out.split()
    coef = [d(x) for x in cs.split(',')]; cerrs = [d(x) for x in ce.split(',')]
    const = d(c); conste = d(cerr)
    viol = []; ratios = []
    fin = [(col, g, up, b) for (col, g, up, b) in terms if col < n]
    # exact
    allfinite = all(math.isfinite(g) and math.isfinite(b) for _, g, _, b in fin)
    for k in range(n):
        ts = [(g, up) for (col, g, up, b) in fin if col == k]
        if not all(math.isfinite(g) for g, _ in ts):
            if math.isfinite(cerrs[k]): viol.append(('coef-nonfinite-input-finite-err', k))
            continue
        exact = sum((F(g) * (-1 if up else 1) for g, up in ts), F(0))
        if not math.isfinite(coef[k]) or not math.isfinite(cerrs[k]):
            if math.isfinite(cerrs[k]): viol.append(('coef-nonfinite-finite-err', k))
            continue
        err = abs(exact - F(coef[k]))
        if err > F(cerrs[k]): viol.append(('coef', k, float(err), cerrs[k]))
        if len(ts) == 1 and cerrs[k] != 0: viol.append(('single-not-exact', k))
        ratios.append((F(cerrs[k]), err))
    if not allfinite:
        if math.isfinite(conste): viol.append(('const-nonfinite-input-finite-err',))
    else:
        exact = sum((F(g) * F(b) * (-1 if up else 1) for _, g, up, b in fin), F(0))
        if not math.isfinite(const) or not math.isfinite(conste):
            if math.isfinite(conste): viol.append(('const-nonfinite-finite-err',))
        else:
            err = abs(exact - F(const))
            if err > F(conste): viol.append(('const', float(err), conste))
            ratios.append((F(conste), err))
    return viol, ratios
N = int(sys.argv[2]) if len(sys.argv) > 2 else 20000
cases = [case() for _ in range(N)]
# hand-made adversarial
hand = [
 (1, [(0, 2.0**-484, False, 2.0**-484)]),  # exactly 2^-968
 (1, [(0, (1+2**-52)*2.0**-485, False, (1+2**-52)*2.0**-484)]),
 (1, [(0, (2-2**-52)*2.0**-486, False, (2-2**-52)*2.0**-484)]),  # just below 2^-968
 (1, [(0, 0.1, False, 2.0**-1000)]),
 (1, [(0, 3.0, False, TINY)]), (1, [(0, 0.5, False, TINY)]), (1, [(0, 0.75, False, 3*TINY)]),
 (1, [(0, MAX, False, 2.0)]), (1, [(0, MAX, False, 1+2**-52)]), (1, [(0, MAX, True, -1.0), (0, MAX, False, 1.0)]),
 (1, [(0, MAX, False, 1.0), (0, MAX, False, 1.0)]),
 (2, [(0, MAX, False, 1.0), (1, 2.0**970, False, 1.0)]),
 (1, [(0, 0.0, False, float('inf'))]), (1, [(0, float('inf'), False, 0.0)]), (1, [(0, float('nan'), False, 1.0)]),
 (1, [(0, 1.0, False, float('nan'))]), (1, [(0, float('inf'), False, 1.0), (0, float('inf'), True, 1.0)]),
 (1, [(0, 1.0, False, float('inf')), (0, 1.0, False, float('-inf'))]),
 (1, [(0, 1.0, False, -0.0)]), (1, [(0, 0.0, True, 5.0)]),
 (1, [(0, 1.0, False, 1.0), (0, 2.0**-53, False, 1.0), (0, 2.0**-53, False, 1.0)]),
 (1, [(0, 1.0, False, 1.0), (0, 1.0, True, 1.0), (0, 2.0**-1074, False, 2.0**-1074)]),
]
cases = hand + cases
inp = "\n".join(str(n) + "".join(f" {c} {h(g)} {1 if u else 0} {h(b)}" for c, g, u, b in t) for n, t in cases) + "\n"
mut = sys.argv[3] if len(sys.argv) > 3 else "0"
out = subprocess.run(["./sub", mut], input=inp, capture_output=True, text=True).stdout.strip().split("\n")
nv = 0; worst = (0, None); pr = 0
for (n, t), o in zip(cases, out):
    v, rat = check(n, t, o)
    if v:
        nv += 1
        if pr < 5: print("VIOL", v, n, [(c, g.hex() if isinstance(g,float) else g, u, b.hex()) for c,g,u,b in t]); pr += 1
    for e, a in rat:
        if a > 0 and e / a > worst[0]: worst = (e / a, (n, t, float(e), float(a)))
print("mutant", mut, "cases", len(cases), "cases with violation", nv)
import math as _m
print("largest recorded/actual log2:", (_m.log2(worst[0].numerator)-_m.log2(worst[0].denominator)) if worst[0] else 0)
if worst[1]: print("  at", worst[1][0], [(c, g.hex(), u, b.hex()) for c,g,u,b in worst[1][1]][:4], worst[1][2], worst[1][3])
