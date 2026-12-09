#!/usr/bin/env python3
"""Kit of step STB-07.1 (SPECIFICATION-v0.2 §4.7): `shiftLimitFactor`, `phaseReturnLimit`,
`shiftBoundsToValues()`.

    python3 -I edit.py <package root> check|tests|stub|final

check  counts every anchor (the stub's in the tree as it is, the final code's in the tree as the
       stub would leave it), writes nothing, and exits non-zero unless each is found exactly
       once and nothing of the step is in the tree yet.
tests  creates `Tests/ZTronLPSimplexTests/BoundShiftTests.swift` from the sibling file of the
       same name (the file must not exist).
stub   installs the compile stub: the two constants (final) and the function with its doc
       comment and a body that moves nothing and returns (0, 0).
final  replaces the stub's body by the final one.

The source edits are exact string replacements, each old string found exactly once. Both
anchors are lines of the group's own area: the last line of the section on pivots below the
tolerance in `SimplexEngine.swift` (not in `SimplexFaultInjection`, not next to
`artificialBounds`), and the mark of the primal loop in `SimplexEngine+Primal.swift`.
"""
import pathlib
import sys

KIT = pathlib.Path(__file__).resolve().parent
ENGINE = "Sources/ZTronLPSimplex/SimplexEngine.swift"
PRIMAL = "Sources/ZTronLPSimplex/SimplexEngine+Primal.swift"
TESTS = "Tests/ZTronLPSimplexTests/BoundShiftTests.swift"
# The names the step introduces: none may be in Sources/ before the step is applied.
NEW_NAMES = ["shiftLimitFactor", "phaseReturnLimit", "shiftBoundsToValues"]

CONSTANTS_ANCHOR = """    var fragilePivotLimit: Int { m + 50 }
"""
CONSTANTS = """
    // MARK: - Bound shifting (specification v0.2 §4.7)

    /// The largest excess over a working bound that a bound shift absorbs
    /// (`shiftBoundsToValues`), in feasibility tolerances and relative to max(1, |bound|). It
    /// protects the answer of the shifted problem: one shift moves a bound by no more than
    /// this (`verification/lean/BoundShift.lean`,
    /// `one_shift_moves_a_bound_by_at_most_the_limit`), and an excess beyond it is not the
    /// rounding of a basis that is still feasible but a basis that lost feasibility, which
    /// phase 1 repairs.
    static var shiftLimitFactor: Double { 100 }

    /// How many times one run of the primal method may return from phase 2 to phase 1,
    /// because a basic variable was found outside a bound by more than a shift absorbs,
    /// before it ends as a numerical failure. It protects the run from going back and forth
    /// between the phases without end.
    static var phaseReturnLimit: Int { 100 }
"""

FUNCTION_ANCHOR = """    // MARK: - The primal loop
"""
DOC = """    /// Bound shifting (specification v0.2 §4.7). A basic variable outside a working bound by
    /// an excess that the feasibility tolerance does not cover (what `primalInfeasibility`
    /// counts) and that is at most `shiftLimitFactor` tolerances times max(1, |bound|) has
    /// that bound moved to its value. Returns how many bounds moved and the largest excess
    /// that is left, 0 when none is: an excess above the limit moves nothing, and each
    /// variable is judged on its own. An infinite bound has no excess, and a value that is
    /// not a number is none, as it is none for `primalInfeasibility`. With nothing left the
    /// basis is primal feasible for the working bounds.
    ///
    /// A shift only widens the working interval and puts the value inside it, so the shifted
    /// problem is a relaxation of the true one (`verification/lean/BoundShift.lean`,
    /// `shift_makes_value_feasible`, `shift_only_widens`, `true_bounds_inside_working_bounds`,
    /// `relaxed_minimum_bounds_true_minimum`). It is a bound perturbation: `boundsPerturbed`
    /// goes up when a bound moved, and the end of the run puts the true bounds back
    /// (`removeBoundPerturbation`). Until then a fixed variable that was shifted is not fixed
    /// (`fixed_variable_shift`): `exchange` gives it the status of the bound it leaves at.
    ///
    /// The excess is measured from the working bound of the moment, not from the true one.
    /// One shift moves a bound by at most the limit
    /// (`one_shift_moves_a_bound_by_at_most_the_limit`); k shifts of the same bound can move
    /// it by k times the limit (`repeated_shifts_reach_k_times_the_limit`).
"""
STUB_BODY = """    mutating func shiftBoundsToValues() -> (shifted: Int, unabsorbed: Double) {
        (0, 0)
    }
"""
FINAL_BODY = """    mutating func shiftBoundsToValues() -> (shifted: Int, unabsorbed: Double) {
        let tolerance = tol.primalFeasibility
        var shifted = 0
        var unabsorbed = 0.0
        for k in 0..<m {
            let j = Int(head[k])
            let value = x[j]
            let below = lower[j] - value
            let above = value - upper[j]
            if below > tolerance {
                if below <= Self.shiftLimitFactor * tolerance * Swift.max(1, Swift.abs(lower[j])) {
                    lower[j] = value
                    shifted += 1
                } else {
                    unabsorbed = Swift.max(unabsorbed, below)
                }
            } else if above > tolerance {
                if above <= Self.shiftLimitFactor * tolerance * Swift.max(1, Swift.abs(upper[j])) {
                    upper[j] = value
                    shifted += 1
                } else {
                    unabsorbed = Swift.max(unabsorbed, above)
                }
            }
        }
        if shifted > 0 { boundsPerturbed = true }
        return (shifted, unabsorbed)
    }
"""

# (file, old, new): the stub's edits on the tree as it is, the final edits on the stub's tree.
STUB = [
    (ENGINE, CONSTANTS_ANCHOR, CONSTANTS_ANCHOR + CONSTANTS),
    (PRIMAL, FUNCTION_ANCHOR, DOC + STUB_BODY + "\n" + FUNCTION_ANCHOR),
]
FINAL = [
    (PRIMAL, STUB_BODY, FINAL_BODY),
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
        if (root / TESTS).exists():
            fail(f"{TESTS} already exists")
        if not (KIT / "BoundShiftTests.swift").is_file():
            fail("the kit's BoundShiftTests.swift is missing")
        apply(texts, STUB, "stub", report)
        apply(texts, FINAL, "final", report)
        print("\n".join(report))
        print("check: every anchor found exactly once; nothing of the step is in the tree")
        return
    if mode == "tests":
        target = root / TESTS
        if target.exists():
            fail(f"{TESTS} already exists")
        target.write_text((KIT / "BoundShiftTests.swift").read_text(encoding="utf-8"), encoding="utf-8")
        print(f"tests: created {TESTS}")
        return
    texts = sources(root)
    apply(texts, STUB if mode == "stub" else FINAL, mode, report)
    for relative, text in texts.items():
        (root / relative).write_text(text, encoding="utf-8")
    print("\n".join(report))
    print(f"{mode}: applied")


if __name__ == "__main__":
    main()
