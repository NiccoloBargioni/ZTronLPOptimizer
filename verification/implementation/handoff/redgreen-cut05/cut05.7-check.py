# CUT-05.7: the accounting of `Tableau.measuredDot`, step for step in doubles, against exact
# fractions. Not part of the package: the author's own check of the algorithm before the Swift.
# Run: python3 -I check.py
from fractions import Fraction as F
import math, random, struct

TINY = 5e-324
CERT = 2.0 ** -968
INF = math.inf

def fl(q):
    """The double nearest to the fraction q (ties to even), by CPython's correctly rounded int division."""
    try:
        return q.numerator / q.denominator
    except OverflowError:
        return INF if q > 0 else -INF

def fma_remainder(x, y, p):
    if not (math.isfinite(x) and math.isfinite(y) and math.isfinite(p)):
        return math.nan
    return fl(F(x) * F(y) - F(p))

def next_up(v):
    if math.isnan(v) or v == INF: return v
    if v == 0: return TINY
    bits = struct.unpack("<q", struct.pack("<d", v))[0]
    bits += 1 if v > 0 else -1
    return struct.unpack("<d", struct.pack("<q", bits))[0]

def add(x, y):
    try: return x + y
    except OverflowError: return INF

def sum_remainder(x, y, s):
    y_part = s - x
    x_part = s - y_part
    return (x - x_part) + (y - y_part)

def sum_upward(x, y):
    s = x + y
    return next_up(s) if sum_remainder(x, y, s) > 0 else s

def mul(x, y):
    try: return x * y
    except OverflowError: return INF if (x > 0) == (y > 0) else -INF

def measured(pairs):
    high = low = error = 0.0
    for x, y in pairs:
        product = mul(x, y)
        if product == 0 and (x == 0 or y == 0): continue
        remainder = fma_remainder(x, y, product)
        s = high + product
        e = sum_remainder(high, product, s)
        gathered = e + remainder
        lost1 = sum_remainder(e, remainder, gathered)
        tail = low + gathered
        lost2 = sum_remainder(low, gathered, tail)
        error = sum_upward(sum_upward(error, abs(lost1)), abs(lost2))
        if abs(product) < CERT: error = sum_upward(error, TINY)
        high, low = s, tail
    value = high + low
    rest = sum_remainder(high, low, value)
    if not (math.isfinite(error) and math.isfinite(value) and math.isfinite(rest)):
        return value, rest, INF
    return value, rest, error

def show(name, pairs, expected=None):
    got = measured(pairs)
    ok = "" if expected is None else ("  OK" if got == expected else "  DIFFERENT from %r" % (expected,))
    print("%-34s %s%s" % (name, tuple(v.hex() if math.isfinite(v) else v for v in got), ok))
    return got

