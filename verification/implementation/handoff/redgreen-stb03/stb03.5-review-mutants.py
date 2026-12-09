# Mutation run for item 6 of the review of STB-03.5 (2026-12-08, at the owner's word "Yes, run
# them"): the five changes the review names, one at a time, against the step's suites alone,
# `swift test --filter ZTronLPBranchAndBoundTests.CheckedNode` (CheckedNodeBoundTests,
# CheckedNodeBoundRuleTests, CheckedNodeBoundFindingTests). SURVIVED shows a gap: the suites let
# the changed code through. Nothing is repaired and no test is added. The first run (BASE) is
# the code as it stands. Every source is restored whatever happens, and checked by sha256.
# Run from anywhere: python3 -I verification/implementation/handoff/redgreen-stb03/stb03.5-review-mutants.py
# Arguments, if any, name the mutants to run (the table is then not rewritten).
import hashlib, io, os, re, subprocess, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(HERE))))
BB = "Sources/ZTronLPBranchAndBound/"
OUT = os.path.join(HERE, "stb03.5-review-mutants.tsv")
FILTER = "ZTronLPBranchAndBoundTests.CheckedNode"
# (name, what, [(file, old, new, occurrences)])
MUTANTS = [
    ("BASE", "the code as it stands", []),
    ("M1", "nodeBound returns the objective, checked bound or not",
     [(BB + "NodeLPStrategy.swift",
       "        guard let dualBound else { return parent }\n        return Swift.min(objective, dualBound)\n",
       "        return objective\n", 1)]),
    ("M2", "the root's parent bound is its objective, not -infinity",
     [(BB + "BranchAndBound.swift", "parent: -.infinity)", "parent: rootObjective)", 1)]),
    ("M3", "a node with no checked bound takes its objective, not its parent's bound",
     [(BB + "TreeSearch.swift", "result.nodeBound(objective: objective, parent: node.bound)",
       "result.nodeBound(objective: objective, parent: objective)", 1)]),
    ("M4", "children carry max(objective, probe) as before the step",
     [(BB + "TreeSearch.swift", "bound: Swift.max(bound, probed ?? bound)",
       "bound: Swift.max(objective, probed ?? objective)", 1)]),
    ("M5", "nodeResult drops the checked bound",
     [(BB + "NodeLPStrategy.swift", ", dualBound: outcome.dualBound)", ")", 1)]),
]

def sha(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()

files = sorted({f for _, _, changes in MUTANTS for f, _, _, _ in changes})
originals = {f: io.open(os.path.join(ROOT, f), encoding="utf-8").read() for f in files}
before = {f: sha(t) for f, t in originals.items()}
for name, _, changes in MUTANTS:
    for f, old, _, occurrences in changes:
        assert originals[f].count(old) == occurrences, (name, f, old, originals[f].count(old))
chosen = [m for m in MUTANTS if not sys.argv[1:] or m[0] in sys.argv[1:]]
rows = []
try:
    for name, what, changes in chosen:
        texts = dict(originals)
        for f, old, new, _ in changes:
            texts[f] = texts[f].replace(old, new)
        for f in files:
            io.open(os.path.join(ROOT, f), "w", encoding="utf-8").write(texts[f])
        began = time.time()
        run = subprocess.run(["swift", "test", "--filter", FILTER], cwd=ROOT, capture_output=True, text=True)
        out = run.stdout + run.stderr
        failed = sorted(set(re.findall(r"✘ Test (\w+)\(", out)))
        summary = next((l.strip() for l in out.splitlines() if "Test run with" in l), "no summary: " + out[-300:].replace("\n", " "))
        if "error:" in out and "Test run with" not in out:
            verdict = "build failed"
        elif name == "BASE":
            verdict = "green" if run.returncode == 0 else "RED"
        else:
            verdict = "killed" if run.returncode != 0 else "SURVIVED"
        change = " ; ".join(f"{os.path.basename(f)}: {old.strip()}  =>  {new.strip()}".replace("\n", " ⏎ ") for f, old, new, _ in changes) or "(none)"
        rows.append((name, verdict, what, change, " ".join(failed), summary, f"{time.time() - began:.0f} s"))
        print("\t".join(rows[-1][:2] + rows[-1][4:]), flush=True)
finally:
    for f in files:
        io.open(os.path.join(ROOT, f), "w", encoding="utf-8").write(originals[f])
    after = {f: sha(io.open(os.path.join(ROOT, f), encoding="utf-8").read()) for f in files}
    assert after == before, "a source was not restored"
    print("sources restored, sha256 unchanged", flush=True)
if not sys.argv[1:]:
    with io.open(OUT, "w", encoding="utf-8") as table:
        table.write("mutant\tverdict\twhat\tchange\ttests that failed\tsummary\ttime\n")
        for row in rows:
            table.write("\t".join(row) + "\n")
