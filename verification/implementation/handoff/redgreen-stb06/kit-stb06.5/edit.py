#!/usr/bin/env python3
# Kit of step STB-06.5 (SPECIFICATION-v0.2.md, group STB-06). Run as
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

# ---- STB-06.5: the default of `Simplex.init(perturbation:)` becomes `.automatic` ----

SIMPLEX = "Sources/ZTronLPSimplex/Simplex.swift"
TESTS_FILE = "Tests/ZTronLPSimplexTests/StartPerturbationTests.swift"

TEST_OLD = """    /// The default of `Simplex.init` is not changed by the step that adds the case.
    @Test func theDefaultIsStillOnStall() {
        #expect(Simplex().perturbation == .onStall && Simplex(.primal).perturbation == .onStall)
    }
"""
TEST_NEW = """    /// The default of `Simplex.init` is `.automatic` (STB-06.5; until then it was `.onStall`,
    /// and the step that added the case left it so).
    @Test func theDefaultIsAutomatic() {
        #expect(Simplex().perturbation == .automatic && Simplex(.primal).perturbation == .automatic)
    }
"""

DEFAULT_OLD = "        perturbation: Perturbation = .onStall,\n"
DEFAULT_NEW = "        perturbation: Perturbation = .automatic,\n"

DOC_OLD = """        /// bound, is not perturbed at its start, and neither is a run with a cutoff.
        case automatic
"""
DOC_NEW = """        /// bound, is not perturbed at its start, and neither is a run with a cutoff. The default.
        case automatic
"""

KIT = Kit(
    pathlib.Path(__file__).resolve().parent,
    # The test of STB-06.1 that held the default where it was is replaced by its successor.
    tests=[("replace", TESTS_FILE, TEST_OLD, TEST_NEW)],
    # No stub: the step declares nothing new, and the tree STB-06.4 leaves is what the test
    # is seen red against.
    stub=[],
    final=[
        ("replace", SIMPLEX, DEFAULT_OLD, DEFAULT_NEW),
        ("replace", SIMPLEX, DOC_OLD, DOC_NEW),
    ],
)

if __name__ == "__main__":
    sys.exit(KIT.main(sys.argv))
