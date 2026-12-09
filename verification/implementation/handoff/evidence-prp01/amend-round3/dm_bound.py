"""Round 3: D-M's cost, derived bound, checked on every measured instance and on a fuzz.

E'_run - E'_one <= c_mag*(n_i + 3k + 1 + j)*ulp(H)                       (magnitude part)
                 + tau_f*(n_c + 1)*ulp(S)              (tau part, tau > 0; 0 at tau <= 0)
                 + 5*ulp(P)                            (E''s own four roundings)
c_mag = RU(3r + gamma_i), tau_f = RU(RU(1 + 3r + gamma_i)*tau); H the largest value the
magnitude sum of that side held during the call (up to the entry); k the terms of that sum
the call replaced before the entry; j <= k + 1 those of the k + 1 terms taken out (the
entry's own, the k old ones) whose product is below 2^-968; S the running S as summed
(u_i + sum |a_ij| over the continuous entries); n_c the continuous entries; P the largest of
|E'|, |tau part|, magnitude part of the running E'; ulp at least 2^-1074.

Run: python3 -I -B <this file> [fuzz N]   (from the repository root)
"""
import sys, math, random
sys.path.insert(0, "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/precheck-prp01")
import amended as A
from fractions import Fraction as F

TINY = A.TINY
U = {"on": False}            # D-U scratch patch: the tau part is 0 at tau = +-0


def ulp(x):
    if not math.isfinite(x):
        return math.inf
    return max(math.ulp(x), TINY)


class Sums(A.RunningSums):
    """RunningSums with D-U (when U["on"]) and instrumentation: H per side, k per side, the
    products below 2^-968 taken out."""
    def __init__(self, p, row):
        self.H = {True: 0.0, False: 0.0}
        self.k = {True: 0, False: 0}
        self.tiny_out = {True: 0, False: 0}
        self._p_ = p
        # replay the initial sum to record H (the sums are monotone: H = the final value)
        super().__init__(p, row)
        for s in (True, False):
            self.H[s] = self.mag[s]

    def replace(self, a, old, new):
        if a == 0:
            return
        for side in (True, False):
            o = old[0] if (a > 0) == side else old[1]
            n = new[0] if (a > 0) == side else new[1]
            if o == n:
                continue
            self.k[side] += 1
            if math.isfinite(a) and math.isfinite(o) and abs(a) * abs(o) != 0 and abs(a * o) < 2.0 ** -968:
                self.tiny_out[side] += 1
            t = self.term(a, o, False)
            if t is None:
                self.cnt[side] -= 1
            else:
                self.mag[side] = self.p._sub_up(self.mag[side], t)
                self.H[side] = max(self.H[side], self.mag[side])
            t = self.term(a, n, True)
            if t is None:
                self.cnt[side] += 1
            else:
                self.mag[side] = self.p._add_up(self.mag[side], t)
                self.H[side] = max(self.H[side], self.mag[side])

    def _assembled(self, cont, mag, cnt):
        if cnt > 0:
            return A.INF
        p = self.p
        t1 = self.tau_f if (U["on"] and p.tau == 0) else p._mul_up(self.tau_f, cont)
        e = p._add_up(t1, p._mul_up(self.c_mag, mag))
        if "O" in p.decisions:
            e = p._add_up(e, (len(p.lp.rows[self.row]) + 3) * TINY)
        return e

    def parts(self, side, a, integer, lower, upper):
        """(t1, t2, mag', cont') of E' for one entry, as less() computes them."""
        mag, cnt, cont = self.mag[side], self.cnt[side], self.cont
        if a != 0:
            b = lower if (a > 0) == side else upper
            t = self.term(a, b, False)
            if t is None:
                cnt -= 1
            else:
                mag = self.p._sub_up(mag, t)
            if self.continuous_room and math.isfinite(a) and not integer:
                cont = self.p._sub_up(cont, abs(a))
        p = self.p
        t1 = self.tau_f if (U["on"] and p.tau == 0) else p._mul_up(self.tau_f, cont)
        t2 = p._mul_up(self.c_mag, mag)
        return t1, t2, mag, cont, cnt


