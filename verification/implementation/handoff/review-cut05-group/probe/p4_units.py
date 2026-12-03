# Direct fuzz of Tableau.dot, sumUpward, productUpward, gomoryFraction and the two gamma formulas
# (real Swift code through probe/swift/units) against exact rational arithmetic.
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import random, subprocess
from fractions import Fraction as F
from lib import *

UNITS = os.path.join(HERE, "swift", "units")
U = F(1, 2 ** 53)


def call(lines):
    res = subprocess.run([UNITS], input="\n".join(lines) + "\n", capture_output=True, text=True, check=True)
    return [l.split() for l in res.stdout.splitlines()]


def rnd(rng, wild):
    kind = rng.random()
    if kind < 0.08:
        return 0.0
    if kind < 0.3:
        return float(rng.choice([1, -1, 2, 3, -2, 0.5, 0.25, 4, 8]))
    if kind < 0.6:
        return rng.uniform(-3, 3)
    e = rng.randint(-40, 40) if not wild else rng.choice([rng.randint(-1074, -900), rng.randint(-600, -400), rng.randint(-60, 60), rng.randint(400, 500)])
    return rng.uniform(1, 2) * 2.0 ** e * rng.choice([1, -1])


def dot_fuzz(rng, count, wild):
    lines, cases = [], []
    for _ in range(count):
        k = rng.choice([1, 1, 2, 2, 3, 4, 6, 10, 30])
        rho = [rnd(rng, wild) for _ in range(k)]
        col = [rnd(rng, wild) for _ in range(k)]
        if rng.random() < 0.4 and k >= 2:
            # massive cancellation: make the last product nearly cancel the sum of the others
            s = sum(F(a) * F(b) for a, b in zip(rho[:-1], col[:-1]))
            if rho[-1] != 0 and s != 0:
                try:
                    col[-1] = float(-s / F(rho[-1]))
                except OverflowError:
                    pass
        lines.append("D %d %s %s" % (k, " ".join(str(d2b(v)) for v in rho), " ".join(str(d2b(v)) for v in col)))
        cases.append((rho, col))
    out = call(lines)
    worst, exact_count, tight = 0.0, 0, 0
    for (rho, col), o in zip(cases, out):
        value, error, exact = b2d(o[0]), b2d(o[1]), o[2] == "1"
        truth = sum(F(a) * F(b) for a, b in zip(rho, col))
        if not math.isfinite(value) or not math.isfinite(error):
            assert not exact
            continue
        diff = abs(F(value) - truth)
        if exact:
            exact_count += 1
            assert diff == 0 and error == 0, ("certified exact but not", rho, col)
        else:
            assert error > 0
            assert diff <= F(error), ("dot error bound broken", rho, col, value, error, float(diff))
            if diff > 0:
                worst = max(worst, float(diff / F(error)))
            if diff == 0:
                tight += 1
    print("dot (wild=%s): %d cases, %d certified exact, largest |error|/bound = %.3f, not certified though exact: %d" % (
        wild, count, exact_count, worst, tight))


def upward_fuzz(rng, count):
    lines, cases = [], []
    for _ in range(count):
        x, y = abs(rnd(rng, True)), abs(rnd(rng, True))
        if rng.random() < 0.2:
            x = rng.uniform(0, 1) * 2.0 ** rng.randint(-1074, -1000)
        lines.append("U %d %d" % (d2b(x), d2b(y)))
        cases.append((x, y))
    for (x, y), o in zip(cases, call(lines)):
        s, p = b2d(o[0]), b2d(o[1])
        assert s == INF or F(s) >= F(x) + F(y), ("sumUpward below", x, y)
        assert p == INF or F(p) >= F(x) * F(y), ("productUpward below", x, y)
        # and not more than one double above the exact value rounded up, except below 2^-968
        if s != INF:
            assert F(next_down(s)) < F(x) + F(y) or s == 0
        if p != INF and x * y >= 2.0 ** -968:
            assert F(next_down(p)) < F(x) * F(y) or p == 0, ("productUpward two steps up", x, y)
    print("sumUpward / productUpward: %d cases, never below the exact value, tight above 2^-968" % count)


