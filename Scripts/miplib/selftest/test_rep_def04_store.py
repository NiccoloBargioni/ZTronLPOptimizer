"""Tests of the repair of the solution store (step 8 of the review of DEF-04, findings 1 to 5 and 7):
what may be a reference, whose store it is, and that an error of the store costs no run and no
record. The healthy cases stand beside the defects.

    python3 -I <this file>      (DEF04_SCRIPTS: the folder of the scripts)
"""
import contextlib, errno, gzip, importlib.util, io, json, os, shutil, subprocess, sys, tempfile, unittest, zipfile

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.abspath(os.environ.get("DEF04_SCRIPTS") or os.path.join(HERE, ".."))
FILES = ("run-panel.py", "verdict.py", "watchdog.py", "check_solution.py", "panel-quick.txt", "panel-full.txt")

# min 2x + 3y, x + y >= 2, x and y integer in [0, 10]: the optimum is 4 at (2, 0).
MODEL = """NAME small
ROWS
 N cost
 G need
COLUMNS
 M1 'MARKER' 'INTORG'
 x cost 2 need 1
 y cost 3 need 1
 M2 'MARKER' 'INTEND'
RHS
 rhs need 2
BOUNDS
 UP b x 10
 UP b y 10
ENDATA
"""


def point(objective, **values):
    return f"# objective {objective}\n# status feasible\n" + "".join(f"{k} {v}\n" for k, v in values.items())


BEST, WORSE = point(4, x=2, y=0), point(6, x=0, y=2)

# A runner of the tests' own: it logs the reference it was given, refuses (as the real one does,
# before its first record) one that holds the text of STUB_REFUSES, and returns for the k-th
# strategy the k-th text of STUB_POINTS as the point's file.
STUB = """#!{python} -I
import json, os, sys
a = sys.argv[1:]
def option(name):
    if name in a:
        k = a.index(name); v = a[k + 1]; del a[k:k + 2]; return v
folder, reference = option("--solution-dir"), option("--reference")
instance, strategy = a[1], a[5]
text = open(reference).read() if reference else None
with open({log!r}, "a") as f:
    f.write(json.dumps({{"instance": instance, "reference": text}}) + "\\n")
if os.environ.get("STUB_DIES"):
    sys.exit(134)
if text and os.environ.get("STUB_REFUSES") and os.environ["STUB_REFUSES"] in text:
    sys.exit("Runner: --reference: not taken")
read = {{"instance": instance, "phase": "read", "rows": 1, "columns": 2, "integers": 2, "sense": "min"}}
if reference:
    read["referenceObjective"] = float([l for l in text.splitlines() if l.startswith("# objective")][0].split()[2])
print(json.dumps(read), flush=True)
if os.environ.get("STUB_CRASH"):
    sys.exit(3)
points = json.loads(os.environ["STUB_POINTS"])
answers = [l for l in open({log!r})]
text = points[min(len(answers) - 1, len(points) - 1)]
name = instance + ".s.sol"
open(os.path.join(folder, name), "w").write(text)
print(json.dumps({{"instance": instance, "strategy": strategy, "status": "feasible", "wall": 0.0, "defenses": [],
                  "solution": name, "violationBounds": 0, "violationRows": 0, "integrality": 0, "objective": 0.0}}), flush=True)
"""
# In place of check_solution.py: the same answer, and the files it was asked about in a log.
COUNTING = """import runpy, sys
with open(LOG, "a") as f:
    f.write(sys.argv[2] + "\\n")
sys.argv[0] = REAL
runpy.run_path(REAL, run_name="__main__")
"""


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


