# Mutation run for the test gaps of the review of STB-03.2 (2026-12-07, at the owner's word
# "Yes, run them"): one changed DualBound.swift per gap, against the step's suite alone,
# `swift test --filter ZTronLPCoreTests.DualBoundTests`. SURVIVED shows the gap: the suite
# lets the changed function through. Nothing is repaired and no test is added. The first run
# (BASE) is the function as it stands. The counts are the ones the three measured tests keep
# under a known issue and name in their comments only (3,365, 235 and 11 as the function
# stands). The source is restored whatever happens.
# Run from anywhere: python3 -I verification/implementation/handoff/redgreen-stb03/stb03.2-review-mutants.py
# Arguments, if any, name the mutants to run (the table is then not rewritten).
import io, os, re, subprocess, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(HERE))))
SRC = os.path.join(ROOT, "Sources/ZTronLPCore/Model/DualBound.swift")
OUT = os.path.join(HERE, "stb03.2-review-mutants.tsv")
LOGS = os.environ.get("MUTANT_LOGS")
LIMIT = "let limit = tolerance * Swift.max(1, Swift.abs(c[j]))"
ROW_LIMIT = "magnitude <= tolerance * Swift.max(1, magnitude)"
ADD = "dropped += magnitude"
# The three measured tests whose counts are read from the run, and the number of the four cases
# of `whatIsPassedOverMustNotPutTheBoundAboveTheMinimum` that its one wrapper records.
SHORT = {"theFunctionGivesANumberExactlyWhereTheFormulaHasOne": "wide",
         "theRepairOfTheReviewChangesNoAnswerOnOrdinaryNumbers": "decimals",
         "scalingByPowersOfTwoLeavesTheBoundAsItIs": "scaled"}
# (name, the review's finding, what, [(old, new, occurrences)])
MUTANTS = [
    ("BASE", "-", "the function as it stands", []),
    ("G1", "1", "a reduced cost below zero that is dropped on a missing upper bound is not reported: a number where the formula has none, with nothing dropped",
     [("                let magnitude = Swift.abs(reducedCost)\n                guard magnitude.isFinite && magnitude <= limit else { return nil }\n                dropped += magnitude\n",
       "                let magnitude = Swift.abs(reducedCost)\n                guard magnitude.isFinite && magnitude <= limit else { return nil }\n                dropped += Swift.max(reducedCost, 0)\n", 1)]),
    ("G2", "2", "a row's multiplier below 2^-41 is taken as zero, bound or no bound: smaller than any the generators draw, reached once a problem is scaled; nothing is dropped",
     [("            if multiplier == 0 { continue }\n", "            if Swift.abs(multiplier) < 0x1p-41 { continue }\n", 1)]),
    ("G3", "3", "the limit of a column half as wide again",
     [(LIMIT, "let limit = 1.5 * tolerance * Swift.max(1, Swift.abs(c[j]))", 1)]),
    ("G4", "4", "the limit of a column is the tolerance alone: max(1, abs(c_j)) taken as 1",
     [(LIMIT, "let limit = tolerance", 1)]),
    ("G5a", "5a", "<= as < at the three limits",
     [(ROW_LIMIT, "magnitude < tolerance * Swift.max(1, magnitude)", 1),
      ("magnitude <= limit else", "magnitude < limit else", 2)]),
    ("G5b", "5b", "dropped = magnitude in place of += at the three places",
     [(ADD, "dropped = magnitude", 3)]),
    ("G5c", "5c", "the limit of a row is the tolerance alone",
     [(ROW_LIMIT, "magnitude <= tolerance", 1)]),
    ("G5d", "5d", "a sum of dropped magnitudes that is not finite is returned",
     [("guard bound.isFinite && dropped.isFinite else { return nil }", "guard bound.isFinite else { return nil }", 1)]),
]
original = io.open(SRC, encoding="utf-8").read()
chosen = [m for m in MUTANTS if not sys.argv[1:] or m[0] in sys.argv[1:]]
for name, _, _, changes in MUTANTS:
    for old, _, occurrences in changes:
        assert original.count(old) == occurrences, (name, old, original.count(old))
rows = []
try:
    for name, finding, what, changes in chosen:
        text = original
        for old, new, _ in changes:
            text = text.replace(old, new)
        io.open(SRC, "w", encoding="utf-8").write(text)
        began = time.time()
        run = subprocess.run(["swift", "test", "--filter", "ZTronLPCoreTests.DualBoundTests"], cwd=ROOT, capture_output=True, text=True)
        out = run.stdout + run.stderr
        if LOGS:
            io.open(os.path.join(LOGS, name + ".txt"), "w", encoding="utf-8").write(out)
        built = "error:" not in out
        failed = sorted(set(re.findall(r"✘ Test (\w+)\([\w:]*\) failed", out)))
        summary = (re.findall(r"Test run with .*", out) or ["no summary"])[-1].strip()
        counts = re.findall(r"Test (\w+)\([\w:]*\) recorded a known issue[^\n]*Expectation failed: (\w+) == 0\n(?:↳[^\n]*\n)*?↳\s+\2 → (\d+)", out)
        counted = " ".join(sorted(set(SHORT.get(test, test) + "." + k + "=" + v for test, k, v in counts)))
        counted += " passedOver=%d" % out.count("whatIsPassedOverMustNotPutTheBoundAboveTheMinimum() recorded a known issue")
        if not built:
            verdict = "not built"
        elif run.returncode == 0:
            verdict = "green" if not changes else "SURVIVED"
        else:
            verdict = "killed" if failed else "exit %d, no failed test named" % run.returncode
        code = " ; ".join(old.strip().replace("\n", " ⏎ ") + "  =>  " + new.strip().replace("\n", " ⏎ ") for old, new, _ in changes) or "(none)"
        rows.append((name, finding, verdict, what, code, " ".join(failed), counted, summary, "%d s" % (time.time() - began)))
        print(name, verdict, "|", " ".join(failed), "|", counted, "|", summary, "| %d s" % (time.time() - began), flush=True)
finally:
    io.open(SRC, "w", encoding="utf-8").write(original)
if not sys.argv[1:]:
    with io.open(OUT, "w", encoding="utf-8") as f:
        f.write("mutant\tfinding\tverdict\twhat\tchange\ttests that failed\tcounts under a known issue\tsummary\ttime\n")
        for row in rows:
            f.write("\t".join(row) + "\n")
    print("restored; written", OUT)
else:
    print("restored")
