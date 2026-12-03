# Exact-arithmetic port of the presolve (v0.1 rules, P1 test, P2, P3) and its postsolve,
# as read from new/PresolveWorkspace.swift, new/PresolveRules+*.swift, new/Presolve.swift.
# Fractions throughout: substitution is exact, so E = 0 and the singleton gate never opens.
# Purpose: the logic of the interactions (step order, duals, statuses), not rounding.
from fractions import Fraction as F
import math

INF = math.inf
FEAS = F(1, 10**7)
ULP1 = F(1, 2**52)
SIGMA = F(1, 10**12)
RHO = F(1, 10**10)

BASIC, AT_LOWER, AT_UPPER, FREE, FIXED = "basic", "atLower", "atUpper", "free", "fixed"


def fin(v):
    return v != INF and v != -INF


class LP:
    def __init__(self, rows, rl, ru, c, xl, xu):
        # rows: list of dict col->coef (Fractions, nonzero)
        self.rows = rows
        self.m = len(rows)
        self.n = len(c)
        self.rl, self.ru, self.c, self.xl, self.xu = list(rl), list(ru), list(c), list(xl), list(xu)
        self.cols = [dict() for _ in range(self.n)]
        for i, r in enumerate(rows):
            for j, a in r.items():
                self.cols[j][i] = a


class Infeasible(Exception):
    pass


