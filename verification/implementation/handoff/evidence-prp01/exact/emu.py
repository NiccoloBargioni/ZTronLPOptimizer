# Emulator of the second build's allowance and implied bounds (Propagation.swift), with the
# mutants of mutants2.py as flags, and the exact values of the amended spec (§8.2, PRP-01.4) in
# Python fractions. Single-row problems. Swift's Rounded.* semantics from the prototype
# (verification/implementation/handoff/precheck-prp01/amended.py), RowActivity from its
# SwiftActivity port. Run with python3 -I -B.
import sys
import math
from fractions import Fraction as Fr

sys.dont_write_bytecode = True
sys.path.insert(0, "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/precheck-prp01")
import amended as A  # noqa: E402

INF = math.inf
R = A.ROUNDOFF
TINY = A.TINY
THREE_R = 3 * R
TWO_R = 2 * R
ONE_PLUS_3R = 1 + THREE_R
ONE_MINUS_3R = 1 - THREE_R


def nu(x):
    return math.nextafter(x, INF)


def nd(x):
    return math.nextafter(x, -INF)


# ---- Swift's Rounded, mutant-aware -----------------------------------------------------------
def r_sum(x, y, up, mut=()):
    return A.swift_sum(x, y, up)


def r_diff(x, y, up, mut=()):
    return A.swift_sum(x, -y, up)


def r_prod(x, y, up, mut=()):
    p = x * y
    if not math.isfinite(p):
        return p
    if x == 0 or y == 0:
        return p
    if abs(p) < 2.0 ** -968:
        return nu(p) if up else nd(p)
    err = Fr(x) * Fr(y) - Fr(p)
    if up:
        if "M51" in mut:
            return p
        return p if err <= 0 else nu(p)
    return p if err >= 0 else nd(p)


def r_quot(x, y, up, mut=()):
    q = A._ieee_div(x, y)
    if not math.isfinite(q):
        return q
    if x == 0:
        return q
    if abs(x) < 2.0 ** -968 or abs(q) < 2.0 ** -968:
        return nu(q) if up else nd(q)
    rem = Fr(x) - Fr(q) * Fr(y)
    if rem == 0 and "M53" not in mut:
        return q
    above = (rem > 0) == (y > 0)
    if up:
        if "M52" in mut:
            return q
        return nu(q) if above else q
    return q if above else nd(q)


# ---- the build ------------------------------------------------------------------------------
def unit(a):
    big = 0.0
    for x in a:
        big = A.swift_max(big, abs(x))
    return A.swift_min(1, big) if big > 0 else 1.0


def gamma(n, mut=()):
    share = (n + 3) * 2.0 ** -53
    return r_quot(share, 1 - share, "M20" not in mut, mut)


def factors(a, tau, without, mut=()):
    n = len(a)
    ncount = sum(1 for x in a if x != 0) if "M06" in mut else n
    g = gamma(ncount, mut)
    if tau < 0:
        if "M204" in mut:
            f = ONE_MINUS_3R
        else:
            f = r_diff(ONE_MINUS_3R, g, "M202" in mut, mut)
    else:
        f = r_sum(ONE_PLUS_3R, g, True, mut)
    tau_up = not (tau < 0) if "M209" in mut else True
    tauF = r_prod(f, tau, tau_up, mut)
    M = r_sum(THREE_R, g, True, mut)
    w = r_sum(TWO_R, g, True, mut)
    if "M233" in mut and without is not None:
        absn = n - 1
    elif "M239" in mut:
        absn = sum(1 for x in a if x != 0)
    else:
        absn = n
    absolute = (absn + 3) * TINY
    return tauF, M, w, absolute


def term(a, b, up, mut=()):
    if not (math.isfinite(a) and math.isfinite(b)):
        return None
    above = r_prod(abs(a), abs(b), True, mut)
    if not math.isfinite(above):
        return None
    return above if up else r_prod(abs(a), abs(b), False, mut)


def assembled(tauF, M, absolute, S, mag, cnt, mut=()):
    if cnt > 0:
        return INF
    if "M19" in mut:
        rel = tauF * S + M * mag
    elif "M232" in mut:
        return r_sum(r_sum(absolute, r_prod(tauF, S, True, mut), True, mut), r_prod(M, mag, True, mut), True, mut)
    else:
        rel = r_sum(r_prod(tauF, S, True, mut), r_prod(M, mag, "M212" not in mut, mut), "M213" not in mut, mut)
    return r_sum(rel, absolute, True, mut)


def sums(a, integer, lo, up, tau, without=None, mut=()):
    """One pass: (S, magMin, cntMin, magMax, cntMax)."""
    S = unit(a)
    room = not (tau < 0)
    if "M227" in mut:
        room = True
    magmin = magmax = 0.0
    cmin = cmax = 0
    n = len(a)
    for e in range(n):
        if "M09" in mut and without is not None:
            if e == without:
                continue
            # M09 leaves out every entry of the excluded entry's column: caller passes cols
        elif e == without:
            continue
        x = a[e]
        if x == 0:
            continue
        if room and math.isfinite(x) and not integer[e]:
            S = S + abs(x) if "M18" in mut else r_sum(S, abs(x), True, mut)
        t = term(x, lo[e] if x > 0 else up[e], "M17" not in mut, mut)
        if t is None:
            cmin += 1
        else:
            magmin = magmin + t if "M16" in mut else r_sum(magmin, t, True, mut)
        t = term(x, up[e] if x > 0 else lo[e], True, mut)
        if t is None:
            cmax += 1
        else:
            magmax = r_sum(magmax, t, True, mut)
    return S, magmin, cmin, magmax, cmax


