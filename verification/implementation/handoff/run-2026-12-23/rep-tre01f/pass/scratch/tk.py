"""Toolkit of the group review of TRE-01 (2026-12-23): models in the review's text format,
HiGHS 1.16.1 as the reference, the checker's rule in fractions, enumeration of small models.
Run with python3 -I -B from G/scratch (HiGHS writes its log where it stands)."""
import concurrent.futures as cf
import itertools
import math
import os
import pathlib
import random
import re
import subprocess
import sys
from fractions import Fraction

HERE = pathlib.Path("/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
INF = float("inf")


def num(t):
    return float(t)


def fmt(v):
    if v == INF:
        return "inf"
    if v == -INF:
        return "-inf"
    return repr(float(v))


class Model:
    def __init__(self, name, c, l, u, integer, rows, sense="min", c0=0.0):
        self.name, self.c, self.l, self.u, self.integer, self.rows = name, list(c), list(l), list(u), list(integer), rows
        self.sense, self.c0 = sense, c0  # rows: [(rl, ru, [(j, a)])]

    @property
    def n(self):
        return len(self.c)

    @property
    def m(self):
        return len(self.rows)

    def text(self):
        out = [f"MODEL {self.name}", f"N {self.n} M {self.m} SENSE {self.sense} C0 {fmt(self.c0)}"]
        out.append("C " + " ".join(fmt(v) for v in self.c))
        out.append("L " + " ".join(fmt(v) for v in self.l))
        out.append("U " + " ".join(fmt(v) for v in self.u))
        out.append("I " + " ".join("1" if b else "0" for b in self.integer))
        for rl, ru, entries in self.rows:
            out.append(f"R {len(entries)} {fmt(rl)} {fmt(ru)} " + " ".join(f"{j} {fmt(a)}" for j, a in entries))
        out.append("END")
        return "\n".join(out) + "\n"

    def objective(self, x):
        return self.c0 + sum(Fraction(c) * Fraction(v) for c, v in zip(self.c, x))


def read_models(path):
    models, cur = [], None
    for line in open(path):
        f = line.split()
        if not f:
            continue
        k = f[0]
        if k == "MODEL":
            cur = dict(name=f[1], rows=[])
        elif k == "N":
            cur["sense"], cur["c0"] = f[5], num(f[7])
        elif k == "C":
            cur["c"] = [num(t) for t in f[1:]]
        elif k == "L":
            cur["l"] = [num(t) for t in f[1:]]
        elif k == "U":
            cur["u"] = [num(t) for t in f[1:]]
        elif k == "I":
            cur["integer"] = [t == "1" for t in f[1:]]
        elif k == "R":
            kk = int(f[1])
            cur["rows"].append((num(f[2]), num(f[3]), [(int(f[4 + 2 * e]), num(f[5 + 2 * e])) for e in range(kk)]))
        elif k == "END":
            models.append(Model(cur["name"], cur["c"], cur["l"], cur["u"], cur["integer"], cur["rows"], cur["sense"], cur["c0"]))
    return models


def write_models(path, models):
    with open(path, "w") as f:
        for m in models:
            f.write(m.text())


def write_mps(m, path):
    """Free MPS for HiGHS: a row with two different finite sides is written as two rows, every
    column has its bounds written out, so nothing depends on a reader's defaults."""
    rows = []  # (kind, rhs, entries)
    for rl, ru, entries in m.rows:
        if rl == ru:
            rows.append(("E", rl, entries))
        else:
            if rl > -INF:
                rows.append(("G", rl, entries))
            if ru < INF:
                rows.append(("L", ru, entries))
            if rl == -INF and ru == INF:
                rows.append(("N", 0.0, entries))
    out = [f"NAME {m.name}"]
    if m.sense == "max":
        out += ["OBJSENSE", "    MAX"]
    out.append("ROWS")
    out.append(" N COST")
    for i, (kind, _, _) in enumerate(rows):
        out.append(f" {kind} r{i}")
    cols = [[] for _ in range(m.n)]
    for i, (_, _, entries) in enumerate(rows):
        for j, a in entries:
            cols[j].append((f"r{i}", a))
    out.append("COLUMNS")
    marker = 0
    in_int = False
    for j in range(m.n):
        if m.integer[j] and not in_int:
            out.append(f" MARKER{marker} 'MARKER' 'INTORG'")
            marker += 1
            in_int = True
        if not m.integer[j] and in_int:
            out.append(f" MARKER{marker} 'MARKER' 'INTEND'")
            marker += 1
            in_int = False
        out.append(f" x{j} COST {fmt(m.c[j])}")
        for r, a in cols[j]:
            out.append(f" x{j} {r} {fmt(a)}")
    if in_int:
        out.append(f" MARKER{marker} 'MARKER' 'INTEND'")
    out.append("RHS")
    if m.c0 != 0:
        out.append(f" RHS COST {fmt(-m.c0)}")
    for i, (kind, rhs, _) in enumerate(rows):
        if kind != "N" and rhs != 0:
            out.append(f" RHS r{i} {fmt(rhs)}")
    out.append("BOUNDS")
    for j in range(m.n):
        l, u = m.l[j], m.u[j]
        if l == u:
            out.append(f" FX BND x{j} {fmt(l)}")
            continue
        if l == -INF and u == INF:
            out.append(f" FR BND x{j}")
            continue
        out.append(f" MI BND x{j}" if l == -INF else f" LO BND x{j} {fmt(l)}")
        out.append(f" PL BND x{j}" if u == INF else f" UP BND x{j} {fmt(u)}")
    out.append("ENDATA")
    pathlib.Path(path).write_text("\n".join(out) + "\n")


OPTS = {
    "default": "mip_rel_gap = 0\nmip_abs_gap = 0\nthreads = 1\ntime_limit = 60\nlog_to_console = false\n",
    "tight": "mip_rel_gap = 0\nmip_abs_gap = 0\nmip_feasibility_tolerance = 1e-9\nprimal_feasibility_tolerance = 1e-9\n"
             "dual_feasibility_tolerance = 1e-9\nthreads = 1\ntime_limit = 60\nlog_to_console = false\n",
}


def highs(m, mode="default", work=None, keep=False):
    """(status, objective or None, point or None) of HiGHS on the model."""
    work = pathlib.Path(work or HERE / "hw")
    work.mkdir(parents=True, exist_ok=True)
    tag = f"{m.name}-{mode}-{os.getpid()}-{random.getrandbits(30)}"
    mps, sol, opt = work / f"{tag}.mps", work / f"{tag}.sol", work / f"opts-{mode}.txt"
    if not opt.exists():
        opt.write_text(OPTS[mode])
    write_mps(m, mps)
    r = subprocess.run(["/opt/homebrew/bin/highs", "--options_file", str(opt), "--solution_file", str(sol), str(mps)],
                       capture_output=True, text=True, cwd=str(work))
    status, objective, point = "none", None, None
    if sol.exists():
        lines = sol.read_text().splitlines()
        for k, line in enumerate(lines):
            if line.startswith("Model status"):
                status = lines[k + 1].strip()
            if line.startswith("Objective "):
                objective = float(line.split()[1])
            if line.startswith("# Columns"):
                cnt = int(line.split()[2])
                vals = {}
                for t in lines[k + 1:k + 1 + cnt]:
                    a, b = t.split()
                    vals[a] = float(b)
                if point is None and len(vals) == m.n:
                    point = [vals[f"x{j}"] for j in range(m.n)]
        if "# Primal solution values" in lines:
            k = lines.index("# Primal solution values")
            if lines[k + 1].strip() in ("None", "Infeasible"):
                if lines[k + 1].strip() == "None":
                    point, objective = None, None
    if not keep:
        for p in (mps, sol):
            try:
                p.unlink()
            except FileNotFoundError:
                pass
    return status, objective, point


TOL = Fraction(1, 10 ** 6)


def checker(m, x, tol=TOL):
    """The rule of Scripts/miplib/check_solution.py in fractions: None when the point is accepted,
    else (kind, place, miss / limit)."""
    worst = None

    def see(kind, place, value, lo, hi):
        nonlocal worst
        for side, miss in ((lo, None if lo == -INF else Fraction(lo) - value), (hi, None if hi == INF else value - Fraction(hi))):
            if miss is None or miss <= 0:
                continue
            limit = tol * max(1, abs(Fraction(side)))
            ratio = miss / limit
            if ratio > 1 and (worst is None or ratio > worst[2]):
                worst = (kind, place, ratio)

    xs = [Fraction(v) for v in x]
    for j in range(m.n):
        see("bound", j, xs[j], m.l[j], m.u[j])
        if m.integer[j]:
            d = abs(xs[j] - round(xs[j]))
            if d > tol and (worst is None or d / tol > worst[2]):
                worst = ("integrality", j, d / tol)
    for i, (rl, ru, entries) in enumerate(m.rows):
        act = sum(Fraction(a) * xs[j] for j, a in entries)
        see("row", i, act, rl, ru)
    return worst


def furthest(m, x):
    """The largest miss of a bound or a row in units of the checker's limit (0 when none)."""
    xs = [Fraction(v) for v in x]
    worst = Fraction(0)

    def see(value, lo, hi):
        nonlocal worst
        for side, miss in ((lo, None if lo == -INF else Fraction(lo) - value), (hi, None if hi == INF else value - Fraction(hi))):
            if miss is not None and miss > 0:
                worst = max(worst, miss / (TOL * max(1, abs(Fraction(side)))))

    for j in range(m.n):
        see(xs[j], m.l[j], m.u[j])
    for rl, ru, entries in m.rows:
        see(sum(Fraction(a) * xs[j] for j, a in entries), rl, ru)
    return float(worst)


def enumerate_integer(m, tol=Fraction(0), limit=400000):
    """Pure integer models: the best objective over all whole points within `tol` * max(1, |side|)
    of every row (0: exact). (best or None, count of points); None, -1 when too large."""
    assert all(m.integer)
    ranges = [range(math.ceil(l), math.floor(u) + 1) for l, u in zip(m.l, m.u)]
    size = 1
    for r in ranges:
        size *= len(r)
    if size > limit:
        return None, -1
    best, count = None, 0
    rows = [(None if rl == -INF else Fraction(rl), None if ru == INF else Fraction(ru), [(j, Fraction(a)) for j, a in e]) for rl, ru, e in m.rows]
    c = [Fraction(v) for v in m.c]
    for x in itertools.product(*ranges):
        ok = True
        for rl, ru, e in rows:
            act = sum(a * x[j] for j, a in e)
            if rl is not None and rl - act > tol * max(1, abs(rl)):
                ok = False
                break
            if ru is not None and act - ru > tol * max(1, abs(ru)):
                ok = False
                break
        if ok:
            count += 1
            v = sum(cj * xj for cj, xj in zip(c, x)) + Fraction(m.c0)
            if best is None or (v < best if m.sense == "min" else v > best):
                best = v
    return (None if best is None else float(best)), count


def read_out(path):
    """The probe's lines: {(model, cfg): dict}."""
    keys = ["model", "cfg", "status", "obj", "bound", "nodes", "iters", "closed", "incs", "wholes", "wholeit", "sec",
            "admits", "checker", "unresolved", "same", "kinds", "x", "warnings"]
    out = {}
    for line in open(path):
        f = line.rstrip("\n").split("\t")
        d = dict(zip(keys, f))
        d["obj"] = None if d["obj"] == "-" else float(d["obj"])
        d["bound"] = None if d["bound"] == "-" else float(d["bound"])
        d["x"] = None if d["x"] == "-" else [float(t) for t in d["x"].split(",")]
        for k in ("nodes", "iters", "closed", "incs", "wholes", "wholeit"):
            d[k] = int(d[k])
        d["sec"] = float(d["sec"])
        out[(d["model"], d["cfg"])] = d
    return out


def highs_all(models, mode, cache_path, workers=2):
    """HiGHS on every model, cached in a text file: name|status|objective|point."""
    cache = {}
    p = pathlib.Path(cache_path)
    if p.exists():
        for line in p.read_text().splitlines():
            a = line.split("|")
            cache[a[0]] = (a[1], None if a[2] == "-" else float(a[2]), None if a[3] == "-" else [float(t) for t in a[3].split(",")])
    todo = [m for m in models if m.name not in cache]
    if todo:
        with cf.ThreadPoolExecutor(workers) as pool:
            for m, r in zip(todo, pool.map(lambda mm: highs(mm, mode), todo)):
                cache[m.name] = r
        with open(p, "w") as f:
            for k, (s, o, x) in cache.items():
                f.write(f"{k}|{s}|{'-' if o is None else repr(o)}|{'-' if x is None else ','.join(repr(v) for v in x)}\n")
    return cache


def close(a, b, rel=1e-6):
    return abs(a - b) <= rel * max(1.0, abs(a), abs(b))
