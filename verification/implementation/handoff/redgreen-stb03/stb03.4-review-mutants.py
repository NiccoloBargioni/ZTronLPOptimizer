# Mutation run for the test gaps of the review of STB-03.4 (review report item 1, 2026-12-08):
# one changed InteriorPoint.swift per mutant, run twice: against the step's two original tests
# alone (does the gap exist: the reviewer only suspected these mutants survive) and against the
# whole suite `ZTronLPInteriorPointTests.CheckedBoundTests`, which holds the tests written for the
# review (`CheckedBoundTests+Gaps.swift`). The first row (BASE) is the code as it stands.
#
# Another session builds in the checkout, so nothing is mutated there. The runner works in a
# copy of the package whose root it is given: it syncs `Tests/ZTronLPInteriorPointTests/` from
# the checkout into the copy, checks that the copy's InteriorPoint.swift is the checkout's,
# mutates only the copy's file and restores it whatever happens. It refuses to run on the
# checkout itself or inside it. The table is written beside this file in the checkout.
#
# Make the copy once (a cold build of it takes about a minute):
#   rsync -a --exclude .build --exclude .git --exclude .corpora --exclude .claude \
#         --exclude verification <checkout>/ <copy>/
#   (and copy .build/checkouts, .build/repositories, .build/workspace-state.json to fetch nothing)
# Run: python3 -I verification/implementation/handoff/redgreen-stb03/stb03.4-review-mutants.py <copy>
# Further arguments name the mutants to run (the table is then not rewritten). MUTANT_LOGS=<dir>
# keeps each run's output.
import io, os, re, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
CHECKOUT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(HERE))))
OUT = os.path.join(HERE, "stb03.4-review-mutants.tsv")
LOGS = os.environ.get("MUTANT_LOGS")
FILE = "Sources/ZTronLPInteriorPoint/InteriorPoint.swift"
TESTS = "Tests/ZTronLPInteriorPointTests/"
ORIGINALS = "ZTronLPInteriorPointTests.CheckedBoundTests/(aStoppedInteriorPointBoundIsValid|aBoundThroughAStoppedCrossoverIsValid)"
SUITE = "ZTronLPInteriorPointTests.CheckedBoundTests"

if len(sys.argv) < 2:
    sys.exit("usage: stb03.4-review-mutants.py <root of a copy of the package> [mutant ...]")
ROOT = os.path.realpath(sys.argv[1])
checkout = os.path.realpath(CHECKOUT)
if ROOT == checkout or ROOT.startswith(checkout + os.sep):
    sys.exit("refused: %s is the checkout or inside it; give the root of a copy" % ROOT)
if os.path.exists(os.path.join(ROOT, ".git")):
    sys.exit("refused: %s has a .git; a copy made as described has none" % ROOT)
if not os.path.isfile(os.path.join(ROOT, "Package.swift")) or not os.path.isfile(os.path.join(ROOT, FILE)):
    sys.exit("refused: %s is not a copy of the package" % ROOT)

