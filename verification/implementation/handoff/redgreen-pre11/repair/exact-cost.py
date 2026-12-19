"""Exact arithmetic for the rounding-cost rule of P6, before any proof or code.
The update: q = fl(cj / a); cost = fl(ck - q*w) (one fused operation); T = 2^-53 * fl(|q*w|).
Claims checked on doubles with exact rationals:
 C1  exact cost 0 (ck*a == cj*w)            =>  |cost| <= T          (every exact zero is caught)
 C2  always                                  =>  |cost - exact| <= u*|q*w| + u*|cost|   (the accounted rounding)
 C3  |cost| <= T                             =>  |exact| <= ((1+u)^2 + 1) * u*|q*w|      (what is written as 0 was that near 0)
 C4  with a floor F >= 0: |cost| <= T + F    =>  |exact| <= ((1+u)^2 + 1) * u*|q*w| + (1+u)*F
 C5  data off by at most D from a cost whose exact reduced cost is 0  =>  |cost| <= T + D*(1+u) ... checked as |cost| <= T + 2*D
"""
import random, math, sys
from fractions import Fraction as Fr
u = Fr(1, 2**53)
def fl(x):  # correctly rounded Fraction -> double (int true division is correctly rounded)
    return x.numerator / x.denominator
def run(seed, n):
    rng = random.Random(seed)
    bad = [0]*6; zeros = 0; nonzero_written = 0; subn = 0
    for it in range(n):
        kind = it % 3
        if kind == 0:
            # exact cost 0: cj = p*2^e1, a = d*2^e2, w = d*t*2^e3, ck = p*t*2^(e1-e2+e3)
            p = rng.randrange(1, 2**20) * rng.choice([-1, 1]); d = rng.randrange(1, 2**20) * rng.choice([-1, 1]); t = rng.randrange(1, 2**12) * rng.choice([-1, 1])
            e1, e2, e3 = (rng.randrange(-30, 30) for _ in range(3))
            cj = math.ldexp(p, e1); a = math.ldexp(d, e2); w = math.ldexp(d * t, e3); ck = math.ldexp(p * t, e1 - e2 + e3)
        elif kind == 1:
            cj, a, w, ck = (rng.uniform(-1, 1) * 10 ** rng.uniform(-6, 6) for _ in range(4))
            if a == 0: continue
        else:
            # near zero: ck is the rounded product plus a few ulps (rounding of the data)
            cj, a, w = (rng.uniform(-1, 1) * 10 ** rng.uniform(-3, 3) for _ in range(3))
            if a == 0: continue
            ck = fl(Fr(cj) / Fr(a) * Fr(w))
            for _ in range(rng.randrange(0, 4)): ck = math.nextafter(ck, rng.choice([-math.inf, math.inf]))
        q = cj / a
        cost = fl(Fr(ck) - Fr(q) * Fr(w))
        exact = Fr(ck) - Fr(cj) / Fr(a) * Fr(w)
        qw = abs(q * w)                      # fl(|q*w|)
        T = math.ldexp(qw, -53)              # exact scaling
        Tr = u * abs(Fr(q) * Fr(w))          # the real bound
        if qw < 2.3e-308 or abs(q) < 2.3e-308: subn += 1; continue
        if exact == 0:
            zeros += 1
            if not abs(cost) <= T: bad[1] += 1
        if not abs(Fr(cost) - exact) <= Tr + u * abs(Fr(cost)): bad[2] += 1
        if abs(cost) <= T:
            if exact != 0: nonzero_written += 1
            if not abs(exact) <= ((1 + u) ** 2 + 1) * Tr: bad[3] += 1
        F = 4 * math.ulp(max(abs(ck), qw))
        if abs(cost) <= T + F:
            if not abs(exact) <= ((1 + u) ** 2 + 1) * Tr + (1 + u) * Fr(F): bad[4] += 1
        if kind == 2:
            D = abs(Fr(ck) - Fr(fl(Fr(cj) / Fr(a) * Fr(w))))   # how far the data is from the rounded product
            # the intended cost is the exact product: the data is off by at most D + half an ulp of it
            D2 = abs(Fr(ck) - Fr(cj) / Fr(a) * Fr(w))
            if not abs(Fr(cost)) <= Fr(T) + 2 * D2 + u * abs(Fr(cost)): bad[5] += 1
    return bad, zeros, nonzero_written, subn
tot = [0]*6; z = nz = sb = 0
for seed in range(8):
    b, a_, n_, s_ = run(seed, 25000)
    tot = [x + y for x, y in zip(tot, b)]; z += a_; nz += n_; sb += s_
print("cases 200000; exact zeros", z, "; written as 0 though not exactly 0", nz, "; skipped (subnormal)", sb)
print("bad C1..C5:", tot[1:])
# the review's example: min x + t, 3x + 3t = 6
q = 1.0 / 3.0; cost = fl(Fr(1) - Fr(q) * 3); T = math.ldexp(abs(q * 3.0), -53)
print("example: cost", cost.hex(), "T", T.hex(), "caught", abs(cost) <= T)
for entry, c in [(7.0, 1.0), (3.0, 0.1), (10.0, 0.3)]:
    q = c / entry; cost = fl(Fr(c) - Fr(q) * Fr(entry)); T = math.ldexp(abs(q * entry), -53)
    print("entry", entry, "cost", c, ": written", cost, "T", T, "caught", abs(cost) <= T)
