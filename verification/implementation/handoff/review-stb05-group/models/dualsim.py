# A re-implementation, in Python, of SimplexEngine.runDual (snapshot SimplexEngine+Dual.swift:310-630)
# under the boxes of dual phase 1 (installPhaseOneBounds) or the +-1e6 boxes (installArtificialBounds),
# to look at what the dual method does on netlib israel without presolve and scaling.
# The linear algebra is numpy's (explicit inverse, product-form updates, refactor every 100 updates),
# not the package's dense LU: rounding differs, the rules do not.
import sys, math, os
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from parse_mps import read_mps

INF = float('inf')
AT_LOWER, AT_UPPER, FREE, FIXED, BASIC = 'L', 'U', 'F', 'X', 'B'

class Engine:
    def __init__(self, lp, opts=None):
        self.o = dict(perturbation='off', rowmax='all', longstep=True, bland=True, order='auto',
                      box_free=1000.0, box_one=1.0, trace=False, perturb_start=False, stall_window=1000, dse=True, always_bland=False, seed=0x5A17C0DE12345678)
        if opts: self.o.update(opts)
        m, n = lp['m'], lp['n']
        self.m, self.n, self.total = m, n, m + n
        A = np.zeros((m, n))
        for j, col in enumerate(lp['A']):
            for i, v in col.items(): A[i, j] = v
        self.A = A
        self.Afull = np.hstack([A, -np.eye(m)])
        self.rows_nz = [np.nonzero(A[i])[0] for i in range(m)]
        self.trueLower = np.array(lp['xl'] + lp['rl'], dtype=float)
        self.trueUpper = np.array(lp['xu'] + lp['ru'], dtype=float)
        self.lower = self.trueLower.copy(); self.upper = self.trueUpper.copy()
        self.trueCost = np.array(lp['c'] + [0.0] * m); self.cost = self.trueCost.copy()
        self.c0 = lp['c0']
        self.status = [AT_LOWER] * self.total
        self.head = [n + i for i in range(m)]
        self.pos = [-1] * self.total
        for i in range(m):
            self.pos[n + i] = i; self.status[n + i] = BASIC
        self.x = np.zeros(self.total); self.y = np.zeros(m); self.d = np.zeros(self.total)
        for j in range(n):
            self.status[j] = self.natural(j); self.place(j)
        self.dse = np.ones(m)
        self.iterations = 0
        self.updates = 0; self.growth = 0.0
        self.hasFactor = False
        self.tolP = self.tolD = self.tolPivot = 1e-7
        self.costsPerturbed = False
        self.blandRemaining = 0
        self.fragilePivots = 0
        self.rng = self.o['seed']
        self.hashes = []
        self.refactorizations = 0
        self.iterationsSinceResidualCheck = 0
        self.stats = dict(flips=0, degenerate=0, bland_starts=0, cycles=0, fragile=0, rejected=0, zero_primal=0)
        self.log = []

    # --- basics
    def natural(self, j):
        lo, up = self.lower[j], self.upper[j]
        if lo == up: return FIXED
        if lo > -INF: return AT_LOWER
        if up < INF: return AT_UPPER
        return FREE
    def place(self, j):
        s = self.status[j]
        if s in (AT_LOWER, FIXED): self.x[j] = self.lower[j]
        elif s == AT_UPPER: self.x[j] = self.upper[j]
        elif s == FREE: self.x[j] = 0.0
    def refactorize(self):
        B = self.Afull[:, self.head]
        self.Binv = np.linalg.inv(B)
        self.hasFactor = True; self.updates = 0; self.growth = 0.0
        self.refactorizations += 1; self.iterationsSinceResidualCheck = 0
    def needsRefactor(self):
        return self.updates >= 100 or self.growth > 1e7
    def nonbasic_mask(self):
        return np.array([p < 0 for p in self.pos])
    def computePrimals(self):
        nb = self.nonbasic_mask()
        rhs = -(self.Afull[:, nb] @ self.x[nb])
        xb = self.Binv @ rhs
        for k in range(self.m): self.x[self.head[k]] = xb[k]
    def computeDuals(self):
        cb = self.cost[self.head]
        self.y = self.Binv.T @ cb
        self.d = self.cost - self.Afull.T @ self.y
        for k in range(self.m): self.d[self.head[k]] = 0.0
    def objective(self):
        return self.c0 + float(self.trueCost[:self.n] @ self.x[:self.n])
    def flipsRestore(self):
        remaining = 0.0; flipped = False
        for j in range(self.total):
            if self.pos[j] >= 0: continue
            dj = self.d[j]; s = self.status[j]
            if s == AT_LOWER and dj < -self.tolD:
                if self.upper[j] < INF:
                    self.status[j] = AT_UPPER; self.place(j); flipped = True
                else: remaining = max(remaining, -dj)
            elif s == AT_UPPER and dj > self.tolD:
                if self.lower[j] > -INF:
                    self.status[j] = AT_LOWER; self.place(j); flipped = True
                else: remaining = max(remaining, dj)
            elif s == FREE and abs(dj) > self.tolD:
                remaining = max(remaining, abs(dj))
        return remaining, flipped
    def shiftCosts(self):
        shifted = 0
        for j in range(self.total):
            if self.pos[j] >= 0: continue
            dj = self.d[j]; s = self.status[j]
            wrong = (s == AT_LOWER and dj < -self.tolD) or (s == AT_UPPER and dj > self.tolD) or (s == FREE and abs(dj) > self.tolD)
            if wrong:
                self.cost[j] -= dj; self.d[j] = 0.0; shifted += 1
        if shifted: self.costsPerturbed = True
        return shifted
    def nextRandom(self):
        def mix(v):
            M = (1 << 64) - 1
            z = (v + 0x9E3779B97F4A7C15) & M
            z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & M
            z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & M
            return z ^ (z >> 31)
        self.rng = mix(self.rng)
        return (self.rng >> 11) * (1.0 / 9007199254740992.0)
    def perturbCosts(self):
        for j in range(self.total):
            if self.pos[j] >= 0: continue
            amount = 1e-6 * (1 + abs(self.cost[j])) * (0.5 + 0.5 * self.nextRandom())
            if self.status[j] == AT_LOWER: self.cost[j] += amount; self.d[j] += amount
            elif self.status[j] == AT_UPPER: self.cost[j] -= amount; self.d[j] -= amount
        self.costsPerturbed = True
    def degeneracyFraction(self):
        c = 0
        for k in range(self.m):
            j = self.head[k]; v = self.x[j]
            if abs(v - self.lower[j]) <= self.tolP or abs(self.upper[j] - v) <= self.tolP: c += 1
        return c / self.m
    def residualAcceptable(self):
        res = self.Afull @ self.x
        nb = self.nonbasic_mask()
        rhs = self.Afull[:, nb] @ self.x[nb]
        return np.max(np.abs(res)) <= 1e-6 * (1 + np.max(np.abs(rhs)))
    def checkResidual(self):
        self.iterationsSinceResidualCheck = 0
        recomputed = False; fails = 0
        while True:
            if self.residualAcceptable(): return recomputed
            fails += 1
            if fails >= 3: raise RuntimeError('residual check failed three times')
            self.refactorize(); self.computePrimals(); recomputed = True
    def basisKey(self):
        return (frozenset(self.head), frozenset(j for j in range(self.total) if self.pos[j] < 0 and self.status[j] == AT_UPPER))

    # --- boxes
    def installPhaseOne(self):
        free, one = self.o['box_free'], self.o['box_one']
        for j in range(self.total):
            hl, hu = self.trueLower[j] > -INF, self.trueUpper[j] < INF
            if not hl and not hu: self.lower[j], self.upper[j] = -free, free
            elif hl and not hu: self.lower[j], self.upper[j] = 0.0, one
            elif hu and not hl: self.lower[j], self.upper[j] = -one, 0.0
            else: self.lower[j], self.upper[j] = 0.0, 0.0
            if self.pos[j] >= 0: continue
            self.status[j] = FIXED if self.lower[j] == self.upper[j] else (AT_LOWER if self.d[j] >= 0 else AT_UPPER)
            self.place(j)
    def installArtificial(self):
        big = 1e6
        for j in range(self.total):
            if self.pos[j] >= 0: continue
            if self.lower[j] == -INF: self.lower[j] = min(-big, self.upper[j] - 1)
            if self.upper[j] == INF: self.upper[j] = max(big, self.lower[j] + 1)
            self.status[j] = FIXED if self.lower[j] == self.upper[j] else (AT_LOWER if self.d[j] >= 0 else AT_UPPER)
            self.place(j)

    # --- the dual loop
    def runDual(self, limit, sample=None):
        m, n, total = self.m, self.n, self.total
        if not self.hasFactor: self.refactorize()
        self.computePrimals(); self.computeDuals()
        if self.flipsRestore()[1]: self.computePrimals()
        if self.o['perturb_start'] and not self.costsPerturbed: self.perturbCosts()
        verifications = 0; forceRefactor = False; shifts = 0
        bestProgress = -INF; lastProgressIteration = self.iterations
        self.hashes = []
        rejected = [False] * m; rejectedCount = 0
        stallReference = -INF; stallSince = self.iterations; stallAnswered = False
        while True:
            if self.iterations >= limit: return 'iterationLimit'
            if forceRefactor or not self.hasFactor or self.needsRefactor():
                forceRefactor = False
                self.refactorize(); self.computePrimals(); self.checkResidual(); self.computeDuals()
                if self.flipsRestore()[1]: self.computePrimals()
                shifts += self.shiftCosts()
            elif self.iterationsSinceResidualCheck >= 50:
                if self.checkResidual():
                    self.computeDuals()
                    if self.flipsRestore()[1]: self.computePrimals()
                    shifts += self.shiftCosts()
            if self.o['always_bland']: self.blandRemaining = 50
            # leaving row
            r = -1; bestScore = 0.0; feas = self.tolP; infsum = 0.0; ninf = 0
            for k in range(m):
                j = self.head[k]; v = self.x[j]
                viol = max(self.lower[j] - v, v - self.upper[j])
                if viol <= feas: continue
                infsum += viol; ninf += 1
                if rejected[k]: continue
                score = viol * viol / self.dse[k]
                if self.blandRemaining > 0:
                    if r < 0 or j < self.head[r]: r = k
                elif score > bestScore:
                    bestScore = score; r = k
            if sample: sample(self, infsum, ninf)
            if r < 0:
                if self.updates > 0 and verifications < 8:
                    verifications += 1; forceRefactor = True; continue
                if rejectedCount > 0:
                    if verifications < 12:
                        verifications += 1; rejected = [False] * m; rejectedCount = 0; forceRefactor = True; continue
                    raise RuntimeError('no stable pivot for an infeasible row')
                return 'optimal'
            p = self.head[r]
            below = self.x[p] < self.lower[p]
            gap = self.lower[p] - self.x[p] if below else self.x[p] - self.upper[p]
            s = -1.0 if below else 1.0
            rho = self.Binv[r, :].copy()
            rowAlpha = rho @ self.Afull
            # candidate order: sparse path lists touched columns row by row, dense path 0..<total
            nzr = np.nonzero(rho)[0]
            sparse = not (len(nzr) > 0.10 * m)
            if self.o['order'] == 'dense': sparse = False
            if sparse:
                order = []; marked = set()
                for i in nzr:
                    for j in self.rows_nz[i]:
                        if j not in marked: marked.add(j); order.append(int(j))
                    order.append(n + int(i))
            else:
                order = range(total)
            cands = []; rowMax = 0.0; rowMaxElig = 0.0
            for j in order:
                if self.pos[j] >= 0: continue
                entry = s * rowAlpha[j]; mag = abs(entry)
                st = self.status[j]
                if mag > rowMax: rowMax = mag
                if st != FIXED and mag > rowMaxElig: rowMaxElig = mag
                if st == AT_LOWER and entry > 0: cands.append([j, entry, max(self.d[j], 0.0) / entry])
                elif st == AT_UPPER and entry < 0: cands.append([j, entry, min(self.d[j], 0.0) / entry])
                elif st == FREE and entry != 0: cands.append([j, entry, 0.0])
            if self.o['rowmax'] == 'eligible': rowMax = rowMaxElig
            pivTol = max(self.tolPivot * rowMax, 1e-12)
            fragile = False
            if not any(abs(c[1]) > pivTol for c in cands):
                if self.updates > 0 and verifications < 8:
                    verifications += 1; forceRefactor = True; continue
                floor = max(1e-3 * pivTol, 1e-12)
                cands = [c for c in cands if abs(c[1]) > floor]
                if not cands:
                    return 'infeasible'
                if self.fragilePivots >= m + 50: raise RuntimeError('only fragile pivots')
                fragile = True
            else:
                cands = [c for c in cands if abs(c[1]) > pivTol]
            cands.sort(key=lambda c: c[2])   # stable
            first = 0; flips = []
            if self.o['longstep']:
                while first < len(cands) - 1:
                    j, entry, ratio = cands[first]
                    rng = self.upper[j] - self.lower[j]
                    if self.status[j] == FREE or not rng < INF: break
                    red = abs(entry) * rng
                    if gap - red <= feas: break
                    gap -= red; flips.append(j); first += 1
            ratioMax = INF
            for k in range(first, len(cands)):
                lim = cands[k][2] + self.tolD / abs(cands[k][1])
                if lim < ratioMax: ratioMax = lim
            chosen = -1; bestMag = 0.0
            for k in range(first, len(cands)):
                if not cands[k][2] <= ratioMax: continue
                mag = abs(cands[k][1])
                if self.blandRemaining > 0 and self.o['bland']:
                    if chosen < 0 or cands[k][0] < cands[chosen][0]: chosen = k
                elif mag > bestMag:
                    bestMag = mag; chosen = k
            if chosen < 0: chosen = first
            q = cands[chosen][0]
            alpha = self.Binv @ self.Afull[:, q]
            alphaR = alpha[r]
            agreement = 1e-3 * abs(alphaR) if fragile else 1e-6 * (1 + abs(alphaR))
            if abs(alphaR) < 1e-11 or abs(alphaR - rowAlpha[q]) > agreement:
                if self.updates > 0: forceRefactor = True
                else:
                    if not rejected[r]: rejected[r] = True; rejectedCount += 1; self.stats['rejected'] += 1
                continue
            if flips:
                work = np.zeros(m)
                for j in flips:
                    delta = (self.upper[j] - self.lower[j]) if self.status[j] == AT_LOWER else (self.lower[j] - self.upper[j])
                    work += self.Afull[:, j] * delta
                    self.status[j] = AT_UPPER if self.status[j] == AT_LOWER else AT_LOWER
                    self.place(j)
                w = self.Binv @ work
                for k in range(m): self.x[self.head[k]] -= w[k]
                self.stats['flips'] += len(flips)
            target = self.lower[p] if below else self.upper[p]
            thetaP = (self.x[p] - target) / alphaR
            if thetaP != 0:
                for i in range(m):
                    if alpha[i] != 0: self.x[self.head[i]] -= thetaP * alpha[i]
                self.x[q] += thetaP
            else: self.stats['zero_primal'] += 1
            self.x[p] = target
            exactWeight = float(rho @ rho)
            tau = self.Binv @ rho
            kappa = alpha / alphaR
            if self.o['dse']:
                self.dse = np.maximum(self.dse - 2 * kappa * tau + kappa * kappa * exactWeight, 1e-4)
                self.dse[r] = max(exactWeight / (alphaR * alphaR), 1e-4)
            # dual step
            thetaD = self.d[q] / alphaR
            dq_before = self.d[q]
            if thetaD != 0:
                nb = self.nonbasic_mask()
                self.d[nb] -= thetaD * rowAlpha[nb]
                self.y += thetaD * rho
            else: self.stats['degenerate'] += 1
            self.d[q] = 0.0; self.d[p] = -thetaD
            # exchange
            self.head[r] = q; self.pos[q] = r; self.pos[p] = -1
            self.status[q] = BASIC
            self.status[p] = FIXED if self.lower[p] == self.upper[p] else (AT_LOWER if below else AT_UPPER)
            # product-form update of the inverse
            eta = -alpha / alphaR; eta[r] = 1.0 / alphaR
            rowr = self.Binv[r, :].copy()
            self.Binv += np.outer(eta, rowr); self.Binv[r, :] = eta[r] * rowr
            self.updates += 1
            g = np.max(np.abs(alpha / alphaR)); self.growth = max(self.growth, g)
            self.iterations += 1; self.iterationsSinceResidualCheck += 1
            if self.o['trace']:
                self.log.append((self.iterations, p, q, len(flips), dq_before, thetaD, thetaP, alphaR, self.blandRemaining, fragile, len(cands)))
            if rejectedCount > 0: rejected = [False] * m; rejectedCount = 0
            if self.blandRemaining > 0: self.blandRemaining -= 1
            if abs(alphaR) < 1e-7: self.iterationsSinceResidualCheck = 50
            if fragile: self.fragilePivots += 1; forceRefactor = True; self.stats['fragile'] += 1
            key = self.basisKey()
            repeated = key in self.hashes[-64:]
            self.hashes.append(key)
            if repeated:
                self.stats['cycles'] += 1
                if self.blandRemaining == 0:
                    self.blandRemaining = 50; forceRefactor = True; self.hashes = []; self.stats['bland_starts'] += 1
            if self.iterations % 100 == 0:
                progress = self.objective()
                if progress > bestProgress + 1e-9 * (1 + abs(bestProgress)):
                    bestProgress = progress; lastProgressIteration = self.iterations
                elif self.iterations - lastProgressIteration >= 1000 and self.o['perturbation'] == 'onStall' and not self.costsPerturbed and self.degeneracyFraction() > 0.3:
                    self.perturbCosts(); lastProgressIteration = self.iterations; stallAnswered = True
                threshold = stallReference + 1e-9 * (1 + abs(stallReference))
                if not (progress <= threshold):
                    stallReference = progress; stallSince = self.iterations
                elif self.iterations - stallSince >= self.o['stall_window'] and self.o['perturbation'] == 'onStall' and not stallAnswered:
                    self.perturbCosts(); stallAnswered = True; stallSince = self.iterations; lastProgressIteration = self.iterations
            if shifts > 0: self.costsPerturbed = True

