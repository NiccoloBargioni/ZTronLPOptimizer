# Exact arithmetic first (2026-12-12): the rounding on a free column of the substituted cut is paid
# by raising the multiplier of one row that holds the column. 200,000 random cases in fractions:
# delta >= 0 and <= Delta; the column's exact coefficient is the stored double; every other column
# of the row and the constant are within their widened errors; the new cut's slack at any point is
# the old slack plus delta times the row's slack. Run: python3 -I free-column-repair-exact.py
from fractions import Fraction as F
import random
rng = random.Random(20261212)
def q(lo=-50, hi=50, den=64): return F(rng.randint(lo * den, hi * den), rng.choice([1, 2, 3, 7, den, 1000]))
checked = 0
for _ in range(200000):
    n = rng.randint(2, 5); k = rng.randrange(n)
    c = [q() for _ in range(n)]; a = [q() if rng.random() < 0.8 else F(0) for _ in range(n)]
    if a[k] == 0: a[k] = F(rng.choice([-3, -1, 1, 2]), rng.choice([1, 3, 10]))
    sigma = rng.choice([1, -1]); b = q()
    E = [abs(q(0, 1, 1 << 20)) for _ in range(n)]; EC = abs(q(0, 1, 1 << 20)); C = q()
    chat = [c[j] + E[j] * F(rng.randint(-1000, 1000), 1000) for j in range(n)]
    Chat = C + EC * F(rng.randint(-1000, 1000), 1000)
    s = 1 if sigma * a[k] > 0 else -1
    extra = abs(q(0, 1, 1 << 30)) * rng.choice([0, 1])            # the rounding of the stored coefficient
    cp = chat[k] + s * (E[k] + extra)                              # away from the computed one, on the side s
    delta = (cp - c[k]) / (sigma * a[k])
    Delta = (abs(cp - chat[k]) + E[k]) / abs(a[k])
    assert 0 <= delta <= Delta
    c2 = [c[j] + delta * sigma * a[j] for j in range(n)]; C2 = C + delta * sigma * b
    assert c2[k] == cp
    for j in range(n):
        if j != k: assert abs(c2[j] - chat[j]) <= E[j] + Delta * abs(a[j])
    assert abs(C2 - Chat) <= EC + Delta * abs(b)
    x = [q() for _ in range(n)]
    t = sigma * (sum(a[j] * x[j] for j in range(n)) - b)
    slack = sum(c[j] * x[j] for j in range(n)) - (1 + C)
    new = sum(c2[j] * x[j] for j in range(n)) - (1 + C2)
    assert new == slack + delta * t
    checked += 1
c, chat, E, a, sigma, b = F(1, 4), F(1, 4) + F(1, 1024), F(1, 512), F(2), -1, F(3)
print("checked", checked, "cases; wrong side: delta =", (chat + E - c) / (sigma * a), "; right side: delta =", (chat - E - c) / (sigma * a), "Delta =", (E + E) / abs(a))
