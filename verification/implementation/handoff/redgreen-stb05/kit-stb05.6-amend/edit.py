#!/usr/bin/env python3
"""Amendment to step STB-05.6, on top of the checkout as it holds that step: the test
`aSpentCapDoesNotFallBack` also asserts that a start which ends at a spent cap returns the
state phase 1 left (every row's activity is its logical's value; the reduced costs are those
of a fresh factorization). A test-only change: there is no code to stub or to finish.

    python3 -I edit.py <package root> check|tests|stub|final

check  writes nothing and exits non-zero unless the test to replace is found exactly once
       and the amendment is not in the tree yet.
tests  replaces the test (the sibling `DualPhaseOneTests.old.swift`) by the amended one
       (`DualPhaseOneTests.replaced.swift`) in
       `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift`.
stub   changes nothing.
final  changes nothing.
"""
import pathlib
import sys

KIT = pathlib.Path(__file__).resolve().parent
TESTS = "Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift"
OLD_TEST = "DualPhaseOneTests.old.swift"
NEW_TEST = "DualPhaseOneTests.replaced.swift"
# A line of the amended test: it may not be in the tree before the amendment is applied.
MARK = "            #expect(residual <= 1e-9 && drift <= 1e-9"


def main():
    if len(sys.argv) != 3 or sys.argv[2] not in ("check", "tests", "stub", "final"):
        sys.exit("usage: python3 -I edit.py <package root> check|tests|stub|final")
    root = pathlib.Path(sys.argv[1]).resolve()
    mode = sys.argv[2]
    problems = []
    if mode in ("check", "tests"):
        path = root / TESTS
        text = path.read_text(encoding="utf-8") if path.exists() else ""
        old = (KIT / OLD_TEST).read_text(encoding="utf-8")
        count = text.count(old)
        print(f"  {TESTS}: the test to replace (aSpentCapDoesNotFallBack): found {count} time(s)")
        if count != 1:
            problems.append(f"{TESTS}: the test to replace found {count} times, expected 1")
        if MARK in text:
            problems.append(f"{TESTS}: the amendment is already in the file")
        if mode == "tests" and not problems:
            path.write_text(text.replace(old, (KIT / NEW_TEST).read_text(encoding="utf-8")), encoding="utf-8")
            print(f"  replaced the test in {TESTS}")
    else:
        print("  nothing to do: the amendment has no code")
    if problems:
        print("\n".join(["FAILED, nothing written:"] + problems), file=sys.stderr)
        sys.exit(1)
    print(f"{mode}: ok")


if __name__ == "__main__":
    main()
