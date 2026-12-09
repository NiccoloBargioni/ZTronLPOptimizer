#!/usr/bin/env python3
"""Kit of step STB-07.2 (SPECIFICATION-v0.2 §4.7): the fault hook
`SimplexFaultInjection.phaseTwoDrift` and the package counter `injectedDrifts`.

    python3 -I edit.py <package root> check|tests|stub|final

It applies to a tree that holds STB-07.1 (its `shiftBoundsToValues` and its test file).

check  counts every anchor (the stub's in the tree as it is, the final code's in the tree as the
       stub would leave it), writes nothing, and exits non-zero unless each is found exactly
       once and nothing of the step is in the tree yet.
tests  appends the step's tests (the sibling `BoundShiftTests.append.swift`) to the end of
       `Tests/ZTronLPSimplexTests/BoundShiftTests.swift`, as an extension of the suite.
stub   installs the compile stub: the hook's property, the counter, and `injectDrift` with its
       doc comment and a body that pushes nothing and returns false. Nothing calls it.
final  replaces the stub's body by the final one and makes the primal loop call it.

The source edits are exact string replacements, each old string found exactly once, on lines
of the group's own area: in `SimplexEngine.swift` the property `skipRefinement` (not the last
of `SimplexFaultInjection`) and `bestProgressValue` (not next to `artificialBounds`); in
`SimplexEngine+Primal.swift` the mark of the primal loop, the declaration of `phaseReturns` and
the line that measures the infeasibility at the top of the loop.
"""
import pathlib
import sys

KIT = pathlib.Path(__file__).resolve().parent
ENGINE = "Sources/ZTronLPSimplex/SimplexEngine.swift"
PRIMAL = "Sources/ZTronLPSimplex/SimplexEngine+Primal.swift"
TESTS = "Tests/ZTronLPSimplexTests/BoundShiftTests.swift"
APPENDED = "BoundShiftTests.append.swift"
# The names the step introduces: none may be in Sources/ before the step is applied.
NEW_NAMES = ["phaseTwoDrift", "injectedDrifts", "injectDrift", "lastDrift"]
# What must be in the tree already (STB-07.1), each exactly once.
NEEDED = [
    (PRIMAL, "    mutating func shiftBoundsToValues() -> (shifted: Int, unabsorbed: Double) {\n"),
    (TESTS, "@Suite struct BoundShiftTests {\n"),
]
# A name of the appended tests: it may not be in the test file yet.
TEST_MARK = "theDriftHookMovesABasicVariable"
FILE_END = "    }\n}\n"

HOOK_ANCHOR = """    package var skipRefinement = false
"""
HOOK = """    /// In phase 2 of the primal method, every `every` iterations (a value below 1 counts as
    /// 1), one basic variable that sits on a working bound is put `amount` past it, as the
    /// rounding of the updates can leave it, so a test can see what the method does with a
    /// basic variable found outside a bound (specification v0.2 §4.7; `injectDrift` says
    /// which variable). When no basic variable sits on a bound nothing is pushed, and the
    /// first later pass of phase 2 that has one pushes it. `nil`: no push.
    package var phaseTwoDrift: (every: Int, amount: Double)? = nil
"""

COUNTER_ANCHOR = """    var bestProgressValue = Double.infinity
"""
COUNTER = """    /// How many times the fault hook `faults.phaseTwoDrift` has pushed a basic variable past
    /// a bound, over the life of the engine: no run resets it.
    package var injectedDrifts = 0
"""

FUNCTION_ANCHOR = """    // MARK: - The primal loop
"""
DOC = """    /// The fault hook `faults.phaseTwoDrift`: the basic variable at the lowest basis position
    /// that sits on a finite working bound, within the feasibility tolerance, is put `amount`
    /// past that bound — below its lower bound if it sits on that one, above its upper bound
    /// otherwise — and `injectedDrifts` counts it. Returns false, having changed nothing, when
    /// no basic variable sits on a bound. Which variable is a function of the basis and its
    /// values alone: no clock, and nothing drawn from the engine's random stream
    /// (`nextRandom`), whose later draws size the perturbations.
"""
STUB_BODY = """    mutating func injectDrift(_ amount: Double) -> Bool {
        false
    }
"""
FINAL_BODY = """    mutating func injectDrift(_ amount: Double) -> Bool {
        for k in 0..<m {
            let j = Int(head[k])
            if Swift.abs(x[j] - lower[j]) <= tol.primalFeasibility {
                x[j] = lower[j] - amount
            } else if Swift.abs(upper[j] - x[j]) <= tol.primalFeasibility {
                x[j] = upper[j] + amount
            } else {
                continue
            }
            injectedDrifts += 1
            return true
        }
        return false
    }
"""

LOCAL_ANCHOR = """        var phaseReturns = 0
"""
LOCAL = """        // The iteration of the last push of `faults.phaseTwoDrift`.
        var lastDrift = iterations
"""

CALL_ANCHOR = """            let infeasibility = primalInfeasibility()
"""
CALL = """            if phase == 2, let drift = faults.phaseTwoDrift, iterations - lastDrift >= Swift.max(1, drift.every),
                injectDrift(drift.amount) {
                lastDrift = iterations
            }
"""

# (file, old, new): the stub's edits on the tree as it is, the final edits on the stub's tree.
STUB = [
    (ENGINE, HOOK_ANCHOR, HOOK_ANCHOR + HOOK),
    (ENGINE, COUNTER_ANCHOR, COUNTER_ANCHOR + COUNTER),
    (PRIMAL, FUNCTION_ANCHOR, DOC + STUB_BODY + "\n" + FUNCTION_ANCHOR),
]
FINAL = [
    (PRIMAL, STUB_BODY, FINAL_BODY),
    (PRIMAL, LOCAL_ANCHOR, LOCAL_ANCHOR + LOCAL),
    (PRIMAL, CALL_ANCHOR, CALL + CALL_ANCHOR),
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
    """The test file is STB-07.1's, ends with the suite's closing brace and holds no test of this step."""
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
                fail(f"the tree does not hold the step before this one: {relative}: `{needed.strip()}`")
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