class RepDEF04StoreTests(unittest.TestCase):

    def setUp(self):
        self.root = os.path.realpath(tempfile.mkdtemp(prefix="def04rep-"))
        self.addCleanup(self.remove)
        self.scripts = os.path.join(self.root, "Scripts", "miplib")
        self.corpus = os.path.join(self.root, ".corpora", "miplib2017")
        self.store = os.path.join(self.corpus, "solutions")
        self.log = os.path.join(self.root, "starts.log")
        self.checks = os.path.join(self.root, "checks.log")
        os.makedirs(os.path.join(self.scripts, ".build", "release"))
        os.makedirs(self.store)
        for name in FILES:
            shutil.copyfile(os.path.join(SCRIPTS, name), os.path.join(self.scripts, name))
        self.runner = os.path.join(self.scripts, ".build", "release", "Runner")
        with open(self.runner, "w") as f:
            f.write(STUB.format(python=sys.executable, log=self.log))
        os.chmod(self.runner, 0o755)
        self.collection = self.zip("collection.zip", MODEL)

    def remove(self):
        for folder, _, _ in os.walk(self.root):
            os.chmod(folder, 0o755)
        shutil.rmtree(self.root, ignore_errors=True)

    def zip(self, name, model):
        path = os.path.join(self.corpus, name)
        with zipfile.ZipFile(path, "w") as z:
            for instance in ("gt2", "22433"):
                z.writestr(instance + ".mps.gz", gzip.compress(model.encode()))
        return path

    def real_runner(self):
        os.remove(self.runner)
        os.symlink(os.path.join(SCRIPTS, ".build", "release", "Runner"), self.runner)

    def count_checks(self):
        path = os.path.join(self.scripts, "check_solution.py")
        real = os.path.join(self.scripts, "real_check_solution.py")
        os.rename(path, real)
        with open(path, "w") as f:
            f.write(COUNTING.replace("LOG", repr(self.checks)).replace("REAL", repr(real)))

    def run_panel(self, *arguments, points=(BEST,), strategies=("bbdual",), only=("gt2",), **stub):
        """One run of run-panel.py: (exit code, stderr, the strategy records)."""
        for path in (self.log, self.checks):
            if os.path.exists(path):
                os.remove(path)
        env = {k: v for k, v in os.environ.items() if not k.startswith(("ZTRONLP", "STUB"))}
        env.update(STUB_POINTS=json.dumps(list(points)), TMPDIR=self.root, **stub)
        done = subprocess.run([sys.executable, "-I", os.path.join(self.scripts, "run-panel.py"), "quick", "--only", *only,
                               "--strategy", *strategies, "--limit", "5", "--label", "t", *arguments],
                              capture_output=True, text=True, env=env, timeout=100)
        path = os.path.join(self.corpus, "panel", "t.jsonl")
        records = [json.loads(line) for line in read(path).splitlines()] if os.path.exists(path) else []
        return done.returncode, done.stderr, [r for r in records if "strategy" in r]

    def references(self):
        """The text of the reference of each start of the runner, None for one without."""
        return [json.loads(line)["reference"] for line in read(self.log).splitlines()]

    def put(self, text, encoding="utf-8"):
        with open(os.path.join(self.store, "gt2.sol"), "w", encoding=encoding) as f:
            f.write(text)

    def stored(self):
        path = os.path.join(self.store, "gt2.sol")
        return read(path) if os.path.exists(path) else None

    def module(self):
        spec = importlib.util.spec_from_file_location("panel", os.path.join(self.scripts, "run-panel.py"))
        panel = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(panel)
        return panel

    # What may be a reference.

    def test_onlyAPointTheCheckerAcceptsIsAReference(self):
        spoiled = {"row": point(0, x=0, y=0), "bound": point(22, x=11, y=0), "integrality": point(4.5, x=1.5, y=0.5),
                   "objective": point(3, x=2, y=0), "missing column": point(4, x=2),
                   "unknown name": point(4, x=2, y=0, w=1), "is not a number": point(4, x="nan", y=0),
                   "a name and a value": BEST[:-3], "given twice": BEST + "x 2\n"}
        for reason, text in spoiled.items():
            self.put(text)
            code, err, records = self.run_panel("--reference", "store", strategies=("dual", "bbdual"), points=(point(9, x=9, y=9),))
            self.assertEqual((code, self.references()), (0, [None, None]), (reason, err))
            lines = [l for l in err.splitlines() if " reference " in l]
            self.assertEqual(len(lines), 2, err)
            for line in lines:
                self.assertIn("reference none: ", line)
                self.assertIn(reason, line)
            self.assertEqual([("error" in r, "referenceObjective" in r) for r in records], [(False, False)] * 2, reason)

    def test_aStoredFileThatCannotBeOpenedIsNoReferenceAndTheRunGoesOn(self):
        self.put(BEST)
        path = os.path.join(self.store, "gt2.sol")
        os.chmod(path, 0)
        for prepare in (lambda: None, lambda: (os.remove(path), os.mkdir(path)),
                        lambda: (os.rmdir(path), os.symlink("nowhere", path))):
            prepare()
            code, err, records = self.run_panel("--reference", "store", points=(point(9, x=9, y=9),))
            self.assertEqual((code, self.references(), ["error" in r for r in records]), (0, [None], [False]), err)
            self.assertIn("gt2 bbdual reference none: ", err)

    def test_aGoodStoredPointIsTheReferenceOfEveryStrategyAndIsCheckedOnce(self):
        """Healthy, and the cost: one run of the checker per instance and stored file."""
        self.put(BEST)
        self.count_checks()
        code, err, records = self.run_panel("--reference", "store", strategies=("dual", "bbdual", "cpsat"), points=(WORSE,))
        self.assertEqual((code, self.references()), (0, [BEST] * 3), err)
        self.assertEqual([r["referenceObjective"] for r in records], [4, 4, 4])
        self.assertEqual(err.count("reference objective 4 (solutions/gt2.sol)"), 3)
        asked = [os.path.basename(line) for line in read(self.checks).splitlines()]
        self.assertEqual((asked.count("gt2.sol"), asked.count("gt2.s.sol")), (1, 3), asked)

    def test_theReferenceIsTheStoredPointAsItIsWhenAStrategyStarts(self):
        self.put(WORSE)
        _, err, records = self.run_panel("--reference", "store", strategies=("dual", "bbdual"), points=(BEST, WORSE))
        self.assertEqual(self.references(), [WORSE, BEST], err)
        self.assertEqual([r["referenceObjective"] for r in records], [6, 4])

    def test_aPointTheRunnerDoesNotTakeIsDroppedAndTheStrategyIsRun(self):
        """`2D0` is a number of the checker (Fortran's exponent) and none of the runner's reader."""
        self.put(point("4D0", x="2D0", y=0))
        code, err, records = self.run_panel("--reference", "store", STUB_REFUSES="2D0")
        self.assertEqual((code, len(self.references()), self.references()[-1]), (0, 2, None), err)
        self.assertEqual([("error" in r, "referenceObjective" in r) for r in records], [(False, False)])
        self.assertIn("gt2 bbdual reference none: the runner did not take the stored point", err)
        self.assertEqual(len([l for l in err.splitlines() if " reference " in l]), 1, err)

    def test_theBuiltRunnerDoesNotTakeThatPointAndItsStrategyIsRun(self):
        """The same with the runner itself, where one is built beside the scripts under test."""
        if not os.path.exists(os.path.join(SCRIPTS, ".build", "release", "Runner")):
            self.skipTest("no runner is built here: swift build -c release --package-path Scripts/miplib")
        self.put(point("4D0", x="2D0", y=0))
        self.real_runner()
        code, err, records = self.run_panel("--reference", "store")
        self.assertIn("gt2 bbdual reference none: the runner did not take the stored point", err)
        self.assertEqual((code, [r.get("error") for r in records], [r.get("objective") for r in records]), (0, [None], [4]), err)

    def test_aRunnerThatEndsForAnotherReasonIsStartedOnce(self):
        """Healthy: a second start is for a refused reference only."""
        self.put(BEST)
        code, err, records = self.run_panel("--reference", "store", STUB_CRASH="1")  # after its read record
        self.assertEqual((self.references(), [r["error"] for r in records]), ([BEST], ["runner ended with code 3"]), err)
        self.assertEqual([r["referenceObjective"] for r in records], [4])
        os.remove(os.path.join(self.store, "gt2.sol"))
        code, err, records = self.run_panel("--reference", "store", STUB_DIES="1")  # and without a reference
        self.assertEqual((self.references(), [r["error"] for r in records]), ([None], ["runner ended with code 134"]), err)

    # Whose store it is.

    def test_aRunOnAnotherCollectionNeitherReadsNorWritesTheStore(self):
        other = self.zip("other.zip", MODEL.replace("rhs need 2", "rhs need 0"))
        self.put(WORSE)
        code, err, records = self.run_panel("--collection", other, "--reference", "store", points=(BEST,))
        self.assertEqual((code, self.references(), self.stored()), (0, [None], WORSE), err)
        self.assertIs(records[0]["checker"]["accepted"], True, "premise: a better point was at hand")
        self.assertNotIn("stored", records[0])
        self.assertIn("gt2 bbdual reference none: the store holds points of the default collection", err)

    def test_theDefaultCollectionNamedByAnotherPathKeepsItsStore(self):
        link = os.path.join(self.root, "link.zip")
        os.symlink(self.collection, link)
        for path in (self.collection, link, os.path.join(self.corpus, "..", "miplib2017", "collection.zip")):
            self.put(WORSE)
            code, err, records = self.run_panel("--collection", path, "--reference", "store", points=(BEST,))
            self.assertEqual((code, self.references(), self.stored()), (0, [WORSE], BEST), err)
            self.assertIs(records[0]["stored"], True)

    # A stored file that cannot be judged.

    def test_anAcceptedPointReplacesAStoredFileThatCannotBeRead(self):
        for text in (BEST[:-3], point(4, x="nan", y=0), BEST + "x 2\n", point("four", x=2, y=0) + "z\n", "\x00\n"):
            self.put(text)
            code, err, records = self.run_panel(points=(WORSE,))
            self.assertEqual((code, self.stored(), records[0].get("stored")), (0, WORSE, True), (text, err))

    def test_aStoredPointWhoseCheckDidNotEndIsNeitherReplacedNorAReference(self):
        """Healthy: the stored point may be the best one; only its check failed."""
        self.put(WORSE)
        panel = self.module()
        for answer in ({"error": "the checker did not end within 900 s", "exit": None},
                       {"error": "MemoryError", "exit": 1},
                       {"error": "check_solution: the model m.mps line 3: the section SOS is not read", "exit": 2, "unread": "model"}):
            panel.verdicts.check = lambda model, path: answer
            points = os.path.join(self.root, "points")
            os.makedirs(points, exist_ok=True)
            with open(os.path.join(points, "gt2.s.sol"), "w") as f:
                f.write(BEST)
            record = {"solution": "gt2.s.sol", "checker": {"accepted": True, "reasons": [], "objective": 4, "sense": "min"}}
            err = io.StringIO()
            with contextlib.redirect_stderr(err):
                self.assertEqual(panel.offer_to_store("gt2", record, repr(answer), points), record)
            self.assertIn("left as it is", err.getvalue())
            self.assertEqual(self.stored(), WORSE)
            path, why = panel.reference_from_store("gt2", repr(answer))
            self.assertIsNone(path)
            self.assertIn(answer["error"], why)

    # An error of the store.

    def test_anErrorOfTheStoreLosesNoRecordAndNoInstance(self):
        for spoil, undo in ((lambda: os.chmod(self.store, 0o555), lambda: os.chmod(self.store, 0o755)),
                            (lambda: (os.rmdir(self.store), open(self.store, "w").close()), lambda: (os.remove(self.store), os.makedirs(self.store)))):
            spoil()
            code, err, records = self.run_panel("--parallel", "1", points=(BEST,), only=("gt2", "22433"))
            self.assertEqual((code, sorted(r["instance"] for r in records)), (0, ["22433", "gt2"]), err[-500:])
            self.assertEqual([r.get("stored") for r in records], [None, None])
            self.assertEqual(len([l for l in err.splitlines() if "was not stored" in l]), 2, err)
            undo()

    def test_aCopyThatFailsHalfwayLeavesTheStoredPointWhole(self):
        self.put(WORSE)
        panel = self.module()
        points = os.path.join(self.root, "points")
        os.makedirs(points)
        with open(os.path.join(points, "gt2.s.sol"), "w") as f:
            f.write(BEST)
        model = os.path.join(self.root, "gt2.mps")
        with open(model, "w") as f:
            f.write(MODEL)

        def half(source, target):
            with open(target, "w") as f:
                f.write(BEST[:7])
            raise OSError(errno.ENOSPC, "No space left on device")
        panel.shutil = type("shutil", (), {"copyfile": staticmethod(half)})
        record = {"solution": "gt2.s.sol", "checker": {"accepted": True, "reasons": [], "objective": 4, "sense": "min"}}
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(panel.offer_to_store("gt2", record, model, points), record)
        self.assertIn("No space left on device", err.getvalue())
        self.assertEqual((self.stored(), os.listdir(self.store)), (WORSE, ["gt2.sol"]))

    def test_anObjectiveBeyondTheDoublesStopsNothing(self):
        panel = self.module()
        points = os.path.join(self.root, "points")
        os.makedirs(points)
        with open(os.path.join(points, "gt2.s.sol"), "w") as f:
            f.write(BEST)
        record = {"solution": "gt2.s.sol", "checker": {"accepted": True, "reasons": [], "objective": 10 ** 400, "sense": "min"}}
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(panel.offer_to_store("gt2", record, "m.mps", points), record)
        self.assertEqual((err.getvalue().count("\n"), os.listdir(self.store)), (1, []), err.getvalue())


if __name__ == "__main__":
    unittest.main()
