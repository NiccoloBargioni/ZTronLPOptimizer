#!/usr/bin/env python3
"""Kit of step STB-05.3 (SPECIFICATION-v0.2 §4.5): `runDualPhaseOne(iterationLimit:gate:)`.

    python3 -I edit.py <package root> check|tests|stub|final

check  counts every anchor (the stub's in the tree as it is, the final code's in the tree as the
       stub would leave it), writes nothing, and exits non-zero unless each is found exactly
       once and nothing of the step is in the tree yet.
tests  appends the step's tests (the sibling `DualPhaseOneTests.append.swift`) to the end of
       `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift`, as an extension of the suite, and
       writes the finding's suite, `Tests/ZTronLPSimplexTests/PhaseOneValuesFindingTests.swift`
       (a file of its own: the row's filter also matches the name of the file a test is in).
stub   installs the compile stub: `PhaseOneResult` and the function with its doc comment and
       a body that returns a constant.
final  replaces the stub's body by the final one and keeps `runDual` from perturbing the
       costs at its start under the boxes.

The source edits are exact string replacements, each old string found exactly once; no line
of STB-05.1 or STB-05.2 is an anchor. The tests are an append at the end of the file; before
it the script asserts that the file ends with the closing brace of a test and of a type and
that the declarations the new tests use are each there exactly once.
"""
import pathlib
import sys

KIT = pathlib.Path(__file__).resolve().parent
DUAL = "Sources/ZTronLPSimplex/SimplexEngine+Dual.swift"
TESTS = "Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift"
APPENDED = "DualPhaseOneTests.append.swift"
FINDING = "Tests/ZTronLPSimplexTests/PhaseOneValuesFindingTests.swift"
FINDING_SIBLING = "PhaseOneValuesFindingTests.swift"
# The names the step introduces: none may be in the tree before the step is applied.
NEW_NAMES = ["runDualPhaseOne", "PhaseOneResult"]
# What the appended tests use of the test file as STB-05.1 left it.
USED = [
    "@Suite struct DualPhaseOneTests {\n",
    "    static func fiveKinds(c: [Double]) -> CompiledLP {\n",
    "    static func finiteExample() -> CompiledLP {\n",
    "    static func engine(on lp: CompiledLP, structuralBasis: Bool = false) throws -> SimplexEngine {\n",
]
FILE_END = "    }\n}\n"

ANCHOR = """    /// Perturbs the costs of the nonbasic columns by a random relative 1e-6, each in the
"""
DECLARATIONS = """    /// What `runDualPhaseOne` found. Each case is said of the basis the engine holds when the
    /// function returns, under the true costs and the true bounds. None is a claim about the
    /// problem, and none is returned with the boxes in place.
    enum PhaseOneResult {
        /// No dual infeasibility is left after the bound flips: the dual method can go on.
        case dualFeasible
        /// The subproblem's run ended and a dual infeasibility is left that no flip repairs.
        /// If the run ended on the subproblem's optimum, no multipliers are dual feasible for
        /// the true bounds, in exact arithmetic (`verification/lean/DualPhaseOne.lean`,
        /// `negative_value_refutes_dual_feasibility`), and the problem is unbounded if it is
        /// feasible (`improving_recession_direction`). Nothing here concludes that: the
        /// primal method decides, from this basis.
        case dualInfeasible
        /// The run reached the iteration limit. The basis is the one it stopped on.
        case iterationLimit
    }

    /// Dual phase 1 by the boxed subproblem (specification v0.2 §4.5), from any basis. The
    /// boxes go on (`installPhaseOneBounds`) and the dual method runs on the subproblem, with
    /// no cutoff and no perturbation at its start. What it ended on is then measured on the
    /// true data, in this order: the true costs back, if a stall inside the run perturbed
    /// them; the basis factored, if the run left it without its factors; the reduced costs of
    /// the true costs; the boxes off (`removePhaseOneBounds`, which reads those reduced costs
    /// and recomputes x_B); the bound flips, and x_B once more if one was made.
    ///
    /// The verdict is what the flips leave, not the subproblem's objective. At the
    /// subproblem's optimum the two agree in exact arithmetic
    /// (`phase_one_objective_zero_iff_dual_feasible`); the flips are measured on the true
    /// costs whatever the run did. So "infeasible", which the subproblem cannot be (0 lies in
    /// every box) and which the pivot tolerances can still make the run say, is read like
    /// "optimal", and its ray, which proves nothing of the problem, is dropped. Only the
    /// iteration limit is reported as itself.
    ///
    /// A stop signal or a failure inside is thrown on with the boxes in place: `conclude`
    /// and `restoreTrueData` take them off. `phase1Iterations` counts the run's iterations,
    /// then too.
"""
STUB = """    mutating func runDualPhaseOne(iterationLimit: Int, gate: inout WorkGate) async throws -> PhaseOneResult {
        .iterationLimit
    }
"""
FINAL = """    mutating func runDualPhaseOne(iterationLimit: Int, gate: inout WorkGate) async throws -> PhaseOneResult {
        if !hasFactor { try refactorize() }
        await computeDualsAsync()
        installPhaseOneBounds()
        let start = iterations
        defer { phase1Iterations += iterations - start }
        let ended = try await runDual(iterationLimit: iterationLimit, cutoff: nil, gate: &gate)
        lastDualRay = nil
        if costsPerturbed {
            cost = trueCost
            costsPerturbed = false
        }
        if !hasFactor { try refactorize() }
        await computeDualsAsync()
        removePhaseOneBounds()
        if ended == .iterationLimit { return .iterationLimit }
        let flips = restoreDualFeasibilityByFlipping()
        if flips.flipped { computePrimals() }
        return flips.remaining <= tol.dualFeasibility ? .dualFeasible : .dualInfeasible
    }
"""

