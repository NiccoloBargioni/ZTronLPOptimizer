"""gen.py: the models that decide the reading, number for number as the package's tests make them: seeds of family 4 (chains) of
ReviewMPR03GroupTests.Model (SplitMix64, Swift's Int.random by Lemire's method), seed 1305 and the model beside it, and the 2,184 siblings."""
import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk
INF = tk.INF; W = (1 << 64) - 1
class G:
    def __init__(s, seed): s.s = (seed + 0x9E3779B97F4A7C15) & W
    def next(s):
        s.s = (s.s + 0x9E3779B97F4A7C15) & W; z = s.s
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & W; z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & W
        return z ^ (z >> 31)
    def below(s, n):
        m = s.next() * n
        if (m & W) < n:
            t = ((1 << 64) - n) % n
            while (m & W) < t: m = s.next() * n
        return m >> 64
    def integer(s, a, b): return a + s.below(b - a + 1)
    def chance(s, p): return (s.next() >> 11) * (1.0 / 9007199254740992.0) < p
    def pick(s, v): return v[s.integer(0, len(v) - 1)]
    def signed(s, v): return v if s.chance(0.5) else -v
    def entry(s): return s.signed(s.pick([1.0, 2.0, 3.0, 0.5, 4.0, 1.5, 0.3, 7.0]))
def chain(seed):
    assert seed % 12 == 4
    g = G((seed * 2654435761 + 0x3D0B) & W); xl, xu, at, c, whole, E, rl, ru = [], [], [], [], [], [], [], []
    ni, nc = g.integer(1, 3), g.integer(1, 3); base = ni + nc
    for j in range(base):
        low, width, eighths, w = float(g.integer(-3, 2)), g.integer(1, 6), g.integer(0, 8), None
        w = g.integer(0, width); step = float(w) if j < ni else float(width) * float(eighths) / 8
        xl.append(low); xu.append(low + float(width)); at.append(low + step); c.append(float(g.integer(-6, 6)) / 2); whole.append(j < ni)
    cp, ip = ni + g.integer(0, nc - 1), g.integer(0, ni - 1); k = cp if g.chance(0.5) else ip
    for _ in range(g.integer(2, 4)):
        r, act, count = len(rl), 0.0, 0
        for j in range(base):
            if not g.chance(0.7): continue
            v = g.entry(); E.append((r, j, v)); act += v * at[j]; count += 1
        if count == 0: v = g.entry(); E.append((r, 0, v)); act += v * at[0]; count = 1
        slack, above = g.pick([0, 0.5, 1.25, 2, 3.5]), g.pick([0.5, 1, 2]); q = g.integer(0, 4)
        if q in (0, 1): rl.append(-INF); ru.append(act + slack)
        elif q == 2: rl.append(act - slack); ru.append(INF)
        elif q == 3: rl.append(act - slack); ru.append(act + above)
        elif count >= 3: rl.append(act); ru.append(act)
        else: rl.append(-INF); ru.append(act + slack)
    rows = list(range(len(rl))); prev = k
    length = g.integer(2, 12); fixed = g.pick([0.1, 0.5, 2.0, 3.0, 10.0, 100.0, -2.0, -10.0, 0.25, 1.0, -1.0]); varies = g.chance(0.3); d = g.pick([-1.0, 0.0, 1.0, 0.5])
    for link in range(length):
        drawn = g.pick([0.1, 0.5, 2.0, 3.0, 10.0, -2.0, 0.25]); ratio = drawn if varies else fixed; value = (at[prev] - d) / ratio
        below, above = g.pick([0.0, 1.0, 50.0, 100.0]), g.pick([0.5, 2.0, 100.0]); last = link == length - 1; wc = g.chance(0.3)
        dc = float(g.integer(-6, 6)) / 2; cost = dc if last or wc else 0.0; one = g.chance(0.25); il = g.integer(1, 2); others = il if last else 1 if one else 0
        t, r = len(xl), len(rl); E += [(r, t, -ratio), (r, prev, 1.0)]; rl.append(d); ru.append(d)
        xl.append(value - below); xu.append(value + above); at.append(value); c.append(cost); whole.append(False); pool = list(rows)
        while others > 0 and pool:
            row = pool.pop(g.integer(0, len(pool) - 1)); co = g.entry(); E.append((row, t, co)); s = co * value; rl[row] += s; ru[row] += s; others -= 1
        prev = t
    if g.chance(0.3):
        order = list(range(len(rl))); amount, cur = len(order), 0
        while amount > 1:
            q = g.below(amount); amount -= 1; order[cur], order[cur + q] = order[cur + q], order[cur]; cur += 1
        place = {old: new for new, old in enumerate(order)}
        E = [(place[r], j, v) for r, j, v in E]; rl, ru = [rl[o] for o in order], [ru[o] for o in order]
    R = [[] for _ in rl]
    for r, j, v in E: R[r].append((j, v))
    return tk.Model("chain-%d" % seed, c, xl, xu, whole, [(a, b, sorted(e)) for a, b, e in zip(rl, ru, R)])
