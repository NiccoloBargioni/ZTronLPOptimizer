"""Findings of the review of step 7 of DEF-04 (row DEF-04.7: verdict.py, the checker in the records,
--recheck, sweep.py). Each test is red while its finding stands. Run: python3 -I <this file> -v, or
python3 -I -m unittest discover -s <its folder> -p <its name> (with -I, `-m unittest <file>`
does not find a file: the current folder is not on the path). DEF04_SCRIPTS names the folder
of the scripts under test."""
import gzip, importlib.util, json, os, shutil, signal, subprocess, sys, tempfile, time, unittest, zipfile

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.environ.get("DEF04_SCRIPTS") or os.path.join(os.path.dirname(HERE), "pkg", "Scripts", "miplib")

# min 3x + 2y, x + y >= 2, x and y integer in [0, 4]: the optimum is 4 at (0, 2); (2, 0) is worth 6.
MODEL = """NAME TINY
ROWS
 N cost
 G r1
COLUMNS
 M1 'MARKER' 'INTORG'
 x cost 3 r1 1
 y cost 2 r1 1
 M2 'MARKER' 'INTEND'
RHS
 rhs r1 2
BOUNDS
 UP b x 4
 UP b y 4
ENDATA
"""
# The same with a section the checker does not read.
MODEL_NOT_READ = MODEL.replace("ENDATA", "INDICATORS\nENDATA")

# A stand-in for the release runner: it answers (0, 2) with 4 for every strategy, and writes the
# point where the command line has --solution-dir, as Sources/Runner/main.swift does.
RUNNER = """#!PYTHON -I
import json, os, sys
a = sys.argv[1:]
points = None
if "--solution-dir" in a:
    k = a.index("--solution-dir"); points = a[k + 1]; del a[k:k + 2]
short = {"Simplex(.dual)": "dual", "BranchAndBound(engine: Simplex(.dual))": "bbdual"}
name = a[1]
print(json.dumps({"instance": name, "phase": "read", "rows": 1, "columns": 2, "integers": 2, "sense": "min"}), flush=True)
for s in a[5:]:
    r = {"instance": name, "strategy": s, "status": "optimal", "wall": 0.0, "seconds": 0.0, "objective": 4,
         "violationBounds": 0, "violationRows": 0, "integrality": 0, "stamp": os.environ.get("STAMP", "")}
    if points:
        r["solution"] = f"{name}.{short.get(s, s)}.sol"
        with open(os.path.join(points, r["solution"]), "w") as f:
            f.write("# objective 4\\n# status optimal\\nx 0\\ny 2\\n")
    print(json.dumps(r), flush=True)
"""
# In place of check_solution.py: the same answer, SECONDS later.
SLOW = """import runpy, sys, time
time.sleep(SECONDS)
sys.argv[0] = REAL
runpy.run_path(REAL, run_name="__main__")
"""
DUAL, BBDUAL = "Simplex(.dual)", "BranchAndBound(engine: Simplex(.dual))"


def module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


