import math
def two_sum_rem(x, y, s):
    yp = s - x; xp = s - yp
    return (x - xp) + (y - yp)
def sum_up(x, y):
    s = x + y
    return math.nextafter(s, math.inf) if two_sum_rem(x, y, s) > 0 else s
def sum_down(x, y): return -sum_up(-x, -y)
def greedy(items, cap, x):
    order = []
    for p, (c, w, comp) in enumerate(items):
        v = 1 - x[c] if comp else x[c]
        try: key = (1 - v) / w
        except ZeroDivisionError: key = math.nan
        if key != key: return None
        order.append((key, c, p))
    order.sort()
    cover = []; s = 0.0
    for key, c, p in order:
        cover.append(p); s = sum_down(s, items[p][1])
        if s > cap: return cover
    return None
