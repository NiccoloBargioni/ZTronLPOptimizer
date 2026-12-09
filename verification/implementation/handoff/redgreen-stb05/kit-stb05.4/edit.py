#!/usr/bin/env python3
"""Kit of step STB-05.4 (SPECIFICATION-v0.2 §4.5): the `.dualInfeasible` result on a
primal-unbounded LP. A test-only step: there is no code to stub or to finish.

    python3 -I edit.py <package root> check|tests|stub|final

check  writes nothing and exits non-zero unless the tests can be appended and are not in the
       tree yet.
tests  appends the step's tests (the sibling `DualPhaseOneTests.append.swift`) to the end of
       `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift`, as an extension of the suite.
stub   changes nothing: the step has no code.
final  changes nothing: the step has no code.

The tests are an append at the end of the file, so that no line of an earlier step is an
anchor; before it the script asserts that the file ends with the closing brace of a test and
of a type and that the declarations the new tests use are each there exactly once.
"""
import pathlib
import sys

KIT = pathlib.Path(__file__).resolve().parent
TESTS = "Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift"
APPENDED = "DualPhaseOneTests.append.swift"
# Names the step's tests introduce: none may be in the tree before the step is applied.
NEW_NAMES = ["anUnboundedLPIsDualInfeasible", "unboundedExample"]
# What the appended tests use of the test file as STB-05.1 and STB-05.3 left it, and of the
# engine as STB-05.3 left it.
USED = {
    TESTS: [
        "@Suite struct DualPhaseOneTests {\n",
        "    static func strategy(scaled: Bool) -> Simplex {\n",
        "        on lp: CompiledLP, _ strategy: Simplex, factorization: (any BasisFactorization)? = nil\n",
    ],
    "Sources/ZTronLPSimplex/SimplexEngine+Dual.swift": [
        "    mutating func runDualPhaseOne(iterationLimit: Int, gate: inout WorkGate) async throws -> PhaseOneResult {\n",
    ],
}
FILE_END = "    }\n}\n"


def problems_in(root):
    """What stands in the way of the append; empty when nothing does."""
    problems = []
    for file, declarations in USED.items():
        path = root / file
        if not path.exists():
            problems.append(f"{file}: not found")
            continue
        text = path.read_text(encoding="utf-8")
        for used in declarations:
            count = text.count(used)
            print(f"  {file}: `{used.strip()}`: found {count} time(s)")
            if count != 1:
                problems.append(f"{file}: `{used.strip()}` found {count} times, expected 1")
    path = root / TESTS
    if path.exists():
        text = path.read_text(encoding="utf-8")
        if not text.endswith(FILE_END):
            problems.append(f"{TESTS}: does not end with the closing brace of a test and of a type")
        for name in NEW_NAMES:
            if name in text:
                problems.append(f"{TESTS}: `{name}` is already in the file")
    return problems


def main():
    if len(sys.argv) != 3 or sys.argv[2] not in ("check", "tests", "stub", "final"):
        sys.exit("usage: python3 -I edit.py <package root> check|tests|stub|final")
    root = pathlib.Path(sys.argv[1]).resolve()
    mode = sys.argv[2]
    problems = []

    if mode in ("check", "tests"):
        problems = problems_in(root)
        if mode == "tests" and not problems:
            path = root / TESTS
            appended = (KIT / APPENDED).read_text(encoding="utf-8")
            path.write_text(path.read_text(encoding="utf-8") + appended, encoding="utf-8")
            print(f"  appended {len(appended.splitlines())} lines to {TESTS}")
    else:
        print("  nothing to do: the step has no code")

    if problems:
        print("\n".join(["FAILED, nothing written:"] + problems), file=sys.stderr)
        sys.exit(1)
    print(f"{mode}: ok")


if __name__ == "__main__":
    main()