def E(a, integer, lo, up, tau, at_min, without=None, mut=()):
    tauF, M, w, absolute = factors(a, tau, without, mut)
    S, mn, cn, mx, cx = sums(a, integer, lo, up, tau, without, mut)
    return assembled(tauF, M, absolute, S, mn if at_min else mx, cn if at_min else cx, mut)


def residuals(a, integer, lo, up, entry, rl=-INF, ru=INF):
    lp = A.Problem.one_row(a, rl, ru, lo, up, [j for j in range(len(a)) if integer[j]])
    act = A.SwiftActivity(lp, lo, up)
    return act.min_below_without(0, a[entry], lo[entry], up[entry]), act.max_above_without(0, a[entry], lo[entry], up[entry])


def implied_with(a, rl, ru, Lp, Up, Emin, Emax, w, x, mut=()):
    if not (math.isfinite(x) and x != 0):
        return -INF, INF
    most = r_diff(r_sum(ru, Emin, True, mut), Lp, "M36" not in mut, mut)
    least = r_diff(r_diff(rl, Emax, False, mut), Up, "M38" in mut, mut)
    if math.isfinite(most):
        most = r_sum(most, r_prod(w, abs(most), True, mut), "M39" not in mut, mut)
    if math.isfinite(least):
        least = r_diff(least, r_prod(w, abs(least), "M42" not in mut, mut), "M41" in mut, mut)
    fin = lambda v, o: v if math.isfinite(v) else o  # noqa: E731
    if x > 0:
        return (fin(r_quot(least, x, "M43" in mut, mut), -INF), fin(r_quot(most, x, True, mut), INF))
    return (fin(r_quot(most, x, "M45" in mut, mut), -INF), fin(r_quot(least, x, "M46" not in mut, mut), INF))


def implied(a, integer, lo, up, rl, ru, tau, entry, mut=()):
    """The public impliedBounds(row:entry:) (one-pass E')."""
    tauF, M, w, absolute = factors(a, tau, entry, mut)
    if "M09" in mut:
        # every entry of the same column left out: here columns are distinct unless `cols` says
        raise NotImplementedError
    S, mn, cn, mx, cx = sums(a, integer, lo, up, tau, entry, mut)
    if "M236" in mut:
        absolute = 0.0
    Emin = assembled(tauF, M, absolute, S, mn, cn, mut)
    Emax = assembled(tauF, M, absolute, S, mx, cx, mut)
    Lp, Up = residuals(a, integer, lo, up, entry, rl, ru)
    return implied_with(a, rl, ru, Lp, Up, Emin, Emax, w, a[entry], mut)


# ---- exact values of the amended spec ----------------------------------------------------------
def exact_E(a, integer, lo, up, tau, at_min, without=None):
    n = len(a)
    g = Fr(A.gamma_up(n))
    r = Fr(R)
    S = Fr(unit(a))
    mag = Fr(0)
    for e in range(n):
        if e == without or a[e] == 0:
            continue
        b = lo[e] if (a[e] > 0) == at_min else up[e]
        if not math.isfinite(b):
            return INF
        if tau >= 0 and not integer[e]:
            S += abs(Fr(a[e]))
        mag += abs(Fr(a[e]) * Fr(b))
    f = (1 + 3 * r + g) if tau >= 0 else (1 - 3 * r - g)
    return f * Fr(tau) * S + (3 * r + g) * mag + (n + 3) * Fr(TINY)


def exact_activity(a, lo, up, at_min, without):
    s = Fr(0)
    for e in range(len(a)):
        if e == without or a[e] == 0:
            continue
        b = lo[e] if (a[e] > 0) == at_min else up[e]
        if not math.isfinite(b):
            return None
        s += Fr(a[e]) * Fr(b)
    return s


def exact_implied(a, integer, lo, up, rl, ru, tau, entry):
    """(lower, upper) as Fractions or None for no bound: the exact value of the formula."""
    n = len(a)
    g = Fr(A.gamma_up(n))
    w = 2 * Fr(R) + g
    x = Fr(a[entry])
    Emin = exact_E(a, integer, lo, up, tau, True, entry)
    Emax = exact_E(a, integer, lo, up, tau, False, entry)
    L = exact_activity(a, lo, up, True, entry)
    U = exact_activity(a, lo, up, False, entry)
    most = None if (L is None or Emin == INF or ru == INF) else Fr(ru) + Emin - L
    least = None if (U is None or Emax == INF or rl == -INF) else Fr(rl) - Emax - U
    if most is not None:
        most = most + w * abs(most)
    if least is not None:
        least = least - w * abs(least)
    if x > 0:
        return (None if least is None else least / x, None if most is None else most / x)
    return (None if most is None else most / x, None if least is None else least / x)


def ru_(q):
    return A.ru_(q)


def rd_(q):
    return A.rd_(q) if hasattr(A, "rd_") else A.rd(q)
