#!/usr/bin/env python3
"""Kit of step STB-05.5 (SPECIFICATION-v0.2 §4.5): `runDualPhaseOne` in `runDualFromAnyStart`,
and the counter `artificialBoundInstalls`.

    python3 -I edit.py <package root> check|tests|stub|final

check  counts every anchor (the stub's in the tree as it is, the final code's in the tree as the
       stub would leave it), writes nothing, and exits non-zero unless each is found exactly
       once and nothing of the step is in the tree yet.
tests  appends the step's tests (the sibling `DualPhaseOneTests.append.swift`) to the end of
       `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift`, as an extension of the suite.
stub   installs the counter: declared, counted by `installArtificialBounds`, set to 0 at the
       start of a run. The dual method's start is left as it is, so the tests measure it.
final  calls `runDualPhaseOne` where the ±1e6 boxes were installed, and brings two comments
       up to date.

The source edits are exact string replacements, each old string found exactly once. No line of
`runDualPhaseOne` or of `SimplexFaultInjection` is an anchor, and the counter is not declared
after the last property of the engine. The tests are an append at the end of the file; before
it the script asserts that the file ends with the closing brace of a test and of a type and
that the declarations the new tests use are each there exactly once.
"""
import pathlib
import sys

KIT = pathlib.Path(__file__).resolve().parent
ENGINE = "Sources/ZTronLPSimplex/SimplexEngine.swift"
DUAL = "Sources/ZTronLPSimplex/SimplexEngine+Dual.swift"
DRIVER = "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
TESTS = "Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift"
APPENDED = "DualPhaseOneTests.append.swift"
# Names the step introduces: none may be in the tree before the step is applied.
NEW_NAMES = ["artificialBoundInstalls", "phaseOneReplacesTheBigBoxes"]
# What the appended tests use of the test file as the earlier steps left it.
USED = [
    "@Suite struct DualPhaseOneTests {\n",
    "    static func engine(on lp: CompiledLP, structuralBasis: Bool = false) throws -> SimplexEngine {\n",
    "    static func strategy(scaled: Bool) -> Simplex {\n",
    "        on lp: CompiledLP, _ strategy: Simplex, factorization: (any BasisFactorization)? = nil\n",
    "    static let family: [(scaled: Bool, instance: ConstructedInstance)] = (0...20).filter { $0 != 17 }.map { k in\n",
    "    static func unboundedExample(yUnit: Double = 1) -> CompiledLP {\n",
]
FILE_END = "    }\n}\n"

COUNTER_OLD = """    var phase1Iterations = 0
    var refactorizations = 0
"""
COUNTER_NEW = """    var phase1Iterations = 0
    var refactorizations = 0
    /// How often this run has installed the ±1e6 boxes (`installArtificialBounds`): 0 when
    /// dual phase 1 by the boxed subproblem did without them (specification v0.2 §4.5).
    package var artificialBoundInstalls = 0
"""

COUNTED_OLD = """        artificialBounds = true
    }
"""
COUNTED_NEW = """        artificialBounds = true
        artificialBoundInstalls += 1
    }
"""

RESET_OLD = """        phase1Iterations = 0
        refactorizations = 0
"""
RESET_NEW = """        phase1Iterations = 0
        refactorizations = 0
        artificialBoundInstalls = 0
"""

DOC_OLD = """    /// Boxed columns flip to the bound their reduced cost wants. If that is not enough and
    /// the start is primal feasible, the primal method takes over (it needs no phase 1).
    /// Otherwise dual phase 1 boxes the offending columns at ±1e6, the dual method runs, the
    /// artificial bounds are removed, and the primal method cleans up.
"""
DOC_NEW = """    /// Boxed columns flip to the bound their reduced cost wants. If that is not enough and
    /// the start is primal feasible, the primal method takes over (it needs no phase 1).
    /// Otherwise dual phase 1 solves the boxed subproblem (`runDualPhaseOne`, specification
    /// v0.2 §4.5), within the run's iteration cap. From a basis it leaves dual feasible the
    /// dual method goes on, with the run's cutoff. A basis it leaves dual infeasible goes to
    /// the primal method, which decides: that result is no claim about the problem. If the
    /// subproblem reaches the iteration limit, the ±1e6 boxes take over as before phase 1
    /// existed: the dual method runs inside them, they are removed, and the primal method
    /// cleans up.
"""