ALWAYS_OLD = """        if config.perturbation == .always && !costsPerturbed { perturbCosts() }
"""
ALWAYS_NEW = """        // Not under the boxes of dual phase 1: its subproblem is solved on the costs as they are.
        if config.perturbation == .always && !costsPerturbed && !phaseOneBounds { perturbCosts() }
"""

# (name, old, new), all in DUAL
STUB_EDITS = [("PhaseOneResult and runDualPhaseOne, stub", ANCHOR, DECLARATIONS + STUB + "\n" + ANCHOR)]
FINAL_EDITS = [
    ("runDualPhaseOne, final", STUB, FINAL),
    ("the start perturbation of runDual", ALWAYS_OLD, ALWAYS_NEW),
]


def apply(text, edits):
    """Returns the edited text and the anchors that were not found exactly once."""
    problems = []
    for name, old, new in edits:
        count = text.count(old)
        print(f"  {DUAL}: {name}: anchor found {count} time(s)")
        if count != 1:
            problems.append(f"{DUAL}: {name}: anchor found {count} times, expected 1")
            continue
        text = text.replace(old, new)
    return text, problems


def test_file_problems(root):
    """What stands in the way of the append; empty when nothing does."""
    path = root / TESTS
    if not path.exists():
        return [f"{TESTS}: not found (STB-05.1 is not applied)"]
    text = path.read_text(encoding="utf-8")
    problems = []
    for used in USED:
        count = text.count(used)
        print(f"  {TESTS}: `{used.strip()}`: found {count} time(s)")
        if count != 1:
            problems.append(f"{TESTS}: `{used.strip()}` found {count} times, expected 1")
    if not text.endswith(FILE_END):
        problems.append(f"{TESTS}: does not end with the closing brace of a test and of a type")
    if (root / FINDING).exists():
        problems.append(f"{FINDING}: already exists")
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
        text = (root / DUAL).read_text(encoding="utf-8")
        print("stub, on the tree as it is:")
        text, found = apply(text, STUB_EDITS)
        problems += found
        print("final, on the tree as the stub leaves it (in memory):")
        text, found = apply(text, FINAL_EDITS)
        problems += found
    elif mode == "tests":
        problems = test_file_problems(root)
        path = root / TESTS
        if not problems and any(name in path.read_text(encoding="utf-8") for name in NEW_NAMES):
            problems.append(f"{TESTS}: the step's tests are already in the file")
        if not problems:
            appended = (KIT / APPENDED).read_text(encoding="utf-8")
            path.write_text(path.read_text(encoding="utf-8") + appended, encoding="utf-8")
            print(f"  appended {len(appended.splitlines())} lines to {TESTS}")
            (root / FINDING).write_text((KIT / FINDING_SIBLING).read_text(encoding="utf-8"), encoding="utf-8")
            print(f"  wrote {FINDING}")
    else:
        text = (root / DUAL).read_text(encoding="utf-8")
        text, problems = apply(text, STUB_EDITS if mode == "stub" else FINAL_EDITS)
        if not problems:
            (root / DUAL).write_text(text, encoding="utf-8")

    if problems:
        print("\n".join(["FAILED, nothing written:"] + problems), file=sys.stderr)
        sys.exit(1)
    print(f"{mode}: ok")


if __name__ == "__main__":
    main()
