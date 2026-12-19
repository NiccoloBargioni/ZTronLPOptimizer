"""Random small MIPs as MPS; Runner with ZTRONLP_CUTS=off and =mir (and gomory,cover,mir); scipy milp (HiGHS) as reference."""
import json, os, random, subprocess, sys

RUNNER = "/private/tmp/claude-501/s/642156962994/scratchpad/pkg/Scripts/miplib/.build/release/Runner"
OUT = "/private/tmp/claude-501/s/642156962994/scratchpad/review/scratch/models"
os.makedirs(OUT, exist_ok=True)


def gen(seed):
    r = random.Random(seed)
    kind = seed % 3
    cols = []  # (name, lo, hi, integer)
    rows = []  # (sense, coeffs dict, rhs)  sense in L,G,E
    obj = {}
    if kind == 0:
        # fixed charge with VUBs, fractional demand, general integers
        k = r.randint(3, 5)
        for i in range(k):
            cols.append((f"X{i}", 0.0, None, False))
        for i in range(k):
            cols.append((f"Y{i}", 0.0, 1.0, True))
        g = r.randint(1, 2)
        for i in range(g):
            cols.append((f"Z{i}", 0.0, float(r.randint(2, 5)), True))
        for i in range(k):
            u = round(r.uniform(1.5, 9.0), 2)
            rows.append(("L", {f"X{i}": 1.0, f"Y{i}": -u}, 0.0))
            obj[f"X{i}"] = round(r.uniform(0.1, 3), 2)
            obj[f"Y{i}"] = round(r.uniform(1, 20), 2)
        for i in range(g):
            obj[f"Z{i}"] = round(r.uniform(1, 10), 2)
        # demand rows
        for d in range(r.randint(1, 2)):
            c = {f"X{i}": 1.0 for i in range(k) if r.random() < 0.8}
            for i in range(g):
                if r.random() < 0.6:
                    c[f"Z{i}"] = round(r.uniform(0.5, 3.5), 2)
            rows.append(("G", c, round(r.uniform(3, 12), 2)))
        if r.random() < 0.5:
            c = {f"X{i}": round(r.uniform(0.5, 2), 2) for i in range(k)}
            rows.append(("L", c, round(r.uniform(10, 25), 2)))
        sense = "min"
    elif kind == 1:
        # general mixed with fractional data, equality rows, negative bounds
        n = r.randint(4, 7)
        for j in range(n):
            integer = r.random() < 0.5
            lo = float(r.choice([0, 0, -1, -2])) if integer else round(r.choice([0, 0, -1.5, -3.25]), 2)
            hi = lo + (r.randint(1, 4) if integer else round(r.uniform(1, 6), 2))
            cols.append((f"C{j}", lo, hi, integer))
            obj[f"C{j}"] = round(r.uniform(-5, 5), 2)
        for i in range(r.randint(3, 6)):
            c = {f"C{j}": round(r.uniform(-4, 4), 2) for j in range(n) if r.random() < 0.6}
            if not c:
                continue
            s = r.choice(["L", "L", "G", "E"]) if i > 0 else "L"
            rows.append((s, c, round(r.uniform(-3, 8), 3)))
        sense = r.choice(["min", "max"])
    else:
        # lot sizing: periods, production x_t <= C y_t, stock s_t, balance equality
        T = r.randint(3, 5)
        C = round(r.uniform(4, 12), 2)
        for t in range(T):
            cols += [(f"P{t}", 0.0, None, False), (f"S{t}", 0.0, None, False), (f"Y{t}", 0.0, 1.0, True)]
            obj[f"P{t}"] = round(r.uniform(0.5, 2), 2)
            obj[f"S{t}"] = round(r.uniform(0.1, 1), 2)
            obj[f"Y{t}"] = round(r.uniform(5, 30), 2)
        for t in range(T):
            d = round(r.uniform(1, 9), 2)
            c = {f"P{t}": 1.0, f"S{t}": -1.0}
            if t > 0:
                c[f"S{t-1}"] = 1.0
            rows.append(("E", c, d))
            rows.append(("L", {f"P{t}": 1.0, f"Y{t}": -C}, 0.0))
        sense = "min"
    return cols, rows, obj, sense