def like1305(name, entry, side, xl, xu, second=21.1, fourth=15.0):
    rows = [[0, 0.5, 0.5, -4, 0], [4, 0.3, 0, -0.3, -2], [0, 0, entry, 0, 3000], [1, -3, 1, 7, 0], [0, 0.3, -0.5, 4, 0]]
    rl, ru = [-INF, -INF, side, -INF, 4.3], [-3.5, second, side, fourth, 4.3]
    return tk.Model(name, [1.0, 0.0, -0.5, -2.5, -2.5], [0.0, 0.0, 0.0, 1.0, xl], [6.0, 3.0, 4.0, 3.0, xu], [True, True, False, False, False],
                    [(rl[i], ru[i], [(j, float(a)) for j, a in enumerate(rows[i]) if a != 0]) for i in range(5)])
def siblings():
    L = []
    for scale in (100, 1000, 10000, 100000):
        for size in (4, 40, 400):
            for end in (40000, 39990, 39900, 39000, 35000, 30000, 20000, 10000, 5000, 100):
                for below in (10, 33, 133, 1000, 5000, -133):
                    if end - below >= 0: L.append((end, end - below, scale, size))
    st = [1305]
    def nxt(b): st[0] = (st[0] * 6364136223846793005 + 1442695040888963407) & W; return (st[0] >> 33) % b
    for _ in range(1500):
        end = 100 + nxt(39901); below = min(end, 10 + nxt(200 if nxt(2) == 0 else 8000))
        turn = end + below if nxt(8) == 0 else end - below; scale = (100, 1000, 10000, 100000)[nxt(4)]; size = (4, 7, 40, 125, 400)[nxt(5)]
        L.append((end, turn, scale, size))
    return L
def sibling(k, s):
    end, turn, scale, size = s
    return like1305("sib-%d" % k, -(1 / scale), -((3000 * size * 10000 * scale + end) / (10000 * scale)), -float(size), (1 - 1000 * size) / 1000,
                    (211 + 20 * (size - 4)) / 10, (75250000 + 1875 * turn) / 10000000)
def optimum(s):
    end, turn, scale, size = s; best = None
    for x1 in (0, 1):
        top = min(40000, turn + 18800 * x1)
        if top < end: continue
        v = 2.5 * size - 2.6875 + 0.1875 * x1 - 0.8125 * top / 1e4 - (top - end) / 1e4 / (1200 * scale)
        best = v if best is None else min(best, v)
    return best
FOUR = [like1305("seed-1305", -0.0001, -12000.0004, -3.9999999999999996, -3.9989999999999997), like1305("beside-1305", -0.0001, -12000.000399, -4.0, -3.999),
        chain(29680), chain(62572)]
if __name__ == "__main__":
    S = siblings(); print(len(S), "siblings"); tk.write_models("models/decide.txt", FOUR + [sibling(k, s) for k, s in enumerate(S)])
    for m in FOUR: print(m.text())
