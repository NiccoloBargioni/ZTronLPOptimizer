#!/usr/bin/env python3
"""Kit of step STB-05.6 (SPECIFICATION-v0.2 §4.5): the fallback to the ±1e6 boxes when dual
phase 1 hits its iteration limit, its warning, and the hook `phaseOneIterationLimit`.

    python3 -I edit.py <package root> check|tests|stub|final

check  counts every anchor (the tests' and the stub's in the tree as it is, the final code's
       in the tree as the stub would leave it), writes nothing, and exits non-zero unless each
       is found exactly once and nothing of the step is in the tree yet.
tests  in `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift`: replaces STB-05.5's test of
       the interim behaviour at a spent cap (`theIterationLimitKeepsTheBigBoxes`, the sibling
       `DualPhaseOneTests.old.swift`) by this step's (`DualPhaseOneTests.replaced.swift`),
       and appends the step's other tests (`DualPhaseOneTests.append.swift`) to the end of
       the file, as an extension of the suite.
stub   declares the hook; nothing reads it.
final  makes `runDualFromAnyStart` read the hook, fall back only with iterations left, and
       warn; and brings its doc comment and the header comment of the dual file up to date.

The source edits and the replaced test are exact string replacements, each old string found
exactly once. The hook is not declared after the last property of `SimplexFaultInjection`.
"""
import pathlib
import sys

KIT = pathlib.Path(__file__).resolve().parent
ENGINE = "Sources/ZTronLPSimplex/SimplexEngine.swift"
DUAL = "Sources/ZTronLPSimplex/SimplexEngine+Dual.swift"
DRIVER = "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
TESTS = "Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift"
OLD_TEST = "DualPhaseOneTests.old.swift"
NEW_TEST = "DualPhaseOneTests.replaced.swift"
APPENDED = "DualPhaseOneTests.append.swift"
# Names the step introduces: none may be in the tree before the step is applied.
NEW_NAMES = ["phaseOneIterationLimit", "theFallbackStillSolves"]
# What the appended tests use of the test file as the earlier steps left it.
USED = [
    "@Suite struct DualPhaseOneTests {\n",
    "    static func strategy(scaled: Bool) -> Simplex {\n",
    "        on lp: CompiledLP, _ strategy: Simplex, factorization: (any BasisFactorization)? = nil\n",
    "    static let family: [(scaled: Bool, instance: ConstructedInstance)] = (0...20).filter { $0 != 17 }.map { k in\n",
    "        _ lp: CompiledLP, _ strategy: Simplex\n    ) async throws -> (analysis: SimplexAnalysis, installs: Int) {\n",
]
FILE_END = "    }\n}\n"

HOOK_OLD = """    package var refinementIterationLimit: Int? = nil
"""
HOOK_NEW = """    package var refinementIterationLimit: Int? = nil
    /// The iterations dual phase 1 may spend on its subproblem before it gives up and the
    /// ±1e6 boxes take over (`runDualFromAnyStart`); `nil` is the run's own iteration cap,
    /// after which nothing can take over. A test sets 0 to see the fallback.
    package var phaseOneIterationLimit: Int? = nil
"""

DOC_OLD = """    /// the primal method, which decides: that result is no claim about the problem. If the
    /// subproblem reaches the iteration limit, the ±1e6 boxes take over as before phase 1
    /// existed: the dual method runs inside them, they are removed, and the primal method
    /// cleans up.
"""
DOC_NEW = """    /// the primal method, which decides: that result is no claim about the problem.
    ///
    /// The subproblem has no limit of its own but a test's (`faults.phaseOneIterationLimit`,
    /// counted from the call). If it stops at that with iterations of the run's cap left,
    /// the ±1e6 boxes take over as before phase 1 existed, with a warning, once in a run: the
    /// dual method runs inside them, they are removed, and the primal method cleans up,
    /// unless the run inside them reaches the cap itself. If the subproblem stops at the
    /// run's cap, the start ends at the limit, in the state phase 1 left: nothing could
    /// continue, and nothing falls back.
"""

HEADER_OLD = """// Dual phase 1 solves the boxed subproblem of specification v0.2 §4.5 (`runDualPhaseOne`).
// Artificial bounds are its fallback at the iteration limit: free and one-sided nonbasics are
// temporarily boxed at ±1e6, the dual method runs, the artificial bounds are removed, and any
// resulting primal infeasibility is cleaned up by the primal method.
"""
HEADER_NEW = """// Dual phase 1 solves the boxed subproblem of specification v0.2 §4.5 (`runDualPhaseOne`).
// Artificial bounds are its fallback when a limit of the subproblem's own, which only a test's
// hook sets, ends it with iterations of the run left: free and one-sided nonbasics are
// temporarily boxed at ±1e6, the dual method runs, the artificial bounds are removed, and any
// resulting primal infeasibility is cleaned up by the primal method, unless the cap of the run
// comes first. A subproblem that stops at the run's cap ends the start: nothing falls back.
"""

