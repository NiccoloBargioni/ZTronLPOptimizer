#!/usr/bin/env python3
"""Kit of step STB-07.5 (SPECIFICATION-v0.2 §4.7): large drift keeps today's path and
message. The step has no code of its own (the limit is STB-07.3's): the kit changes no source
file.

    python3 -I edit.py <package root> check|tests|stub|final

It applies to a tree that holds STB-07.1 to STB-07.4.

check  verifies that the tree holds the steps before this one (each needed declaration exactly
       once), that the test file ends with a type's closing brace, that nothing of the step
       is in it yet and that the finding suite's file does not exist; writes nothing; exits
       non-zero otherwise.
tests  appends the step's tests (the sibling `BoundShiftTests.append.swift`) to the end of
       `Tests/ZTronLPSimplexTests/BoundShiftTests.swift`, as an extension of the suite, and
       creates `Tests/ZTronLPSimplexTests/BoundShiftFindingTests.swift` from the sibling file
       of the same name: a suite of its own, with one test that fails on purpose (a finding
       outside the group's rows).
stub   nothing to install: verifies what `check` verifies of the sources and says so.
final  the same: the step has no code.
"""
import pathlib
import sys

KIT = pathlib.Path(__file__).resolve().parent
ENGINE = "Sources/ZTronLPSimplex/SimplexEngine.swift"
PRIMAL = "Sources/ZTronLPSimplex/SimplexEngine+Primal.swift"
TESTS = "Tests/ZTronLPSimplexTests/BoundShiftTests.swift"
FINDINGS = "Tests/ZTronLPSimplexTests/BoundShiftFindingTests.swift"
APPENDED = "BoundShiftTests.append.swift"
FINDING_FILE = "BoundShiftFindingTests.swift"
# What must be in the sources already (STB-07.1 to STB-07.3), each exactly once.
NEEDED_SOURCES = [
    (PRIMAL, "                if suppressPerturbation || shiftBoundsToValues().unabsorbed > 0 {\n"),
    (PRIMAL, "                    if phaseReturns > Self.phaseReturnLimit {\n"),
    (ENGINE, "    static var phaseReturnLimit: Int { 100 }\n"),
    (ENGINE, "    package var phaseOneReturns = 0\n"),
    (ENGINE, "    package var phaseTwoDrift: (every: Int, amount: Double)? = nil\n"),
]
# What the appended tests use of the test file as STB-07.4 leaves it, each exactly once.
NEEDED_TESTS = [
    (TESTS, "    static func family() -> [ConstructedInstance] {\n"),
    (TESTS, "    static func primalRun<T>(\n"),
    (TESTS, "    static func counts(\n"),
    (TESTS, "    @Test func shiftsAreRemovedAtTheEnd() async throws {\n"),
]
# A name of the appended tests: it may not be in the test file yet.
TEST_MARK = "largeDriftStillFails"
FILE_END = "    }\n}\n"


def fail(message):
    print("edit.py: " + message, file=sys.stderr)
    sys.exit(1)


def read(root, relative):
    path = root / relative
    if not path.is_file():
        fail(f"{relative} is missing")
    return path.read_text(encoding="utf-8")


def need(root, needed, report):
    for relative, text in needed:
        count = read(root, relative).count(text)
        report.append(f"  needs: {relative}: {count} × `{text.strip()}`")
        if count != 1:
            fail(f"the tree does not hold the steps before this one: {relative}: `{text.strip()}`")


def check_tests(root, report):
    """The test file ends with a type's closing brace and holds no test of this step; the
    finding suite's file is not there."""
    text = read(root, TESTS)
    if not text.endswith(FILE_END):
        fail(f"{TESTS} does not end with a closing brace of a type")
    if TEST_MARK in text:
        fail(f"`{TEST_MARK}` is already in {TESTS}")
    if (root / FINDINGS).exists():
        fail(f"{FINDINGS} already exists")
    for name in (APPENDED, FINDING_FILE):
        if not (KIT / name).is_file():
            fail(f"the kit's {name} is missing")
    report.append(f"  tests: {TESTS} ends with a type's closing brace and has no `{TEST_MARK}`; {FINDINGS} does not exist")
    return text


def main():
    if len(sys.argv) != 3 or sys.argv[2] not in ("check", "tests", "stub", "final"):
        fail("usage: python3 -I edit.py <package root> check|tests|stub|final")
    root = pathlib.Path(sys.argv[1]).resolve()
    mode = sys.argv[2]
    report = []
    if mode == "check":
        need(root, NEEDED_SOURCES, report)
        need(root, NEEDED_TESTS, report)
        check_tests(root, report)
        print("\n".join(report))
        print("check: the tree holds STB-07.1 to STB-07.4; nothing of the step is in the tree; no source anchor (the step has no code)")
        return
    if mode == "tests":
        need(root, NEEDED_TESTS, report)
        text = check_tests(root, report)
        (root / TESTS).write_text(text + "\n" + (KIT / APPENDED).read_text(encoding="utf-8"), encoding="utf-8")
        (root / FINDINGS).write_text((KIT / FINDING_FILE).read_text(encoding="utf-8"), encoding="utf-8")
        print(f"tests: appended {APPENDED} to {TESTS}; created {FINDINGS}")
        return
    need(root, NEEDED_SOURCES, report)
    print("\n".join(report))
    print(f"{mode}: nothing to install (the step has no code)")


if __name__ == "__main__":
    main()
