# Random small LPs with planted forcing structure; reduced problem solved exactly by basis
# enumeration; the expanded triple checked for optimality on the original.
import itertools, random, sys
from fractions import Fraction as F
from port import *


def solve(Mx, rhs):
    """Gaussian elimination over Fractions. Returns solution or None if singular."""
    n = len(Mx)
    A = [list(Mx[i]) + [rhs[i]] for i in range(n)]
    for col in range(n):
        piv = None
        for r in range(col, n):
            if A[r][col] != 0:
                piv = r
                break
        if piv is None:
            return None
        A[col], A[piv] = A[piv], A[col]
        p = A[col][col]
        A[col] = [v / p for v in A[col]]
        for r in range(n):
            if r != col and A[r][col] != 0:
                f = A[r][col]
                A[r] = [a - f * b for a, b in zip(A[r], A[col])]
    return [A[i][n] for i in range(n)]


def column(lp, k):
    """Column k of [A -I] as a dense list."""
    v = [F(0)] * lp.m
    if k < lp.n:
        for i, a in lp.cols[k].items():
            v[i] = a
    else:
        v[k - lp.n] = F(-1)
    return v


def bounds(lp, k):
    return (lp.xl[k], lp.xu[k]) if k < lp.n else (lp.rl[k - lp.n], lp.ru[k - lp.n])


def optimal_bases(lp, cap=6):
    """All (status, x, y) with status an optimal basis of lp (logical form), up to cap."""
    n, m = lp.n, lp.m
    out = []
    tot = n + m
    for basic in itertools.combinations(range(tot), m):
        bset = set(basic)
        B = [[column(lp, k)[i] for k in basic] for i in range(m)]
        if m > 0 and solve(B, [F(0)] * m) is None:
            continue
        nonbasic = [k for k in range(tot) if k not in bset]
        choices = []
        for k in nonbasic:
            lo, hi = bounds(lp, k)
            if lo == hi:
                choices.append([(FIXED, lo)])
            else:
                c = []
                if fin(lo):
                    c.append((AT_LOWER, lo))
                if fin(hi):
                    c.append((AT_UPPER, hi))
                if not c:
                    c.append((FREE, F(0)))
                choices.append(c)
        # duals: B^T y = c_B
        if m > 0:
            BT = [[column(lp, k)[i] for i in range(m)] for k in basic]
            cB = [lp.c[k] if k < n else F(0) for k in basic]
            y = solve(BT, cB)
            if y is None:
                continue
        else:
            y = []
        d = [lp.c[j] - sum(a * y[i] for i, a in lp.cols[j].items()) for j in range(n)] + list(y)
        for combo in itertools.product(*choices):
            status = [BASIC] * tot
            val = [F(0)] * tot
            ok = True
            for k, (st, v) in zip(nonbasic, combo):
                status[k] = st
                val[k] = v
                if st == AT_LOWER and d[k] < 0:
                    ok = False
                if st == AT_UPPER and d[k] > 0:
                    ok = False
                if st == FREE and d[k] != 0:
                    ok = False
            if not ok:
                continue
            if m > 0:
                rhs = [-sum(column(lp, k)[i] * val[k] for k in nonbasic) for i in range(m)]
                xB = solve(B, rhs)
                for k, v in zip(basic, xB):
                    val[k] = v
            feas = True
            for k in basic:
                lo, hi = bounds(lp, k)
                if val[k] < lo or val[k] > hi:
                    feas = False
            if not feas:
                continue
            out.append((status, val[:n], y))
            if len(out) >= cap:
                return out
    return out


