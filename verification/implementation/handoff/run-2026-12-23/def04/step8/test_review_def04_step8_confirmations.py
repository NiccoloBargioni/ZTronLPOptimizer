"""Confirmations of the review of row DEF-04.8 (the solution store of run-panel.py): what was
checked and found right.

    python3 -I <this file>      (DEF04_SCRIPTS: the folder of the scripts)
"""
import contextlib, fcntl, gzip, importlib.util, io, json, os, shutil, subprocess, sys, tempfile, unittest, zipfile

SCRIPTS = os.environ.get("DEF04_SCRIPTS") or os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "pkg", "Scripts", "miplib")
FILES = ("run-panel.py", "verdict.py", "watchdog.py", "check_solution.py", "panel-quick.txt", "panel-full.txt")

# min 2x + 3y, x + y >= 2, x and y integer in [0, 10]: the optimum is 4 at (2, 0).
MODEL = """NAME small
{sense}ROWS
 N cost
 G need
COLUMNS
 M1 'MARKER' 'INTORG'
 x cost 2 need 1
 y cost 3 need 1
 M2 'MARKER' 'INTEND'
RHS
 rhs need {need}
BOUNDS
 UP b x 10
 UP b y 10
ENDATA
"""
MIN = MODEL.format(sense="", need=2)
MAX = MODEL.format(sense="OBJSENSE\n    MAX\n", need=2)


def point(objective, **values):
    return f"# objective {objective}\n# status feasible\n" + "".join(f"{k} {v}\n" for k, v in values.items())


BEST, WORSE = point(4, x=2, y=0), point(6, x=0, y=2)
EQUAL = "# objective 4\n# status optimal\nx 2.0\ny 0.0\n"  # the objective of BEST in other bytes

# A runner of the tests' own: it takes run-panel.py's command line and returns, for the k-th
# strategy started on an instance, the k-th text of STUB_POINTS as the point's file.
STUB = """#!{python} -I
import json, os, sys
a = sys.argv[1:]
def option(name):
    if name in a:
        k = a.index(name); v = a[k + 1]; del a[k:k + 2]; return v
folder, reference = option("--solution-dir"), option("--reference")
instance, strategy = a[1], a[5]
with open({log!r}, "a") as f:
    f.write(json.dumps({{"instance": instance, "reference": open(reference).read() if reference else None}}) + "\\n")
read = {{"instance": instance, "phase": "read", "rows": 1, "columns": 2, "integers": 2, "sense": "min"}}
if reference:
    read["referenceObjective"] = float([l for l in open(reference) if l.startswith("# objective")][0].split()[2])
print(json.dumps(read), flush=True)
if os.environ.get("STUB_CRASH"):
    sys.exit(3)
points = json.loads(os.environ["STUB_POINTS"])
text = points[min(len(open({log!r}).readlines()) - 1, len(points) - 1)]
record = {{"instance": instance, "strategy": strategy, "status": "feasible", "wall": 0.0, "defenses": []}}
if text is not None:
    name = instance + ".s.sol"
    open(os.path.join(folder, name), "w").write(text)
    record.update(solution=name, violationBounds=0, violationRows=0, integrality=0, objective=0.0)
print(json.dumps(record), flush=True)
"""


def text_of(path):
    with open(path) as f:
        return f.read()


