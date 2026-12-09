#!/usr/bin/env python3
"""Kit of step STB-05.1 (SPECIFICATION-v0.2 §4.5): `phase1FreeBox`, `installPhaseOneBounds()`,
the flag `phaseOneBounds`.

    python3 -I edit.py <package root> check|tests|stub|final

check  counts every anchor (the stub's in the tree as it is, the final code's in the tree as the
       stub would leave it), writes nothing, and exits non-zero unless each is found exactly
       once and nothing of the step is in the tree yet.
tests  writes the two test files (siblings of this script).
stub   installs the compile stub: the step's declarations with bodies that do nothing.
final  replaces the stub by the final code and makes the three places that take working bounds
       for something other than the true ones read the new flag.

Exact string replacements only; each old string must occur exactly once in its file.
"""
import pathlib
import sys

KIT = pathlib.Path(__file__).resolve().parent
ENGINE = "Sources/ZTronLPSimplex/SimplexEngine.swift"
DUAL = "Sources/ZTronLPSimplex/SimplexEngine+Dual.swift"
DRIVER = "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
TEST_FILES = {
    "Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift": "DualPhaseOneTests.swift",
    "Tests/ZTronLPSimplexTests/PhaseOneBoundsFindingTests.swift": "PhaseOneBoundsFindingTests.swift",
}
# Names the step introduces: none may be in the sources before it is applied.
NEW_NAMES = ["phaseOneBounds", "phase1FreeBox", "installPhaseOneBounds"]

FLAG_OLD = """    var artificialBounds = false
    /// Set while a clean-up pass runs: no new perturbation may start inside it.
"""
FLAG_NEW = """    var artificialBounds = false
    /// True while the working bounds are the boxes of the dual phase-1 subproblem
    /// (`installPhaseOneBounds`, specification v0.2 §4.5) and not the true bounds.
    var phaseOneBounds = false
    /// Set while a clean-up pass runs: no new perturbation may start inside it.
"""

CONSTANT_OLD = """    static var artificialBound: Double { 1e6 }
"""
CONSTANT_DOC = """    static var artificialBound: Double { 1e6 }

    /// The half-width of the box a free column or logical gets in dual phase 1, in the scaled
    /// problem (specification v0.2 §4.5, §4.9). It protects the size of the values the
    /// subproblem works with: a nonbasic value, and every value of a point inside the boxes,
    /// is at most max(phase1FreeBox, 1) in magnitude (`verification/lean/DualPhaseOne.lean`,
    /// `nonbasic_values_are_bounded_by_the_free_box`, `box_feasible_values_are_bounded`). The
    /// basic values of a vertex that is not inside the boxes are not bounded by it
    /// (`values_are_bounded_by_the_free_box_false`). It must be positive:
    /// `phase_one_objective_zero_iff_dual_feasible` (cᵀx at a vertex placed by
    /// `installPhaseOneBounds` is 0 exactly when its reduced costs are dual feasible for the
    /// true bounds) assumes it.
"""
CONSTANT_STUB = """    static var phase1FreeBox: Double { 0 }
"""
CONSTANT_FINAL = """    static var phase1FreeBox: Double { 1000 }
"""

FUNCTION_OLD = """    /// Perturbs the costs of the nonbasic columns by a random relative 1e-6, each in the
"""
FUNCTION_DOC = """    /// Dual phase 1 by the boxed subproblem (specification v0.2 §4.5): replaces the working
    /// bounds of every column and logical, basic or not, by the box the table gives its true
    /// bounds (free: [−phase1FreeBox, phase1FreeBox]; lower only: [0, 1]; upper only:
    /// [−1, 0]; boxed or fixed: [0, 0]) and places each nonbasic one by its reduced cost:
    /// fixed on a [0, 0] box, else at the lower end of its box if d ≥ 0 and at the upper end
    /// if d < 0. `d` must hold the reduced costs of the basis.
    ///
    /// Any basis is then dual feasible for the boxes, with nothing left to flip
    /// (`verification/lean/DualPhaseOne.lean`, `placement_is_dual_feasible_in_the_box`), and
    /// at its vertex cᵀx = −Σ w·(true dual infeasibility) for the costs `d` belongs to, with
    /// w = `phase1FreeBox` for a free variable and 1 for a one-sided one
    /// (`phase_one_objective_formula`). `x_B` is stale afterwards. `phaseOneBounds` is up
    /// until the true bounds are back (`restoreTrueData`).
"""
FUNCTION_STUB = """    mutating func installPhaseOneBounds() {}
"""
FUNCTION_FINAL = """    mutating func installPhaseOneBounds() {
        let free = Self.phase1FreeBox
        for j in 0..<total {
            switch (trueLower[j] > -.infinity, trueUpper[j] < .infinity) {
            case (false, false): (lower[j], upper[j]) = (-free, free)
            case (true, false): (lower[j], upper[j]) = (0, 1)
            case (false, true): (lower[j], upper[j]) = (-1, 0)
            case (true, true): (lower[j], upper[j]) = (0, 0)
            }
            guard pos[j] < 0 else { continue }
            let before = status[j]
            let after: BasisStatus = lower[j] == upper[j] ? .fixed : (d[j] >= 0 ? .atLower : .atUpper)
            if before == .atUpper { basisHash ^= upperToken(j) }
            status[j] = after
            if after == .atUpper { basisHash ^= upperToken(j) }
            placeNonbasic(j)
        }
        phaseOneBounds = true
    }
"""

