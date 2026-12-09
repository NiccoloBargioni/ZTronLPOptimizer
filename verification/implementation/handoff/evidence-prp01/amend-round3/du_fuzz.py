"""D-U soundness sanity: tau = +-0, coefficients near 1e308 (S overflows), tiny bounds; admitted
points from a grid and the corners must be kept, .infeasible only without one (sides exception
and overflow of sum|a x| skipped)."""
import sys, math, random, itertools
sys.path.insert(0, "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/evidence-prp01/amend-round3")
import dm_bound as D
A = D.A
D.U["on"] = True
rnd = random.Random(5)
INF = math.inf
changed = [0]
viol = 0; probs = 0; adm = 0; infeas = 0; withpts = 0; nan_e_before = 0
for it in range(3000):
    n = rnd.randint(2, 3)
    coef = [rnd.choice([1e308, -1e308, 1.5e308, 8e307, 1.0, -2.0]) for _ in range(n)]
    xl, xu, integer = [], [], []
    for j in range(n):
        if rnd.random() < 0.5:
            lo = rnd.choice([0.0, 1e-300, -1e-300, -2e-308]) ; hi = lo + rnd.choice([1e-300, 2e-300, 1e-308, 0.0])
        else:
            lo = rnd.choice([0.0, -1.0, 1.0]); hi = lo + rnd.choice([0.0, 1.0, 2.0])
            if rnd.random() < 0.4: integer.append(j)
        xl.append(lo); xu.append(hi)
    m = rnd.randint(1, 2)
    rows, rl, ru = [], [], []
    for i in range(m):
        cs = coef if i == 0 else [rnd.choice([1.0, -1.0, 1e308]) for _ in range(n)]
        rows.append([(j, a) for j, a in enumerate(cs)])
        c = rnd.choice([0.0, 1.0, 1e8, -1e8, 2e8, 1e-300])
        ru.append(c + rnd.choice([0.0, 1.0, 1e8]))
        rl.append(-INF if rnd.random() < 0.5 else c - rnd.choice([0.0, 1.0, 1e8]))
    lp = A.Problem(n, rows, rl, ru, xl, xu, tuple(integer))
    for tau in (0.0, -0.0):
        probs += 1
        # candidate points: grid of 5 per coordinate
        grids = []
        for j in range(n):
            if j in integer:
                g = [float(v) for v in range(int(math.ceil(xl[j])), int(math.floor(xu[j])) + 1)]
            else:
                g = sorted(set([xl[j], xu[j], xl[j] + (xu[j] - xl[j]) * 0.5, xl[j] + (xu[j] - xl[j]) * 0.25, xl[j] + (xu[j] - xl[j]) * 0.75]))
            grids.append(g)
        pts = []
        for pt in itertools.product(*grids):
            ok, why = A.admits_detail(list(pt), lp, tau)
            if ok:
                # skip points outside the promise: overflow of sum |a x|, sides exception
                skip = False
                for i in range(m):
                    s = sum(abs(a * pt[j]) for j, a in rows[i])
                    if not math.isfinite(s) or (math.isfinite(rl[i]) and rl[i] > ru[i] and s > abs(rl[i]) + abs(ru[i])):
                        skip = True
                if not skip:
                    pts.append(pt)
        adm += len(pts)
        if pts: withpts += 1
        for order in ([0, 1] if m == 2 else [0], [1, 0] if m == 2 else [0]):
            lpo = lp.reordered(order)
            D.U["on"] = False
            q = D.make(lpo, tau); rq = q.propagate()
            D.U["on"] = True
            p = D.make(lpo, tau)
            res = p.propagate()
            if (rq, q.lower, q.upper) != (res, p.lower, p.upper):
                changed[0] += 1
            if res != "consistent" and res != "limit":
                infeas += 1
                if pts:
                    viol += 1; print("INFEASIBLE with admitted point", it, tau, coef, xl, xu, rl, ru, res, pts[:2])
                continue
            for pt in pts:
                for j in range(n):
                    if j in integer:
                        kept = p.lower[j] <= pt[j] <= p.upper[j]
                    else:
                        rlo = tau + A.R * abs(p.lower[j]); rlo = 0.0 if rlo < 0 else rlo
                        rup = tau + A.R * abs(p.upper[j]); rup = 0.0 if rup < 0 else rup
                        kept = (not math.isfinite(p.lower[j]) or pt[j] >= p.lower[j] - rlo) and (not math.isfinite(p.upper[j]) or pt[j] <= p.upper[j] + rup)
                    if not kept:
                        viol += 1; print("NOT KEPT", it, tau, coef, xl, xu, rl, ru, pt, p.lower, p.upper); break
print(f"D-U fuzz: {probs} problems (tau +-0), {adm} admitted points, {withpts} problems with one, {infeas} infeasible runs, {viol} violations; runs changed by D-U: {changed[0]}")
