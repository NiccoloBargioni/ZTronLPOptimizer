# Mutation run for findings 5 and 6 of the closing review of group STB-03 (2026-12-08): the
# test gaps the review names, one change of the source per gap, against the code after the
# repairs of the fix pass. Each gap has its test, written for it (`AcceptedBoundGapTests`,
# `AcceptedBoundRefusalFindingTests`, `BoundThroughTheLayersTests`); "killed" shows the test
# catches the change, and the column of failed tests shows which (the tests of STB-03.6 alone,
# `AcceptedBoundTests`, let the B-changes through: see the review). Bullets 2 and 3 named code
# that the repair of finding 2 removed (release on acceptance, the held bound); B2 and B3 put
# its behaviour back. The first run (BASE) is the code as it stands. Every source is restored
# whatever happens, and checked by sha256.
# Run from anywhere: python3 -I verification/implementation/handoff/redgreen-stb03/group-review-mutants.py
# Arguments, if any, name the mutants to run (the table is then not rewritten).
import hashlib, io, os, re, subprocess, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(HERE))))
BB = "Sources/ZTronLPBranchAndBound/"
OUT = os.path.join(HERE, "group-review-mutants.tsv")
FILTER = r"ZTronLPBranchAndBoundTests\.(AcceptedBound|BoundThroughTheLayers)"
# (name, what, [(file, old, new, occurrences)])
MUTANTS = [
    ("BASE", "the code as it stands", []),
    ("B1", "finding 5, bullet 1: the gap is tested before the bound is checked in absorb",
     [(BB + "SearchTree.swift",
       "        checkBound()\n        // What ends a search by itself comes first: a search that ends with the node that\n"
       "        // reaches the limit reports its end, not the limit.\n        if !closed { checkGap() }\n",
       "        // What ends a search by itself comes first: a search that ends with the node that\n"
       "        // reaches the limit reports its end, not the limit.\n        if !closed { checkGap() }\n        checkBound()\n", 1)]),
    ("B2", "finding 5, bullet 2: a later acceptance releases the refusal",
     [(BB + "SearchTree.swift",
       "        guard !boundRefused, nodesProcessed > 0, objectiveStep == 0 || incumbentArrived else { return }\n"
       "        if acceptedBound(partsMinimum, incumbent: incumbent.objective) == nil { boundRefused = true }\n",
       "        guard nodesProcessed > 0, objectiveStep == 0 || incumbentArrived else { return }\n"
       "        boundRefused = acceptedBound(partsMinimum, incumbent: incumbent.objective) == nil\n", 1)]),
    ("B3", "finding 5, bullet 3: a refusal holds the parts' bound where it is within the slack, -inf otherwise",
     [(BB + "SearchTree.swift",
       "        boundRefused ? -.infinity : Swift.min(partsBound, incumbent.objective)\n",
       "        boundRefused\n            ? (partsMinimum <= incumbent.objective + gap.slack(for: incumbent.objective)"
       " ? Swift.min(partsMinimum, incumbent.objective) : -.infinity)\n"
       "            : Swift.min(partsBound, incumbent.objective)\n", 1)]),
    ("B4", "finding 5, bullet 4: the warning's two numbers swapped",
     [(BB + "SearchTree.swift",
       '"a proven bound of \\(flip * bound) is \\(flip < 0 ? "below" : "above") the incumbent\'s objective of "\n'
       '                    + "\\(flip * incumbent) by more',
       '"a proven bound of \\(flip * incumbent) is \\(flip < 0 ? "below" : "above") the incumbent\'s objective of "\n'
       '                    + "\\(flip * bound) by more', 1)]),
    ("B5", "finding 5, bullet 5: the incumbent's slack by the relative rule alone, incumbent + relative * incumbent",
     [(BB + "SearchTree.swift", "guard bound > incumbent + gap.slack(for: incumbent) else { return bound }",
       "guard bound > incumbent + gap.relative * incumbent else { return bound }", 1)]),
    ("B6", "finding 5, bullet 6: the parts in flight left out of the parts' minimum",
     [(BB + "SearchTree.swift",
       "        if let flying = inFlightBounds.values.min() { bound = Swift.min(bound, flying) }\n", "", 1)]),
    ("B7", "finding 5, bullet 7: the tree's warnings do not reach the answer",
     [(BB + "BranchAndBound.swift", "warnings: warnings + (summary?.warnings ?? [])", "warnings: warnings", 1)]),
    ("G6a", "finding 6: a node's bound is its objective (the engine's, unchecked)",
     [(BB + "NodeLPStrategy.swift", "        return Swift.max(parent, Swift.min(objective, dualBound))\n",
       "        return objective\n", 1)]),
    ("G6b", "finding 6: the answer's bound left in the minimization form",
     [(BB + "BranchAndBound.swift", "lp.reportedObjective(boundValue)", "boundValue", 1)]),
    ("G6c", "finding 6: the bound events left in the minimization form",
     [(BB + "SearchTree.swift", ".boundImproved(bound: flip * bound,", ".boundImproved(bound: bound,", 1)]),
    ("G6d", "finding 6: the incumbent's objective without the constant c0",
     [(BB + "TreeSearch.swift", "let pointObjective = lp.internalObjective(at: solution)",
       "let pointObjective = lp.internalObjective(at: solution) - lp.c0", 1)]),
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
        run = subprocess.run(["swift", "test", "--filter", FILTER], cwd=ROOT, capture_output=True, text=True, timeout=900)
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
