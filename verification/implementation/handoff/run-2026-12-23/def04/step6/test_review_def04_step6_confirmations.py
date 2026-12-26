#!/usr/bin/env python3
"""Review of DEF-04.6: what was checked and found right (green).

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


SHORT = {"Simplex(.primal)": "primal", "Simplex(.dual)": "dual", "InteriorPoint()": "ipm", "BranchAndBound()": "bb",
         "BranchAndBound(engine: Simplex(.dual))": "bbdual", "CPSAT()": "cpsat", "CPSAT(lpPropagator: false)": "cpsat-nolp",
         "Automatic()": "auto"}
# min -x - y/4 + 1/8 over 3x + y <= 1.7, continuous: the optimum x = 1.7/3 has no short decimal.
THIRD = """NAME third
ROWS
 N obj
 L c1
COLUMNS
 x obj -1 c1 3
 y obj -0.25 c1 1
RHS
 r c1 1.7 obj -0.125
BOUNDS
 UP b y 0.1
ENDATA
"""


def bits(v):
    return struct.pack(">d", v)


def point(path):
    """(header lines, {name: text}) of a .sol file."""
    with open(path, encoding="utf-8") as f:
        lines = f.read().splitlines()
    return ([l for l in lines if l.startswith("# ")], dict(l.split() for l in lines if not l.startswith("# ")))


class ReviewDEF04Step6ConfirmationTests(Case):
    def test_every_strategy_writes_its_point_under_its_short_name_and_the_checker_accepts_it(self):
        mps = self.write("t.mps", MODEL)
        code, records, _ = self.runner(mps, "--solution-dir", "s", *SHORT)
        self.assertEqual(code, 0)
        self.assertEqual({r["strategy"]: r.get("solution") for r in strategy_records(records)},
                         {long: f"t.{short}.sol" for long, short in SHORT.items()})
        self.assertEqual(sorted(os.listdir(os.path.join(self.tmp, "s"))), sorted(f"t.{s}.sol" for s in SHORT.values()))
        for r in strategy_records(records):
            with self.subTest(r["strategy"]):
                _, answer, _ = self.check(mps, os.path.join(self.tmp, "s", r["solution"]))
                relaxation = r["strategy"].startswith(("Simplex", "Interior"))
                self.assertEqual([x for x in answer["reasons"] if not (relaxation and x == "integrality")], [])
                self.assertEqual((r["defenses"], r["status"], "audit" in r), ([], "optimal", False))

    def test_the_short_names_are_those_of_run_panel(self):
        panel = self.panel()
        self.assertEqual({v: k for k, v in panel.SHORT.items()}, SHORT)

    def test_the_numbers_of_the_file_read_back_to_the_bit(self):
        mps = self.write("third.mps", THIRD)
        _, records, _ = self.runner(mps, "--solution-dir", "s", "Simplex(.dual)", name="third")
        header, values = point(os.path.join(self.tmp, "s", "third.dual.sol"))
        self.assertEqual(header[1], "# status optimal")
        self.assertEqual(bits(float(header[0].split()[2])), bits(strategy_records(records)[0]["objective"]))
        x = float(values["x"])
        self.assertAlmostEqual(x, 1.7 / 3, delta=1e-12)
        self.assertNotEqual(bits(x), bits(float(f"{x:.15g}")), "the model tells 17 digits from 15")
        self.assertEqual(bits(x), bits(float(f"{x:.17g}")))
        self.assertGreaterEqual(len(re.sub(r"[^0-9]", "", values["x"]).lstrip("0")), 16)
        self.assertEqual(self.check(mps, os.path.join(self.tmp, "s", "third.dual.sol"))[0], 0)

    def test_an_answer_without_a_point_leaves_no_file_and_no_solution(self):
        mps = self.write("i.mps", MODEL.replace("r c1 7", "r c1 -1"))
        _, records, _ = self.runner(mps, "--solution-dir", "s", BB)
        record = strategy_records(records)[0]
        self.assertEqual((record["status"], "solution" in record, "solutionError" in record), ("infeasible", False, False))
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "s", "t.bb.sol")))

    def test_without_the_option_no_point_is_written(self):
        _, records, _ = self.runner(self.write("t.mps", MODEL), BB)
        self.assertNotIn("solution", strategy_records(records)[0])
        self.assertEqual(os.listdir(self.tmp), ["t.mps"])

    def test_a_point_that_cannot_be_written_is_said_and_the_answer_kept(self):
        mps = self.write("t.mps", MODEL)
        code, records, _ = self.runner(mps, "--solution-dir", mps, BB)
        record = strategy_records(records)[0]
        self.assertEqual((code, record["objective"], "solution" in record), (0, 22, False))
        self.assertIn("could not be written", record["solutionError"])

    def test_a_point_the_runner_wrote_is_its_reference_with_the_models_objective(self):
        mps = self.write("t.mps", MODEL)
        self.runner(mps, "--solution-dir", "s", BB)
        for name, text in (("lf.sol", None), ("crlf.sol", "x 2\r\n\r\ny 3\r\n"), ("other-order.sol", "# a word\ny 3\nx 2")):
            with self.subTest(name):
                sol = os.path.join(self.tmp, "s", "t.bb.sol") if text is None else self.write(name, text)
                code, records, err = self.runner(mps, "--reference", sol, BB)
                self.assertEqual((code, records[0].get("referenceObjective")), (0, 22), err)  # max, constant 10
                self.assertEqual(strategy_records(records)[0]["objective"], 22)

    def test_a_reference_that_does_not_name_the_models_columns_once_each_stops_the_runner(self):
        mps = self.write("t.mps", MODEL)
        for text, word in (("x 2\n", "not given"), ("x 2\ny 3\nz 1\n", "z is no column"), ("x 2\nx 2\ny 3\n", "twice"),
                           ("x nan\ny 3\n", "finite"), ("x inf\ny 3\n", "finite"), ("x 1e999\ny 3\n", "finite"),
                           ("x 2 3\ny 3\n", "finite"), ("x 2\ny", "finite"), ("", "not given")):
            with self.subTest(text):
                code, records, err = self.runner(mps, "--reference", self.write("r.sol", text), BB)
                self.assertEqual((code, records), (2, []))
                self.assertIn(word, err)
        code, _, err = self.runner(mps, "--reference", "no-such-file", BB)
        self.assertEqual(code, 2)
        self.assertIn("cannot be read", err)

    def test_the_audit_names_of_the_specification_are_taken_and_no_other(self):
        mps = self.write("t.mps", MODEL)
        for value in ("all", "presolve", "cuts", "hotStart", "prunes", "presolve,cuts,hotStart,prunes"):
            with self.subTest(value):
                code, records, _ = self.runner(mps, BB, audit=value)
                self.assertEqual((code, strategy_records(records)[0].get("audit")), (0, value))
        for value in ("", "presolve,,cuts", " cuts", "off", "hotstart", "ALL"):
            with self.subTest(value):
                code, records, err = self.runner(mps, BB, audit=value)
                self.assertEqual((code, records), (2, []))
                self.assertIn("ZTRONLP_AUDIT", err)

    def test_an_option_without_a_value_at_the_end_stops_the_runner(self):
        mps = self.write("t.mps", MODEL)
        for name in ("--reference", "--solution-dir"):
            self.assertEqual(self.runner(mps, BB, name)[0], 2)

    def test_a_panel_run_leaves_the_points_its_records_name(self):
        panel = self.panel(models=(("t", MODEL), ("third", THIRD)))
        code, records, _ = self.run_panel(panel, names=("t", "third"), strategies=(("dual", "Simplex(.dual)", 5.0), ("bb", BB, 5.0)))
        self.assertEqual(code, 0)
        named = sorted(r["solution"] for r in strategy_records(records))
        self.assertEqual(named, ["t.bb.sol", "t.dual.sol", "third.bb.sol", "third.dual.sol"])
        self.assertEqual(sorted(os.listdir(os.path.join(panel.PANEL_DIR, "a.points"))), named)
        self.assertFalse(os.path.exists(os.path.join(panel.PANEL_DIR, "a.points.partial")))
        self.assertTrue(all(r["defenses"] == [] for r in strategy_records(records)))

    def test_a_rerun_of_a_label_leaves_no_point_of_the_earlier_run(self):
        panel = self.panel()
        self.run_panel(panel, strategies=(("bb", BB, 5.0),))
        self.run_panel(panel, strategies=(("dual", "Simplex(.dual)", 5.0),))
        self.assertEqual(os.listdir(panel.points_dir("a")), ["t.dual.sol"])

    def test_the_points_of_a_stopped_run_do_not_come_into_the_next_one(self):
        panel = self.panel()
        os.makedirs(panel.points_dir("a") + ".partial")
        self.write(os.path.join("panel", "a.points.partial", "t.cpsat.sol"), "# objective 1\n")
        self.run_panel(panel)
        self.assertEqual(os.listdir(panel.points_dir("a")), ["t.bb.sol"])

    def test_a_run_that_does_not_end_by_itself_leaves_the_earlier_points_and_records(self):
        panel = self.panel()
        self.run_panel(panel)
        with open(os.path.join(panel.points_dir("a"), "t.bb.sol")) as f:
            before = f.read()
        records = self.records(panel, "a")
        good = panel.run_instance

        def broken(name, *rest):
            good(name, *rest)
            raise RuntimeError("a fault of the test")

        panel.run_instance = broken
        with self.assertRaises(RuntimeError):
            self.run_panel(panel, strategies=(("dual", "Simplex(.dual)", 5.0),))
        self.assertEqual(self.records(panel, "a"), records)
        self.assertEqual(os.listdir(panel.points_dir("a")), ["t.bb.sol"])
        with open(os.path.join(panel.points_dir("a"), "t.bb.sol")) as f:
            self.assertEqual(f.read(), before)
        self.assertEqual(os.listdir(panel.points_dir("a") + ".partial"), ["t.dual.sol"])

    def test_the_panel_passes_the_audit_on_and_an_unknown_name_is_an_error_record(self):
        old = os.environ.get("ZTRONLP_AUDIT")
        self.addCleanup(lambda: os.environ.pop("ZTRONLP_AUDIT", None) if old is None else os.environ.update(ZTRONLP_AUDIT=old))
        panel = self.panel()
        os.environ["ZTRONLP_AUDIT"] = "presolve,cuts"
        self.assertEqual(strategy_records(self.run_panel(panel)[1])[0]["audit"], "presolve,cuts")
        os.environ["ZTRONLP_AUDIT"] = "everything"
        record = strategy_records(self.run_panel(panel)[1])[0]
        self.assertEqual(record["error"], "runner ended with code 2")
        self.assertIn('unknown name "everything"', record["stderr"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