def gamma_exact(a, f0, is_integer):
    if is_integer:
        f = a - (a.numerator // a.denominator)
        return f / f0 if f <= f0 else (1 - f) / (1 - f0)
    return a / f0 if a >= 0 else -a / (1 - f0)


def gamma_fuzz(rng, count):
    lines, cases = [], []
    f0s = [0.01 - 1e-9, 0.01, 0.3, 0.5, next_down(0.5), next_up(0.5), 0.75, 0.99, 0.99 + 1e-9, 1 / 3, 0.1, 0.7]
    for _ in range(count):
        f0 = rng.choice(f0s) if rng.random() < 0.5 else rng.uniform(0.01, 0.99)
        kind = rng.random()
        if kind < 0.25:
            a = rng.uniform(-3, 3)
        elif kind < 0.45:
            # next to an integer, or next to a fraction equal to f0
            base = rng.randint(-3, 3) + (f0 if rng.random() < 0.5 else 0)
            a = base
            for _ in range(rng.randint(0, 3)):
                a = next_up(a) if rng.random() < 0.5 else next_down(a)
            if rng.random() < 0.3:
                a = base + rng.uniform(-1, 1) * 2.0 ** rng.randint(-70, -40)
        elif kind < 0.6:
            a = rng.uniform(-1, 1) * 2.0 ** rng.randint(-1074, -1000)
        elif kind < 0.7:
            a = rng.uniform(-1, 1) * 2.0 ** rng.randint(40, 60)
        elif kind < 0.8:
            a = float(rng.randint(-5, 5))
        else:
            a = rng.uniform(-0.5, 0.5)
        lines.append("G %d %d" % (d2b(a), d2b(f0)))
        cases.append((a, f0))
    low_int, low_cont, above = 0.0, 0.0, 0
    for (a, f0), o in zip(cases, call(lines)):
        gi, gc = b2d(o[0]), b2d(o[1])
        ei, ec = gamma_exact(F(a), F(f0), True), gamma_exact(F(a), F(f0), False)
        assert 0 <= gi <= 1 and gc >= abs(a)
        assert (gi == 0) == (F(a).denominator == 1), ("integer gamma zero", a, f0)
        assert (gc == 0) == (a == 0)
        sub = F(TINY) / 2
        # not below the formula by more than 3u of itself, or half a subnormal step
        assert F(gi) >= ei * (1 - 3 * U) - sub, ("integer gamma low", a, f0, gi, float(ei))
        assert F(gc) >= ec * (1 - 2 * U) - sub, ("continuous gamma low", a, f0, gc, float(ec))
        if ei > F(2.0 ** -1000) and F(gi) < ei:
            low_int = max(low_int, float((ei - F(gi)) / ei / U))
        if ec > F(2.0 ** -1000) and F(gc) < ec:
            low_cont = max(low_cont, float((ec - F(gc)) / ec / U))
        # the raise: for any exact coefficient within e of a, (gamma + e/room).nextUp covers its gamma
        room = min(f0, 1 - f0)
        for e in [0.0, 2.0 ** -1074, 2.0 ** -60, 2.0 ** -40, 1e-9, 1e-3, 0.3, abs(a) * 2.0 ** -50]:
            for formula, is_integer in ((gi, True), (gc, False)):
                raised = next_up(formula + e / room)
                for star in (F(a) - F(e), F(a) + F(e), F(a) + F(e) * F(rng.randrange(-1000, 1001), 1000)):
                    need = gamma_exact(star, F(f0), is_integer)
                    assert F(raised) >= need * (1 - 3 * U), ("the raise is short", a, f0, e, is_integer, float(need), raised)
                    if F(raised) < need:
                        above += 1
    print("gamma: %d cases; lowest integer gamma %.2f u below the formula, continuous %.2f u; raised gamma below the gamma of a coefficient within the error (but within 3u): %d" % (
        count, low_int, low_cont, above))


def fraction_fuzz(rng, count):
    lines, cases = [], []
    for _ in range(count):
        kind = rng.random()
        if kind < 0.4:
            v = rng.uniform(-5, 5)
        elif kind < 0.6:
            v = rng.uniform(-0.5, 0)
        elif kind < 0.8:
            v = rng.uniform(-1, 1) * 2.0 ** rng.randint(0, 53)
        else:
            v = rng.randint(-4, 4) + rng.choice([0.01, 0.99, 0.01 - 1e-9, 0.99 + 1e-9, 0.01 - 2e-9, 0.5])
        lines.append("F %d" % d2b(v))
        cases.append(v)
    kept = 0
    for v, o in zip(cases, call(lines)):
        frac = F(v) - (F(v).numerator // F(v).denominator)
        if o[0] == "nil":
            assert not (F(0.01) - F(1e-9) + F(1, 2 ** 50) <= frac <= F(0.99) + F(1e-9) - F(1, 2 ** 50)), v
            continue
        kept += 1
        f0 = b2d(o[0])
        assert 0 < f0 < 1
        if -0.5 < v < 0:
            assert abs(F(f0) - frac) <= F(1, 2 ** 54), v
        else:
            assert F(f0) == frac, v
    print("gomoryFraction: %d cases, %d kept; exact outside (-0.5, 0), within 2^-54 inside" % (count, kept))


rng = random.Random(int(sys.argv[1]) if len(sys.argv) > 1 else 7)
dot_fuzz(rng, 20000, False)
dot_fuzz(rng, 20000, True)
upward_fuzz(rng, 20000)
fraction_fuzz(rng, 20000)
gamma_fuzz(rng, 6000)