CUTOFF_OLD = """            // The dual objective only grows; once it reaches the cutoff the node is done.
            if let cutoff, !costsPerturbed, !artificialBounds, objectiveValue() >= cutoff {
"""
CUTOFF_NEW = """            // The dual objective only grows; once it reaches the cutoff the node is done. Not
            // under the boxes of dual phase 1: the objective there is the subproblem's.
            if let cutoff, !costsPerturbed, !artificialBounds, !phaseOneBounds, objectiveValue() >= cutoff {
"""

RESTORE_OLD = """    /// Restores the true bounds and costs if an earlier run was interrupted while a
    /// perturbation or the artificial bounds of dual phase 1 were in place.
    mutating func restoreTrueData() {
        if boundsPerturbed || artificialBounds {
"""
RESTORE_NEW = """    /// Restores the true bounds and costs if an earlier run was interrupted while a
    /// perturbation, the artificial bounds of dual phase 1 or the boxes of its subproblem
    /// (`installPhaseOneBounds`) were in place.
    mutating func restoreTrueData() {
        if boundsPerturbed || artificialBounds || phaseOneBounds {
"""

LOWERED_OLD = """            boundsPerturbed = false
            artificialBounds = false
            rebuildHash()
"""
LOWERED_NEW = """            boundsPerturbed = false
            artificialBounds = false
            phaseOneBounds = false
            rebuildHash()
"""

CONCLUDE_OLD = """        if boundsPerturbed || artificialBounds || costsPerturbed {
            restoreTrueData()
"""
CONCLUDE_NEW = """        if boundsPerturbed || artificialBounds || phaseOneBounds || costsPerturbed {
            restoreTrueData()
"""

# (name, file, old, new)
STUB = [
    ("the flag's declaration", ENGINE, FLAG_OLD, FLAG_NEW),
    ("phase1FreeBox, stub", DUAL, CONSTANT_OLD, CONSTANT_DOC + CONSTANT_STUB),
    ("installPhaseOneBounds, stub", DUAL, FUNCTION_OLD, FUNCTION_DOC + FUNCTION_STUB + "\n" + FUNCTION_OLD),
]
FINAL = [
    ("phase1FreeBox, final", DUAL, CONSTANT_STUB, CONSTANT_FINAL),
    ("installPhaseOneBounds, final", DUAL, FUNCTION_STUB, FUNCTION_FINAL),
    ("the cutoff test of runDual", DUAL, CUTOFF_OLD, CUTOFF_NEW),
    ("restoreTrueData, condition", DRIVER, RESTORE_OLD, RESTORE_NEW),
    ("restoreTrueData, flag lowered", DRIVER, LOWERED_OLD, LOWERED_NEW),
    ("conclude, condition", DRIVER, CONCLUDE_OLD, CONCLUDE_NEW),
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


def write(root, texts):
    for name, text in texts.items():
        (root / name).write_text(text, encoding="utf-8")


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
        for target in TEST_FILES:
            if (root / target).exists():
                problems.append(f"{target}: already exists")
        texts = read(root)
        print("stub, on the tree as it is:")
        problems += apply(texts, STUB)
        print("final, on the tree as the stub leaves it (in memory):")
        problems += apply(texts, FINAL)
    elif mode == "tests":
        for target, sibling in TEST_FILES.items():
            if (root / target).exists():
                problems.append(f"{target}: already exists")
        if not problems:
            for target, sibling in TEST_FILES.items():
                (root / target).write_text((KIT / sibling).read_text(encoding="utf-8"), encoding="utf-8")
                print(f"  wrote {target}")
    else:
        texts = read(root)
        problems = apply(texts, STUB if mode == "stub" else FINAL)
        if not problems:
            write(root, texts)

    if problems:
        print("\n".join(["FAILED, nothing written:"] + problems), file=sys.stderr)
        sys.exit(1)
    print(f"{mode}: ok")


if __name__ == "__main__":
    main()