class Tree:
    """A package folder of its own: the scripts copied, a collection made of `models`, a store
    and a panel folder that start empty; the runner is the built one or the stub above."""

    def __init__(self, case, models, stub):
        self.root = tempfile.mkdtemp(prefix="def04-step8-")
        case.addCleanup(self.remove)
        self.scripts = os.path.join(self.root, "Scripts", "miplib")
        self.corpus = os.path.join(self.root, ".corpora", "miplib2017")
        self.store = os.path.join(self.corpus, "solutions")
        self.log = os.path.join(self.root, "starts.log")
        os.makedirs(os.path.join(self.scripts, ".build", "release"))
        os.makedirs(self.corpus)
        for name in FILES:
            shutil.copyfile(os.path.join(SCRIPTS, name), os.path.join(self.scripts, name))
        runner = os.path.join(self.scripts, ".build", "release", "Runner")
        if stub:
            with open(runner, "w") as f:
                f.write(STUB.format(python=sys.executable, log=self.log))
            os.chmod(runner, 0o755)
        else:
            os.symlink(os.path.join(SCRIPTS, ".build", "release", "Runner"), runner)
        self.collection("collection.zip", models)

    def remove(self):
        if os.path.isdir(self.store):
            os.chmod(self.store, 0o755)
        shutil.rmtree(self.root, ignore_errors=True)

    def collection(self, name, models):
        path = os.path.join(self.corpus, name)
        with zipfile.ZipFile(path, "w") as z:
            for instance, text in models.items():
                z.writestr(instance + ".mps.gz", gzip.compress(text.encode()))
        return path

    def run(self, *arguments, points=(), label="t", only=("gt2",), crash=False):
        """One run of run-panel.py: (exit code, stderr, the records of the label's file)."""
        if os.path.exists(self.log):
            os.remove(self.log)
        env = {k: v for k, v in os.environ.items() if not k.startswith(("ZTRONLP", "STUB"))}
        env.update(STUB_POINTS=json.dumps(list(points)), TMPDIR=self.root, **({"STUB_CRASH": "1"} if crash else {}))
        done = subprocess.run([sys.executable, "-I", os.path.join(self.scripts, "run-panel.py"), "quick", "--only", *only,
                               "--limit", "5", "--label", label]
                              + ([] if "--strategy" in arguments else ["--strategy", "bbdual"]) + list(arguments),
                              capture_output=True, text=True, env=env, timeout=60)
        path = os.path.join(self.corpus, "panel", label + ".jsonl")
        path = path if os.path.exists(path) else path + ".partial"
        records = [json.loads(line) for line in text_of(path).splitlines()] if os.path.exists(path) else []
        return done.returncode, done.stderr, records

    def starts(self):
        return [json.loads(line) for line in text_of(self.log).splitlines()]

    def put(self, text, name="gt2.sol"):
        os.makedirs(self.store, exist_ok=True)
        with open(os.path.join(self.store, name), "w") as f:
            f.write(text)

    def stored(self, name="gt2.sol"):
        path = os.path.join(self.store, name)
        return text_of(path) if os.path.exists(path) else None


def strategies(records):
    return [r for r in records if "strategy" in r]


