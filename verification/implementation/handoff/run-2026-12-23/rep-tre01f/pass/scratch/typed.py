"""typed.py: for each answer that the second search changed: has its choice of whole numbers a point of the model as written
(HiGHS on the model with the integer columns fixed there)? "empty": the part is empty as written. A number: it is not, and
that is its optimum as written."""
import sys, collections
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk
from judge import read, near
X = "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch/"
MODE = [k for k in tk.OPTS if "1e-9" in tk.OPTS[k] or "e-9" in k or "tight" in k]
mode = MODE[0] if MODE else "default"
print("mode", mode)
def fixed(m, x):
    l, u = list(m.l), list(m.u)
    for j in range(m.n):
        if m.integer[j]: l[j] = u[j] = float(round(x[j]))
    return tk.Model(m.name + "f", m.c, l, u, [False] * m.n, m.rows, m.sense, m.c0)
def run(fam, models, after="second3"):
    A = read(X + "before/" + fam + ".txt"); B = read(X + after + "/" + fam + ".txt"); M = {m.name: m for m in tk.read_models(X + "models/" + models)}
    todo = {}
    for q, a in A.items():
        b = B[q]
        if a["obj"] is None or b["obj"] is None or b["x"] in ("-", "") or near(a["obj"], b["obj"]): continue
        x = [float(t) for t in b["x"].split(",")]; m = M[q[0]]
        whole = tuple(round(x[j]) for j in range(m.n) if m.integer[j])
        xa = [float(t) for t in a["x"].split(",")] if a["x"] not in ("-", "") else None
        same = xa is not None and whole == tuple(round(xa[j]) for j in range(m.n) if m.integer[j])
        todo.setdefault((q[0], whole), []).append((q[1], a["obj"], b["obj"], same, x))
    def one(k): return k, tk.highs(fixed(M[k[0]], todo[k][0][4]), mode)
    with ThreadPoolExecutor(3) as p: R = dict(p.map(one, todo))
    c = collections.Counter()
    for k, v in todo.items():
        s, o, _ = R[k]; empty = s == "Infeasible"; c["empty" if empty else "not empty"] += len(v)
        if not empty or v[0][3]: print(fam, k[0], [(e, ao, bo, "same whole numbers" if s_ else "") for e, ao, bo, s_, _ in v], "as written:", s, o)
    print(fam, dict(c))
if __name__ == "__main__":
    run("planted", "plantedmixed.txt"); run("plantednr", "plantedmixed.txt"); run("hostile", "hostile.txt")