def check(lp, x, y, status, tag, problems, with_duals=True):
    n, m = lp.n, lp.m
    act = [sum(a * x[j] for j, a in lp.rows[i].items()) for i in range(m)]
    val = list(x) + act
    d = [lp.c[j] - sum(a * y[i] for i, a in lp.cols[j].items()) for j in range(n)] + list(y)
    for k in range(n + m):
        lo, hi = bounds(lp, k)
        name = ("x%d" % k) if k < n else ("row%d" % (k - n))
        if val[k] < lo or val[k] > hi:
            problems.append("%s: primal infeasible %s = %s not in [%s, %s]" % (tag, name, val[k], lo, hi))
        if with_duals:
            if d[k] > 0 and val[k] != lo:
                problems.append("%s: d>0 off lower: %s d=%s val=%s lo=%s" % (tag, name, d[k], val[k], lo))
            if d[k] < 0 and val[k] != hi:
                problems.append("%s: d<0 off upper: %s d=%s val=%s hi=%s" % (tag, name, d[k], val[k], hi))
    if status is None:
        return
    nb = sum(1 for s in status if s == BASIC)
    if nb != m:
        problems.append("%s: %d basic for %d rows" % (tag, nb, m))
        return
    basic = [k for k in range(n + m) if status[k] == BASIC]
    if m > 0:
        B = [[column(lp, k)[i] for k in basic] for i in range(m)]
        if solve(B, [F(0)] * m) is None:
            problems.append("%s: singular basis %s" % (tag, basic))
            return
    for k in range(n + m):
        lo, hi = bounds(lp, k)
        name = ("x%d" % k) if k < n else ("row%d" % (k - n))
        s = status[k]
        if s == AT_LOWER and val[k] != lo:
            problems.append("%s: status atLower but %s=%s lo=%s" % (tag, name, val[k], lo))
        if s == AT_UPPER and val[k] != hi:
            problems.append("%s: status atUpper but %s=%s hi=%s" % (tag, name, val[k], hi))
        if s == FIXED and not (lo == hi == val[k]):
            problems.append("%s: status fixed but %s=%s [%s,%s]" % (tag, name, val[k], lo, hi))
        if s == FREE and not (lo == -INF and hi == INF and val[k] == 0):
            problems.append("%s: status free but %s=%s [%s,%s]" % (tag, name, val[k], lo, hi))
        if with_duals:
            if s == BASIC and d[k] != 0:
                problems.append("%s: basic with d=%s: %s" % (tag, d[k], name))
            if s == AT_LOWER and d[k] < 0:
                problems.append("%s: atLower with d=%s: %s" % (tag, d[k], name))
            if s == AT_UPPER and d[k] > 0:
                problems.append("%s: atUpper with d=%s: %s" % (tag, d[k], name))


def gen(rng):
    n = rng.randint(2, 5)
    m = rng.randint(1, 4)
    xl, xu, xs = [], [], []
    for j in range(n):
        r = rng.random()
        lo = F(rng.choice([0, 0, 0, 1, -1, 2]))
        if r < 0.1:
            hi = lo
        elif r < 0.6:
            hi = lo + rng.choice([1, 2, 3])
        elif r < 0.85:
            hi = INF
        else:
            lo, hi = -INF, F(rng.choice([0, 1, 3]))
        if r >= 0.92:
            lo, hi = -INF, INF
        # the target vertex
        cands = [v for v in (lo, hi) if fin(v)]
        x = rng.choice(cands) if cands else F(rng.choice([0, 1]))
        if rng.random() < 0.2 and fin(lo) and fin(hi) and hi - lo >= 2:
            x = lo + 1
        if rng.random() < 0.15 and not fin(hi) and fin(lo):
            x = lo + rng.choice([1, 2])
        xl.append(lo); xu.append(hi); xs.append(x)
    c = [F(rng.choice([-3, -2, -1, 0, 0, 1, 2, 3])) for _ in range(n)]
    rows, rl, ru = [], [], []
    for i in range(m):
        kind = rng.random()
        k = rng.choice([1, 1, 2, 2, 2, 3])
        colsel = rng.sample(range(n), min(k, n))
        row = {}
        if kind < 0.45:
            # forcing at the target if the columns are on bounds there
            atUpper = rng.random() < 0.5
            for j in colsel:
                mag = F(rng.choice([1, 1, 2]))
                if xs[j] == xl[j]:
                    a = mag if atUpper else -mag
                elif xs[j] == xu[j]:
                    a = -mag if atUpper else mag
                else:
                    a = mag * rng.choice([1, -1])
                row[j] = a
            s = sum(a * xs[j] for j, a in row.items())
            t = rng.random()
            if atUpper:
                lo_, hi_ = (-INF, s) if t < 0.5 else ((s, s) if t < 0.75 else (s - rng.choice([1, 2]), s))
            else:
                lo_, hi_ = (s, INF) if t < 0.5 else ((s, s) if t < 0.75 else (s, s + rng.choice([1, 2])))
        else:
            for j in colsel:
                row[j] = F(rng.choice([1, 1, 2, -1, -2]))
            s = sum(a * xs[j] for j, a in row.items())
            t = rng.random()
            sl = rng.choice([0, 0, 1, 2])
            if t < 0.3:
                lo_, hi_ = s - sl, INF
            elif t < 0.6:
                lo_, hi_ = -INF, s + sl
            elif t < 0.8:
                lo_, hi_ = s, s
            else:
                lo_, hi_ = s - sl, s + rng.choice([0, 1, 3])
        rows.append(row); rl.append(lo_); ru.append(hi_)
    return LP(rows, rl, ru, c, xl, xu)


