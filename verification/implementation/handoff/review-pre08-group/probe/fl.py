# Double emulation of the workspace's row arithmetic for ONE row, with exact rationals beside it.
# Copies: RowActivity.add / replace / init / update, PresolveWorkspace.substitute / subtract /
# accumulate / deactivate / fixedColumns (one row), forcingAllowances, forcingBoundRounding,
# forcingSide, isRounding, removalTolerance, rowMagnitudeTolerance, activityVerdictTolerance,
# activityViolation, singletonBound.
import math
from fractions import Fraction as F

INF = math.inf
TINY = 5e-324
FEAS = 1e-7
SLACK_RATIO = 1e-12
RANGE_RATIO = 1e-10
LARGEST = 1e15
FLOOR = 2.0 ** -968


def up(x):
    return math.nextafter(x, INF)


def down(x):
    return math.nextafter(x, -INF)


def fma(a, b, c):
    """fl(a*b + c), correctly rounded (finite arguments)."""
    return float(F(a) * F(b) + F(c))


def is_summed(a, bound):
    p = a * bound
    return (not math.isnan(p)) and abs(p) <= LARGEST


class Side:
    """One side (min or max) of one row's activity: double-double + allowance + count."""

    def __init__(self):
        self.high = 0.0
        self.low = 0.0
        self.err = 0.0
        self.counted = 0

    def add(self, a, bound, negated):
        product = a * bound
        remainder = fma(a, bound, -product)
        if negated:
            product = -product
            remainder = -remainder
        high, low = self.high, self.low
        s = high + product
        shifted = s - high
        error = (high - (s - shifted)) + (product - shifted)
        gathered = error + remainder
        tail = low + gathered
        gshift = gathered - error
        glost = (error - (gathered - gshift)) + (remainder - gshift)
        tshift = tail - low
        tlost = (low - (tail - tshift)) + (gathered - tshift)
        lost = abs(glost) + abs(tlost)
        if abs(product) < FLOOR and a != 0 and bound != 0:
            lost += TINY
        if lost != 0:
            self.err = up(self.err + up(lost))
        total = s + tail
        moved = total - s
        self.low = (s - (total - moved)) + (tail - moved)
        self.high = total

    def replace(self, a, old, new):
        if is_summed(a, old):
            self.add(a, old, True)
        else:
            assert self.counted > 0
            self.counted -= 1
        if is_summed(a, new):
            self.add(a, new, False)
        else:
            self.counted += 1