def start(lp, opts=None):
    e = Engine(lp, opts)
    e.refactorize(); e.computePrimals(); e.computeDuals()
    rem, fl = e.flipsRestore()
    if fl: e.computePrimals()
    return e, rem

if __name__ == '__main__':
    path = sys.argv[1]; mode = sys.argv[2]; limit = int(sys.argv[3])
    opts = {}
    for a in sys.argv[4:]:
        k, v = a.split('=')
        if v in ('True', 'False'): v = (v == 'True')
        else:
            try: v = float(v)
            except ValueError: pass
        opts[k] = v
    lp = read_mps(path)
    e, rem = start(lp, opts)
    print('start: dual infeasibility after flips', rem, 'primal infeasible rows', sum(1 for k in range(e.m) if max(e.lower[e.head[k]] - e.x[e.head[k]], e.x[e.head[k]] - e.upper[e.head[k]]) > 1e-7))
    if mode == 'phase1': e.installPhaseOne()
    else: e.installArtificial()
    samples = []
    def sample(en, infsum, ninf):
        if en.iterations % 50 == 0 and (not samples or samples[-1][0] != en.iterations):
            samples.append((en.iterations, en.objective(), infsum, ninf, en.blandRemaining))
    ended = e.runDual(limit, sample)
    for sm in samples[:60]: print('it %5d obj %.10g  infsum %.6g  ninf %d bland %d' % sm)
    if len(samples) > 60:
        print('...')
        for sm in samples[-5:]: print('it %5d obj %.10g  infsum %.6g  ninf %d bland %d' % sm)
    print('ended', ended, 'iterations', e.iterations, 'objective', e.objective(), 'refactorizations', e.refactorizations)
    print('stats', e.stats, 'costsPerturbed', e.costsPerturbed)
