#!/usr/bin/env python3
# Kit of step STB-06.1 (SPECIFICATION-v0.2.md, group STB-06). Run as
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

# ---- STB-06.1: `Simplex.Perturbation.automatic`, `SimplexEngine.startPerturbationShare` ----

SIMPLEX = "Sources/ZTronLPSimplex/Simplex.swift"
DUAL = "Sources/ZTronLPSimplex/SimplexEngine+Dual.swift"
PRIMAL = "Sources/ZTronLPSimplex/SimplexEngine+Primal.swift"
TESTS_FILE = "Tests/ZTronLPSimplexTests/StartPerturbationTests.swift"

CASE_OLD = """        /// degenerate, with the basic variables far from their bounds.
        case onStall
    }
"""
CASE_DOC = """        /// degenerate, with the basic variables far from their bounds.
        case onStall
        /// The dual method perturbs its costs before its first iteration when more than 30% of
        /// the nonbasic reduced costs of its start basis are zero within the dual tolerance, and
        /// otherwise does as `.onStall`; the primal method does as `.onStall` (specification
        /// v0.2 §4.6). A run that starts from `WarmStart.incremental`, a node of branch and
        /// bound, is not perturbed at its start, and neither is a run with a cutoff.
        case automatic

        /// Whether a stall is answered with a perturbation: `.onStall`, and `.automatic`, which
        /// is `.onStall` in everything but the dual method's start.
"""
HELPER_STUB = "        var waitsForAStall: Bool { self == .onStall }\n"
HELPER_FINAL = "        var waitsForAStall: Bool { self == .onStall || self == .automatic }\n"

SHARE_OLD = "    static var stallProgress: Double { 1e-9 }\n"
SHARE_DOC = """    static var stallProgress: Double { 1e-9 }

    /// The share of the nonbasic reduced costs of its start basis that are zero within the
    /// dual tolerance above which the dual method perturbs its costs before its first
    /// iteration, under `Simplex.Perturbation.automatic` (specification v0.2 §4.6, §4.9). It
    /// protects a run from a dual degenerate start, whose pivots leave the objective where it
    /// is from the first one on, against waiting `stallWindow` iterations for the
    /// perturbation. "More than": a share of exactly 0.30 does not perturb
    /// (`verification/lean/StartPerturbation.lean`, `share_boundary_examples`).
"""
SHARE_STUB = "    static var startPerturbationShare: Double { 0 }\n"
SHARE_FINAL = "    static var startPerturbationShare: Double { 0.30 }\n"

DUAL_FIRST_OLD = """                } else if iterations - lastProgressIteration >= 1_000, config.perturbation == .onStall,
                          !costsPerturbed, degeneracyFraction() > 0.3 {"""
DUAL_FIRST_NEW = """                } else if iterations - lastProgressIteration >= 1_000, config.perturbation.waitsForAStall,
                          !costsPerturbed, degeneracyFraction() > 0.3 {"""
DUAL_SECOND_OLD = "                } else if iterations - stallSince >= Self.stallWindow, config.perturbation == .onStall,\n"
DUAL_SECOND_NEW = "                } else if iterations - stallSince >= Self.stallWindow, config.perturbation.waitsForAStall,\n"
PRIMAL_OLD = """                } else if iterations - lastProgressIteration >= 1_000, config.perturbation == .onStall,
                          !boundsPerturbed, !suppressPerturbation, degeneracyFraction() > 0.3 {"""
PRIMAL_NEW = """                } else if iterations - lastProgressIteration >= 1_000, config.perturbation.waitsForAStall,
                          !boundsPerturbed, !suppressPerturbation, degeneracyFraction() > 0.3 {"""

KIT = Kit(
    pathlib.Path(__file__).resolve().parent,
    tests=[("new", TESTS_FILE, ("file", "StartPerturbationTests.swift"))],
    stub=[
        ("replace", SIMPLEX, CASE_OLD, CASE_DOC + HELPER_STUB + "    }\n"),
        ("replace", DUAL, SHARE_OLD, SHARE_DOC + SHARE_STUB),
    ],
    final=[
        ("replace", SIMPLEX, HELPER_STUB, HELPER_FINAL),
        ("replace", DUAL, SHARE_STUB, SHARE_FINAL),
        ("replace", DUAL, DUAL_FIRST_OLD, DUAL_FIRST_NEW),
        ("replace", DUAL, DUAL_SECOND_OLD, DUAL_SECOND_NEW),
        ("replace", PRIMAL, PRIMAL_OLD, PRIMAL_NEW),
    ],
)

if __name__ == "__main__":
    sys.exit(KIT.main(sys.argv))