CALL_OLD = """        installArtificialBounds()
        let boxed = try await runDual(iterationLimit: cap, cutoff: nil, gate: &gate)
"""
CALL_NEW = """        // Phase 1 puts its boxes in place of the working bounds and leaves the true ones
        // behind: a perturbation of the bounds that an earlier pass left is taken off first.
        if boundsPerturbed { removeBoundPerturbation() }
        switch try await runDualPhaseOne(iterationLimit: cap, gate: &gate) {
        case .dualFeasible:
            return try await runDual(iterationLimit: cap, cutoff: cutoff, gate: &gate)
        case .dualInfeasible:
            return try await runPrimal(iterationLimit: cap, gate: &gate)
        case .iterationLimit:
            break
        }
        installArtificialBounds()
        let boxed = try await runDual(iterationLimit: cap, cutoff: nil, gate: &gate)
"""

HEADER_OLD = """// Dual phase 1 uses artificial bounds: free and one-sided nonbasics are temporarily boxed at
// ±1e6, the dual method runs, the artificial bounds are removed, and any resulting primal
// infeasibility is cleaned up by the primal method.
"""
HEADER_NEW = """// Dual phase 1 solves the boxed subproblem of specification v0.2 §4.5 (`runDualPhaseOne`).
// Artificial bounds are its fallback at the iteration limit: free and one-sided nonbasics are
// temporarily boxed at ±1e6, the dual method runs, the artificial bounds are removed, and any
// resulting primal infeasibility is cleaned up by the primal method.
"""

# (name, file, old, new)
STUB_EDITS = [
    ("the counter's declaration", ENGINE, COUNTER_OLD, COUNTER_NEW),
    ("the count in installArtificialBounds", DUAL, COUNTED_OLD, COUNTED_NEW),
    ("the counter's reset in run", DRIVER, RESET_OLD, RESET_NEW),
]
FINAL_EDITS = [
    ("runDualFromAnyStart, doc", DRIVER, DOC_OLD, DOC_NEW),
    ("runDualFromAnyStart, the call of phase 1", DRIVER, CALL_OLD, CALL_NEW),
    ("the file's header comment", DUAL, HEADER_OLD, HEADER_NEW),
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


def test_file_problems(root):
    """What stands in the way of the append; empty when nothing does."""
    path = root / TESTS
    if not path.exists():
        return [f"{TESTS}: not found"]
    text = path.read_text(encoding="utf-8")
    problems = []
    for used in USED:
        count = text.count(used)
        print(f"  {TESTS}: `{used.strip()}`: found {count} time(s)")
        if count != 1:
            problems.append(f"{TESTS}: `{used.strip()}` found {count} times, expected 1")
    if not text.endswith(FILE_END):
        problems.append(f"{TESTS}: does not end with the closing brace of a test and of a type")
    return problems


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
        problems += test_file_problems(root)
        texts = read(root)
        print("stub, on the tree as it is:")
        problems += apply(texts, STUB_EDITS)
        print("final, on the tree as the stub leaves it (in memory):")
        problems += apply(texts, FINAL_EDITS)
    elif mode == "tests":
        problems = test_file_problems(root)
        path = root / TESTS
        if not problems and any(name in path.read_text(encoding="utf-8") for name in NEW_NAMES):
            problems.append(f"{TESTS}: the step's tests are already in the file")
        if not problems:
            appended = (KIT / APPENDED).read_text(encoding="utf-8")
            path.write_text(path.read_text(encoding="utf-8") + appended, encoding="utf-8")
            print(f"  appended {len(appended.splitlines())} lines to {TESTS}")
    else:
        texts = read(root)
        problems = apply(texts, STUB_EDITS if mode == "stub" else FINAL_EDITS)
        if not problems:
            for name, text in texts.items():
                (root / name).write_text(text, encoding="utf-8")

    if problems:
        print("\n".join(["FAILED, nothing written:"] + problems), file=sys.stderr)
        sys.exit(1)
    print(f"{mode}: ok")


if __name__ == "__main__":
    main()