class Workspace:
    def __init__(self, lp, rules=("fixed", "singleton", "emptyRows", "emptyCols", "redundant", "forcing")):
        self.lp = lp
        self.rules = set(rules)
        self.xl, self.xu = list(lp.xl), list(lp.xu)
        self.rl, self.ru = list(lp.rl), list(lp.ru)
        self.c0 = F(0)
        self.colA = [True] * lp.n
        self.rowA = [True] * lp.m
        self.rowCount = [len(r) for r in lp.rows]
        self.colCount = [len(c) for c in lp.cols]
        self.rowShift = [F(0)] * lp.m
        self.steps = []
        self.removed = [F(0)] * lp.n
        self.unbounded = None
        self.changed = False

    # --- activity (recomputed, exact)
    def minAct(self, i):
        s = F(0)
        for j, a in self.lp.rows[i].items():
            if not self.colA[j]:
                continue
            b = self.xl[j] if a > 0 else self.xu[j]
            if not fin(b):
                return -INF
            s += a * b
        return s

    def maxAct(self, i):
        s = F(0)
        for j, a in self.lp.rows[i].items():
            if not self.colA[j]:
                continue
            b = self.xu[j] if a > 0 else self.xl[j]
            if not fin(b):
                return INF
            s += a * b
        return s

    def removalTol(self, i):
        largest = F(0)
        for j, a in self.lp.rows[i].items():
            if self.colA[j]:
                largest = max(largest, abs(a))
        return FEAS * min(F(1), largest)

    def rowMagTol(self, i):
        mag = F(1)
        for v in (self.lp.rl[i], self.lp.ru[i], self.rl[i], self.ru[i]):
            if fin(v):
                mag = max(mag, abs(v))
        return FEAS * mag

    def verdictTol(self, i, atMin):
        contrib = F(0)
        for j, a in self.lp.rows[i].items():
            if not self.colA[j]:
                continue
            b = (self.xl[j] if (a > 0) == atMin else self.xu[j])
            if fin(b):
                contrib += abs(a * b)
        return max(self.rowMagTol(i), FEAS * self.rowShift[i], FEAS * contrib)

    def activityViolation(self, i):
        tol = self.rowMagTol(i)
        least, most = self.minAct(i), self.maxAct(i)
        if fin(least) and fin(self.ru[i]) and least > self.ru[i] + tol and least > self.ru[i] + self.verdictTol(i, True):
            return "above"
        if fin(least) and self.ru[i] == -INF:
            return "above"
        if fin(most) and fin(self.rl[i]) and most < self.rl[i] - tol and most < self.rl[i] - self.verdictTol(i, False):
            return "below"
        if fin(most) and self.rl[i] == INF:
            return "below"
        return None

    def substitute(self, i, a, v):
        p = a * v
        self.rowShift[i] += abs(p)
        self.rowCount[i] -= 1
        if fin(self.rl[i]):
            self.rl[i] -= p
        if fin(self.ru[i]):
            self.ru[i] -= p

    def normalize(self, j):
        if self.xl[j] > self.xu[j]:
            gap = self.xl[j] - self.xu[j]
            if fin(gap) and gap <= FEAS * (1 + abs(self.xl[j])):
                mid = (self.xl[j] + self.xu[j]) / 2
                self.xl[j] = self.xu[j] = mid
            else:
                raise Infeasible("crossed bounds col %d" % j)

    def fixedColumns(self):
        for j in range(self.lp.n):
            if not self.colA[j]:
                continue
            before = (self.xl[j], self.xu[j])
            self.normalize(j)
            if before != (self.xl[j], self.xu[j]):
                self.changed = True
            if "fixed" not in self.rules or self.xl[j] != self.xu[j]:
                continue
            v = self.xl[j]
            for i, a in self.lp.cols[j].items():
                if self.rowA[i]:
                    self.substitute(i, a, v)
            self.c0 += self.lp.c[j] * v
            self.colA[j] = False
            self.removed[j] = v
            self.steps.append(("fixedColumn", j, v))
            self.changed = True

    def activityInfeasibility(self):
        if not (self.rules & {"redundant", "forcing"}):
            return
        for i in range(self.lp.m):
            if self.rowA[i] and self.rowCount[i] >= 2 and self.activityViolation(i):
                raise Infeasible("P1 row %d" % i)

    def lowerRed(self, i, tol):
        if self.rl[i] == -INF:
            return True
        least = self.minAct(i)
        return fin(least) and least >= self.rl[i] - tol

    def upperRed(self, i, tol):
        if self.ru[i] == INF:
            return True
        most = self.maxAct(i)
        return fin(most) and most <= self.ru[i] + tol

    def redundantRows(self):
        if "redundant" not in self.rules:
            return
        for i in range(self.lp.m):
            if not (self.rowA[i] and self.rowCount[i] >= 2):
                continue
            lo = self.lowerRed(i, FEAS)
            up = self.upperRed(i, FEAS)
            if (lo and self.rl[i] > -INF) or (up and self.ru[i] < INF):
                tol = self.removalTol(i)
                lo = lo and self.lowerRed(i, tol)
                up = up and self.upperRed(i, tol)
            if not (lo and up):
                if lo and self.rl[i] > -INF:
                    self.rl[i] = -INF
                    self.steps.append(("relaxedRowSide", i, False))
                    self.changed = True
                elif up and self.ru[i] < INF:
                    self.ru[i] = INF
                    self.steps.append(("relaxedRowSide", i, True))
                    self.changed = True
                continue
            self.rowA[i] = False
            for j in self.lp.rows[i]:
                if self.colA[j]:
                    self.colCount[j] -= 1
            self.steps.append(("redundantRow", i))
            self.changed = True

    def allowances(self, i, atMin):
        contrib = F(0)
        smallest = None
        for j, a in self.lp.rows[i].items():
            if not self.colA[j]:
                continue
            b = self.xl[j] if (a > 0) == atMin else self.xu[j]
            contrib += abs(a * b)
            v = abs(a) * max(F(1), abs(b))
            smallest = v if smallest is None else min(smallest, v)
        rb = self.ru[i] if atMin else self.rl[i]
        return SIGMA * max(abs(rb), contrib), (RHO * smallest if smallest is not None else INF)

    def isRounding(self, d, i, atMin):
        sig, rho = self.allowances(i, atMin)
        seen = abs(d)
        return seen <= sig and seen <= rho

    def forcingSide(self, i):
        least, most = self.minAct(i), self.maxAct(i)
        upperMiss = least - self.ru[i] if fin(least) and fin(self.ru[i]) else INF
        lowerMiss = self.rl[i] - most if fin(most) and fin(self.rl[i]) else INF
        uc = abs(upperMiss) <= FEAS
        lc = abs(lowerMiss) <= FEAS
        if not (uc or lc):
            return None
        if self.activityViolation(i) is not None:
            return None
        tol = self.removalTol(i)
        if uc and (self.rl[i] == -INF or self.rl[i] <= least + tol) and self.isRounding(upperMiss, i, True):
            return "upper"
        if lc and (self.ru[i] == INF or self.ru[i] >= most - tol) and self.isRounding(lowerMiss, i, False):
            return "lower"
        return None

    def forcingRows(self):
        if "forcing" not in self.rules:
            return
        for i in range(self.lp.m):
            if not (self.rowA[i] and self.rowCount[i] >= 2):
                continue
            side = self.forcingSide(i)
            if side is None:
                continue
            atUpper = side == "upper"
            forced = []
            for j in sorted(self.lp.rows[i]):
                a = self.lp.rows[i][j]
                if not self.colA[j]:
                    continue
                atLower = (a > 0) == atUpper
                v = self.xl[j] if atLower else self.xu[j]
                assert fin(v)
                forced.append((j, a, v, atLower))
            self.rowA[i] = False
            for j in self.lp.rows[i]:
                if self.colA[j]:
                    self.colCount[j] -= 1
            for (j, a, v, atLower) in forced:
                for k, ak in self.lp.cols[j].items():
                    if self.rowA[k]:
                        self.substitute(k, ak, v)
                self.c0 += self.lp.c[j] * v
                self.colA[j] = False
                self.removed[j] = v
            self.steps.append(("forcingRow", i, atUpper, forced))
            self.changed = True

    def singletonRows(self):
        if "singleton" not in self.rules:
            return
        for i in range(self.lp.m):
            if not (self.rowA[i] and self.rowCount[i] == 1):
                continue
            col = None
            for j in sorted(self.lp.rows[i]):
                if self.colA[j]:
                    col = j
                    break
            if col is None:
                continue
            a = self.lp.rows[i][col]
            lo = self.rl[i] / a if fin(self.rl[i]) else (self.rl[i] if a > 0 else -self.rl[i])
            hi = self.ru[i] / a if fin(self.ru[i]) else (self.ru[i] if a > 0 else -self.ru[i])
            if a < 0:
                lo, hi = hi, lo
            tl = lo > self.xl[col]
            tu = hi < self.xu[col]
            if tl:
                self.xl[col] = lo
            if tu:
                self.xu[col] = hi
            self.rowA[i] = False
            self.colCount[col] -= 1
            self.steps.append(("singletonRow", i, col, a, tl, tu))
            self.changed = True

    def emptyRowViolation(self, i):
        tol = FEAS * (1 + self.rowShift[i])
        if self.rl[i] > tol or self.ru[i] < -tol:
            raise Infeasible("empty row %d" % i)

    def emptyRows(self):
        if "emptyRows" not in self.rules:
            return
        for i in range(self.lp.m):
            if self.rowA[i] and self.rowCount[i] == 0:
                self.emptyRowViolation(i)
                self.rowA[i] = False
                self.steps.append(("emptyRow", i))
                self.changed = True

    def emptyColumns(self):
        if "emptyCols" not in self.rules:
            return
        for j in range(self.lp.n):
            if not (self.colA[j] and self.colCount[j] == 0):
                continue
            self.normalize(j)
            cost = self.lp.c[j]
            if cost > 0:
                v, st = self.xl[j], AT_LOWER
            elif cost < 0:
                v, st = self.xu[j], AT_UPPER
            elif self.xl[j] > -INF:
                v, st = self.xl[j], AT_LOWER
            elif self.xu[j] < INF:
                v, st = self.xu[j], AT_UPPER
            else:
                v, st = F(0), FREE
            if not fin(v):
                if self.unbounded is None:
                    self.unbounded = j
                if cost > 0:
                    v, st = (self.xu[j], AT_UPPER) if self.xu[j] < INF else (F(0), FREE)
                else:
                    v, st = (self.xl[j], AT_LOWER) if self.xl[j] > -INF else (F(0), FREE)
            if self.xl[j] == self.xu[j]:
                st = FIXED
            self.c0 += cost * v
            self.colA[j] = False
            self.removed[j] = v
            self.steps.append(("emptyColumn", j, v, st))
            self.changed = True

    def run(self, maxPasses=20):
        self.changed = True
        p = 0
        while self.changed and p < maxPasses:
            self.changed = False
            p += 1
            self.fixedColumns()
            self.activityInfeasibility()
            self.redundantRows()
            self.forcingRows()
            self.singletonRows()
            self.emptyRows()
            self.emptyColumns()
        for j in range(self.lp.n):
            if self.colA[j]:
                self.normalize(j)
        for i in range(self.lp.m):
            if self.rowA[i] and self.rowCount[i] == 0:
                self.emptyRowViolation(i)
        return Presolve(self)


