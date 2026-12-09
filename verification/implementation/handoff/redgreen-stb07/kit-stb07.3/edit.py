#!/usr/bin/env python3
"""Kit of step STB-07.3 (SPECIFICATION-v0.2 §4.7): the primal loop shifts a bound under a
small excess and stays in phase 2; a larger excess returns to phase 1, `phaseReturnLimit`
times at most. The package counter `phaseOneReturns`.

    python3 -I edit.py <package root> check|tests|stub|final

It applies to a tree that holds STB-07.1 and STB-07.2.

check  counts every anchor (the stub's in the tree as it is, the final code's in the tree as the
       stub would leave it), writes nothing, and exits non-zero unless each is found exactly
       once and nothing of the step is in the tree yet.
tests  appends the step's tests (the sibling `BoundShiftTests.append.swift`) to the end of
       `Tests/ZTronLPSimplexTests/BoundShiftTests.swift`, as extensions of the suite.
stub   installs the compile stub: the counter `phaseOneReturns`, counted where the loop
       returns to phase 1 today. The loop itself does what it did (no shift, limit 25).
final  replaces the block `phase == 2 && infeasibility.max > 0` by the final one.

The source edits are exact string replacements, each old string found exactly once, on lines
of the group's own area: in `SimplexEngine.swift` the counter of STB-07.2 (`injectedDrifts`);
in `SimplexEngine+Primal.swift` the `phaseReturns` block of the primal loop.
"""
import pathlib
import sys

KIT = pathlib.Path(__file__).resolve().parent
ENGINE = "Sources/ZTronLPSimplex/SimplexEngine.swift"
PRIMAL = "Sources/ZTronLPSimplex/SimplexEngine+Primal.swift"
TESTS = "Tests/ZTronLPSimplexTests/BoundShiftTests.swift"
APPENDED = "BoundShiftTests.append.swift"
# The names the step introduces: none may be in Sources/ before the step is applied.
NEW_NAMES = ["phaseOneReturns"]
# What must be in the tree already (STB-07.1, STB-07.2), each exactly once.
NEEDED = [
    (PRIMAL, "    mutating func shiftBoundsToValues() -> (shifted: Int, unabsorbed: Double) {\n"),
    (PRIMAL, "    mutating func injectDrift(_ amount: Double) -> Bool {\n"),
    (ENGINE, "    static var phaseReturnLimit: Int { 100 }\n"),
    (TESTS, "    static func family() -> [ConstructedInstance] {\n"),
    (TESTS, "    static func primalRun<T>(\n"),
]
# A name of the appended tests: it may not be in the test file yet.
TEST_MARK = "smallDriftStaysInPhaseTwo"
FILE_END = "    }\n}\n"

COUNTER_ANCHOR = """    package var injectedDrifts = 0
"""
COUNTER = """    /// How many times the primal method has gone back from phase 2 to phase 1 because a basic
    /// variable was outside a bound and no bound shift absorbed it, over the life of the
    /// engine: no run resets it. The time that ends a run as a failure is not a return.
    package var phaseOneReturns = 0
"""

COUNT_ANCHOR = """                    throw EngineFailure.numerical("primal feasibility could not be maintained")
                }
"""
COUNT = """                phaseOneReturns += 1
"""

STUB_BLOCK = """            let infeasibility = primalInfeasibility()
            if phase == 2 && infeasibility.max > 0 {
                // Drift, or a bound that moved under a basic variable.
                phaseReturns += 1
                if phaseReturns > 25 {
                    throw EngineFailure.numerical("primal feasibility could not be maintained")
                }
                phaseOneReturns += 1
                phase = 1
            }
"""
FINAL_BLOCK = """            var infeasibility = primalInfeasibility()
            if phase == 2 && infeasibility.max > 0 {
                // Drift, or a bound that moved under a basic variable. An excess within the
                // limit of a shift is absorbed by its working bound and the method stays in
                // phase 2 (specification v0.2 §4.7): the values, the reduced costs and the
                // pricing weights do not read the bounds, so nothing is recomputed
                // (`verification/lean/BoundShift.lean`, `status_rule_does_not_read_the_bound`).
                // A larger excess sends the method back to phase 1, `phaseReturnLimit` times
                // at most. A shift is a bound perturbation, and none starts inside a clean-up
                // pass (`suppressPerturbation`), whose caller follows it with no clean-up of
                // its own: there every excess goes back to phase 1. A run that is shifted at
                // every iteration stays in phase 2; what bounds it is its iteration limit.
                if suppressPerturbation || shiftBoundsToValues().unabsorbed > 0 {
                    phaseReturns += 1
                    if phaseReturns > Self.phaseReturnLimit {
                        throw EngineFailure.numerical("primal feasibility could not be maintained")
                    }
                    phaseOneReturns += 1
                    phase = 1
                }
                infeasibility = primalInfeasibility()
            }
"""

