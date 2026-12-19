import random, math
M = 1.7976931348623157e308
def sr(x, y, s):
    yp = s - x; xp = s - yp
    return (x - xp) + (y - yp)
cnt = {}
for i in range(3000000):
    k = random.random()
    x = random.choice([-1,1]) * (M if random.random()<0.3 else M*random.uniform(0.3,1.0))
    y = random.choice([-1,1]) * (M if random.random()<0.3 else 2.0**random.randint(960,1023)*random.uniform(1,2))
    if random.random()<0.5: x, y = y, x
    if not (math.isfinite(x) and math.isfinite(y)): continue
    s = x + y
    if not math.isfinite(s): continue
    if not math.isfinite(sr(x, y, s)):
        key = ("x=max" if abs(x)==M else "x<max", "y=max" if abs(y)==M else "y<max")
        cnt[key] = cnt.get(key, 0) + 1
print(cnt)
x = 3 * 2.0**970; y = -M; s = x + y
print(x.hex(), s.hex(), s - x, sr(x, y, s))
