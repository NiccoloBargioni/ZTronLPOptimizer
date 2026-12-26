"""Findings of the review of row DEF-04.8 (the solution store of run-panel.py): one bare failing
test per finding, named by what should hold.

    python3 -I <this file>      (DEF04_SCRIPTS: the folder of the scripts)
"""
import gzip, json, os, shutil, subprocess, sys, tempfile, unittest, zipfile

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


class ReviewDEF04Step8FindingTests(unittest.TestCase):

    def test_aSpoiledStoredPointIsNotPassedOnAsTheReference(self):
        """F1. The stored point is checked when a new point is offered, never when it is used:
        a stored file whose point breaks the row (0, 0) is given to the real runner and its
        objective 0, below the optimum 4, is logged and recorded as the reference's."""
        t = Tree(self, {"gt2": MIN}, stub=False)
        t.put(point(0, x=0, y=0))
        code, err, records = t.run("--reference", "store")
        self.assertEqual(code, 0, err)
        self.assertEqual(strategies(records)[0].get("objective"), 4)
        self.assertNotIn("reference objective 0 ", err)
        self.assertEqual([r["referenceObjective"] for r in records if r.get("referenceObjective") == 0], [])

    def test_aRunOnAnotherCollectionDoesNotSetTheReferenceOfThisOne(self):
        """F2. `--collection PATH` is an option of the same script and the store is one folder:
        with no file edited by hand, the optimum 0 of another model of the same name becomes
        the reference of this collection's model, whose optimum is 4."""
        t = Tree(self, {"gt2": MIN}, stub=False)
        other = t.collection("other.zip", {"gt2": MODEL.format(sense="", need=0)})
        t.run("--collection", other, label="other")
        code, err, records = t.run("--reference", "store")
        self.assertEqual(code, 0, err)
        self.assertEqual(strategies(records)[0].get("objective"), 4)
        self.assertEqual([r["referenceObjective"] for r in records if r.get("referenceObjective") == 0], [])

    def test_anAcceptedPointReplacesAStoredFileCutInTheMiddleOfALine(self):
        """F3. A stored file cut inside a line is exit 2 of the checker, the same answer as "could
        not judge": it is left alone at every later offer, so the instance has no usable stored
        point again until somebody deletes the file."""
        t = Tree(self, {"gt2": MIN}, stub=True)
        t.put(BEST[:-3])  # `... x 2 / y`
        code, err, records = t.run(points=[BEST])
        self.assertEqual(code, 0, err)
        self.assertIs(strategies(records)[0]["checker"]["accepted"], True)
        self.assertEqual(t.stored(), BEST)

    def test_aStoredFileThatCannotBeReadDoesNotCostTheInstanceItsRuns(self):
        """F4. `--reference store` starts the runner with a stored file it cannot take, the runner
        stops (exit 2), and every strategy of the instance is an error record: nothing is solved.
        Two ways there: the cut file, and, with nothing edited by hand, a point stored by a run
        on another collection whose model of that name has other column names."""
        for way in ("cut", "another collection"):
            with self.subTest(way):
                t = Tree(self, {"gt2": MIN}, stub=False)
                if way == "cut":
                    t.put(BEST[:-3])
                else:
                    t.run("--collection", t.collection("other.zip", {"gt2": MIN.replace(" x ", " u ")}), label="other")
                code, err, records = t.run("--reference", "store")
                self.assertEqual(code, 0, err)
                self.assertEqual([r.get("error") for r in strategies(records)], [None])

    def test_aStoreThatCannotBeWrittenDoesNotStopTheRun(self):
        """F5. An OSError of the store (no right to write, a full disk) leaves `run_instance`: the
        run stops, the record of the solve that was just done is lost, and so are the
        instances after it."""
        t = Tree(self, {"gt2": MIN, "22433": MIN}, stub=True)
        os.makedirs(t.store)
        os.chmod(t.store, 0o555)
        code, err, records = t.run("--parallel", "1", points=[BEST], only=("gt2", "22433"))
        self.assertEqual(sorted(r["instance"] for r in strategies(records)), ["22433", "gt2"], err[-600:])
        self.assertEqual(code, 0)

    def test_aPointInsideTheTolerancesDoesNotEvictAnExactPoint(self):
        """F6. "Better" is read on points the checker accepts within 1e-6: with x <= 1000000 z and
        cost 100 z, z = 1e-6 is accepted at the objective 0.0001 and evicts the exact optimum
        100. DEF-16.8 will then call a right `optimal 100` a proof contradiction."""
        model = ("NAME bigm\nROWS\n N cost\n G need\n L link\nCOLUMNS\n x need 1 link 1\n M1 'MARKER' 'INTORG'\n"
                 " z cost 100 link -1000000\n M2 'MARKER' 'INTEND'\nRHS\n rhs need 1\nBOUNDS\n UP b x 10\n UP b z 1\nENDATA\n")
        t = Tree(self, {"gt2": model}, stub=True)
        exact = point(100, x=1, z=1)
        t.run(points=[exact])
        self.assertEqual(t.stored(), exact)
        code, err, records = t.run(points=[point("0.0001", x=1, z="0.000001")])
        self.assertIs(strategies(records)[0]["checker"]["accepted"], True, err)
        self.assertEqual(t.stored(), exact)

    def test_everyStrategyRecordOfAReferenceRunCarriesTheReferencesObjective(self):
        """F7. The module's text says the reference's objective "is in the read record and in every
        strategy's record"; the record of a strategy whose runner ended without an answer (a
        crash, the kill at the limit, the memory watchdog) has none."""
        t = Tree(self, {"gt2": MIN}, stub=True)
        t.put(BEST)
        code, err, records = t.run("--reference", "store", crash=True)
        self.assertEqual([r.get("referenceObjective") for r in records if r.get("phase") == "read"], [4], err)
        self.assertEqual([r.get("referenceObjective") for r in strategies(records)], [4])


if __name__ == "__main__":
    unittest.main()
