#!/usr/bin/env python3
"""Kit of step STB-05.7 (SPECIFICATION-v0.2 §4.5): the corpus check. A test-only step: there
is no code to stub or to finish.

    python3 -I edit.py <package root> check|tests|stub|final

check  writes nothing and exits non-zero unless the tests can be appended and are not in the
       tree yet.
tests  appends the step's tests (the sibling `DualPhaseOneTests.append.swift`) to the end of
       `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift`, as an extension of the suite, and
       writes the finding's suite, `Tests/ZTronLPSimplexTests/PhaseOneStallFindingTests.swift`
       (a file of its own: the group's filter also matches the name of the file a test is in).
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
FINDING = "Tests/ZTronLPSimplexTests/PhaseOneStallFindingTests.swift"
FINDING_SIBLING = "PhaseOneStallFindingTests.swift"
# Names the step's tests introduce: none may be in the tree before the step is applied.
NEW_NAMES = ["noNodeLPOfTheseModelsEntersPhaseOne", "netlibAgreesThroughPhaseOneAndThroughTheFallback", "branchingModels"]
# What the appended tests use of the test file as the earlier steps left it.
USED = [
    "@Suite struct DualPhaseOneTests {\n",
    "import ZTronLPTestSupport\n",
    "        on lp: CompiledLP, _ strategy: Simplex, factorization: (any BasisFactorization)? = nil\n",
    "    static let family: [(scaled: Bool, instance: ConstructedInstance)] = (0...20).filter { $0 != 17 }.map { k in\n",
    "        _ lp: CompiledLP, _ strategy: Simplex\n    ) async throws -> (analysis: SimplexAnalysis, installs: Int) {\n",
    "        _ lp: CompiledLP, _ strategy: Simplex, phaseOneIterationLimit: Int?\n    ) async throws -> (analysis: SimplexAnalysis, installs: Int, leftABox: Bool) {\n",
]
FILE_END = "    }\n}\n"


def problems_in(root):
    """What stands in the way of the append; empty when nothing does."""
    path = root / TESTS
    if not path.exists():
        return [f"{TESTS}: not found"]
    text = path.read_text(encoding="utf-8")
    problems = []
    for used in USED:
        count = text.count(used)
        print(f"  {TESTS}: `{used.strip().splitlines()[0]}`: found {count} time(s)")
        if count != 1:
            problems.append(f"{TESTS}: `{used.strip().splitlines()[0]}` found {count} times, expected 1")
    if not text.endswith(FILE_END):
        problems.append(f"{TESTS}: does not end with the closing brace of a test and of a type")
    for name in NEW_NAMES:
        if name in text:
            problems.append(f"{TESTS}: `{name}` is already in the file")
    if (root / FINDING).exists():
        problems.append(f"{FINDING}: already exists")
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
            (root / FINDING).write_text((KIT / FINDING_SIBLING).read_text(encoding="utf-8"), encoding="utf-8")
            print(f"  wrote {FINDING}")
    else:
        print("  nothing to do: the step has no code")
    if problems:
        print("\n".join(["FAILED, nothing written:"] + problems), file=sys.stderr)
        sys.exit(1)
    print(f"{mode}: ok")


if __name__ == "__main__":
    main()
