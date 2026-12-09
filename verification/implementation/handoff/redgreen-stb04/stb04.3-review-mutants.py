# Mutation run for the test gaps of the review of STB-04.3 (review report findings 1, 2 and 3,
# 2026-12-08): one mutated source file per mutant, each run twice: against the step's tests as
# they were before the review pass (the versions of `ViolationRecordTests.swift` and
# `StoppedCrossoverTests.swift` in git ref refs/steps/STB-04.3: does the gap exist), and against
# the same suites as they stand in the checkout, with the tests written for the review (is it
# closed). The first row (BASE) is the code as it stands, green both times.
#
# Nothing is mutated in the checkout. The runner works in a copy of the package whose root it is
# given: it syncs the two test targets from the checkout into the copy, checks that the copy's
# three mutated sources are the checkout's, mutates only the copy and restores the copy's sources
# and test files whatever happens. It refuses to run on the checkout itself or inside it. The
# table is written beside this file in the checkout. It reads the old tests with `git show`, a
# read-only command, in the checkout.
#
# Make the copy once (a cold build of it takes a few minutes):
#   rsync -a --exclude .build --exclude .git --exclude .corpora --exclude .claude \
#         --exclude verification <checkout>/ <copy>/
#   (and copy .build/checkouts, .build/repositories, .build/workspace-state.json to fetch nothing)
# Run: python3 -I verification/implementation/handoff/redgreen-stb04/stb04.3-review-mutants.py <copy>
# Further arguments name the mutants to run (the table is then not rewritten). MUTANT_LOGS=<dir>
# keeps each run's output.
import io, os, re, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
CHECKOUT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(HERE))))
OUT = os.path.join(HERE, "stb04.3-review-mutants.tsv")
LOGS = os.environ.get("MUTANT_LOGS")
REF = "refs/steps/STB-04.3"
TEST_FILES = [
    "Tests/ZTronLPOptimizerTests/ViolationRecordTests.swift",
    "Tests/ZTronLPInteriorPointTests/StoppedCrossoverTests.swift",
]
TEST_DIRS = ["Tests/ZTronLPOptimizerTests/", "Tests/ZTronLPInteriorPointTests/"]
# The suites of the two files: ViolationRecordTests, StoppedCrossoverTests, StoppedCrossoverRecordTests.
FILTER = "ZTronLPOptimizerTests\\.ViolationRecordTests|ZTronLPInteriorPointTests\\.StoppedCrossover"
BB = "Sources/ZTronLPBranchAndBound/BranchAndBound.swift"
CP = "Sources/ZTronLPCPSAT/CPSAT.swift"
SC = "Sources/ZTronLPInteriorPoint/InteriorPoint+StoppedCrossover.swift"
IP = "Sources/ZTronLPInteriorPoint/InteriorPoint.swift"
SOURCES = [BB, CP, SC, IP]

if len(sys.argv) < 2:
    sys.exit("usage: stb04.3-review-mutants.py <root of a copy of the package> [mutant ...]")
ROOT = os.path.realpath(sys.argv[1])
checkout = os.path.realpath(CHECKOUT)
if ROOT == checkout or ROOT.startswith(checkout + os.sep):
    sys.exit("refused: %s is the checkout or inside it; give the root of a copy" % ROOT)
if os.path.exists(os.path.join(ROOT, ".git")):
    sys.exit("refused: %s has a .git; a copy made as described has none" % ROOT)
if not os.path.isfile(os.path.join(ROOT, "Package.swift")) or not all(os.path.isfile(os.path.join(ROOT, f)) for f in SOURCES):
    sys.exit("refused: %s is not a copy of the package" % ROOT)

MAP = "primal.map { Violation(of: $0, on: problem) }"
ZEROS = "Violation(of: primal ?? [Double](repeating: 0, count: problem.n), on: problem)"
KEPT = ('let text = "crossover-lite ended with \\(crossed.status); returning the interior solution"\n'
        '            base.warnings.append(text)\n')
# (name, review finding, what it changes, [(file, old, new, occurrences)])
MUTANTS = [
    ("BASE", "-", "the code as it stands", []),
    ("M1", "1", "branch and bound: an answer without a point measures the zero point",
     [(BB, MAP, ZEROS, 1)]),
    ("M2", "1", "CP-SAT: an answer without a point measures the zero point",
     [(CP, MAP, ZEROS, 1)]),
    ("M3", "1", "interior point: a crossover stopped at a feasible vertex keeps the vertex's violation",
     [(SC, "        answer.violation = nil\n", "", 1)]),
    ("M4", "3", "interior point: the interior solution kept after a crossover that did not end optimal loses its violation",
     [(IP, KEPT, KEPT + "            base.violation = nil\n", 1)]),
]