class Row:
    """One row a.x in [rl, ru] over columns with working bounds; everything the P3 test reads."""

    def __init__(self, a, xl, xu, rl, ru):
        self.a = list(a)
        self.xl = list(xl)
        self.xu = list(xu)
        self.rl = rl
        self.ru = ru
        self.model_rl = rl
        self.model_ru = ru
        self.rlR = 0.0
        self.ruR = 0.0
        self.shift = 0.0
        n = len(a)
        self.active = [True] * n
        self.mn = Side()
        self.mx = Side()
        # exact: products of substituted entries
        self.moved = F(0)
        for j in range(n):
            aj = self.a[j]
            if aj == 0:
                continue
            at_min = self.xl[j] if aj > 0 else self.xu[j]
            at_max = self.xu[j] if aj > 0 else self.xl[j]
            if is_summed(aj, at_min):
                self.mn.add(aj, at_min, False)
            else:
                self.mn.counted += 1
            if is_summed(aj, at_max):
                self.mx.add(aj, at_max, False)
            else:
                self.mx.counted += 1

    # -- RowActivity.update for this row
    def update(self, j, old, new):
        lc = old[0] != new[0]
        uc = old[1] != new[1]
        if not lc and not uc:
            return
        a = self.a[j]
        if a == 0:
            return
        minc = lc if a > 0 else uc
        maxc = uc if a > 0 else lc
        if minc:
            self.mn.replace(a, old[0] if a > 0 else old[1], new[0] if a > 0 else new[1])
        if maxc:
            self.mx.replace(a, old[1] if a > 0 else old[0], new[1] if a > 0 else new[0])

    def set_bounds(self, j, lo, hi):
        self.update(j, (self.xl[j], self.xu[j]), (lo, hi))
        self.xl[j] = lo
        self.xu[j] = hi

    def deactivate(self, j):
        self.update(j, (self.xl[j], self.xu[j]), (0.0, 0.0))
        self.active[j] = False

    @staticmethod
    def accumulate(mag, s):
        if not math.isfinite(mag):
            return INF
        if mag == 0:
            return s
        if s == 0:
            return mag
        t = s + mag
        return up(t) if math.isfinite(t) else INF

    def _subtract(self, product, prounding, bound, acc):
        before = bound
        after = before - product
        if not math.isfinite(before):
            return after, acc
        if not math.isfinite(after):
            return after, INF
        partner = after - before
        lost = (before - (after - partner)) + (-product - partner)
        acc = self.accumulate(prounding, acc)
        acc = self.accumulate(abs(lost), acc)
        return after, acc

    def substitute(self, coefficient, value):
        product = coefficient * value
        self.shift += abs(product)
        self.moved += F(coefficient) * F(value)
        if not math.isfinite(product):
            self.rl -= product
            self.ru -= product
            self.rlR = self.ruR = INF
            return
        pr = abs(fma(coefficient, value, -product))
        if abs(product) < FLOOR and coefficient != 0 and value != 0:
            pr += TINY
        self.rl, self.rlR = self._subtract(product, pr, self.rl, self.rlR)
        self.ru, self.ruR = self._subtract(product, pr, self.ru, self.ruR)

    def fix(self, j, value=None):
        """fixedColumns / forcingRows for a column of this row that leaves with `value`."""
        v = self.xl[j] if value is None else value
        self.substitute(self.a[j], v)
        self.deactivate(j)

    # -- readings
    def min_activity(self):
        return -INF if self.mn.counted > 0 else self.mn.high

    def max_activity(self):
        return INF if self.mx.counted > 0 else self.mx.high

    def removal_tolerance(self):
        largest = 0.0
        for j, a in enumerate(self.a):
            if self.active[j]:
                largest = max(largest, abs(a))
        return FEAS * min(1.0, largest)

    def row_magnitude_tolerance(self):
        m = 1.0
        for v in (self.model_rl, self.model_ru, self.rl, self.ru):
            if math.isfinite(v):
                m = max(m, abs(v))
        return FEAS * m

    def verdict_tolerance(self, at_min):
        c = 0.0
        for j, a in enumerate(self.a):
            if not self.active[j]:
                continue
            mag = abs(a * (self.xl[j] if (a > 0) == at_min else self.xu[j]))
            if mag <= LARGEST:
                c += mag
        return max(self.row_magnitude_tolerance(), FEAS * self.shift, FEAS * c)

    def activity_violation(self):
        tol = self.row_magnitude_tolerance()
        least, most = self.min_activity(), self.max_activity()
        if math.isfinite(least) and least > self.ru + tol and least > self.ru + self.verdict_tolerance(True):
            return "aboveUpper"
        if math.isfinite(most) and most < self.rl - tol and most < self.rl - self.verdict_tolerance(False):
            return "belowLower"
        return None

    def allowances(self, at_min):
        contributions = 0.0
        smallest = INF
        for j, a in enumerate(self.a):
            if not self.active[j] or a == 0:
                continue
            bound = self.xl[j] if (a > 0) == at_min else self.xu[j]
            contributions += abs(a * bound)
            smallest = min(smallest, abs(a) * max(1.0, abs(bound)))
        row_bound = self.ru if at_min else self.rl
        return SLACK_RATIO * max(abs(row_bound), contributions), RANGE_RATIO * smallest

    def bound_rounding(self, at_min, mutant=False):
        b = self.ruR if at_min else self.rlR
        s = self.mn.err if at_min else self.mx.err
        if b == 0 or s == 0 or mutant:
            return b + s
        return up(b + s)

    def is_rounding(self, distance, at_min, why=None, mutant=False):
        sigma, rho = self.allowances(at_min)
        seen = abs(distance)
        unseen = self.bound_rounding(at_min, mutant)
        reach = seen + unseen if (seen == 0 or unseen == 0) else up(seen + unseen)
        if why is not None:
            why.update(seen=seen, unseen=unseen, reach=reach, sigma=sigma, rho=rho,
                       sigma_ok=seen <= sigma, rho_ok=reach <= rho)
        return seen <= sigma and reach <= rho

    def forcing_side(self, why=None, mutant=False):
        least, most = self.min_activity(), self.max_activity()
        upper_miss = least - self.ru if math.isfinite(least) and math.isfinite(self.ru) else INF
        lower_miss = self.rl - most if math.isfinite(most) and math.isfinite(self.rl) else INF
        uc = abs(upper_miss) <= FEAS
        lc = abs(lower_miss) <= FEAS
        if why is not None:
            why.update(upper_miss=upper_miss, lower_miss=lower_miss, first=uc or lc)
        if not (uc or lc):
            return None
        if self.activity_violation() is not None:
            if why is not None:
                why["p1"] = True
            return None
        tol = self.removal_tolerance()
        if uc and self.rl <= least + tol and self.is_rounding(upper_miss + self.mn.low, True, why, mutant):
            return "upper"
        if lc and self.ru >= most - tol and self.is_rounding(lower_miss - self.mx.low, False, why, mutant):
            return "lower"
        return None

    # -- exact
    def true_min(self):
        t = F(0)
        for j, a in enumerate(self.a):
            if self.active[j] and a != 0:
                t += F(a) * F(self.xl[j] if a > 0 else self.xu[j])
        return t

    def true_max(self):
        t = F(0)
        for j, a in enumerate(self.a):
            if self.active[j] and a != 0:
                t += F(a) * F(self.xu[j] if a > 0 else self.xl[j])
        return t

    def true_ru(self):
        return F(self.model_ru) - self.moved

    def true_rl(self):
        return F(self.model_rl) - self.moved


def singleton_bound(bound, rounding, side, coefficient):
    plain = bound / coefficient
    if rounding == 0:
        return plain
    size = max(1.0, abs(plain))
    gate = RANGE_RATIO * (abs(coefficient) * size) if math.isfinite(size) else RANGE_RATIO * abs(bound)
    if rounding <= gate:
        return plain
    moved = down(bound - rounding) if side == "lower" else up(bound + rounding)
    q = moved / coefficient
    from_below = (side == "lower") == (coefficient > 0)
    return down(q) if from_below else up(q)


if __name__ == "__main__":
    # The two cases of theSumsOwnRoundingCountsInTheForcingTest
    r = Row([2.0**49, 2.0**-5, -(2.0**-60), -(2.0**-5)], [1, 1, -5, 0], [2, 2, 1, 1], -INF, 2.0**49)
    print("a", r.mn.high.hex(), r.mn.low, r.mn.err.hex(), r.ruR, r.allowances(True), r.forcing_side())
    b = Row([2.0**49, float.fromhex("0x1.0000000000001p-10"), float.fromhex("0x1.0000000000001p-5"), -(2.0**-5 + 2.0**-10)],
            [1, 1, 1, 0], [2, 2, 2, 1], -INF, 2.0**49)
    print("b", b.mn.high.hex(), b.mn.low, b.mn.err.hex(), b.ruR, b.allowances(True), b.forcing_side())