def write_mps(path, cols, rows, obj, sense):
    lines = ["NAME          P"]
    if sense == "max":
        lines += ["OBJSENSE", "    MAX"]
    lines.append("ROWS")
    lines.append(" N  OBJ")
    for i, (s, c, b) in enumerate(rows):
        lines.append(f" {s}  R{i}")
    lines.append("COLUMNS")
    inint = False
    for (name, lo, hi, integer) in cols:
        if integer and not inint:
            lines.append("    M1        'MARKER'                 'INTORG'")
            inint = True
        if not integer and inint:
            lines.append("    M2        'MARKER'                 'INTEND'")
            inint = False
        entries = []
        if name in obj:
            entries.append(("OBJ", obj[name]))
        for i, (s, c, b) in enumerate(rows):
            if name in c:
                entries.append((f"R{i}", c[name]))
        if not entries:
            entries.append(("OBJ", 0.0))
        for rn, v in entries:
            lines.append(f"    {name:<8}  {rn:<8}  {v!r}")
    if inint:
        lines.append("    M2        'MARKER'                 'INTEND'")
    lines.append("RHS")
    for i, (s, c, b) in enumerate(rows):
        lines.append(f"    RHS       R{i:<7}  {b!r}")
    lines.append("BOUNDS")
    for (name, lo, hi, integer) in cols:
        if lo != 0.0:
            lines.append(f" LO BND       {name:<8}  {lo!r}")
        if hi is not None:
            lines.append(f" UP BND       {name:<8}  {hi!r}")
        elif integer:
            lines.append(f" PL BND       {name:<8}")
    lines.append("ENDATA")
    open(path, "w").write("\n".join(lines) + "\n")


def reference(path):
    opt = OUT + "/highs.opt"
    open(opt, "w").write("mip_rel_gap = 0\nmip_abs_gap = 0\nprimal_feasibility_tolerance = 1e-9\nmip_feasibility_tolerance = 1e-9\n")
    p = subprocess.run(["/opt/homebrew/bin/highs", "--options_file", opt, path], capture_output=True, text=True, timeout=60)
    status = None
    for l in p.stdout.splitlines():
        l = l.strip()
        if l.startswith("Status") and status is None:
            status = l.split()[-1]
        if l.startswith("Primal bound"):
            pb = float(l.split()[-1])
    if status != "Optimal":
        return None
    return pb


def run(path, cuts, strategy):
    env = dict(os.environ)
    env["ZTRONLP_CUTS"] = cuts
    p = subprocess.run([RUNNER, path, "m", "1", "10", "512", strategy], capture_output=True, text=True, env=env, timeout=60)
    recs = [json.loads(l) for l in p.stdout.splitlines() if l.startswith("{")]
    recs = [x for x in recs if "strategy" in x]
    return recs[0] if recs else {"error": p.stderr}


if __name__ == "__main__":
    a, b = int(sys.argv[1]), int(sys.argv[2])
    strategies = sys.argv[3].split("|") if len(sys.argv) > 3 else ["BranchAndBound()"]
    for seed in range(a, b):
        cols, rows, obj, sense = gen(seed)
        path = f"{OUT}/m{seed}.mps"
        write_mps(path, cols, rows, obj, sense)
        ref = reference(path)
        for st in strategies:
            res = {}
            for cuts in ["off", "mir", "gomory,cover,mir"]:
                res[cuts] = run(path, cuts, st)
            line = []
            bad = False
            for cuts, rec in res.items():
                o = rec.get("objective")
                stt = rec.get("status", rec.get("error"))
                ok = (ref is None and "infeasible" in str(stt)) or (ref is not None and o is not None and abs(o - ref) <= 1e-6 * max(1, abs(ref)) and stt == "optimal")
                if not ok:
                    bad = True
                line.append(f"{cuts}: {stt} {o} rows {rec.get('violationRows')} rb {rec.get('rootBoundAfter')}")
            if bad:
                print(f"seed {seed} kind {seed%3} {st} {sense} ref {ref!r}: " + " | ".join(line), flush=True)
    print("done", a, b)