class PropU(A.Propagator):
    def assembled_allowance(self, row, s_cont, s_mag):
        tau_f, c_mag = self.allowance_factors(row)
        t1 = tau_f if (U["on"] and self.tau == 0) else self._mul_up(tau_f, s_cont)
        t2 = self._mul_up(c_mag, s_mag)
        e = self._add_up(t1, t2)
        if "O" in self.decisions:
            e = self._add_up(e, (len(self.lp.rows[row]) + 3) * TINY)
        return e


A.RunningSums = Sums       # in this process only; amended.py is unchanged


def make(lp, tau, itol=1e-6, allowance="running"):
    return PropU(lp, A.Tolerances(tau, itol), rule="second", activity="swift", allowance=allowance,
                 rounding="swift")


def bound(p, row, sums, side, e, Eprime, t1, t2):
    entries = p.lp.rows[row]
    n_i = len(entries)
    n_c = sum(1 for (j, a) in entries if a != 0 and math.isfinite(a) and not p.is_integer[j])
    tau_f, c_mag = p.allowance_factors(row)
    k = sums.k[side]
    j, a = entries[e]
    b = p.lower[j] if (a > 0) == side else p.upper[j]
    own_tiny = 1 if (math.isfinite(a) and math.isfinite(b) and abs(a) * abs(b) != 0 and abs(a * b) < 2.0 ** -968) else 0
    jt = sums.tiny_out[side] + own_tiny
    mag_part = F(c_mag) * (n_i + 3 * k + 1 + jt) * F(ulp(sums.H[side])) if math.isfinite(sums.H[side]) else math.inf
    if p.tau > 0 and sums.continuous_room:
        S = sums.cont
        tau_part = F(tau_f) * (n_c + 1) * F(ulp(S)) if math.isfinite(S) and math.isfinite(tau_f) else math.inf
    elif p.tau == 0 and not U["on"] and not math.isfinite(sums.cont):
        tau_part = math.inf          # 0*inf = NaN without D-U
    else:
        tau_part = F(0)
    P = max(abs(Eprime), abs(t1), abs(t2))
    last = 5 * F(ulp(P)) if math.isfinite(P) else math.inf
    if math.inf in (mag_part, tau_part, last):
        return math.inf, (mag_part, tau_part, last)
    return mag_part + tau_part + last, (mag_part, tau_part, last)


def measured_tighten(p, row, only=None):
    """A running tighten, line for line as Propagator._tighten_running, measuring at each entry
    (or at the entries in `only`) E'_run against the one-pass E' at the same bounds."""
    entries = p.lp.rows[row]
    p.work += len(entries)
    out = []
    if not entries:
        return out
    sums = Sums(p, row)
    again = False
    for e, (j, a) in enumerate(entries):
        integer = p.is_integer[j]
        ol, ou = p.lower[j], p.upper[j]
        emin = sums.less(True, a, integer, ol, ou)
        emax = sums.less(False, a, integer, ol, ou)
        if only is None or e in only:
            for side, er in ((True, emin), (False, emax)):
                eo = p.row_allowance(row, side, e)
                if not (math.isfinite(er) and math.isfinite(eo)):
                    out.append(dict(e=e, side=side, run=er, one=eo, excess=None, bound=None))
                    continue
                t1, t2, _m, _c, _n = sums.parts(side, a, integer, ol, ou)
                B, comp = bound(p, row, sums, side, e, er, t1, t2)
                ex = F(er) - F(eo)
                out.append(dict(e=e, side=side, run=er, one=eo, excess=ex, bound=B, comp=comp,
                                n=len(entries), k=sums.k[side], H=sums.H[side], S=sums.cont))
        lo, up = p.implied_with(row, e, emin, emax)
        nl, nu = ol, ou
        lm = um = False
        s = p._offered(lo, lo, nl, nu, integer, True)
        if s:
            nl, lm = s[0], True
            again = again or s[1]
        s = p._offered(up, up, nu, nl, integer, False)
        if s:
            nu, um = s[0], True
            again = again or s[1]
        if um and not lm:
            s = p._offered(lo, lo, nl, nu, integer, True)
            if s:
                nl = s[0]
                again = again or s[1]
        if not lm and not um:
            continue
        p._install(j, nl, nu)
        col = p.lp.cols[j]
        p.work += len(col)
        own = 0
        for (other, _e, aa) in col:
            if other == row:
                own += 1
                sums.replace(aa, (ol, ou), (nl, nu))
            else:
                p.queue.enqueue(other)
        if own > 1:
            again = True
    if again:
        p.queue.enqueue(row)
    return out


