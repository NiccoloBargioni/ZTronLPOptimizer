#!/usr/bin/env python3
"""Kit of step STB-05.2 (SPECIFICATION-v0.2 §4.5): `removePhaseOneBounds()`.

    python3 -I edit.py <package root> check|tests|stub|final

check  counts every anchor (the stub's in the tree as it is, the final code's in the tree as the
       stub would leave it), writes nothing, and exits non-zero unless each is found exactly
       once and nothing of the step is in the tree yet.
tests  appends the step's tests (the sibling `DualPhaseOneTests.append.swift`) to the end of
       `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift`, as an extension of the suite.
stub   installs the compile stub: the function with its doc comment and an empty body.
final  replaces the stub's body by the final one.

The source edits are exact string replacements, each old string found exactly once. The tests
are an append at the end of the file, so that no line of STB-05.1's tests is an anchor; before
it the script asserts that the file ends with the suite's closing brace and that the three
declarations the new tests use are each there exactly once.
"""
import pathlib
import sys

KIT = pathlib.Path(__file__).resolve().parent
DUAL = "Sources/ZTronLPSimplex/SimplexEngine+Dual.swift"
TESTS = "Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift"
APPENDED = "DualPhaseOneTests.append.swift"
# The name the step introduces: it may not be in the tree before the step is applied.
NEW_NAME = "removePhaseOneBounds"
# What the appended tests use of STB-05.1's test file.
USED = [
    "@Suite struct DualPhaseOneTests {\n",
    "    static func fiveKinds(c: [Double]) -> CompiledLP {\n",
    "    static func engine(on lp: CompiledLP, structuralBasis: Bool = false) throws -> SimplexEngine {\n",
]
FILE_END = "    }\n}\n"

ANCHOR = """    /// Perturbs the costs of the nonbasic columns by a random relative 1e-6, each in the
"""
DOC = """    /// Takes the boxes of the dual phase-1 subproblem off (specification v0.2 §4.5): the
    /// working bounds are the true ones again and every nonbasic column and logical goes to a
    /// true bound, or to 0 when it has none. A lower-only, upper-only, free or fixed one has
    /// one status to take, wherever it sat in its box: at its bound, free, fixed
    /// (`nonbasicStatus`). A boxed one, which sat at 0, takes the bound the sign of its
    /// reduced cost asks for, at lower if d ≥ 0 and at upper if d < 0
    /// (`verification/lean/DualPhaseOne.lean`, `removal_boxed_status_by_sign`): on the bound
    /// nearest to 0 it can break the sign rule of a basis that is dual feasible
    /// (`removal_status_rule_boxed_counterexample`). `d` must hold the reduced costs of the
    /// basis.
    ///
    /// If the subproblem's objective is 0 at the vertex, every status given here keeps its
    /// sign rule, in exact arithmetic (`removal_keeps_dual_feasibility`,
    /// `removal_keeps_status_rule_unless_boxed`). If it is not, a one-sided or free variable
    /// can be left with a reduced cost of the wrong sign: its true bounds allow no other status.
    ///
    /// The basic values are recomputed for the nonbasic values as they are then. Without a
    /// factorization of the basis (`hasFactor`) they are left as they are, stale: the method
    /// that runs next factors the basis and computes them. Does nothing when the boxes are
    /// not in place.
"""
STUB = """    mutating func removePhaseOneBounds() {}
"""
FINAL = """    mutating func removePhaseOneBounds() {
        guard phaseOneBounds else { return }
        for j in 0..<total {
            lower[j] = trueLower[j]
            upper[j] = trueUpper[j]
            guard pos[j] < 0 else { continue }
            let before = status[j]
            let boxed = lower[j] > -.infinity && upper[j] < .infinity && lower[j] != upper[j]
            let after = boxed ? (d[j] >= 0 ? BasisStatus.atLower : .atUpper) : nonbasicStatus(j, preferred: before)
            if before == .atUpper { basisHash ^= upperToken(j) }
            status[j] = after
            if after == .atUpper { basisHash ^= upperToken(j) }
            placeNonbasic(j)
        }
        phaseOneBounds = false
        if hasFactor { computePrimals() }
    }
"""

# (name, old, new), all in DUAL
STUB_EDITS = [("removePhaseOneBounds, stub", ANCHOR, DOC + STUB + "\n" + ANCHOR)]
FINAL_EDITS = [("removePhaseOneBounds, final", STUB, FINAL)]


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
        problems.append(f"{TESTS}: does not end with the closing brace of a test and of the suite")
    return problems


def main():
    if len(sys.argv) != 3 or sys.argv[2] not in ("check", "tests", "stub", "final"):
        sys.exit("usage: python3 -I edit.py <package root> check|tests|stub|final")
    root = pathlib.Path(sys.argv[1]).resolve()
    mode = sys.argv[2]
    problems = []

    if mode == "check":
        for swift in sorted(list((root / "Sources").rglob("*.swift")) + list((root / "Tests").rglob("*.swift"))):
            if NEW_NAME in swift.read_text(encoding="utf-8"):
                problems.append(f"{swift.relative_to(root)}: `{NEW_NAME}` is already in the tree")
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
        if not problems and NEW_NAME in path.read_text(encoding="utf-8"):
            problems.append(f"{TESTS}: `{NEW_NAME}` is already in the file")
        if not problems:
            appended = (KIT / APPENDED).read_text(encoding="utf-8")
            path.write_text(path.read_text(encoding="utf-8") + appended, encoding="utf-8")
            print(f"  appended {len(appended.splitlines())} lines to {TESTS}")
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