class ReviewDEF04Step8ConfirmationTests(unittest.TestCase):

    def test_theFirstAcceptedPointIsStoredByteForByte(self):
        t = Tree(self, {"gt2": MIN}, stub=True)
        code, err, records = t.run(points=[WORSE])
        self.assertEqual((code, t.stored()), (0, WORSE), err)
        self.assertIs(strategies(records)[0]["stored"], True)
        self.assertIn("gt2 stored 6 (gt2.s.sol)", err)
        self.assertEqual(os.listdir(t.store), ["gt2.sol"])
        kept = os.path.join(t.corpus, "panel", "t.points", "gt2.s.sol")  # the run's own point stays
        self.assertEqual(text_of(kept), WORSE)

    def test_aBetterPointReplacesByARenameAndNotInPlace(self):
        t = Tree(self, {"gt2": MIN}, stub=True)
        t.put(WORSE)
        link = os.path.join(t.root, "old")
        os.link(os.path.join(t.store, "gt2.sol"), link)  # the old file itself must stay whole
        with open(os.path.join(t.store, "gt2.sol.new"), "w") as f:
            f.write("left by a killed run")
        t.run(points=[BEST])
        self.assertEqual(t.stored(), BEST)
        self.assertEqual(text_of(link), WORSE)
        self.assertEqual(os.listdir(t.store), ["gt2.sol"])

    def test_aWorseAndAnEqualPointLeaveTheFileAsItIs(self):
        t = Tree(self, {"gt2": MIN}, stub=True)
        t.put(BEST)
        before = os.stat(os.path.join(t.store, "gt2.sol"))
        for text in (WORSE, EQUAL):
            _, err, records = t.run(points=[text])
            self.assertIs(strategies(records)[0]["checker"]["accepted"], True, err)
            self.assertNotIn("stored", strategies(records)[0])
            after = os.stat(os.path.join(t.store, "gt2.sol"))
            self.assertEqual((t.stored(), after.st_ino, after.st_mtime_ns), (BEST, before.st_ino, before.st_mtime_ns))

    def test_onAMaximizationTheLargerObjectiveIsTheBetter(self):
        t = Tree(self, {"gt2": MAX}, stub=True)
        for text, kept in ((WORSE, WORSE), (BEST, WORSE), (point(50, x=10, y=10), point(50, x=10, y=10))):
            t.run(points=[text])
            self.assertEqual(t.stored(), kept)

    def test_aRefusedPointIsNeverStored(self):
        t = Tree(self, {"gt2": MIN}, stub=True)
        spoiled = {"row": point(0, x=0, y=0), "bound": point(22, x=11, y=0), "integrality": point(4.5, x=1.5, y=0.5),
                   "objective": point(3, x=2, y=0), "missing column": point(4, x=2), "unknown name": point(4, x=2, y=0, w=1)}
        for reason, text in spoiled.items():
            _, err, records = t.run(points=[text])
            self.assertIn(reason, strategies(records)[0]["checker"]["reasons"], err)
            self.assertIsNone(t.stored(), reason)
        for text in (point("nan", x="nan", y=0), "", None):  # no answer of the checker, no names, no file
            t.run(points=[text])
            self.assertIsNone(t.stored(), text)

    def test_aStoredFileTheCheckerRefusesGivesWay(self):
        for spoiled in (point(0, x=0, y=0), point(-5, x=2, y=0), "", BEST.replace("y 0\n", "")):
            t = Tree(self, {"gt2": MIN}, stub=True)
            t.put(spoiled)
            t.run(points=[WORSE])
            self.assertEqual(t.stored(), WORSE, spoiled)

    def test_aLyingHeaderOfTheStoredFileDoesNotKeepABetterPointOut(self):
        t = Tree(self, {"gt2": MIN}, stub=True)
        t.put(WORSE.replace("# objective 6", "# objective 1"))
        t.run(points=[BEST])
        self.assertEqual(t.stored(), BEST)

    def test_aStoredFileTheCheckerDidNotFinishIsLeftAlone(self):
        t = Tree(self, {"gt2": MIN}, stub=True)
        t.put(WORSE)
        spec = importlib.util.spec_from_file_location("panel", os.path.join(t.scripts, "run-panel.py"))
        panel = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(panel)
        panel.verdicts.check = lambda model, path: {"error": "the checker did not end within 900 s", "exit": None}
        points = os.path.join(t.root, "points")
        os.makedirs(points)
        with open(os.path.join(points, "gt2.s.sol"), "w") as f:
            f.write(BEST)
        record = {"solution": "gt2.s.sol", "checker": {"accepted": True, "objective": 4, "sense": "min"}}
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(panel.offer_to_store("gt2", record, "unused.mps", points), record)
        self.assertIn("left as it is", err.getvalue())
        self.assertEqual(t.stored(), WORSE)

    def test_theStrategiesOfOneRunKeepTheBestOfTheirPoints(self):
        t = Tree(self, {"gt2": MIN}, stub=True)
        _, _, records = t.run("--strategy", "dual", "bbdual", "cpsat", points=[WORSE, BEST, WORSE])
        self.assertEqual([r.get("stored") for r in strategies(records)], [True, True, None])
        self.assertEqual(t.stored(), BEST)

    def test_eachInstanceHasItsOwnFileWithTwoRunnersAtATime(self):
        t = Tree(self, {"gt2": MIN, "22433": MAX}, stub=True)
        t.run(points=[BEST], only=("gt2", "22433"))
        self.assertEqual(sorted(os.listdir(t.store)), ["22433.sol", "gt2.sol"])

    def test_aSecondRunIsRefusedWhileOneHoldsTheLockOfTheStoresCorpus(self):
        t = Tree(self, {"gt2": MIN}, stub=True)
        os.makedirs(os.path.join(t.corpus, "panel"))
        with open(os.path.join(t.corpus, "panel", ".lock"), "a+") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            code, err, _ = t.run(points=[BEST])
        self.assertEqual(code, 2)
        self.assertIn("one run at a time", err)
        self.assertIsNone(t.stored())

    def test_theStoredPointReachesTheRunnerOnlyWhenAskedFor(self):
        t = Tree(self, {"gt2": MIN}, stub=True)
        t.put(BEST)
        _, err, records = t.run(points=[WORSE])
        self.assertEqual([s["reference"] for s in t.starts()], [None])
        self.assertFalse([r for r in records if "referenceObjective" in r])
        self.assertNotIn("reference", err)
        _, err, records = t.run("--reference", "store", points=[WORSE])
        self.assertEqual([s["reference"] for s in t.starts()], [BEST])
        self.assertIn("gt2 bbdual reference objective 4 (solutions/gt2.sol)", err)
        self.assertEqual([r.get("referenceObjective") for r in records if r.get("phase") == "read"], [4])
        self.assertEqual(strategies(records)[0]["referenceObjective"], 4)

    def test_withoutAStoredPointTheRunGoesOnWithoutAReference(self):
        t = Tree(self, {"gt2": MIN}, stub=False)
        code, err, records = t.run("--reference", "store")
        self.assertEqual(code, 0, err)
        self.assertIn("gt2 bbdual reference none: no stored point", err)
        self.assertEqual(strategies(records)[0]["objective"], 4)
        self.assertNotIn("referenceObjective", strategies(records)[0])

    def test_theBuiltRunnerReadsBackWhatTheStoreKept(self):
        for model, best in ((MIN, 4), (MAX, 50)):
            t = Tree(self, {"gt2": model}, stub=False)
            t.run(label="first")
            _, err, records = t.run("--reference", "store")
            self.assertIn(f"reference objective {best} ", err)
            self.assertEqual(strategies(records)[0].get("referenceObjective"), best)
            self.assertNotIn("stored", strategies(records)[0])


if __name__ == "__main__":
    unittest.main()
