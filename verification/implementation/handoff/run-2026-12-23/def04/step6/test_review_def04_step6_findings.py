#!/usr/bin/env python3
"""Review of DEF-04.6: the findings, one bare failing test each, named by what should hold.

    python3 -I <this file>       (DEF04_SCRIPTS: the scripts folder; `-m unittest <file>` cannot import
    it under -I, `-m unittest discover -s <its folder> -p <its name>` can)
"""
import argparse
import contextlib
import gzip
import importlib.util
import io
import json
import os
import re
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
import unittest
import zipfile

sys.dont_write_bytecode = True
SCRIPTS = os.environ.get("DEF04_SCRIPTS") or os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "pkg", "Scripts", "miplib")
RUNNER = os.path.join(SCRIPTS, ".build", "release", "Runner")
CHECKER = os.path.join(SCRIPTS, "check_solution.py")
BB = "BranchAndBound()"

# max 3x + 2y + 10, 2x + y <= 7, 0 <= x <= 5, 0 <= y <= 4, integer: 22 at (2, 3) (or 21 at (1, 4)).
MODEL = """NAME t
OBJSENSE
    MAX
ROWS
 N obj
 L c1
COLUMNS
 M 'MARKER' 'INTORG'
 x obj 3 c1 2
 y obj 2 c1 1
 M 'MARKER' 'INTEND'
RHS
 r c1 7 obj -10
BOUNDS
 UP b x 5
 UP b y 4
ENDATA
"""


class Case(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="def04-6-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def write(self, name, text):
        path = os.path.join(self.tmp, name)
        with open(path, "wb") as f:
            f.write(text if isinstance(text, bytes) else text.encode("utf-8"))
        return path

    def runner(self, mps, *rest, name="t", audit=None, limit="5"):
        """(exit code, records, stderr) of the runner."""
        env = {k: v for k, v in os.environ.items() if not k.startswith("ZTRONLP_")}
        if audit is not None:
            env["ZTRONLP_AUDIT"] = audit
        p = subprocess.run([RUNNER, mps, name, "1", limit, "512", *rest], capture_output=True, text=True,
                           env=env, cwd=self.tmp, timeout=50)
        return p.returncode, [json.loads(line) for line in p.stdout.splitlines() if line.startswith("{")], p.stderr

    def check(self, mps, sol):
        """(exit code, the checker's JSON or None, stderr)."""
        p = subprocess.run([sys.executable, "-I", CHECKER, mps, sol], capture_output=True, text=True, timeout=50)
        return p.returncode, json.loads(p.stdout) if p.stdout else None, p.stderr

    def panel(self, runner=None, models=(("t", MODEL),)):
        """run-panel.py on a collection and a panel folder of this test's own."""
        spec = importlib.util.spec_from_file_location("run_panel_review6", os.path.join(SCRIPTS, "run-panel.py"))
        panel = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(panel)
        panel.PANEL_DIR = os.path.join(self.tmp, "panel")
        panel.STORE = os.path.join(self.tmp, "solutions")
        panel.RUNNER = runner or RUNNER
        self.zip = os.path.join(self.tmp, "collection.zip")
        with zipfile.ZipFile(self.zip, "w") as z:
            for name, text in models:
                z.writestr(f"collection/{name}.mps.gz", gzip.compress(text.encode()))
        return panel

    def run_panel(self, panel, label="a", names=("t",), strategies=(("bb", BB, 5.0),)):
        """(exit code, records of the final file, stderr) of one panel run in this process."""
        args = argparse.Namespace(label=label, tolerance_scale=None, collection=self.zip, parallel=1)
        before = {s: signal.getsignal(s) for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)}
        out, err = io.StringIO(), io.StringIO()
        try:
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                code = panel.run(args, [(n, "guard", list(strategies)) for n in names])
        finally:
            for s, handler in before.items():
                signal.signal(s, handler)
        return code, self.records(panel, label), err.getvalue()

    def records(self, panel, label):
        with open(os.path.join(panel.PANEL_DIR, label + ".jsonl"), encoding="utf-8") as f:
            return [json.loads(line) for line in f]

    def standin(self, body):
        """A stand-in runner: `body` sees `args` (sys.argv without the options), `points` and `emit`."""
        return self.make_executable("Runner", f"#!{sys.executable} -I\n" + """import json, os, sys
argv = sys.argv[1:]
points = None
if "--solution-dir" in argv:
    k = argv.index("--solution-dir"); points = argv[k + 1]; del argv[k:k + 2]
def emit(**f): print(json.dumps(f), flush=True)
name, strategy = argv[1], argv[-1]
emit(instance=name, phase="read", rows=1, columns=2, integers=2, sense="max")
""" + body)

    def make_executable(self, name, text):
        path = self.write(name, text)
        os.chmod(path, 0o755)
        return path