CHECKED = "problem.dualBound(y: y, tolerance: tolerances.dualFeasibility).map { problem.reportedObjective($0.bound) }"
ITERATE = "return checkedBound(ofDuals: pre.expandDual(outcome.y), on: original)"
CROSSED = "let bound = checkedBound(ofDuals: dual.map { flip * $0 }, on: original)"
# (name, review item, what it changes, [(old, new, occurrences)])
MUTANTS = [
    ("BASE", "-", "the code as it stands", []),
    ("M1", "1", "the bound of the iterate computed on the presolved problem, with the unexpanded y",
     [(ITERATE, "return checkedBound(ofDuals: outcome.y, on: pre.reduced)", 1)]),
    ("M2", "1", "the flip of a maximizing model dropped: the bound returned in the minimization form",
     [(CHECKED, "problem.dualBound(y: y, tolerance: tolerances.dualFeasibility).map { $0.bound }", 1)]),
    ("M3", "1", "c0 counted twice",
     [(CHECKED, "problem.dualBound(y: y, tolerance: tolerances.dualFeasibility).map { problem.reportedObjective($0.bound + problem.c0) }", 1)]),
    ("M4", "1", "c0 not counted",
     [(CHECKED, "problem.dualBound(y: y, tolerance: tolerances.dualFeasibility).map { problem.reportedObjective($0.bound - problem.c0) }", 1)]),
    ("M5", "1", "the un-flip of the crossover's duals dropped",
     [(CROSSED, "let bound = checkedBound(ofDuals: dual, on: original)", 1)]),
    ("M6", "1 (own)", "c0 added after the flip with the sign of the minimization form",
     [(CHECKED, "problem.dualBound(y: y, tolerance: tolerances.dualFeasibility).map { problem.reportedObjective($0.bound - problem.c0) + problem.c0 }", 1)]),
    ("M7", "1 (own)", "the presolved problem's constant (which holds the removed columns' share) counted on top of the problem as given",
     [(ITERATE, "return checkedBound(ofDuals: pre.expandDual(outcome.y), on: original).map { $0 + original.reportedObjective(pre.reduced.c0 - original.c0) }", 1)]),
]

subprocess.run(["rsync", "-a", "--delete", os.path.join(CHECKOUT, TESTS), os.path.join(ROOT, TESTS)], check=True)
SRC = os.path.join(ROOT, FILE)
original = io.open(SRC, encoding="utf-8").read()
if original != io.open(os.path.join(CHECKOUT, FILE), encoding="utf-8").read():
    sys.exit("refused: the copy's %s is not the checkout's; make the copy again" % FILE)
chosen = [m for m in MUTANTS if len(sys.argv) == 2 or m[0] in sys.argv[2:]]
for name, _, _, changes in MUTANTS:
    for old, _, occurrences in changes:
        assert original.count(old) == occurrences, (name, old, original.count(old))


def run(filter_):
    out = subprocess.run(["swift", "test", "--filter", filter_], cwd=ROOT, capture_output=True, text=True)
    text = out.stdout + out.stderr
    failed = sorted(set(re.findall(r"✘ Test (\w+)\([\w:]*\) (?:failed|recorded an issue)", text)))
    built = "error:" not in text
    if not built:
        verdict = "not built"
    elif out.returncode == 0:
        verdict = "green"
    else:
        verdict = "KILLED" if failed else "exit %d, no failed test named" % out.returncode
    return verdict, failed, text


rows = []
try:
    for name, item, what, changes in chosen:
        text = original
        for old, new, _ in changes:
            text = text.replace(old, new)
        io.open(SRC, "w", encoding="utf-8").write(text)
        began = time.time()
        alone, alone_failed, alone_out = run(ORIGINALS)
        suite, suite_failed, suite_out = run(SUITE)
        if changes:
            alone = "SURVIVED" if alone == "green" else alone
            suite = "SURVIVED" if suite == "green" else suite
        if LOGS:
            io.open(os.path.join(LOGS, name + "-originals.txt"), "w", encoding="utf-8").write(alone_out)
            io.open(os.path.join(LOGS, name + "-suite.txt"), "w", encoding="utf-8").write(suite_out)
        code = " ; ".join(old.strip() + "  =>  " + new.strip() for old, new, _ in changes) or "(none)"
        seconds = "%d s" % (time.time() - began)
        rows.append((name, item, what, code, alone, " ".join(alone_failed), suite, " ".join(suite_failed), seconds))
        print(name, "| originals:", alone, " ".join(alone_failed), "| suite:", suite, " ".join(suite_failed), "|", seconds, flush=True)
finally:
    io.open(SRC, "w", encoding="utf-8").write(original)
if len(sys.argv) == 2:
    with io.open(OUT, "w", encoding="utf-8") as f:
        f.write("mutant\treview item\twhat it changes\tchange\tthe two original tests\tfailed there\tthe suite with the new tests\tfailed there\ttime\n")
        for row in rows:
            f.write("\t".join(row) + "\n")
    print("restored; written", OUT)
else:
    print("restored")
