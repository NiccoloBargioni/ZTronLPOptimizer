"""Review of CUT-20.3, finding 4: is "relative to the larger of the two" told apart from
"relative to the smaller" by any pair of doubles? |c − d| ≤ 1e-9·max(c, d) against
|c − d| ≤ 1e-9·min(c, d), both computed in doubles as the code does. A search over c and the
doubles d just past 1e-9·c above it."""
import math, random
random.seed(2003)
found = []
for _ in range(400000):
    c = random.uniform(0.5, 4.0)
    d = c + 1e-9 * c
    for step in range(-3, 4):
        e = d
        for _ in range(abs(step)): e = math.nextafter(e, math.inf if step > 0 else -math.inf)
        larger = abs(c - e) <= 1e-9 * max(c, e); smaller = abs(c - e) <= 1e-9 * min(c, e)
        if larger != smaller: found.append((c, e, larger, smaller))
print(len(found), 'pairs told apart of 2,800,000 tried')
for c, e, l, s in found[:3]: print(repr(c), repr(e), 'larger:', l, 'smaller:', s)
simple = [(c, e) for c, e, l, s in found if len(repr(c)) <= 8]
print(simple[:3])