def ratio(rec):
    if rec["excess"] is None or rec["bound"] in (None, math.inf):
        return None
    if rec["bound"] == 0:
        return 0.0 if rec["excess"] <= 0 else math.inf
    return float(rec["excess"] / rec["bound"])


def instance(name, coef, xl, xu, ru, tau=1e-7, integer=(), entry=0, side=True):
    lp = A.Problem.one_row(coef, -math.inf, ru, xl, xu, integer)
    p = make(lp, tau)
    while p.next_row() is not None:
        pass
    one = make(lp, tau, allowance="onepass")
    up_one = one.implied_bounds(0, entry)[1]
    recs = measured_tighten(p, 0, only={entry})
    rec = [r for r in recs if r["side"] == side][0]
    up_run = p.upper[entry]
    mp, tp, lp_ = rec["comp"]
    print(f"{name}: n_i={rec['n']} k={rec['k']} H={rec['H']!r} S={rec['S']!r}")
    print(f"   E'_run={rec['run']!r} E'_one={rec['one']!r} excess={float(rec['excess']):.6g}")
    print(f"   bound={float(rec['bound']):.6g} (magnitude {float(mp):.4g}, tau {float(tp):.4g}, last {float(lp_):.4g})"
          f" ratio={ratio(rec):.4f}")
    print(f"   upper bound: running {up_run!r} one-pass {up_one!r} loosening {up_run - up_one:.6g}"
          f" (= {(up_run - up_one) / tau if tau else float('nan'):.3g} tau)")
    return ratio(rec)


def measured():
    rs = {}
    k = 20
    rs["DM-1"] = instance("DM-1", [1.0] * 21, [-1e19] + [1.0] * k, [math.inf] + [2.0] * k, 0.0,
                          integer=tuple(range(1, 21)))
    k = 200
    rs["DM-1b"] = instance("DM-1b", [1.0] * 201, [-1e18] + [1.0] * k, [math.inf] + [2.0] * k, 0.0,
                           integer=tuple(range(1, 201)))
    rs["DM-1t"] = instance("DM-1t", [1e15] + [0.3] * 20, [0.0] * 21, [math.inf] * 21, 1.0)
    n = 1000
    rs["C4R2-F1 (magnitude)"] = instance("C4R2-F1 magnitude", [1.0] * (n + 1), [-1e18] + [0.01] * n,
                                         [math.inf] + [1.0] * n, n * 0.01 + 5)
    rs["C4R2-F1 (tau)"] = instance("C4R2-F1 tau", [1e20] + [0.01] * n, [0.0] * (n + 1), [math.inf] + [1.0] * n, 0.0)
    rs["DM-2 (continuous, tau 1e-7)"] = instance("DM-2 continuous", [5e-324], [1.0], [100.0], 0.0)
    rs["DM-2 (integer, tau 0)"] = instance("DM-2 integer", [5e-324], [1.0], [100.0], 0.0, tau=0.0, integer=(0,))
    for (n, big) in [(1000, 1e15), (1000, 1e18), (100, 1e19), (10000, 1e15)]:
        rs[f"crafted n={n} big={big:g}"] = instance(f"crafted (dm.py) n={n} big={big:g}", [1.0] * (n + 1),
                                                    [-big] + [0.01] * n, [math.inf] + [1.0] * n, n * 0.01 + 5)
    print("MAX RATIO measured:", max(v for v in rs.values() if v is not None))
    return rs


