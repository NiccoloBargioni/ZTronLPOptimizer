"""D-U checks on the prototype (scratch patch: the tau part is 0 at tau = +-0; amended.py unchanged)."""
import sys, math
sys.path.insert(0, "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/evidence-prp01/amend-round3")
import dm_bound as D
A = D.A
INF = math.inf
for u in (False, True):
    D.U["on"] = u
    print("=== D-U", "on" if u else "off")
    for tau in (0.0, -0.0):
        # PRP-01.5: 1e308 x + 1e308 y <= 1e8, x, y continuous in [1e-300, 2e-300]
        lp = A.Problem.one_row([1e308, 1e308], -INF, 1e8, [1e-300, 1e-300], [2e-300, 2e-300])
        p = D.make(lp, tau)
        E = p.row_allowance(0, True, None)
        L = p.activity.min_below(0)
        res = p.propagate()
        print(f"tau={tau!r} row test: E={E!r} min={L!r} ru+E={p._add_up(1e8, E)!r} -> {res}, work {p.work}, bounds {p.lower} {p.upper}")
        # PRP-01.4: tighten of 1e308 x0 + 1e308 x1 <= 1, x0 in [0, inf), x1 in [0, 1e-300]
        lp = A.Problem.one_row([1e308, 1e308], -INF, 1.0, [0.0, 0.0], [INF, 1e-300])
        p = D.make(lp, tau)
        while p.next_row() is not None:
            pass
        one = p.implied_bounds(0, 0)
        sums = A.RunningSums(p, 0)
        Erun = sums.less(True, 1e308, False, 0.0, INF)
        p.tighten(0)
        print(f"tau={tau!r} tighten: one-pass implied x0 {one!r}, running E' {Erun!r}, after tighten x0 in [{p.lower[0]!r}, {p.upper[0]!r}], x1 in [{p.lower[1]!r}, {p.upper[1]!r}], work {p.work}, queue {p.queue.rows}")
        # the rule at the largest x0 kept
        x0 = p.upper[0]
        if math.isfinite(x0):
            print("   admits(x0 = upper, x1 = 0):", A.admits([x0, 0.0], lp, tau), " admits(nextUp):", A.admits([A.next_up(x0), 0.0], lp, tau))
    # tau > 0 and tau = +inf: S overflow gives +inf (unchanged)
    for tau in (1e-7,):
        lp = A.Problem.one_row([1e308, 1e308], -INF, 1.0, [0.0, 0.0], [INF, 1e-300])
        p = D.make(lp, tau)
        print(f"tau={tau!r}: E={p.row_allowance(0, True, None)!r}; running E' x0 {A.RunningSums(p, 0).less(True, 1e308, False, 0.0, INF)!r}; one-pass implied {p.implied_bounds(0, 0)!r}")
    # tau = -inf with an overflowing magnitude sum: NaN; without: -inf
    lp = A.Problem.one_row([1e300, 1e300], -INF, 1.0, [1e8, 1e8], [2e8, 2e8])
    p = D.make(lp, -INF)
    print("tau=-inf, magnitude sum overflowing: E =", p.row_allowance(0, True, None), "; row 1e300 x0 + 1e300 x1 on [1e8, 2e8]")
    lp = A.Problem.one_row([1.0, 1.0], -INF, 1.0, [0.0, 0.0], [1.0, 1.0])
    p = D.make(lp, -INF)
    print("tau=-inf, finite sums: E =", p.row_allowance(0, True, None))
    p = D.make(lp, math.nan)
    print("tau=NaN, finite: E =", p.row_allowance(0, True, None))
    lp = A.Problem.one_row([1.0, 1.0], -INF, 4.0, [0.0, 0.0], [INF, INF])
    p = D.make(lp, math.nan)
    print("tau=NaN, infinite b_j (max side): E max =", p.row_allowance(0, False, None), "E min =", p.row_allowance(0, True, None))