ulp = 2.0 ** -52
third = 1.0 / 3
print("the row's hand cases")
show("(1,-1).(1,1)", [(1.0, 1.0), (-1.0, 1.0)], (0.0, 0.0, 0.0))
show("(1,-fl(1/3)).(1,3)", [(1.0, 1.0), (-third, 3.0)], (2.0 ** -54, 0.0, 0.0))
show("(1,2^-60).(1,1)", [(1.0, 1.0), (2.0 ** -60, 1.0)], (1.0, 2.0 ** -60, 0.0))
show("(1,2^-60,2^-120).(1,1,1)", [(1.0, 1.0), (2.0 ** -60, 1.0), (2.0 ** -120, 1.0)], (1.0, 2.0 ** -60, 2.0 ** -120))
show("(2^-600).(2^-500)", [(2.0 ** -600, 2.0 ** -500)], (0.0, 0.0, TINY))
print("   error of (1e200).(1e200):", measured([(1e200, 1e200)])[2])
print("the author's cases")
show("lost1: (2^60,1+u).(1,1+u)", [(2.0 ** 60, 1.0), (1 + ulp, 1 + ulp)], (2.0 ** 60, 1 + 2 * ulp, 2.0 ** -104))
show("upward, second addition", [(1.0, 1.0), (2.0 ** -60, 1.0), (2.0 ** -120, 1.0), (2.0 ** -180, 1.0)], (1.0, 2.0 ** -60, next_up(2.0 ** -120)))
show("upward, third addition", [(1.0, 1.0), (2.0 ** -60, 1.0), (2.0 ** -120, 1.0), (2.0 ** -600, 2.0 ** -500)], (1.0, 2.0 ** -60, next_up(2.0 ** -120)))
s = 2.0 ** -100
show("upward, first and second", [(2.0 ** 60, 1.0), (1 + ulp, 1 + ulp), (s * (1 + ulp), s * (1 + ulp))], (2.0 ** 60, 1 + 2 * ulp, next_up(next_up(2.0 ** -104))))
show("carry into value", [(1.0, 1.0), (2.0 ** -53, 1.0), (2.0 ** -53, 1.0)], (1 + ulp, 0.0, 0.0))
show("negative low", [(1.0, 1.0), (2.0 ** -53, 1.0), (2.0 ** -54, 1.0)], (1 + ulp, -2.0 ** -54, 0.0))
big = 1.7976931348623157e308
print("   overflow at the end:", measured([(big, 1.0), (2.0 ** 969, 1.0), (2.0 ** 969, 1.0)]))
show("at the threshold", [(1.0, CERT)], (CERT, 0.0, 0.0))
show("below the threshold", [(1.0, CERT / 2)], (CERT / 2, 0.0, TINY))
show("below, negative", [(-3.0, 2.0 ** -970)], (-3 * 2.0 ** -970, 0.0, TINY))
small = (1 + ulp) * 2.0 ** -1000
show("a remainder that rounded", [(1 + ulp, small)])
show("subnormal", [(1.0, TINY)], (TINY, 0.0, TINY))

# The claim, exactly: |sum - (value + low)| <= error, on random sums of every kind.
random.seed(57)
def draw(kind):
    if kind == 0: return random.choice([-1.0, 1.0, 2.0, 0.5, 3.0, 0.0, 0.25])
    if kind == 1: return random.uniform(-10, 10)
    if kind == 2: return random.uniform(-1, 1) * 2.0 ** random.randint(-60, 60)
    if kind == 3: return random.uniform(-1, 1) * 2.0 ** random.randint(-540, -470)   # products around 2^-968 and 2^-1074
    return random.uniform(-1, 1) * 2.0 ** random.randint(-300, 300)
cases = failures = with_error = with_low = uncertified = 0
worst = F(0)
for trial in range(200000):
    kind = random.randint(0, 4)
    count = random.randint(1, 9)
    pairs = [(draw(kind), draw(kind)) for _ in range(count)]
    if random.random() < 0.3 and count >= 2:        # cancellation: the last term takes the others away
        x = draw(kind) or 1.0
        pairs[-1] = (x, -sum(a * b for a, b in pairs[:-1]) / x)
    value, low, error = measured(pairs)
    if not math.isfinite(error): continue
    exact = sum(F(a) * F(b) for a, b in pairs)
    miss = abs(exact - F(value) - F(low))
    cases += 1
    if miss > F(error): failures += 1; print("FAIL", pairs, value, low, error, float(miss))
    if error > 0: with_error += 1; worst = max(worst, miss / F(error))
    if low != 0: with_low += 1
    if any(a != 0 and b != 0 and abs(a * b) < CERT for a, b in pairs): uncertified += 1
    if abs(low) > math.ulp(value) / 2 and value != 0: failures += 1; print("LOW", pairs, value, low)
print("fuzz: %d sums, %d failures; error > 0 in %d, low != 0 in %d, an uncertified product in %d; largest miss/error %.3f"
      % (cases, failures, with_error, with_low, uncertified, float(worst)))