class Presolve:
    def __init__(self, w):
        lp = w.lp
        self.original = lp
        self.steps = list(w.steps)
        self.removed = list(w.removed)
        self.colOrigin = [j for j in range(lp.n) if w.colA[j]]
        self.rowOrigin = [i for i in range(lp.m) if w.rowA[i]]
        newcol = {j: k for k, j in enumerate(self.colOrigin)}
        rows = []
        for i in self.rowOrigin:
            rows.append({newcol[j]: a for j, a in lp.rows[i].items() if w.colA[j]})
        self.reduced = LP(rows, [w.rl[i] for i in self.rowOrigin], [w.ru[i] for i in self.rowOrigin],
                          [lp.c[j] for j in self.colOrigin], [w.xl[j] for j in self.colOrigin],
                          [w.xu[j] for j in self.colOrigin])
        self.c0 = w.c0
        self.unbounded = w.unbounded

    def expandPrimal(self, x):
        full = list(self.removed)
        for k, j in enumerate(self.colOrigin):
            full[j] = x[k]
        return full

    def redCostWithoutRow(self, col, row, y):
        d = self.original.c[col]
        for i, a in sorted(self.original.cols[col].items()):
            if i != row:
                d -= a * y[i]
        return d

    def forcingDual(self, row, atUpper, cols, y):
        dual = F(0)
        att = None
        for (j, a, v, atLower) in cols:
            ratio = self.redCostWithoutRow(j, row, y) / a
            if (ratio < dual) if atUpper else (ratio > dual):
                dual = ratio
                att = j
            elif ratio == dual and att is not None and j < att:
                att = j
        return dual, att

    def singletonClaim(self, col, tl, tu, y):
        d = self.original.c[col]
        mag = abs(d)
        for i, a in sorted(self.original.cols[col].items()):
            t = a * y[i]
            d -= t
            mag += abs(t)
        rounding = (len(self.original.cols[col]) + 1) * ULP1 * mag
        claimable = abs(d) > rounding
        return d, claimable and tl and d > 0, claimable and tu and d < 0

    def expandDual(self, y):
        full = [F(0)] * self.original.m
        for k, i in enumerate(self.rowOrigin):
            full[i] = y[k]
        for st in reversed(self.steps):
            kind = st[0]
            if kind == "redundantRow":
                full[st[1]] = F(0)
            elif kind == "forcingRow":
                _, row, atUpper, cols = st
                full[row] = self.forcingDual(row, atUpper, cols, full)[0]
            elif kind == "singletonRow":
                _, row, col, a, tl, tu = st
                d, cl, cu = self.singletonClaim(col, tl, tu, full)
                if cl or cu:
                    full[row] = d / a
        return full

    def expandBasis(self, status_r, y=None):
        lp = self.original
        n, m = lp.n, lp.m
        rn = self.reduced.n
        full = [F(0)] * m
        if y is not None:
            for k, i in enumerate(self.rowOrigin):
                full[i] = y[k]
        status = [BASIC] * (n + m)
        for k, j in enumerate(self.colOrigin):
            status[j] = status_r[k]
        for k, i in enumerate(self.rowOrigin):
            status[n + i] = status_r[rn + k]
        for st in reversed(self.steps):
            kind = st[0]
            if kind == "fixedColumn":
                status[st[1]] = FIXED
            elif kind == "emptyColumn":
                status[st[1]] = st[3]
            elif kind == "emptyRow":
                status[n + st[1]] = BASIC
            elif kind == "redundantRow":
                status[n + st[1]] = BASIC
            elif kind == "forcingRow":
                _, row, atUpper, cols = st
                for (j, a, v, atLower) in cols:
                    status[j] = AT_LOWER if atLower else AT_UPPER
                status[n + row] = BASIC
                if y is not None:
                    dual, att = self.forcingDual(row, atUpper, cols, full)
                    full[row] = dual
                    if att is not None:
                        status[att] = BASIC
                        side = AT_UPPER if atUpper else AT_LOWER
                        status[n + row] = FIXED if lp.rl[row] == lp.ru[row] else side
            elif kind == "relaxedRowSide":
                _, row, upper = st
                kept = AT_LOWER if upper else AT_UPPER
                if status[n + row] == kept and lp.rl[row] == lp.ru[row]:
                    status[n + row] = FIXED
            elif kind == "singletonRow":
                _, row, col, a, tl, tu = st
                cur = status[col]
                onLower = tl and cur in (AT_LOWER, FIXED)
                onUpper = (not onLower) and tu and cur in (AT_UPPER, FIXED)
                if y is not None:
                    d, cl, cu = self.singletonClaim(col, tl, tu, full)
                    if cl or cu:
                        full[row] = d / a
                    if cur == FIXED:
                        if tl and tu:
                            onLower = d >= 0
                            onUpper = not onLower
                        else:
                            onLower = cl
                            onUpper = cu
                            if not cl and not cu:
                                if tl:
                                    status[col] = AT_UPPER
                                if tu:
                                    status[col] = AT_LOWER
                logical = None
                if onLower:
                    logical = AT_LOWER if a > 0 else AT_UPPER
                elif onUpper:
                    logical = AT_UPPER if a > 0 else AT_LOWER
                if logical is not None:
                    status[col] = BASIC
                    status[n + row] = FIXED if lp.rl[row] == lp.ru[row] else logical
                else:
                    status[n + row] = BASIC
        return status
