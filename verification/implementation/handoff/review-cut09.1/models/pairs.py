import random, math, sys
R = random.Random(4242)
MAX = sys.float_info.max; SUB = 2.0**-1074; u = 2.0**-52
special = [0.0, -0.0, SUB, -SUB, 2.0**-1022, -2.0**-1022, MAX, -MAX, math.inf, -math.inf, 1.0, -1.0, u, u/2, 3*u/2,
           1+u, -(1+u), MAX/2, math.nextafter(MAX, 0), 2.0**1023, -2.0**1023, 2.0**970, 2.0**971, 1e308, -1e308, 0.1, 0.2, 0.3, 1/3]
def rnd():
    c = R.randint(0, 6)
    if c == 0: return R.choice(special)
    if c == 1: return R.choice([-1, 1]) * R.random() * 2.0 ** R.randint(-1074, 1023)
    if c == 2: return R.choice([-1, 1]) * R.randint(1, 2**20) * SUB
    if c == 3: return R.choice([-1, 1]) * (1 + R.randint(0, 8) * u) * 2.0 ** R.randint(-60, 60)
    if c == 4: return R.choice([-1, 1]) * (2 - R.randint(0, 8) * u) * 2.0 ** 1023
    if c == 5: return R.choice([-1, 1]) * R.random() * 2.0 ** R.randint(1015, 1023)
    return R.choice([-1, 1]) * R.random() * 2.0 ** R.randint(-1074, -1000)
with open('pairs.txt', 'w') as f:
    for _ in range(200000):
        a = rnd(); b = rnd()
        if R.random() < .3: b = -a * R.choice([1, 1 + u, 1 - u/2]) if math.isfinite(a) else b
        if R.random() < .1: b = math.nextafter(-a, R.choice([math.inf, -math.inf])) if math.isfinite(a) else b
        f.write(f'{a.hex()} {b.hex()}\n')
