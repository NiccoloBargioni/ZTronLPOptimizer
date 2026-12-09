#!/usr/bin/env python3
# Kit of step STB-06.2, second delivery (SPECIFICATION-v0.2.md, group STB-06). Run as
#   python3 -I edit.py <package root> check|tests|stub|final
# check writes nothing; tests + stub + final leave the step's final state.
# The part every edit.py of group STB-06 shares (copied into each kit, so that a kit stands on
# its own). Exact string replacements only; each old string must occur exactly once and each
# new string must not be there yet.
import pathlib
import sys


class Kit:
    def __init__(self, kit_dir, tests, stub, final):
        self.kit = pathlib.Path(kit_dir)
        self.tests, self.stub, self.final = tests, stub, final

    def text(self, value):
        """A replacement text: a string, or ('file', name) for a sibling file of the kit."""
        if isinstance(value, tuple):
            return (self.kit / value[1]).read_text(encoding="utf-8")
        return value

    def run_stage(self, root, stage, edits, files, problems, report):
        for edit in edits:
            kind = edit[0]
            path = root / edit[1]
            key = str(edit[1])
            if kind == "new":
                exists = key in files or path.exists()
                report.append(f"{stage}: new file {key}: {'ALREADY THERE' if exists else 'absent, as it must be'}")
                if exists:
                    problems.append(f"{stage}: {key} already exists")
                files[key] = self.text(edit[2])
                continue
            if key not in files:
                if not path.exists():
                    problems.append(f"{stage}: {key} is missing")
                    report.append(f"{stage}: {key}: MISSING")
                    continue
                files[key] = path.read_text(encoding="utf-8")
            content = files[key]
            if kind == "append":
                anchor, addition = self.text(edit[2]), self.text(edit[3])
                found = content.count(anchor)
                at_end = content.endswith(anchor)
                applied = content.count(addition)
                report.append(f"{stage}: {key}: end anchor found {found}, at the end {at_end}, addition already there {applied}")
                if found != 1 or not at_end or applied != 0:
                    problems.append(f"{stage}: {key}: append anchor {anchor[-60:]!r}")
                    continue
                files[key] = content + addition
            else:
                old, new = self.text(edit[2]), self.text(edit[3])
                found, applied = content.count(old), content.count(new)
                first = old.strip().splitlines()[0][:70]
                report.append(f"{stage}: {key}: anchor found {found}, replacement already there {applied}: {first!r}")
                if found != 1 or applied != 0:
                    problems.append(f"{stage}: {key}: {first!r} found {found}, replacement there {applied}")
                    continue
                files[key] = content.replace(old, new)

    def main(self, argv):
        if len(argv) != 3 or argv[2] not in ("check", "tests", "stub", "final"):
            print("usage: python3 -I edit.py <package root> check|tests|stub|final", file=sys.stderr)
            return 2
        root, mode = pathlib.Path(argv[1]), argv[2]
        files, problems, report = {}, [], []
        if mode == "check":
            # A dry run of tests, stub and final, in that order, in memory: nothing is written.
            self.run_stage(root, "tests", self.tests, files, problems, report)
            self.run_stage(root, "stub", self.stub, files, problems, report)
            self.run_stage(root, "final", self.final, files, problems, report)
        else:
            self.run_stage(root, mode, {"tests": self.tests, "stub": self.stub, "final": self.final}[mode], files, problems, report)
        print("\n".join(report))
        if problems:
            print("\nNOT APPLICABLE:\n" + "\n".join(problems), file=sys.stderr)
            return 1
        if mode == "check":
            print(f"\ncheck: every anchor found exactly once, nothing applied yet ({len(report)} anchors); nothing written")
            return 0
        for key, content in files.items():
            target = root / key
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(content, encoding="utf-8")
            print(f"wrote {key}")
        return 0

# ---- STB-06.2: `zeroReducedCostShare()` and the perturbation at the dual method's start ----

ENGINE = "Sources/ZTronLPSimplex/SimplexEngine.swift"
DUAL = "Sources/ZTronLPSimplex/SimplexEngine+Dual.swift"
DRIVER = "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
TESTS_FILE = "Tests/ZTronLPSimplexTests/StartPerturbationTests.swift"
FINDINGS_FILE = "Tests/ZTronLPSimplexTests/StartPerturbationFindingTests.swift"

# The end of the test file as STB-06.1 leaves it.
TESTS_END = """        #expect(automatic.iterations == onStall.iterations && onStall.iterations > 1_000, "\\(automatic.iterations), \\(onStall.iterations)")
        #expect(automatic.basis == onStall.basis)
    }
}
"""

COUNTER_OLD = "    package var artificialBoundInstalls = 0\n"
COUNTER_NEW = COUNTER_OLD + """    /// How often this run has perturbed its costs at the dual method's start, under
    /// `Simplex.Perturbation.automatic` (specification v0.2 §4.6): 0 or 1.
    package var startPerturbations = 0
    /// Up from the beginning of a run without a cutoff until the dual method has had its
    /// start, the first entry of `runDual` that is not under the boxes of dual phase 1, or a
    /// clean-up has begun. Only while it is up may `.automatic` perturb the costs there.
    var dualStartPending = false
"""

