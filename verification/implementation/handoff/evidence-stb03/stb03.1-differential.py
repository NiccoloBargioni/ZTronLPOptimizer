# The function as built against the bound summed over the rationals (STB-03.1, 2026-12-06).
#
# The problems are those of stb03.1-exact-prototype.py (same generator, same seed: 200 per size
# of bound, 1,400 in all, each at the multipliers its costs were built from; nothing makes
# those optimal, and every bound is finite). `CompiledLP.dualBound(y:)` is run on them
# by a test that is not part of the suite (stb03.1-differential-test.swift.txt beside this
# file: copy it into Tests/ZTronLPCoreTests/ as a .swift file, run it, delete it).
#
#   python3 -I stb03.1-differential.py write <problems.txt>
#   STB03_PROBLEMS=<problems.txt> STB03_RESULTS=<results.txt> swift test --filter DualBoundDifferentialScratch
#   python3 -I stb03.1-differential.py check <problems.txt> <results.txt>
#
# `check` reports, per size of bound: the size of the exact bounds (median and largest
# magnitude); whether the function's double is the prototype's ("exact products") bit for bit;
# in how many problems it is above the exact bound and by how much at most, in doubles and in
# units of the last place of the exact bound; and how far below it at most, in the same units.
import importlib.util, math, os, random, sys
from fractions import Fraction as F

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("prototype", os.path.join(HERE, "stb03.1-exact-prototype.py"))
prototype = importlib.util.module_from_spec(spec)
SIZES = [1.0, 1e3, 1e6, 1e9, 1e12, 1e15, 1e18]

def problems():
    # The prototype's measurement, problem for problem: it draws from one generator.
    rng = random.Random(20261206)
    for big in SIZES:
        for _ in range(200):
            P, ystar = prototype.problem(rng, rng.randint(3, 12), rng.randint(3, 20), big)
            yield big, P, ystar

def load_prototype():
    # The prototype prints its table when run as a script; loaded as a module it only defines.
    source = open(os.path.join(HERE, "stb03.1-exact-prototype.py"), encoding="utf-8").read()
    head = source.split("rng = random.Random(20261206)")[0]
    exec(compile(head, "stb03.1-exact-prototype.py", "exec"), prototype.__dict__)

def write(path):
    with open(path, "w", encoding="utf-8") as f:
        for big, (c, c0, cols, xl, xu, rl, ru), y in problems():
            m, n = len(rl), len(c)
            f.write(f"P {m} {n} {big.hex()}\n")
            for tag, values in (("c0", [c0]), ("c", c), ("xl", xl), ("xu", xu), ("rl", rl), ("ru", ru), ("y", y)):
                f.write(tag + " " + " ".join(float(v).hex() for v in values) + "\n")
            for j, col in enumerate(cols):
                f.write(f"col {j} " + " ".join(f"{i} {float(a).hex()}" for i, a in sorted(col)) + "\n")

def ulp(x):
    return math.ulp(float(x)) if x != 0 else 5e-324

def check(path, results):
    got = [line.strip() for line in open(results, encoding="utf-8") if line.strip()]
    rows = {}
    for k, (big, P, y) in enumerate(problems()):
        # The matrix as the file gives it: entries in ascending row order within a column.
        P = (P[0], P[1], [sorted(col) for col in P[2]], P[3], P[4], P[5], P[6])
        exact = prototype.bound_exact(P, y)
        assert got[k] != "nil", ("no bound", k)
        swift = float.fromhex(got[k])
        row = rows.setdefault(big, {"n": 0, "same": 0, "above": 0, "worst": F(0), "ulps": F(0), "below": F(0), "sizes": []})
        row["n"] += 1
        row["sizes"].append(abs(exact))
        row["same"] += swift == prototype.bound_float(P, y, "exact-products")
        over = F(swift) - exact
        if over > 0:
            row["above"] += 1
            row["worst"] = max(row["worst"], over)
            row["ulps"] = max(row["ulps"], over / F(ulp(exact)))
        else:
            row["below"] = max(row["below"], -over / F(ulp(exact)))
    assert len(got) == sum(r["n"] for r in rows.values()), (len(got), "results for", sum(r["n"] for r in rows.values()))
    print("bound of the large columns | problems | exact bound, median and largest magnitude | the prototype's double, bit for bit | above the exact bound in | by at most | in units of its last place | below it by at most, in those units")
    for big in SIZES:
        r = rows[big]
        sizes = sorted(r["sizes"])
        print(f"{big:8g} | {r['n']} | {float(sizes[len(sizes) // 2]):.3g}, {float(sizes[-1]):.3g} | {r['same']} | {r['above']} | {float(r['worst']):.3g} | {float(r['ulps']):.3g} | {float(r['below']):.3g}")

if __name__ == "__main__":
    load_prototype()
    if sys.argv[1:2] == ["write"]:
        write(sys.argv[2])
    elif sys.argv[1:2] == ["check"]:
        check(sys.argv[2], sys.argv[3])
    else:
        sys.exit("usage: write <problems.txt> | check <problems.txt> <results.txt>")
