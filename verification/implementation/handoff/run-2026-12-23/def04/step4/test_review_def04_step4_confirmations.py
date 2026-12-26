"""Review of row DEF-04.4: what was checked and found right. Every expected number is worked out
by hand from the model's text. Run: python3 -I <this file>  (DEF04_SCRIPTS)."""
import ast, json, os, subprocess, sys, tempfile, unittest
from fractions import Fraction as F

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.environ.get("DEF04_SCRIPTS", os.path.join(HERE, "..", "pkg", "Scripts", "miplib"))
CHECKER = os.path.join(SCRIPTS, "check_solution.py")

# max 2 a - 3 b + 0.1 c + 5;  g: a + b >= 1 (range 2: [1, 3]);  l: a - c <= 4;  e: b + c = 2
# a integer in [-2, 5], b in (-inf, 7], c in [0, inf)
MODEL = """NAME t
OBJSENSE
    MAX
ROWS
 N  profit
 G  g
 L  l
 E  e
 N  spare
COLUMNS
    M  'MARKER'  'INTORG'
    a  profit  2    g  1
    a  l  1         spare  9
    M  'MARKER'  'INTEND'
    b  profit  -3   g  1
    b  e  1
    c  profit  0.1  l  -1
    c  e  1
RHS
    s  profit  -5   g  1
    s  l  4         e  2
RANGES
    s  g  2
BOUNDS
 LO s a -2
 UP s a 5
 MI s b
 UP s b 7
ENDATA
"""
GOOD = {"a": "1", "b": "0.5", "c": "1.5"}  # g 1.5, l -0.5, e 2; the objective 2 - 1.5 + 0.15 + 5