class Tree(unittest.TestCase):
    """A copy of the scripts in a folder of its own, with a corpus of tiny models and the
    stand-in runner: nothing outside the folder is read or written."""

    def setUp(self):
        self.root = os.path.realpath(tempfile.mkdtemp(prefix="def04s7-"))
        self.addCleanup(shutil.rmtree, self.root, True)
        self.scripts = os.path.join(self.root, "Scripts", "miplib")
        os.makedirs(os.path.join(self.scripts, ".build", "release"))
        for f in os.listdir(SCRIPTS):
            if f.endswith((".py", ".txt")):
                shutil.copy(os.path.join(SCRIPTS, f), self.scripts)
        runner = os.path.join(self.scripts, ".build", "release", "Runner")
        with open(runner, "w") as f:
            f.write(RUNNER.replace("PYTHON", sys.executable))
        os.chmod(runner, 0o755)
        self.corpus = os.path.join(self.root, ".corpora", "miplib2017")
        self.panel = os.path.join(self.corpus, "panel")
        os.makedirs(self.panel)
        self.models({"gt2": MODEL, "22433": MODEL})
        with open(os.path.join(self.corpus, "miplib2017-v37.solu"), "w") as f:
            f.write("=opt= gt2 4\n=opt= 22433 4\n")
        with open(os.path.join(self.corpus, "collection-v1.test"), "w") as f:
            f.write("gt2.mps.gz\n22433.mps.gz\n")
        self.tmp = os.path.join(self.root, "tmp")
        os.makedirs(self.tmp)

    def models(self, texts):
        with zipfile.ZipFile(os.path.join(self.corpus, "collection.zip"), "w") as z:
            for name, text in texts.items():
                z.writestr(name + ".mps.gz", gzip.compress(text.encode()))

    def command(self, script, *args):
        return [sys.executable, "-I", os.path.join(self.scripts, script), *args]

    def environment(self, **more):
        env = {k: v for k, v in os.environ.items() if not k.startswith("ZTRONLP_")}
        return {**env, "TMPDIR": self.tmp, **more}

    def call(self, script, *args, **env):
        return subprocess.run(self.command(script, *args), capture_output=True, text=True, timeout=50,
                              env=self.environment(**env))

    def run_panel(self, *names, strategies=("bbdual",), label="t", **env):
        done = self.call("run-panel.py", "quick", "--only", *(names or ("gt2",)), "--strategy", *strategies,
                         "--limit", "1", "--label", label, **env)
        self.assertEqual(done.returncode, 0, done.stderr)
        return done.stdout

    def recheck(self, *more, label="t"):
        return self.call("run-panel.py", "--recheck", "--label", label, *more)

    def point(self, name="gt2", short="bbdual", label="t"):
        return os.path.join(self.panel, label + ".points", f"{name}.{short}.sol")

    def write_point(self, text, **which):
        with open(self.point(**which), "w") as f:
            f.write(text)

    def records(self, label="t", path=None):
        with open(path or os.path.join(self.panel, label + ".jsonl")) as f:
            return [r for r in map(json.loads, f) if "strategy" in r]

    def cell(self, name="gt2", label="t"):
        """The last cell of the instance's row in the summary."""
        out = self.call("run-panel.py", "--summary-only", "--label", label).stdout
        return next(l for l in out.splitlines() if l.startswith(f"| `{name}` |")).split("|")[-2].strip()

    def slow_checker(self, seconds):
        path = os.path.join(self.scripts, "check_solution.py")
        real = os.path.join(self.scripts, "real_check_solution.py")
        os.rename(path, real)
        with open(path, "w") as f:
            f.write(SLOW.replace("SECONDS", str(seconds)).replace("REAL", repr(real)))

    def wait_for(self, what, seconds=20):
        end = time.time() + seconds
        while time.time() < end:
            if what():
                return
            time.sleep(0.05)
        self.fail("the premise did not come about in time")


