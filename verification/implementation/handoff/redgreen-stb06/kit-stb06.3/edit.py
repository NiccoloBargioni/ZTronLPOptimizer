#!/usr/bin/env python3
# Kit of step STB-06.3 (SPECIFICATION-v0.2.md, group STB-06). Run as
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

# ---- STB-06.3: a run that starts from `.incremental` is not perturbed at the start ----

SIMPLEX = "Sources/ZTronLPSimplex/Simplex.swift"
DRIVER = "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
TESTS_FILE = "Tests/ZTronLPSimplexTests/StartPerturbationTests.swift"

# The end of the test file as STB-06.2 leaves it.
TESTS_END = """        let primal = try await Self.run(equal, Self.strategy(.automatic, .primal))
        #expect(primal.starts == 0 && primal.outcome.status == .optimal, "\\(primal.starts), \\(primal.outcome.status)")
    }
}
"""

PREPARE_OLD = "            // The changes are the node's bounds relative to the engine's problem.\n"
PREPARE_NEW = """            // The changes are the node's bounds relative to the engine's problem. A node's
            // start is one bound change from optimal: `.automatic` does not perturb it
            // (specification v0.2 §4.6), and the run follows `.onStall`.
            dualStartPending = false
"""

SOLVE_OLD = """            original = original.applying(changes)
            warmStart = .basis(parent)
"""
SOLVE_NEW = """            original = original.applying(changes)
            // The changes are in the problem now. The start stays a node's: the engine does
            // not perturb it at the start (`Perturbation.automatic`, specification v0.2 §4.6).
            warmStart = .incremental(parent: parent, changes: [])
"""

MAPPED_OLD = """        case .incremental:
            mapped = .none   // rewritten to .basis by the caller
"""
MAPPED_NEW = """        case .incremental(let parent, _):
            // A node's start, its changes already in the problem (`solve`): the parent's basis,
            // mapped as a `.basis` start is, and still a node's start to the engine.
            if parent.status.count == original.n + original.m {
                mapped = .incremental(parent: pre.reduceBasis(parent), changes: [])
            } else {
                warnings.append("the warm-start basis does not fit the problem and was ignored")
                mapped = .none
            }
"""

KIT = Kit(
    pathlib.Path(__file__).resolve().parent,
    tests=[("append", TESTS_FILE, TESTS_END, ("file", "StartPerturbationTests.append.swift"))],
    # No stub: the step declares nothing new, and the tree STB-06.2 leaves is what the tests
    # are seen red against.
    stub=[],
    final=[
        ("replace", DRIVER, PREPARE_OLD, PREPARE_NEW),
        ("replace", SIMPLEX, SOLVE_OLD, SOLVE_NEW),
        ("replace", SIMPLEX, MAPPED_OLD, MAPPED_NEW),
    ],
)

if __name__ == "__main__":
    sys.exit(KIT.main(sys.argv))
