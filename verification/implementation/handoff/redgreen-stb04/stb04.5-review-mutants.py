# Mutation run for the test gaps of the review of STB-04.5 (review report
# `verification/implementation/handoff/review-stb04-5/report.md`, findings 1 to 3, and the order
# of finding 6; 2026-12-08): one mutated `DoubleDouble.swift` per mutant, each run twice: against
# the step's tests as the reviewer read them (`DoubleDoubleTests.swift` in git ref
# refs/steps/STB-04.5: does the gap exist), and against the test file as it stands in the
# checkout, with the tests written for the review (is it closed). The first row (BASE) is the
# code as it stands, green both times.
#
# Nothing is mutated in the checkout. `DoubleDouble.swift` imports nothing, so the runner makes
# a package of three targets under the root it is given: the checkout's `DoubleDouble.swift` as
# `ZTronLPNumerics`, the checkout's `SeededGenerator` alone as `ZTronLPTestSupport`, and the
# test file as `ZTronLPNumericsTests`, run by `swift test` there. It refuses a root that is the
# checkout or inside it. It also checks that the checkout's `DoubleDouble.swift` differs from
# the one of refs/steps/STB-04.5 in comment lines only. The table is written beside this file.
#
# Run: python3 -I verification/implementation/handoff/redgreen-stb04/stb04.5-review-mutants.py <root>
# Further arguments name the mutants to run (the table is then not rewritten). MUTANT_LOGS=<dir>
# keeps each run's output. DRAFT_SOURCE=<file> and DRAFT_TESTS=<file> stand in for the
# checkout's two files, for a run before they are put in (the table is then not rewritten).
import os, re, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
CHECKOUT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(HERE))))
OUT = os.path.join(HERE, "stb04.5-review-mutants.tsv")
LOGS = os.environ.get("MUTANT_LOGS")
REF = "refs/steps/STB-04.5"
SOURCE = "Sources/ZTronLPNumerics/DoubleDouble.swift"
TESTS = "Tests/ZTronLPNumericsTests/DoubleDoubleTests.swift"
GENERATORS = "Sources/ZTronLPTestSupport/Generators.swift"

PACKAGE = """// swift-tools-version: 6.0
import PackageDescription

let settings: [SwiftSetting] = [.swiftLanguageMode(.v6)]
let package = Package(
    name: "stb045mutants",
    platforms: [.macOS(.v12)],
    targets: [
        .target(name: "ZTronLPNumerics", swiftSettings: settings),
        .target(name: "ZTronLPTestSupport", swiftSettings: settings),
        .testTarget(
            name: "ZTronLPNumericsTests", dependencies: ["ZTronLPNumerics", "ZTronLPTestSupport"],
            swiftSettings: settings),
    ]
)
"""

PRODUCT = "    return (product, (-product).addingProduct(a, b))\n"
# name, review finding, what it changes, old text, new text
MUTANTS = [
    ("M1", "1", "an addition's rounding error reaches the low part without its sign",
     "        high = sum\n        low += error\n",
     "        high = sum\n        low += error.magnitude\n"),
    ("M2", "1", "a product's rounding error reaches the low part without its sign",
     "        low += error\n        add(product)\n",
     "        low += error.magnitude\n        add(product)\n"),
    ("M3", "2", "a product with a factor of zero has an error of 1",
     PRODUCT, "    return (product, a == 0 || b == 0 ? 1 : (-product).addingProduct(a, b))\n"),
    ("M4", "3", "a product below the floor has an error of 0",
     PRODUCT, "    return (product, abs(product) < 0x1p-968 ? 0 : (-product).addingProduct(a, b))\n"),
    ("M5", "6", "the paper's order: the two errors of a step are added together, then to the low part",
     "        let (product, error) = twoProduct(a, b)\n        low += error\n        add(product)\n",
     "        let (product, error) = twoProduct(a, b)\n        let (sum, sumError) = twoSum(high, product)\n"
     "        high = sum\n        low += sumError + error\n"),
]


def read(path):
    with open(path, encoding="utf-8") as handle:
        return handle.read()


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(text)