SHARE_OLD = """    /// Restores the true costs.
    mutating func removeCostPerturbation() async {"""
SHARE_HEAD = """    /// `zero` of `nonbasic` as a share; 0 when `nonbasic` is 0: there is no share then, the
    /// quotient would be 0/0, and 0 is above no threshold
    /// (`verification/lean/StartPerturbation.lean`, the note on N = 0).
    static func share(of zero: Int, among nonbasic: Int) -> Double {
"""
SHARE_STUB_BODY = "        0\n"
SHARE_FINAL_BODY = "        nonbasic > 0 ? Double(zero) / Double(nonbasic) : 0\n"
ZERO_HEAD = """    }

    /// The share of the nonbasic columns and logicals whose reduced cost is zero within the
    /// dual tolerance, |d_j| ≤ `tol.dualFeasibility`, whatever their status; 0 when nothing
    /// is nonbasic. `d` must hold the reduced costs of the basis. For z of N > 0, "above
    /// `startPerturbationShare`" is 10·z > 3·N (`share_threshold_as_integers`).
    func zeroReducedCostShare() -> Double {
"""
ZERO_STUB_BODY = "        0   // stub\n"
ZERO_FINAL_BODY = """        var nonbasic = 0
        var zero = 0
        for j in 0..<total where pos[j] < 0 {
            nonbasic += 1
            if Swift.abs(d[j]) <= tol.dualFeasibility { zero += 1 }
        }
        return Self.share(of: zero, among: nonbasic)
"""
ZERO_TAIL = """    }

"""

ALWAYS_OLD = "        if config.perturbation == .always && !costsPerturbed && !phaseOneBounds { perturbCosts() }\n"
ALWAYS_NEW = ALWAYS_OLD + """        // `.automatic` (specification v0.2 §4.6): once in a run, at the dual method's start. An
        // entry under the boxes of dual phase 1 is not the start; the entry that follows it is:
        // phase 2, or the fallback inside the ±1e6 boxes, from the basis the start was entered
        // with. An entry under `suppressPerturbation`, a clean-up, ends the wait unperturbed.
        // A start that is dual feasible stays so (`verification/lean/StartPerturbation.lean`,
        // `perturbation_keeps_dual_feasibility`); one that is so only within the tolerance
        // becomes exactly so while `tol.dualFeasibility` is at most half the 1e-6 of
        // `perturbCosts` (`perturbation_within_tolerance_start_true_form`): the default 1e-7
        // is, a caller's tolerance above 5e-7 is not, and a reduced cost can then stay on the
        // wrong side, inside that tolerance, as it was before.
        if dualStartPending && !phaseOneBounds {
            dualStartPending = false
            if config.perturbation == .automatic, !costsPerturbed, !suppressPerturbation,
                zeroReducedCostShare() > Self.startPerturbationShare {
                perturbCosts()
                startPerturbations += 1
            }
        }
"""

RESET_OLD = "        phase1Iterations = 0\n"
RESET_NEW = RESET_OLD + """        startPerturbations = 0
        // A run with a cutoff is not perturbed at its start (`.automatic`, specification v0.2
        // §4.6): under perturbed costs the dual loop does not test the cutoff.
        dualStartPending = cutoff == nil
"""

CLEANUP_OLD = """        if boundsPerturbed {
            removeBoundPerturbation()
            if primalInfeasibility().max > 0 {
"""
CLEANUP_NEW = """        if boundsPerturbed {
            removeBoundPerturbation()
            // A clean-up is not the dual method's start (`.automatic`, specification v0.2 §4.6).
            dualStartPending = false
            if primalInfeasibility().max > 0 {
"""

KIT = Kit(
    pathlib.Path(__file__).resolve().parent,
    tests=[
        ("append", TESTS_FILE, TESTS_END, ("file", "StartPerturbationTests.append.swift")),
        ("new", FINDINGS_FILE, ("file", "StartPerturbationFindingTests.swift")),
    ],
    stub=[
        ("replace", ENGINE, COUNTER_OLD, COUNTER_NEW),
        ("replace", DUAL, SHARE_OLD, SHARE_HEAD + SHARE_STUB_BODY + ZERO_HEAD + ZERO_STUB_BODY + ZERO_TAIL + SHARE_OLD),
    ],
    final=[
        ("replace", DUAL, SHARE_HEAD + SHARE_STUB_BODY, SHARE_HEAD + SHARE_FINAL_BODY),
        ("replace", DUAL, ZERO_HEAD + ZERO_STUB_BODY, ZERO_HEAD + ZERO_FINAL_BODY),
        ("replace", DUAL, ALWAYS_OLD, ALWAYS_NEW),
        ("replace", DRIVER, RESET_OLD, RESET_NEW),
        ("replace", DRIVER, CLEANUP_OLD, CLEANUP_NEW),
    ],
)

if __name__ == "__main__":
    sys.exit(KIT.main(sys.argv))
