#!/usr/bin/env python3
# Kit of step STB-06.4 (SPECIFICATION-v0.2.md, group STB-06). Run as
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

# ---- STB-06.4: `cleanupIterationLimit: Int? = nil`; a clean-up without a cap of its own ----

ENGINE = "Sources/ZTronLPSimplex/SimplexEngine.swift"
DRIVER = "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
TESTS_FILE = "Tests/ZTronLPSimplexTests/StartPerturbationTests.swift"

# The end of the test file as STB-06.3 leaves it.
TESTS_END = """        #expect(analysis.warnings.contains("the warm-start basis does not fit the problem and was ignored"), "\\(analysis.warnings)")
        #expect(analysis.primal?[Int(node.change.column)] == 0)
    }
}
"""

HOOK_OLD = """    /// The iteration budget of the clean-up that follows the removal of a perturbation
    /// (§7.3: bounded to 500). A test lowers it to see the budget being enforced.
    package var cleanupIterationLimit = 500
"""
HOOK_NEW = """    /// An iteration budget of its own for the clean-up that follows the removal of a
    /// perturbation, counted from the clean-up's first iteration: past it the run fails.
    /// `nil`: the clean-up has no budget of its own and runs to the run's iteration limit
    /// (specification v0.2 §4.6). A test sets one to see a budget being enforced.
    package var cleanupIterationLimit: Int? = nil
"""

BOUND_OLD = """                let cleaned = try await runDual(iterationLimit: iterations + faults.cleanupIterationLimit, cutoff: nil, gate: &gate)
                if cleaned == .iterationLimit {
                    throw EngineFailure.numerical("the clean-up after bound perturbation exceeded \\(faults.cleanupIterationLimit) iterations")
                }
                status = cleaned
"""
BOUND_STUB = """                let budget = faults.cleanupIterationLimit ?? 500   // stub: the cap as it was
                let cleaned = try await runDual(iterationLimit: iterations + budget, cutoff: nil, gate: &gate)
                if cleaned == .iterationLimit {
                    throw EngineFailure.numerical("the clean-up after bound perturbation exceeded \\(budget) iterations")
                }
                status = cleaned
"""
BOUND_FINAL = """                let first = iterations
                let limit = faults.cleanupIterationLimit.map { first + $0 } ?? cap
                let cleaned = try await runDual(iterationLimit: limit, cutoff: nil, gate: &gate)
                if cleaned == .iterationLimit, let budget = faults.cleanupIterationLimit {
                    throw EngineFailure.numerical("the clean-up after bound perturbation exceeded \\(budget) iterations")
                }
                await warnIfLong(cleanUpAfter: "bound", iterations: iterations - first)
                status = cleaned
"""
COST_OLD = """                let cleaned = try await runPrimalCleanup(iterationLimit: iterations + faults.cleanupIterationLimit, gate: &gate)
                if cleaned == .iterationLimit {
                    throw EngineFailure.numerical("the clean-up after cost perturbation exceeded \\(faults.cleanupIterationLimit) iterations")
                }
                status = cleaned
"""
COST_STUB = """                let budget = faults.cleanupIterationLimit ?? 500   // stub: the cap as it was
                let cleaned = try await runPrimalCleanup(iterationLimit: iterations + budget, gate: &gate)
                if cleaned == .iterationLimit {
                    throw EngineFailure.numerical("the clean-up after cost perturbation exceeded \\(budget) iterations")
                }
                status = cleaned
"""
COST_FINAL = """                let first = iterations
                let limit = faults.cleanupIterationLimit.map { first + $0 } ?? cap
                let cleaned = try await runPrimalCleanup(iterationLimit: limit, gate: &gate)
                if cleaned == .iterationLimit, let budget = faults.cleanupIterationLimit {
                    throw EngineFailure.numerical("the clean-up after cost perturbation exceeded \\(budget) iterations")
                }
                await warnIfLong(cleanUpAfter: "cost", iterations: iterations - first)
                status = cleaned
"""

DOC_OLD = """    /// Runs the requested method, with dual phase 1 when the start is not dual feasible, then
    /// removes any perturbation and lets the other method clean up (at most 500 iterations).
"""
THRESHOLD_HEAD = """    /// The iterations of a clean-up past which the run says that it was long (specification
    /// v0.2 §4.6): `longCleanUpIterations`, or a tenth of the rows where that is more.
"""
THRESHOLD_STUB = "    static func longCleanUp(rows: Int) -> Int { 0 }\n"
THRESHOLD_FINAL = "    static func longCleanUp(rows: Int) -> Int { Swift.max(longCleanUpIterations, rows / 10) }\n"
CONSTANT_HEAD = """
    /// The cap a clean-up had before specification v0.2 §4.6 took it off. It protects nothing
    /// now but the reader of a run's warnings: a clean-up past it is reported, not stopped.
"""
CONSTANT_STUB = "    static var longCleanUpIterations: Int { 0 }\n"
CONSTANT_FINAL = "    static var longCleanUpIterations: Int { 500 }\n"
WARN_FINAL = """
    /// Warns when a clean-up took more than `longCleanUp(rows:)` iterations: once for that
    /// clean-up, when it has returned, with the count.
    mutating func warnIfLong(cleanUpAfter kind: String, iterations taken: Int) async {
        let threshold = Self.longCleanUp(rows: m)
        guard taken > threshold else { return }
        await warn(
            "the clean-up after \\(kind) perturbation took \\(taken) iterations, more than the \\(threshold) past which it is reported")
    }
"""
DOC_STUB = "\n" + DOC_OLD
DOC_FINAL = """
    /// Runs the requested method, with dual phase 1 when the start is not dual feasible, then
    /// removes any perturbation and lets the other method clean up. A clean-up has no cap of
    /// its own (specification v0.2 §4.6): it runs to `cap`, the run's iteration limit, and
    /// under the gate, and ending there it ends the run at its iteration limit; only a test's
    /// `faults.cleanupIterationLimit` makes passing a budget a failure.
"""

KIT = Kit(
    pathlib.Path(__file__).resolve().parent,
    tests=[("append", TESTS_FILE, TESTS_END, ("file", "StartPerturbationTests.append.swift"))],
    stub=[
        ("replace", ENGINE, HOOK_OLD, HOOK_NEW),
        ("replace", DRIVER, DOC_OLD, THRESHOLD_HEAD + THRESHOLD_STUB + CONSTANT_HEAD + CONSTANT_STUB + DOC_STUB),
        ("replace", DRIVER, BOUND_OLD, BOUND_STUB),
        ("replace", DRIVER, COST_OLD, COST_STUB),
    ],
    final=[
        ("replace", DRIVER, THRESHOLD_STUB, THRESHOLD_FINAL),
        ("replace", DRIVER, CONSTANT_STUB + DOC_STUB, CONSTANT_FINAL + WARN_FINAL + DOC_FINAL),
        ("replace", DRIVER, BOUND_STUB, BOUND_FINAL),
        ("replace", DRIVER, COST_STUB, COST_FINAL),
    ],
)

if __name__ == "__main__":
    sys.exit(KIT.main(sys.argv))