def shown(ref, path):
    return subprocess.run(["git", "show", f"{ref}:{path}"], cwd=CHECKOUT, capture_output=True, text=True,
                          check=True).stdout


def code_lines(text):
    return [line for line in text.splitlines() if line.strip() and not line.strip().startswith("//")]


def generator():
    text = read(os.path.join(CHECKOUT, GENERATORS))
    start, end = text.index("/// SplitMix64"), text.index("/// An LP whose optimum is known by construction.")
    return text[start:end]


def run(root, label):
    began = time.time()
    done = subprocess.run(["swift", "test"], cwd=root, capture_output=True, text=True, timeout=900)
    out = done.stdout + done.stderr
    if LOGS:
        write(os.path.join(LOGS, label + ".txt"), out)
    total = re.search(r"Test run with (\d+) tests? in \d+ suites? (passed|failed)", out)
    failed = sorted(set(re.findall(r"✘ Test (\w+)\(\) failed", out)))
    if not total:
        sys.stderr.write(out[-3000:])
        return None, failed, time.time() - began
    return int(total.group(1)), failed, time.time() - began


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__ or "usage: stb04.5-review-mutants.py <root> [mutant ...]")
    root = os.path.realpath(sys.argv[1])
    wanted = sys.argv[2:]
    checkout = os.path.realpath(CHECKOUT)
    if root == checkout or root.startswith(checkout + os.sep):
        sys.exit("the root is the checkout or inside it: nothing is run there")
    draft_source, draft_tests = os.environ.get("DRAFT_SOURCE"), os.environ.get("DRAFT_TESTS")
    source = read(draft_source or os.path.join(CHECKOUT, SOURCE))
    new_tests = read(draft_tests or os.path.join(CHECKOUT, TESTS))
    old_tests = shown(REF, TESTS)
    if code_lines(source) != code_lines(shown(REF, SOURCE)):
        sys.exit(f"{SOURCE} differs from {REF} in more than comment lines: nothing is run")
    for name, _, _, old, new in MUTANTS:
        if source.count(old) != 1:
            sys.exit(f"{name}: {source.count(old)} matches of its text in {SOURCE}, nothing is run")

    write(os.path.join(root, "Package.swift"), PACKAGE)
    write(os.path.join(root, "Sources/ZTronLPTestSupport/SeededGenerator.swift"), generator())
    rows = []
    cases = [("BASE", "-", "the code as it stands", None, None)] + list(MUTANTS)
    for name, finding, what, old, new in cases:
        if wanted and name not in wanted:
            continue
        mutated = source if old is None else source.replace(old, new)
        write(os.path.join(root, SOURCE), mutated)
        cells, seconds = [], 0.0
        for label, tests in (("old", old_tests), ("new", new_tests)):
            write(os.path.join(root, TESTS), tests)
            total, failed, took = run(root, f"{name}-{label}")
            seconds += took
            if total is None:
                cells += ["NO RUN (no test run in the output)", ""]
            elif old is None:
                cells += [("green" if not failed else "RED") + f" ({total - len(failed)} passed)", " ".join(failed)]
            else:
                verdict = "SURVIVED" if not failed else "KILLED"
                cells += [f"{verdict} ({total - len(failed)} passed)", " ".join(failed)]
        change = "(none)" if old is None else "DoubleDouble.swift: " + " ".join(old.split()) + "  =>  " + " ".join(new.split())
        rows.append([name, finding, what, change] + cells + [f"{seconds:.0f} s"])
        print("\t".join(rows[-1][:1] + rows[-1][4:]), flush=True)
    write(os.path.join(root, SOURCE), source)
    write(os.path.join(root, TESTS), new_tests)

    if wanted or draft_source or draft_tests:
        print("the table is not rewritten (named mutants or draft files)")
        return
    header = ["mutant", "review finding", "what it changes", "change", f"the step's tests ({REF})", "failed there",
              "the suite with the review's tests", "failed there", "time"]
    write(OUT, "\n".join("\t".join(row) for row in [header] + rows) + "\n")
    print("written:", OUT)


main()
