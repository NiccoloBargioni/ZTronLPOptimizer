# Mutation run for the test gaps of the review of STB-04.4 (review report
# `verification/implementation/handoff/review-stb04-4/report.md`, findings 2 to 7, 2026-12-08):
# one mutated `Simplex.swift` per mutant, each run twice: against the step's tests as they were
# before the review pass (the versions of `RoundingFloorWarningTests.swift` and
# `ViolationTests.swift` in git ref refs/steps/STB-04.4: does the gap exist), and against the
# same suites as they stand in the checkout, with the tests written for the review (is it
# closed). The first row (BASE) is the code as it stands, green both times. The suite of the
# review's two defects, `RoundingFloorWarningFindingTests`, fails on purpose and is not run.
#
# Nothing is mutated in the checkout. The runner works in a copy of the package whose root it is
# given: it syncs the two test targets from the checkout into the copy, checks that the copy's
# `Simplex.swift` is the checkout's, mutates only the copy and restores the copy's source and test
# files whatever happens. It refuses to run on the checkout itself or inside it. The table is
# written beside this file in the checkout. It reads the old tests with `git show`, a read-only
# command, in the checkout. One build per mutant: the second run rebuilds the test target only.
#
# Make the copy once (a cold build of it takes about a minute):
#   rsync -a --exclude .build --exclude .git --exclude .corpora --exclude .claude \
#         --exclude verification <checkout>/ <copy>/
#   (and copy .build/checkouts, .build/repositories, .build/workspace-state.json to fetch nothing)
# Run: python3 -I verification/implementation/handoff/redgreen-stb04/stb04.4-review-mutants.py <copy>
# Further arguments name the mutants to run (the table is then not rewritten). MUTANT_LOGS=<dir>
# keeps each run's output.
import io, os, re, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
CHECKOUT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(HERE))))
OUT = os.path.join(HERE, "stb04.4-review-mutants.tsv")
LOGS = os.environ.get("MUTANT_LOGS")
REF = "refs/steps/STB-04.4"
TEST_FILES = [
    "Tests/ZTronLPSimplexTests/RoundingFloorWarningTests.swift",
    "Tests/ZTronLPCoreTests/ViolationTests.swift",
]
TEST_DIRS = ["Tests/ZTronLPSimplexTests/", "Tests/ZTronLPCoreTests/"]
# The suites of the two files. `RoundingFloorWarningFindingTests` does not match the first.
FILTER = "ZTronLPSimplexTests\\.RoundingFloorWarningTests|ZTronLPCoreTests\\.ViolationTests"
SX = "Sources/ZTronLPSimplex/Simplex.swift"
SOURCES = [SX]

if len(sys.argv) < 2:
    sys.exit("usage: stb04.4-review-mutants.py <root of a copy of the package> [mutant ...]")
ROOT = os.path.realpath(sys.argv[1])
checkout = os.path.realpath(CHECKOUT)
if ROOT == checkout or ROOT.startswith(checkout + os.sep):
    sys.exit("refused: %s is the checkout or inside it; give the root of a copy" % ROOT)
if os.path.exists(os.path.join(ROOT, ".git")):
    sys.exit("refused: %s has a .git; a copy made as described has none" % ROOT)
if not os.path.isfile(os.path.join(ROOT, "Package.swift")) or not all(os.path.isfile(os.path.join(ROOT, f)) for f in SOURCES):
    sys.exit("refused: %s is not a copy of the package" % ROOT)

CALL_SOLVED = "let text = Self.roundingFloorWarning(for: x, violation: violation, on: original, tolerances: tolerances)"
CALL_POSTSOLVED = "let text = Self.roundingFloorWarning(for: x, violation: violation, on: original, tolerances: relativeRule) {"
# (name, review finding, what it changes, [(file, old, new, occurrences)])
MUTANTS = [
    ("BASE", "-", "the code as it stands", []),
    ("M1", "2", "the floor printed is row 0's, not the named row's",
     [(SX, "let floor = original.roundingFloors(at: x)[row]", "let floor = original.roundingFloors(at: x)[0]", 1)]),
    ("M2", "2", "the row named is the one with the largest relative excess, excess / max(1, t)",
     [(SX, "        var worst = -Double.infinity\n",
       "        var worst = -Double.infinity\n        var worstRelative = -Double.infinity\n", 1),
      (SX, "            if excess > worst { (row, worst) = (i, excess) }\n",
       "            let relative = excess / Swift.max(1, terms[i])\n"
       "            if relative > worstRelative { (row, worst, worstRelative) = (i, excess, relative) }\n", 1)]),
    ("M3", "3", "a column bound is allowed the tolerance alone (max(1, |x_j|) dropped)",
     [(SX, "guard excess <= tolerance * Swift.max(1, Swift.abs(x[j])) else { return nil }",
       "guard excess <= tolerance else { return nil }", 1)]),
    ("M4", "3", "a row is allowed the tolerance times the sum of its coefficients' magnitudes, not of its terms at x",
     [(SX, "let terms = original.rowTermMagnitudes(at: x)",
       "let terms = original.rowTermMagnitudes(at: [Double](repeating: 1, count: original.n))", 1)]),
    ("M5", "4", "case .solved hands the default tolerances, not the solve's",
     [(SX, CALL_SOLVED, CALL_SOLVED.replace("tolerances: tolerances)", "tolerances: Tolerances())"), 1)]),
    ("M6", "4", "solveReduced hands postsolved the default tolerances as its rule, not the solve's",
     [(SX, "infeasiblePointViolation: infeasiblePointViolation, relativeRule: tolerances)",
       "infeasiblePointViolation: infeasiblePointViolation, relativeRule: Tolerances())", 1)]),
    ("M7", "5", "postsolved measures the engine's point on the reduced problem, not on the problem as given",
     [(SX, CALL_POSTSOLVED,
       "let text = Self.roundingFloorWarning(for: outcome.x, violation: violation, on: pre.reduced, tolerances: relativeRule) {", 1)]),
    ("M8", "6", "postsolved hands the unmasked violation, so an infeasible answer under .omitted can warn",
     [(SX, CALL_POSTSOLVED,
       "let text = Self.roundingFloorWarning(for: x, violation: primal.map { Self.absoluteViolation(of: $0, on: original) }, "
       "on: original, tolerances: relativeRule) {", 1)]),
    ("M9", "7", "the text prints the violation plus the floor where it prints the violation",
     [(SX, "is exceeded by \\(worst) in absolute terms", "is exceeded by \\(worst + floor) in absolute terms", 1)]),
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
    failed = sorted(set(re.findall(r"✘ Test (\w+)\([\w:]*\) (?:with \d+ test cases? )?(?:failed|recorded an issue)", text)))
    passed = len(set(re.findall(r"✔ Test (\w+)\([\w:]*\) (?:with \d+ test cases? )?passed", text)))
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
        f.write("mutant\treview finding\twhat it changes\tchange\tthe step's tests (refs/steps/STB-04.4)\tfailed there\tthe suites with the review's tests\tfailed there\ttime\n")
        for row in rows:
            f.write("\t".join(row) + "\n")
    print("restored; written", OUT)
else:
    print("restored")