class ReviewDEF04Step7FindingTests(Tree):

    # 1 (critical)
    def test_a_point_edited_to_a_value_that_is_no_number_is_not_a_tick(self):
        self.run_panel()
        self.assertIn("✓", self.cell())
        self.write_point("# objective 4\n# status optimal\nx nan\ny 2\n")
        self.recheck()
        self.assertNotIn("✓", self.cell())

    def test_a_point_file_cut_in_the_middle_of_a_line_is_not_a_tick(self):
        self.run_panel()
        self.write_point("# objective 4\n# status optimal\nx 0\ny")
        self.recheck()
        self.assertNotIn("✓", self.cell())

    def test_a_refused_point_whose_file_is_then_lost_does_not_become_a_tick(self):
        self.run_panel()
        self.write_point("# objective 4\n# status optimal\nx 0\ny 1\n")
        self.recheck()
        self.assertIn("✗", self.cell(), "premise: the edited point is refused")
        os.remove(self.point())
        self.recheck()
        self.assertNotIn("✓", self.cell())

    # 2 (critical)
    def test_a_point_worth_another_objective_than_the_records_is_not_a_tick(self):
        self.run_panel()
        self.write_point("# objective 6\n# status optimal\nx 2\ny 0\n")  # a point of the model, worth 6; the record says 4
        self.recheck()
        self.assertEqual(self.records()[0]["checker"]["objective"], 6, "premise")
        self.assertNotIn("✓", self.cell())

    def test_a_point_without_its_objective_line_is_judged_against_the_records_objective(self):
        self.run_panel()
        self.write_point("# status optimal\nx 2\ny 0\n")
        self.recheck()
        self.assertNotIn("✓", self.cell())

    # 3 (high)
    def test_a_point_claimed_on_a_model_the_reference_proves_infeasible_is_a_contradiction(self):
        with open(os.path.join(self.corpus, "miplib2017-v37.solu"), "w") as f:
            f.write("=inf= gt2\n")  # no value, as every =inf= line of the real file
        self.run_panel()
        self.assertIn("✗", self.cell())

    # 4 (medium)
    def test_the_summary_says_which_tick_the_checker_did_not_give(self):
        self.models({"gt2": MODEL, "22433": MODEL_NOT_READ})
        self.run_panel("gt2", "22433")
        by = {r["instance"]: r["checker"] for r in self.records()}
        self.assertTrue(by["gt2"].get("accepted"), "premise")
        self.assertIn("error", by["22433"], "premise")
        without_seconds = lambda cell: cell.rsplit(" ", 1)[0]
        self.assertNotEqual(without_seconds(self.cell("gt2")), without_seconds(self.cell("22433")))

    # 5 (medium)
    def test_every_record_of_the_sweep_that_returned_a_point_has_the_checkers_answer(self):
        done = self.call("sweep.py", "--only", "gt2", "--limit", "1", "--parallel", "1", "--budget", "64")
        self.assertEqual(done.returncode, 0, done.stderr)
        records = self.records(path=os.path.join(self.corpus, "sweep2", "results.jsonl"))
        with_point = [r for r in records if "violationRows" in r]
        self.assertEqual(len(with_point), 8, "premise")
        self.assertEqual([r["strategy"] for r in with_point if "checker" not in r], [])

    # 6 (medium)
    def test_a_stopped_run_does_not_wait_for_the_checker(self):
        self.slow_checker(12)
        proc = subprocess.Popen(self.command("run-panel.py", "quick", "--only", "gt2", "--strategy", "bbdual",
                                             "--limit", "1", "--label", "t"),
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=self.environment())
        try:
            self.wait_for(lambda: os.path.exists(os.path.join(self.panel, "t.points.partial", "gt2.bbdual.sol")))
            time.sleep(1)
            sent = time.time()
            proc.send_signal(signal.SIGTERM)
            proc.wait(40)
            self.assertLess(time.time() - sent, 7)  # the script's own bound: 5 s of `drain.join`, and a little
        finally:
            if proc.poll() is None:
                proc.kill()
                proc.wait()

    # 7 (medium)
    def test_a_recheck_does_not_put_old_records_over_those_of_a_run_that_ended_meanwhile(self):
        self.run_panel("gt2", "22433", STAMP="old")
        self.slow_checker(3)
        recheck = subprocess.Popen(self.command("run-panel.py", "--recheck", "--label", "t"),
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=self.environment())
        try:
            self.wait_for(lambda: any(f.startswith(".recheck-") for f in os.listdir(self.panel)))
            run = self.call("run-panel.py", "quick", "--only", "gt2", "--strategy", "bbdual", "--limit", "1",
                            "--label", "t", STAMP="new")
            self.assertIsNone(recheck.poll(), "premise: the run ends before the recheck")
            recheck.wait(40)
        finally:
            if recheck.poll() is None:
                recheck.kill()
                recheck.wait()
        if run.returncode == 0:  # a run that is refused while a recheck runs is as good
            self.assertEqual([r["stamp"] for r in self.records()], ["new"])

    # 8 (medium)
    def test_no_absolute_path_of_this_machine_is_in_a_record(self):
        self.models({"gt2": MODEL_NOT_READ})
        self.run_panel()
        self.assertIn("error", self.records()[0]["checker"], "premise")
        self.assertNotIn(self.root, json.dumps(self.records()))

    # 9 (low)
    def test_a_recheck_goes_on_after_an_instance_that_cannot_be_extracted(self):
        self.run_panel("22433", "gt2")
        self.write_point("# objective 4\n# status optimal\nx 0\ny 1\n")
        self.models({"gt2": MODEL})  # 22433 is gone from the collection
        self.recheck()
        self.assertIn("✗", self.cell("gt2"))

    # 10 (low)
    def test_a_dry_run_of_the_recheck_changes_no_record(self):
        self.run_panel()
        path = os.path.join(self.panel, "t.jsonl")
        with open(path, "rb") as f:
            before = f.read()
        self.write_point("# objective 4\n# status optimal\nx 0\ny 1\n")
        self.recheck("--dry-run")
        with open(path, "rb") as f:
            self.assertEqual(f.read(), before)

    # 11 (low)
    def test_a_stopped_recheck_leaves_no_model_behind(self):
        self.run_panel()
        self.slow_checker(5)
        proc = subprocess.Popen(self.command("run-panel.py", "--recheck", "--label", "t"),
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=self.environment())
        self.wait_for(lambda: any(files for d, _, files in os.walk(self.panel) if ".recheck-" in d))
        time.sleep(0.5)
        proc.send_signal(signal.SIGTERM)
        proc.wait(40)
        self.assertEqual([f for f in os.listdir(self.panel) if f.startswith(".recheck-")], [])

    # 12 (low)
    def test_an_answer_that_does_not_accept_the_point_is_not_a_tick_without_a_reason_either(self):
        v = module("verdict", os.path.join(self.scripts, "verdict.py"))
        record = {"status": "optimal", "objective": 4, "violationBounds": 0, "violationRows": 0, "integrality": 0}
        _, category = v.verdict(record, v.Reference("opt", 4.0, "min", 2, False), {"accepted": False, "reasons": []})
        self.assertEqual(category, "wrong")


if __name__ == "__main__":
    unittest.main()