class ReviewDEF04Step4ConfirmationTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)

    def run_checker(self, point, model=MODEL):
        m, p = (os.path.join(self.folder.name, name) for name in ("m.mps", "p.sol"))
        for path, data in ((m, model), (p, point)):
            with open(path, "wb") as f:
                f.write(data if isinstance(data, bytes) else data.encode())
        return subprocess.run([sys.executable, "-I", CHECKER, m, p], capture_output=True, text=True, timeout=30)

    def answer(self, point=None, header="", model=MODEL, **changed):
        """The JSON line, its numbers as fractions; the point is GOOD with `changed` in it."""
        if point is None:
            point = header + "".join(f"{n} {v}\n" for n, v in {**GOOD, **changed}.items() if v is not None)
        done = self.run_checker(point, model)
        self.assertIn(done.returncode, (0, 1), done.stderr)
        self.assertEqual(done.stdout.count("\n"), 1)
        return json.loads(done.stdout, parse_float=F, parse_int=F)

    def refused(self, point, line):
        done = self.run_checker(point)
        self.assertEqual((done.returncode, done.stdout), (2, ""), point)
        self.assertEqual(len(done.stderr.splitlines()), 1)
        self.assertIn(f"p.sol line {line}:", done.stderr)

    def test_theRowsCommandShowsThreeZerosAndSeven(self):
        s = os.path.join(SCRIPTS, "selftest")
        done = subprocess.run([sys.executable, "-I", CHECKER, f"{s}/m1.mps", f"{s}/m1-good.sol"],
                              capture_output=True, text=True, timeout=30)
        a = json.loads(done.stdout, parse_float=F)
        self.assertEqual((done.returncode, a["bound"], a["row"], a["integrality"], a["objective"], a["reported"]),
                         (0, 0, 0, 0, 7, 7))

    def test_theObjectiveHasItsConstantAndTheModelsOwnSign(self):
        a = self.answer(header="# objective 5.65\n# status optimal by proof\n")
        self.assertEqual((a["objective"], a["reported"], a["sense"], a["status"]),
                         (F("5.65"), F("5.65"), "max", "optimal by proof"))
        self.assertEqual((a["bound"], a["boundAt"], a["row"], a["rowAt"], a["integrality"], a["integralityAt"]),
                         (0, None, 0, None, 0, None))

    def test_excessOverEitherBoundIsExactAndNamed(self):
        for changed, want in (({"a": "-2.000000000000000001"}, (F(1, 10 ** 18), "a")), ({"a": "5.25"}, (F("0.25"), "a")),
                              ({"b": "7.5"}, (F("0.5"), "b")), ({"b": "-1e30"}, (0, None)), ({"c": "-0.125"}, (F("0.125"), "c")),
                              ({"a": "6", "b": "10"}, (3, "b")), ({"a": "9", "b": "8"}, (4, "a"))):
            with self.subTest(changed=changed):
                a = self.answer(**changed)
                self.assertEqual((a["bound"], a["boundAt"]), want)

    def test_aZeroOutsideItsBoundsIsAnExcess(self):
        a = self.answer(model=MODEL.replace("LO s a -2", "LO s a 1"), a="0")
        self.assertEqual((a["bound"], a["boundAt"]), (1, "a"))

    def test_excessOverEitherSideOfEachRowIsExactAndNamed(self):
        for changed, want in (({"a": "0"}, (F("0.5"), "g")), ({"a": "3"}, (F("0.5"), "g")),  # g 0.5 and 3.5 against [1, 3]
                              ({"a": "8", "b": "-5", "c": "3"}, (4, "e")),  # g 3, l 5, e -2
                              ({"a": "8", "b": "-6", "c": "0"}, (8, "e")),  # g 2, l 8, e -6
                              ({"a": "4", "b": "-1", "c": "3.25"}, (F("0.25"), "e")),
                              ({"a": "5", "b": "-2.5", "c": "0"}, (F("4.5"), "e")),
                              ({"b": "2", "c": "-4"}, (4, "e")), ({"b": "2", "c": "0", "a": "9"}, (8, "g"))):
            with self.subTest(changed=changed):
                a = self.answer(**changed)
                self.assertEqual((a["row"], a["rowAt"]), want)
        a = self.answer(a="5", b="1.5", c="0.5", model=MODEL.replace("    s  g  2\n", "    s  g  9\n"))
        self.assertEqual((a["row"], a["rowAt"]), (F("0.5"), "l"))  # l 4.5 against 4

    def test_integralityIsTheDistanceToTheNearestIntegerAndForIntegerColumnsOnly(self):
        for value, want in (("0.75", F("0.25")), ("1.25", F("0.25")), ("-0.4", F("0.4")), ("2.5", F("0.5")), ("3.5", F("0.5")),
                            ("0.99999999999999999", F(1, 10 ** 17))):
            with self.subTest(value=value):
                a = self.answer(a=value)
                self.assertEqual((a["integrality"], a["integralityAt"]), (want, "a"))

    def test_nothingIsRounded(self):
        # In doubles 1e16 + 1 - 1e16 is 0 and 0.1 + 0.2 - 0.3 is 5.6e-17.
        model = ("NAME t\nROWS\n N o\n E e\nCOLUMNS\n p o 1 e 1\n q o 1 e 1\n r o -1 e -1\nRHS\n s e 0\nENDATA\n")
        a = self.answer("p 1e16\nq 1\nr 1e16\n", model=model)
        self.assertEqual((a["objective"], a["row"]), (1, 1))
        a = self.answer("p 0.1\nq 0.2\nr 0.3\n", model=model)
        self.assertEqual((a["objective"], a["row"]), (0, 0))
        a = self.answer("p 1." + "3" * 60 + "\nq 0\nr 0\n", model=model)
        self.assertEqual(a["objective"], F("1." + "3" * 60))

    def test_theExtremesOfDoublesArePrintedWithEveryDigit(self):
        big, small = "1.7976931348623157e+308", "4.9406564584124654e-324"
        a = self.answer(b="-" + big, c=small, a="0", header=f"# objective -{small}\n")
        self.assertEqual(a["objective"], 3 * F(big) + F(small) / 10 + 5)
        self.assertEqual(a["reported"], -F(small))

    def test_exponentsSignsAndPlainFormsAreRead(self):
        for text, want in (("+1.5E-1", "0.15"), ("15D-2", "0.15"), (".15", "0.15"), ("1.", "1"), ("-0", "0"), ("-.5e+1", "-5"), ("007", "7")):
            with self.subTest(text=text):
                self.assertEqual(self.answer(b=text)["objective"], F(7) + F("0.15") - 3 * F(want))

    def test_textsThatAreNoDecimalNumberAreRefusedWithTheirLine(self):
        for text in ("nan", "NaN", "inf", "-Infinity", "0x1p3", "1_0", "1/2", "\u0661", "1e", "--1", "1,5", "e5", "."):
            with self.subTest(text=text):
                self.refused(f"a 1\nb {text}\nc 1\n", 2)
        self.refused("# objective nan\na 1\n", 1)
        self.refused("# objective inf\na 1\n", 1)

    def test_aNameGivenTwiceAndASecondObjectiveAreRefused(self):
        self.refused("a 1\nb 1\na 1\n", 3)
        self.refused("# objective 1\n# objective 1\n", 2)
        self.refused("a 1 2\n", 1)
        self.refused("a\n", 1)

    def test_unknownAndMissingNamesAreCountedAndNamed(self):
        a = self.answer(b=None, c=None, zz="1", yy="2", spare="3", header="# a comment\n#\n\n")
        self.assertEqual((a["unknownNames"], a["firstUnknownName"], a["missingColumns"], a["firstMissingColumn"]), (3, "zz", 2, "b"))
        self.assertEqual((a["objective"], a["row"], a["rowAt"], a["reported"], a["status"]), (7, 2, "e", None, None))
        a = self.answer("")
        self.assertEqual((a["missingColumns"], a["firstMissingColumn"], a["objective"]), (3, "a", 5))

    def test_aMissingColumnsBoundsAreNotTested(self):
        a = self.answer(a=None, model=MODEL.replace("LO s a -2", "LO s a 1"))
        self.assertEqual((a["bound"], a["missingColumns"]), (0, 1))

    def test_lineEndsAndBytesThatAreNotUTF8AreRead(self):
        a = self.answer(b"# objective 5.65\r\n# status \xe9t\xe9\r\na 1\r\nb\t0.5\r\nc 1.5\r\n\xe8 1")
        self.assertEqual((a["reported"], a["missingColumns"], a["unknownNames"]), (F("5.65"), 0, 1))

    def test_filesThatAreNotThereExitTwo(self):
        p = os.path.join(self.folder.name, "none")
        for args in ([p, p], [self.folder.name, p], ["--dump"], ["a", "b", "c"]):
            done = subprocess.run([sys.executable, "-I", CHECKER, *args], capture_output=True, text=True, timeout=30)
            self.assertEqual((done.returncode, done.stdout), (2, ""), args)

    def test_theCheckerIsAloneAndHasNoFloat(self):
        with open(CHECKER, encoding="utf-8") as f:
            tree = ast.parse(f.read())
        imports = {a.name for n in ast.walk(tree) if isinstance(n, ast.Import) for a in n.names}
        imports |= {n.module for n in ast.walk(tree) if isinstance(n, ast.ImportFrom)}
        self.assertEqual(imports, {"json", "re", "sys", "fractions"})
        for n in ast.walk(tree):
            self.assertFalse(isinstance(n, ast.Constant) and isinstance(n.value, float), getattr(n, "lineno", 0))
            self.assertFalse(isinstance(n, ast.Name) and n.id in ("float", "math", "eval", "exec"), getattr(n, "lineno", 0))
            self.assertFalse(isinstance(n, ast.BinOp) and isinstance(n.op, ast.Div), getattr(n, "lineno", 0))


if __name__ == "__main__":
    unittest.main()