def show(lp):
    s = []
    for i, r in enumerate(lp.rows):
        s.append("  row%d: %s <= %s <= %s" % (i, lp.rl[i], " + ".join("%s*x%d" % (a, j) for j, a in sorted(r.items())), lp.ru[i]))
    s.append("  c=%s xl=%s xu=%s" % (list(map(str, lp.c)), list(map(str, lp.xl)), list(map(str, lp.xu))))
    return "\n".join(s)


def main(seed0, count, rules):
    stats = dict(instances=0, infeasible=0, nobasis=0, checked=0, forcing=0, forcingWithDual=0, bad=0, unb=0)
    seen = {}
    for seed in range(seed0, seed0 + count):
        rng = random.Random(seed)
        lp = gen(rng)
        stats["instances"] += 1
        try:
            pre = Workspace(lp, rules).run()
        except Infeasible:
            stats["infeasible"] += 1
            continue
        if pre.unbounded is not None:
            stats["unb"] += 1
            continue
        bases = optimal_bases(pre.reduced)
        if not bases:
            stats["nobasis"] += 1
            continue
        nforce = sum(1 for s in pre.steps if s[0] == "forcingRow")
        stats["forcing"] += nforce
        for (st_r, x_r, y_r) in bases:
            stats["checked"] += 1
            x = pre.expandPrimal(x_r)
            y = pre.expandDual(y_r)
            for s in pre.steps:
                if s[0] == "forcingRow" and y[s[1]] != 0:
                    stats["forcingWithDual"] += 1
            problems = []
            check(lp, x, y, pre.expandBasis(st_r, y_r), "duals", problems)
            check(lp, x, y, pre.expandBasis(st_r, None), "statuses", problems, with_duals=False)
            if problems:
                stats["bad"] += 1
                key = problems[0].split(":")[1][:30] + "|" + ",".join(s[0] for s in pre.steps)
                kinds = tuple(sorted(set(p.split(":")[0] + ":" + p.split(":")[1].strip()[:22] for p in problems)))
                if kinds not in seen:
                    seen[kinds] = 0
                seen[kinds] += 1
                if seen[kinds] <= 2:
                    print("=== seed", seed)
                    print(show(lp))
                    print("  steps:", pre.steps)
                    print("  reduced status", st_r, "x_r", list(map(str, x_r)), "y_r", list(map(str, y_r)))
                    print("  x", list(map(str, x)), "y", list(map(str, y)))
                    print("  basis(duals)   ", pre.expandBasis(st_r, y_r))
                    print("  basis(statuses)", pre.expandBasis(st_r, None))
                    for p in problems:
                        print("   !!", p)
                break
    print(stats)
    for k, v in seen.items():
        print(v, k)


if __name__ == "__main__":
    seed0 = int(sys.argv[1]) if len(sys.argv) > 1 else 0
    count = int(sys.argv[2]) if len(sys.argv) > 2 else 2000
    rules = sys.argv[3].split(",") if len(sys.argv) > 3 else ["fixed", "singleton", "emptyRows", "emptyCols", "redundant", "forcing"]
    main(seed0, count, rules)