for d in TEST_DIRS:
    subprocess.run(["rsync", "-a", "--delete", os.path.join(CHECKOUT, d), os.path.join(ROOT, d)], check=True)
originals = {}
for f in SOURCES:
    text = io.open(os.path.join(ROOT, f), encoding="utf-8").read()
    if text != io.open(os.path.join(CHECKOUT, f), encoding="utf-8").read():
        sys.exit("refused: the copy's %s is not the checkout's; make the copy again" % f)
    originals[f] = text
NEW = {f: io.open(os.path.join(CHECKOUT, f), encoding="utf-8").read() for f in TEST_FILES}
OLD = {f: subprocess.run(["git", "show", "%s:%s" % (REF, f)], cwd=CHECKOUT, capture_output=True, text=True, check=True).stdout
       for f in TEST_FILES}
chosen = [m for m in MUTANTS if len(sys.argv) == 2 or m[0] in sys.argv[2:]]
for name, _, _, changes in MUTANTS:
    for f, old, _, occurrences in changes:
        assert originals[f].count(old) == occurrences, (name, f, old, originals[f].count(old))


def put_tests(versions):
    for f, text in versions.items():
        io.open(os.path.join(ROOT, f), "w", encoding="utf-8").write(text)


def run():
    out = subprocess.run(["swift", "test", "--filter", FILTER], cwd=ROOT, capture_output=True, text=True)
    text = out.stdout + out.stderr
    failed = sorted(set(re.findall(r"✘ Test (\w+)\([\w:]*\) (?:failed|recorded an issue)", text)))
    passed = len(set(re.findall(r"✔ Test (\w+)\([\w:]*\) passed", text)))
    built = "error:" not in text
    if not built:
        verdict = "not built"
    elif out.returncode == 0:
        verdict = "green"
    else:
        verdict = "KILLED" if failed else "exit %d, no failed test named" % out.returncode
    return verdict, failed, passed, text


rows = []
try:
    for name, finding, what, changes in chosen:
        for f in SOURCES:
            text = originals[f]
            for file, old, new, _ in changes:
                if file == f:
                    text = text.replace(old, new)
            io.open(os.path.join(ROOT, f), "w", encoding="utf-8").write(text)
        began = time.time()
        put_tests(OLD)
        before, before_failed, before_passed, before_out = run()
        put_tests(NEW)
        after, after_failed, after_passed, after_out = run()
        if changes:
            before = "SURVIVED" if before == "green" else before
            after = "SURVIVED" if after == "green" else after
        if LOGS:
            io.open(os.path.join(LOGS, name + "-old-tests.txt"), "w", encoding="utf-8").write(before_out)
            io.open(os.path.join(LOGS, name + "-new-tests.txt"), "w", encoding="utf-8").write(after_out)
        code = " ; ".join("%s: %s  =>  %s" % (os.path.basename(file), old.strip().replace("\n", " "), new.strip().replace("\n", " ") or "(removed)")
                          for file, old, new, _ in changes) or "(none)"
        seconds = "%d s" % (time.time() - began)
        rows.append((name, finding, what, code, "%s (%d passed)" % (before, before_passed), " ".join(before_failed),
                     "%s (%d passed)" % (after, after_passed), " ".join(after_failed), seconds))
        print(name, "| old tests:", before, before_passed, " ".join(before_failed), "| new tests:", after, after_passed,
              " ".join(after_failed), "|", seconds, flush=True)
finally:
    for f in SOURCES:
        io.open(os.path.join(ROOT, f), "w", encoding="utf-8").write(originals[f])
    put_tests(NEW)
if len(sys.argv) == 2:
    with io.open(OUT, "w", encoding="utf-8") as f:
        f.write("mutant\treview finding\twhat it changes\tchange\tthe step's tests (refs/steps/STB-04.3)\tfailed there\tthe suites with the review's tests\tfailed there\ttime\n")
        for row in rows:
            f.write("\t".join(row) + "\n")
    print("restored; written", OUT)
else:
    print("restored")
