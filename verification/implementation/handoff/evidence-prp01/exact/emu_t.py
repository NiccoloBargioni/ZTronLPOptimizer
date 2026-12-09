# tighten(row:) of the second build for one row (running sums, D-L), with the D-L mutants as
# flags; and the exact implied bound of each entry over the bounds at its moment.
import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
A = emu.A
INF = math.inf

class Sums:
    def __init__(self, a, integer, lo, up, tau, mut):
        self.mut = mut
        self.tauF, self.M, self.w, self.absolute = emu.factors(a, tau, None, mut)
        self.room = not (tau < 0)
        self.cont = emu.unit(a)
        self.mag = {True: 0.0, False: 0.0}; self.cnt = {True: 0, False: 0}
        for e, x in enumerate(a):
            if x == 0: continue
            if self.room and math.isfinite(x) and not integer[e]:
                self.cont = emu.r_sum(self.cont, abs(x), True)
            for side in (True, False):
                b = lo[e] if (x > 0) == side else up[e]
                t = emu.term(x, b, True)
                if t is None: self.cnt[side] += 1
                else: self.mag[side] = emu.r_sum(self.mag[side], t, True)
    def replace(self, x, old, new):
        if x == 0: return
        m = self.mut
        for side in (True, False):
            o = old[0] if (x > 0) == side else old[1]
            n = new[0] if (x > 0) == side else new[1]
            if o == n: continue
            t = emu.term(x, o, "M23" in m)
            if t is None: self.cnt[side] -= 1
            else: self.mag[side] = emu.r_diff(self.mag[side], t, "M24" not in m)
            t = emu.term(x, n, "M25" not in m)
            if t is None: self.cnt[side] += 1
            else: self.mag[side] = emu.r_sum(self.mag[side], t, True)
    def less(self, side, x, integer, lower, upper):
        m = self.mut
        mag, cnt, cont = self.mag[side], self.cnt[side], self.cont
        if x != 0:
            b = lower if (x > 0) == side else upper
            t = emu.term(x, b, "M26" in m)
            if t is None: cnt -= 1
            else: mag = emu.r_diff(mag, t, "M27" not in m)
            if self.room and math.isfinite(x) and not integer:
                cont = emu.r_diff(cont, abs(x), "M28" not in m)
        return emu.assembled(self.tauF, self.M, self.absolute, cont, mag, cnt)

def tighten(a, integer, lo, up, rl, ru, tau, mut=(), itol=1e-6):
    """Returns (lower, upper, log) after one tighten; log[e] = (bounds before the entry, implied, taken?)"""
    lo = list(lo); up = list(up)
    lp = A.Problem.one_row(a, rl, ru, lo, up, [j for j in range(len(a)) if integer[j]])
    act = A.SwiftActivity(lp, lo, up)
    s = Sums(a, integer, lo, up, tau, mut)
    log = []
    for e, x in enumerate(a):
        ol, ou = lo[e], up[e]
        emin = s.less(True, x, integer[e], ol, ou); emax = s.less(False, x, integer[e], ol, ou)
        Lp = act.min_below_without(0, x, ol, ou); Up = act.max_above_without(0, x, ol, ou)
        il, iu = emu.implied_with(a, rl, ru, Lp, Up, emin, emax, s.w, x, mut)
        before = (list(lo), list(up))
        nl, nu_ = ol, ou; lm = um = False
        def offer(imp, old, other, low):
            rng = other - old if low else old - other
            return A.accepted(imp, old, rng, integer[e], low, itol)
        t = offer(il, nl, nu_, True)
        if t is not None: nl, lm = t, True
        t = offer(iu, nu_, nl, False)
        if t is not None: nu_, um = t, True
        if um and not lm:
            t = offer(il, nl, nu_, True)
            if t is not None: nl = t
        log.append((before, (il, iu), (nl != ol, nu_ != ou)))
        if not lm and not um: continue
        act.update(e, (ol, ou), (nl, nu_))
        lo[e], up[e] = nl, nu_
        s.replace(x, (ol, ou), (nl, nu_))
    return lo, up, log