# (file, old, new): the stub's edits on the tree as it is, the final edits on the stub's tree.
STUB = [
    (ENGINE, COUNTER_ANCHOR, COUNTER_ANCHOR + COUNTER),
    (PRIMAL, COUNT_ANCHOR, COUNT_ANCHOR + COUNT),
]
FINAL = [
    (PRIMAL, STUB_BLOCK, FINAL_BLOCK),
]


def fail(message):
    print("edit.py: " + message, file=sys.stderr)
    sys.exit(1)


def read(root, relative):
    path = root / relative
    if not path.is_file():
        fail(f"{relative} is missing")
    return path.read_text(encoding="utf-8")


def apply(texts, edits, label, report):
    """Applies the edits to the texts in memory, each old string exactly once."""
    for relative, old, new in edits:
        count = texts[relative].count(old)
        first = old.strip().splitlines()[0].strip()
        report.append(f"  {label}: {relative}: {count} × `{first}`")
        if count != 1:
            fail(f"{label}: expected exactly one occurrence in {relative}, found {count}: `{first}`")
        texts[relative] = texts[relative].replace(old, new)


def sources(root):
    return {relative: read(root, relative) for relative in (ENGINE, PRIMAL)}


def check_tests(root, report):
    """The test file ends with a type's closing brace and holds no test of this step."""
    text = read(root, TESTS)
    if not text.endswith(FILE_END):
        fail(f"{TESTS} does not end with a closing brace of a type")
    if TEST_MARK in text:
        fail(f"`{TEST_MARK}` is already in {TESTS}")
    if not (KIT / APPENDED).is_file():
        fail(f"the kit's {APPENDED} is missing")
    report.append(f"  tests: {TESTS} ends with a type's closing brace and has no `{TEST_MARK}`")
    return text


def main():
    if len(sys.argv) != 3 or sys.argv[2] not in ("check", "tests", "stub", "final"):
        fail("usage: python3 -I edit.py <package root> check|tests|stub|final")
    root = pathlib.Path(sys.argv[1]).resolve()
    mode = sys.argv[2]
    report = []
    if mode == "check":
        texts = sources(root)
        for name in NEW_NAMES:
            for path in sorted((root / "Sources").rglob("*.swift")):
                if name in path.read_text(encoding="utf-8"):
                    fail(f"`{name}` is already in {path.relative_to(root)}: the step is applied, or the name is taken")
        for relative, needed in NEEDED:
            count = read(root, relative).count(needed)
            report.append(f"  needs: {relative}: {count} × `{needed.strip()}`")
            if count != 1:
                fail(f"the tree does not hold the steps before this one: {relative}: `{needed.strip()}`")
        check_tests(root, report)
        apply(texts, STUB, "stub", report)
        apply(texts, FINAL, "final", report)
        print("\n".join(report))
        print("check: every anchor found exactly once; nothing of the step is in the tree")
        return
    if mode == "tests":
        text = check_tests(root, report)
        (root / TESTS).write_text(text + "\n" + (KIT / APPENDED).read_text(encoding="utf-8"), encoding="utf-8")
        print(f"tests: appended {APPENDED} to {TESTS}")
        return
    texts = sources(root)
    apply(texts, STUB if mode == "stub" else FINAL, mode, report)
    for relative, text in texts.items():
        (root / relative).write_text(text, encoding="utf-8")
    print("\n".join(report))
    print(f"{mode}: applied")


if __name__ == "__main__":
    main()