def strategy_records(records):
    return [r for r in records if "strategy" in r]


class ReviewDEF04Step6FindingTests(Case):
    def test_medium_a_reference_that_is_not_feasible_is_refused_or_its_violation_recorded(self):
        # SolveContext.referenceSolution is "a feasible point of the problem as given". (5, 4) has
        # 2x + y = 14 over the side 7; its objective 33 is better than the optimum 22.
        mps, sol = self.write("t.mps", MODEL), self.write("r.sol", "x 5\ny 4\n")
        self.assertEqual(self.check(mps, sol)[1]["reasons"], ["row"])
        code, records, err = self.runner(mps, "--reference", sol, BB)
        said = any(re.search("(?i)reference.*(violation|feasible)", key) for r in records for key in r)
        self.assertTrue(code == 2 or said or "feasible" in err,
                        f"exit {code}, referenceObjective {records[0].get('referenceObjective')}, and not one word")

    def test_medium_a_reference_whose_objective_overflows_ends_with_exit_2_and_a_line(self):
        mps, sol = self.write("t.mps", MODEL), self.write("r.sol", "x 1e308\ny 1e308\n")
        code, _, err = self.runner(mps, "--reference", sol, BB)
        self.assertIn(code, (0, 2), "the runner aborts: " + err[:120])

    def test_medium_the_new_records_of_a_label_never_stand_beside_the_points_of_the_earlier_run(self):
        # The earlier run's folder cannot be emptied (here: it is write-protected). The new records
        # take their final name first; then the folder of the new points cannot.
        body = """v = open(os.path.join(os.path.dirname(sys.argv[0]), "value")).read()
open(os.path.join(points, name + ".bb.sol"), "w").write("# objective " + v + "\\n")
emit(instance=name, strategy=strategy, status="optimal", objective=float(v), solution=name + ".bb.sol",
     violationBounds=0, violationRows=0, integrality=0, defenses=[], wall=0.1)
"""
        panel = self.panel(self.standin(body))
        self.write("value", "21")
        self.run_panel(panel)
        folder = panel.points_dir("a")
        os.chmod(folder, 0o500)
        self.addCleanup(lambda: os.path.isdir(folder) and os.chmod(folder, 0o700))
        self.write("value", "22")
        code, records, err = self.run_panel(panel)
        record = strategy_records(records)[0]
        path = os.path.join(folder, record["solution"])
        if os.path.exists(path):
            with open(path) as f:
                self.assertEqual(f.read(), f"# objective {record['objective']:g}\n",
                                 f"the record's point is the earlier run's; exit {code}; stderr: {err[-200:]}")

    def test_medium_every_strategy_record_carries_defenses_and_the_audit_that_was_asked(self):
        # main.swift: "Every strategy record carries `defenses`", "The strategies' records carry the
        # value as it was given, as `audit`"; run-panel.py says both too. A record with `error` does not.
        mps = self.write("c.mps", MODEL.replace("'INTORG'", "'INTEND'"))  # continuous: CP-SAT refuses it
        _, records, _ = self.runner(mps, "CPSAT()", "NoSuchStrategy()", audit="all")
        for r in strategy_records(records):
            with self.subTest(r["strategy"]):
                self.assertEqual((r.get("defenses"), r.get("audit")), ([], "all"), r)

    def test_low_no_absolute_path_of_this_machine_is_in_a_record_whose_point_could_not_be_written(self):
        # run-panel.py scrubs `error` and `stderr` only; the runner's new field is `solutionError`.
        # The stand-in takes the write permission of the folder away and starts the real runner.
        wrapper = self.make_executable("Runner", f"""#!{sys.executable} -I
import os, sys
os.chmod(sys.argv[sys.argv.index("--solution-dir") + 1], 0o500)
os.execv({RUNNER!r}, [{RUNNER!r}] + sys.argv[1:])
""")
        panel = self.panel(wrapper)
        panel.ROOT = self.tmp
        _, records, _ = self.run_panel(panel)
        os.chmod(panel.points_dir("a"), 0o700)
        record = strategy_records(records)[0]
        self.assertIn("solutionError", record)
        self.assertNotIn(self.tmp, json.dumps(record))

    def test_low_an_option_given_twice_is_refused_and_not_run_as_strategies(self):
        mps, sol = self.write("t.mps", MODEL), self.write("r.sol", "x 2\ny 3\n")
        code, records, _ = self.runner(mps, "--reference", sol, "--reference", sol, BB)
        self.assertEqual((code, [r["strategy"] for r in strategy_records(records) if "error" in r]), (2, []))

    def test_low_an_option_without_its_value_does_not_take_the_next_option_for_it(self):
        mps, sol = self.write("t.mps", MODEL), self.write("r.sol", "x 2\ny 3\n")
        code, _, _ = self.runner(mps, "--solution-dir", "--reference", sol, BB)
        self.assertEqual((code, os.path.exists(os.path.join(self.tmp, "--reference"))), (2, False))

    def test_low_a_point_the_checker_accepts_is_read_as_a_reference(self):
        # "a point in that format": check_solution.py and the package's MPS reader both take 1D0.
        mps, sol = self.write("t.mps", MODEL), self.write("r.sol", "x 1D0\ny 4\n")
        self.assertEqual(self.check(mps, sol)[0], 0)
        code, _, err = self.runner(mps, "--reference", sol, BB)
        self.assertEqual(code, 0, err)

    def test_low_the_point_of_a_model_with_a_latin1_name_is_accepted(self):
        # The package reads a file that is not UTF-8 as Latin-1 and the runner writes the name in
        # UTF-8; the checker keeps the model's byte. No such file among the 948 smallest of MIPLIB 2017.
        mps = self.write("l.mps", MODEL.replace(" y ", " \u00e9 ").encode("latin-1"))
        _, records, _ = self.runner(mps, "--solution-dir", "s", BB)
        self.assertEqual(strategy_records(records)[0]["status"], "optimal")
        code, answer, _ = self.check(mps, os.path.join(self.tmp, "s", "t.bb.sol"))
        self.assertEqual((code, answer and answer["reasons"]), (0, []))

    def test_low_the_point_of_a_model_with_a_column_named_by_a_number_sign_is_accepted(self):
        # The line `# 3` of the column `#` is a comment to both readers. No such name in those 948 files.
        mps = self.write("h.mps", MODEL.replace(" y ", " # "))
        _, records, _ = self.runner(mps, "--solution-dir", "s", BB)
        self.assertEqual(strategy_records(records)[0]["status"], "optimal")
        code, answer, _ = self.check(mps, os.path.join(self.tmp, "s", "t.bb.sol"))
        self.assertEqual((code, answer and answer["reasons"]), (0, []))


if __name__ == "__main__":
    unittest.main(verbosity=2)
