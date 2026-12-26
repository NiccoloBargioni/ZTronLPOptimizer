"""Confirmations of the review of step 7 of DEF-04 (row DEF-04.7: verdict.py, the checker in the records,
--recheck, sweep.py). Each test is green. Run: python3 -I <this file> -v, or
python3 -I -m unittest discover -s <its folder> -p <its name> (with -I, `-m unittest <file>`
does not find a file: the current folder is not on the path). DEF04_SCRIPTS names the folder
of the scripts under test."""
import argparse, gzip, importlib.util, json, os, shutil, signal, subprocess, sys, tempfile, time, unittest, zipfile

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


class ReviewDEF04Step7ConfirmationTests(Tree):

    def test_every_record_with_a_point_has_a_checker_field_and_the_optimum_is_a_tick(self):
        out = self.run_panel("gt2", "22433", strategies=("dual", "bbdual"))
        records = self.records()
        self.assertEqual(len(records), 4)
        for r in records:
            self.assertIs(r["checker"]["accepted"], True)
            self.assertEqual(r["checker"]["objective"], 4)
        self.assertIn("4 ✓", self.cell("gt2"))
        self.assertIn("4 ✓", self.cell("22433"))
        self.assertIn("| guard | solved 0, bound 2, point 0, nothing 0, ✗ 0 | solved 2, bound 0, point 0, nothing 0, ✗ 0 |", out)

    def test_a_value_moved_by_one_turns_the_verdict_and_back(self):
        self.run_panel()
        good = "# objective 4\n# status optimal\nx 0\ny 2\n"
        for x, y in ((1, 2), (-1, 2), (0, 3), (0, 1)):
            self.write_point(f"# objective 4\n# status optimal\nx {x}\ny {y}\n")
            self.assertEqual(self.recheck().returncode, 0)
            self.assertIn("✗ point", self.cell(), (x, y))
        self.write_point(good)
        self.recheck()
        self.assertIn("4 ✓", self.cell())

    def test_a_point_that_is_empty_shortened_or_of_another_model_is_refused(self):
        self.run_panel()
        for text in ("", "# objective 4\n# status optimal\nx 0\n", "# objective 4\nx1 0\ny1 2\n",
                     "# objective 4\nx 0\ny 2\nz 0\n", "# objective 4.1\nx 0\ny 2\n", "# objective 4\nx 0.5\ny 1.25\n"):
            self.write_point(text)
            self.recheck()
            self.assertIn("✗ point", self.cell(), repr(text))

    def test_compare_takes_the_verdict_of_the_stored_answer(self):
        self.run_panel(label="a")
        self.run_panel(label="b")
        self.assertEqual(self.call("compare.py", "a", "b").returncode, 0)
        self.write_point("# objective 4\n# status optimal\nx 0\ny 1\n", label="b")
        self.recheck(label="b")
        done = self.call("compare.py", "a", "b")
        self.assertEqual(done.returncode, 1)
        self.assertIn("gt2 bbdual: ✗ in B (4 ✗ point", done.stdout)

    def test_a_recheck_keeps_every_other_line_as_it_was(self):
        self.run_panel("gt2", "22433")
        path = os.path.join(self.panel, "t.jsonl")
        with open(path, "a") as f:
            f.write('{"cut off\n')
        with open(path) as f:
            before = f.read().splitlines()
        self.write_point("# objective 4\n# status optimal\nx 0\ny 1\n")
        self.recheck()
        with open(path) as f:
            after = f.read().splitlines()
        changed = [json.loads(b) for a, b in zip(before, after) if a != b]
        self.assertEqual(len(before), len(after))
        self.assertEqual([r["instance"] for r in changed], ["gt2"])
        self.assertEqual(sorted(os.listdir(self.panel)), [".lock", "t.jsonl", "t.points"])

    def test_a_recheck_of_a_label_that_does_not_exist_is_one_line_and_exit_2(self):
        done = self.recheck(label="none")
        self.assertEqual((done.returncode, done.stderr.count("\n")), (2, 1))

    def test_a_checker_that_crashes_hangs_or_prints_nothing_is_an_error_and_not_an_answer(self):
        v = module("verdict", os.path.join(self.scripts, "verdict.py"))
        path = os.path.join(self.scripts, "check_solution.py")
        for text, timeout, says in (("raise SystemError('boom')", 20, "boom"), ("print('[1]')", 20, "no answer"), ("print('{}')", 20, "no answer"),
                                    ("import time; time.sleep(9)", 1, "did not end within 1 s"),
                                    ("print('{\"accepted\": tr')", 20, "no answer")):
            with open(path, "w") as f:
                f.write(text)
            answer = v.check("m", "p", timeout=timeout)
            self.assertNotIn("accepted", answer)
            self.assertIn(says, answer["error"])

    def test_the_rules_of_ben_01_6(self):
        v = module("verdict", os.path.join(self.scripts, "verdict.py"))
        good = {"accepted": True, "reasons": []}
        def refused(*reasons):
            return {"accepted": False, "reasons": list(reasons)}
        def record(status, objective=None, **more):
            r = {"status": status, "violationBounds": 0, "violationRows": 0, "integrality": 0, **more}
            return r if objective is None else {**r, "objective": objective}
        cases = [  # record, (kind, value, sense, integers, LP engine), checker, category
            (record("optimal", 1000.09), ("opt", 1000.0, "min", 1, False), good, "ok"),
            (record("optimal", 1000.11), ("opt", 1000.0, "min", 1, False), good, "wrong"),
            (record("feasible(x)", 999.0), ("opt", 1000.0, "min", 1, False), good, "wrong"),
            (record("feasible(x)", 1001.0), ("opt", 1000.0, "min", 1, False), good, "stopped"),
            (record("feasible(x)", 1001.0), ("opt", 1000.0, "max", 1, False), good, "wrong"),
            (record("optimal", 999.0), ("best", 1000.0, "min", 1, False), good, "claim"),
            (record("optimal", 1000.0), ("best", 1000.0, "min", 1, False), good, "ok"),
            (record("optimal", 5.0), ("unkn", None, "min", 1, False), good, "unchecked"),
            ({"status": "infeasible"}, ("inf", None, "min", 1, False), None, "ok"),
            ({"status": "infeasible"}, ("opt", 1.0, "min", 1, False), None, "wrong"),
            ({"status": "unbounded"}, ("unbd", None, "min", 1, False), None, "ok"),
            ({"status": "noSolution(x)"}, ("opt", 1.0, "min", 1, False), None, "noanswer"),
            ({"error": "killed"}, ("opt", 1.0, "min", 1, False), None, "noanswer"),
            (None, ("opt", 1.0, "min", 1, False), None, "missing"),
            # an LP engine on an integer model: a relaxation
            (record("optimal", 900.0), ("opt", 1000.0, "min", 1, True), refused("integrality"), "ok"),
            (record("optimal", 1001.0), ("opt", 1000.0, "min", 1, True), refused("integrality"), "wrong"),
            (record("optimal", 900.0), ("opt", 1000.0, "min", 1, True), refused("row", "integrality"), "wrong"),
            # the checker's answer stands before the runner's own measures, both ways
            (record("optimal", 1000.0, violationRows=1.0), ("opt", 1000.0, "min", 1, False), good, "ok"),
            # and those decide, within 1e-5, where it gave none
            (record("optimal", 1000.0, violationRows=2e-5), ("opt", 1000.0, "min", 1, False), None, "wrong"),
            (record("optimal", 1000.0, violationRows=-1), ("opt", 1000.0, "min", 1, False), None, "wrong"),
            (record("optimal", 1000.0, integrality=2e-5), ("opt", 1000.0, "min", 1, False), None, "wrong"),
            (record("optimal", 1000.0, violationRows=1e-6), ("opt", 1000.0, "min", 1, False), None, "ok"),
        ]
        for reason in ("bound", "row", "integrality", "objective", "unknown name", "missing column"):
            for status in ("optimal", "feasible(x)"):
                cases.append((record(status, 1000.0), ("opt", 1000.0, "min", 1, False), refused(reason), "wrong"))
        for r, reference, checker, category in cases:
            self.assertEqual(v.verdict(r, v.Reference(*reference), checker)[1], category, (r, reference, checker))

    def test_the_sweep_adds_the_answer_once_it_is_given_a_folder_of_points(self):
        sweep = module("sweep", os.path.join(self.scripts, "sweep.py"))
        points = os.path.join(self.root, "p")
        os.makedirs(points)
        mps = os.path.join(self.root, "m.mps")
        with open(mps, "w") as f:
            f.write(MODEL)
        with open(os.path.join(points, "m.sol"), "w") as f:
            f.write("# objective 4\nx 0\ny 2\n")
        record = {"strategy": BBDUAL, "solution": "m.sol"}
        self.assertIs(sweep.verdict.checked(record, mps, points)["checker"]["accepted"], True)
        self.assertIs(sweep.verdict.checked(record, mps, None), record)
        with open(sweep.RUNNER, "w") as f:  # a runner that names the point's file
            f.write(f"#!{sys.executable} -I\nprint({json.dumps(record)!r})\n")
        os.makedirs(sweep.OUT)
        sweep.run("m", mps, argparse.Namespace(threads=1, limit=1, budget=64, points=points))
        self.assertIs(self.records(path=sweep.RESULTS)[0]["checker"]["accepted"], True)


if __name__ == "__main__":
    unittest.main()