def fuzz(N, seed=20261204):
    rnd = random.Random(seed)
    taus = [1e-7, 0.0, -0.0, 1e-3, 0.5, 1e-300, 5e-324, -1e-7, -0.5]
    worst = (0.0, None)
    kcount = [0]
    kworst = [0.0]
    count = 0
    over = 0
    for it in range(N):
        n = rnd.randint(1, 7)
        if rnd.random() < 0.3:
            # dominant family: one big term, many small ones, two-sided rows so that bounds move
            n = rnd.randint(3, 12)
            big = 10.0 ** rnd.randint(14, 24)
            coef = [1.0] * n
            xl = [-big * rnd.uniform(0.5, 1)] + [rnd.choice([0.01, 0.3, 1.0, 0.1])] * (n - 1)
            xu = [big * rnd.uniform(0.5, 1)] + [rnd.choice([1.0, 2.0, 7.0])] * (n - 1)
            ru = rnd.uniform(0, 20)
            rl = ru - rnd.uniform(0, 5) if rnd.random() < 0.7 else -math.inf
            integer = [j for j in range(1, n) if rnd.random() < 0.5]
            for j in integer:
                xl[j] = math.floor(xl[j]); xu[j] = math.ceil(xu[j])
            order = list(range(n)); rnd.shuffle(order)
            coef = [coef[i] for i in order]; xl = [xl[i] for i in order]; xu = [xu[i] for i in order]
            integer = [order.index(j) for j in integer]
            tau = rnd.choice(taus)
            lp = A.Problem(n, [[(j, a) for j, a in enumerate(coef)]], [rl], [ru], xl, xu, tuple(integer))
            p = make(lp, tau)
            while p.next_row() is not None:
                pass
            for _rep in range(2):
                for r in measured_tighten(p, 0):
                    q = ratio(r)
                    if q is None:
                        continue
                    count += 1
                    if r["k"] > 0:
                        kcount[0] += 1
                        kworst[0] = max(kworst[0], q)
                    if q > 1:
                        over += 1
                    if q > worst[0]:
                        worst = (q, ("dominant", it, tau, coef, xl, xu, rl, ru, integer, r["e"], r["side"], r["k"], float(r["excess"])))
            continue
        coef = []
        for _ in range(n):
            kind = rnd.random()
            if kind < 0.1:
                c = rnd.choice([5e-324, 1e-320, 2.0 ** -1000, 1e-310]) * rnd.randint(1, 9)
            elif kind < 0.3:
                c = rnd.choice([1.0, 0.01, 0.3, 0.1, 0.0625])
            elif kind < 0.4:
                c = 10.0 ** rnd.randint(10, 300)
            else:
                c = rnd.uniform(0.01, 100) * 10.0 ** rnd.randint(-6, 6)
            coef.append(c if rnd.random() < 0.7 else -c)
        xl, xu, integer = [], [], []
        for j in range(n):
            mag = 10.0 ** rnd.randint(-3, 22) if rnd.random() < 0.5 else rnd.choice([1.0, 0.01, 2.0 ** -1000, 1e-310])
            lo = -mag * rnd.uniform(0.5, 2)
            hi = mag * rnd.uniform(0.5, 2)
            if rnd.random() < 0.15:
                lo = -math.inf
            if rnd.random() < 0.15:
                hi = math.inf
            if rnd.random() < 0.3:
                integer.append(j)
                lo = math.floor(lo) if math.isfinite(lo) else lo
                hi = math.ceil(hi) if math.isfinite(hi) else hi
            xl.append(lo)
            xu.append(hi)
        ru = rnd.choice([0.0, 1.0, 1e10, -1e5, 1e20]) * rnd.uniform(0.5, 1.5)
        rl = -math.inf if rnd.random() < 0.6 else ru - abs(ru) * rnd.uniform(0, 2) - rnd.uniform(0, 10)
        lp = A.Problem(n, [[(j, a) for j, a in enumerate(coef)]], [rl], [ru], xl, xu, tuple(integer))
        tau = rnd.choice(taus)
        try:
            p = make(lp, tau)
        except Exception:
            continue
        while p.next_row() is not None:
            pass
        for _rep in range(2):      # two tightens: the second starts from moved bounds
            recs = measured_tighten(p, 0)
            for r in recs:
                q = ratio(r)
                if q is None:
                    continue
                count += 1
                if r["k"] > 0:
                    kcount[0] += 1
                    kworst[0] = max(kworst[0], q)
                if r["comp"][0] != 0 and q > 0.5 and r["k"] == 0:
                    pass
                if q > 1:
                    over += 1
                if q > worst[0]:
                    worst = (q, (it, tau, coef, xl, xu, rl, ru, integer, r["e"], r["side"], r["k"], float(r["excess"])))
    print(f"FUZZ: {N} rows, {count} finite E' compared, {over} above the bound, worst ratio {worst[0]:.4f}")
    print("   worst:", worst[1])
    print(f"   with k > 0: {kcount[0]} E' values, worst ratio {kworst[0]:.4f}")


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "fuzz":
        fuzz(int(sys.argv[2]), int(sys.argv[3]) if len(sys.argv) > 3 else 20261204)
    else:
        measured()