CALL_OLD = """        switch try await runDualPhaseOne(iterationLimit: cap, gate: &gate) {
"""
CALL_NEW = """        var limit = cap
        if let budget = faults.phaseOneIterationLimit, budget < cap - iterations {
            limit = iterations + Swift.max(budget, 0)
        }
        switch try await runDualPhaseOne(iterationLimit: limit, gate: &gate) {
"""

LIMIT_OLD = """        case .iterationLimit:
            break
        }
        installArtificialBounds()
"""
LIMIT_NEW = """        case .iterationLimit:
            if iterations >= cap { return .iterationLimit }
            if artificialBoundInstalls == 0 {
                await warn("dual phase 1 hit its iteration limit; continuing with artificial bounds")
            }
        }
        installArtificialBounds()
"""

# (name, file, old, new)
STUB_EDITS = [("the hook's declaration", ENGINE, HOOK_OLD, HOOK_NEW)]
FINAL_EDITS = [
    ("runDualFromAnyStart, doc", DRIVER, DOC_OLD, DOC_NEW),
    ("runDualFromAnyStart, the limit of phase 1", DRIVER, CALL_OLD, CALL_NEW),
    ("runDualFromAnyStart, the fallback", DRIVER, LIMIT_OLD, LIMIT_NEW),
    ("the header comment of the dual file", DUAL, HEADER_OLD, HEADER_NEW),
]
SOURCES = [ENGINE, DUAL, DRIVER]


def read(root):
    return {name: (root / name).read_text(encoding="utf-8") for name in SOURCES}


def apply(texts, edits):
    """Applies the edits to `texts` in place; returns the anchors that were not found once."""
    problems = []
    for name, file, old, new in edits:
        count = texts[file].count(old)
        print(f"  {file}: {name}: anchor found {count} time(s)")
        if count != 1:
            problems.append(f"{file}: {name}: anchor found {count} times, expected 1")
            continue
        texts[file] = texts[file].replace(old, new)
    return problems


def edited_tests(root):
    """The test file with the step's tests in it, and what stands in the way; nothing is written."""
    path = root / TESTS
    if not path.exists():
        return None, [f"{TESTS}: not found"]
    text = path.read_text(encoding="utf-8")
    problems = []
    for used in USED:
        count = text.count(used)
        print(f"  {TESTS}: `{used.strip().splitlines()[0]}`: found {count} time(s)")
        if count != 1:
            problems.append(f"{TESTS}: `{used.strip().splitlines()[0]}` found {count} times, expected 1")
    old = (KIT / OLD_TEST).read_text(encoding="utf-8")
    count = text.count(old)
    print(f"  {TESTS}: the test to replace (theIterationLimitKeepsTheBigBoxes): found {count} time(s)")
    if count != 1:
        problems.append(f"{TESTS}: the test to replace found {count} times, expected 1")
    if not text.endswith(FILE_END):
        problems.append(f"{TESTS}: does not end with the closing brace of a test and of a type")
    for name in NEW_NAMES:
        if name in text:
            problems.append(f"{TESTS}: `{name}` is already in the file")
    if problems:
        return None, problems
    text = text.replace(old, (KIT / NEW_TEST).read_text(encoding="utf-8"))
    return text + (KIT / APPENDED).read_text(encoding="utf-8"), []


def main():
    if len(sys.argv) != 3 or sys.argv[2] not in ("check", "tests", "stub", "final"):
        sys.exit("usage: python3 -I edit.py <package root> check|tests|stub|final")
    root = pathlib.Path(sys.argv[1]).resolve()
    mode = sys.argv[2]
    problems = []

    if mode == "check":
        for swift in sorted(list((root / "Sources").rglob("*.swift")) + list((root / "Tests").rglob("*.swift"))):
            text = swift.read_text(encoding="utf-8")
            for name in NEW_NAMES:
                if name in text:
                    problems.append(f"{swift.relative_to(root)}: `{name}` is already in the tree")
        print("tests, on the tree as it is:")
        problems += edited_tests(root)[1]
        texts = read(root)
        print("stub, on the tree as it is:")
        problems += apply(texts, STUB_EDITS)
        print("final, on the tree as the stub leaves it (in memory):")
        problems += apply(texts, FINAL_EDITS)
    elif mode == "tests":
        text, problems = edited_tests(root)
        if not problems:
            (root / TESTS).write_text(text, encoding="utf-8")
            print(f"  replaced one test and appended the others in {TESTS}")
    else:
        texts = read(root)
        problems = apply(texts, STUB_EDITS if mode == "stub" else FINAL_EDITS)
        if not problems:
            for name, text in texts.items():
                (root / name).write_text(text, encoding="utf-8")

    if problems:
        print("\n".join(["FAILED, nothing written:"] + sorted(set(problems))), file=sys.stderr)
        sys.exit(1)
    print(f"{mode}: ok")


if __name__ == "__main__":
    main()
