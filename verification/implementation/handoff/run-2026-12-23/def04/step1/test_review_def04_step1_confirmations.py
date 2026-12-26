"""Confirmations of the review of row DEF-04.1 (the reader's part 1): what was checked and holds.

    python3 -I test_review_def04_step1_confirmations.py        (`-I -m unittest <file>` does not find it: -I leaves this folder off the path)
    DEF04_SCRIPTS=<folder of check_solution.py> selects other scripts.
"""
import ast
import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest
from fractions import Fraction

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.environ.get("DEF04_SCRIPTS", os.path.join(HERE, "..", "pkg", "Scripts", "miplib"))
CHECKER = os.path.join(SCRIPTS, "check_solution.py")
spec = importlib.util.spec_from_file_location("check_solution", CHECKER)
cs = importlib.util.module_from_spec(spec)
sys.dont_write_bytecode = True
spec.loader.exec_module(cs)

ROWS = "ROWS\n N  cost\n L  c1\n G  c2\n E  c3\nCOLUMNS\n"
HEAD = "NAME m\n" + ROWS


def read(text):
    data = text if isinstance(text, bytes) else text.encode("utf-8")
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "model.mps")
        with open(path, "wb") as f:
            f.write(data)
        return cs.read_model(path)


def coefficients(m):
    """{column: {row: coefficient}}, the objective's included."""
    answer = {}
    for j, name in enumerate(m.columns):
        answer[name] = {m.rows[i][0]: v for i, v in m.entries[j].items()}
        if j in m.cost:
            answer[name][m.objective] = m.cost[j]
    return answer


class ReviewDEF04Step1ConfirmationTests(unittest.TestCase):
    def refused(self, text, part):
        with self.assertRaises(cs.Unreadable) as caught:
            read(text)
        self.assertIn(part, str(caught.exception))

    def test_theRowsCommandPrintsItsThreeCounts(self):
        done = subprocess.run([sys.executable, "-I", CHECKER, "--dump", os.path.join(SCRIPTS, "selftest", "m1.mps")],
                              capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)
        for line in ("rows 3", "columns 4 (2 integer)", "entries 9"):
            self.assertIn(line, done.stdout.splitlines())

    def test_m1IsReadEntryByEntry(self):
        m = cs.read_model(os.path.join(SCRIPTS, "selftest", "m1.mps"))
        self.assertEqual(m.rows, [("c1", "L"), ("c2", "G"), ("c3", "E")])
        self.assertEqual({m.columns[j] for j in m.integer}, {"x1", "x2"})
        self.assertEqual(coefficients(m), {
            "x1": {"cost": 1, "c1": 1, "c3": 1}, "x2": {"cost": 2, "c2": 1, "c3": Fraction(-3, 10)},
            "y1": {"cost": 10, "c1": 1, "c3": 1}, "y2": {"cost": 20, "c1": -1, "c2": 1, "c3": 1}})

    def test_onlyTheStandardLibraryAndNoFloat(self):
        """No use of `float`, no float literal in the whole file, no import
        beyond json, re, sys and fractions."""
        with open(CHECKER) as f:
            tree = ast.parse(f.read())
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                self.assertLessEqual({a.name for a in node.names}, {"json", "re", "sys"})
            elif isinstance(node, ast.ImportFrom):
                self.assertEqual(node.module, "fractions")
            elif isinstance(node, ast.Constant):
                self.assertNotIsInstance(node.value, float, f"line {getattr(node, 'lineno', '?')}")
            elif isinstance(node, ast.Name):
                self.assertNotEqual(node.id, "float", f"line {node.lineno}")

    def test_everySpellingOfANumberIsExact(self):
        for text, value in (("0.1", Fraction(1, 10)), ("-.5", Fraction(-1, 2)), ("+3.", Fraction(3)),
                            ("2.5e-3", Fraction(1, 400)), ("1D2", Fraction(100)), ("1d-1", Fraction(1, 10)),
                            ("0.1000000000000000055511151231257827", Fraction(1000000000000000055511151231257827, 10**34)),
                            ("-0", Fraction(0)), ("1E+2", Fraction(100))):
            with self.subTest(text):
                m = read(HEAD + f"    x  c1  {text}\nENDATA\n")
                self.assertEqual(m.entries[0][0], value)
                self.assertIs(type(m.entries[0][0]), Fraction)

    def test_aTextThatIsNoNumberIsRefusedWithItsLine(self):
        for text in ("nan", "inf", "1_0", "1/3", "\u0663", "0x10", "1e", "--1", "1.2.3", "."):
            with self.subTest(text):
                self.refused(HEAD + f"    x  c1  {text}\nENDATA\n", "line 8")

    def test_theSenseIsReadInBothForms(self):
        for text, sense in (("", "min"), ("OBJSENSE MAX\n", "max"), ("OBJSENSE\n    MAX\n", "max"),
                            ("OBJSENSE MAXIMIZE\n", "max"), ("objsense\n maximize\n", "max"),
                            ("OBJSENSE MIN\n", "min"), ("OBJSENSE\n    MINIMIZE\n", "min")):
            with self.subTest(text):
                self.assertEqual(read("NAME m\n" + text + ROWS + "    x c1 1\nENDATA\n").sense, sense)
        self.refused("OBJSENSE\n    UP\n" + ROWS + "ENDATA\n", "line 2")

    def test_aColumnIsIntegerBetweenTheMarkersOnly(self):
        m = read(HEAD + "    a c1 1\n    M1 'MARKER' 'INTORG'\n    b c1 1\n    M2 'MARKER' 'INTEND'\n    c c1 1\n"
                 "    M3                 'MARKER'                 'INTORG'\n    d c1 1\n"
                 "    M4                 'MARKER'                 'INTEND'\n    e c1 1\nENDATA\n")
        self.assertEqual({m.columns[j] for j in m.integer}, {"b", "d"})
        self.assertEqual(len(m.columns), 5, "a marker is no column")
        self.refused(HEAD + "    M1 'MARKER' 'INTFOO'\nENDATA\n", "INTFOO")

    def test_dollarFieldsAreCommentsWhereNoRowIsNamed(self):
        m = read("NAME m\nROWS\n N cost\n L c1 $ note\n G c2\nCOLUMNS\n    x c1 1 $note c2 5\n    x c2 2 $ n\n"
                 "    y c1 1 c2 3 $ n n n\nENDATA\n")
        self.assertEqual(coefficients(m), {"x": {"c1": 1, "c2": 2}, "y": {"c1": 1, "c2": 3}})

    def test_aRowOrAColumnMayBeNamedWithADollar(self):
        m = read("NAME m\nROWS\n N $c\n L $r\nCOLUMNS\n    $x  $c  1  $r  2\nENDATA\n")
        self.assertEqual(coefficients(m), {"$x": {"$c": 1, "$r": 2}})

    def test_theLineOfWairoaIsReadAsTheFormatSays(self):
        """Line 319,610 of neos-5044663-wairoa: a zero and a comment at column 40."""
        m = read("NAME m\nROWS\n N  OBJ\n L  LB_full\nCOLUMNS\n"
                 "    C0063540  LB_full              0   $ empty column\nENDATA\n")
        self.assertEqual(coefficients(m), {"C0063540": {"LB_full": 0}})

    def test_starAndEmptyLinesAreSkipped(self):
        m = read("* a\n\nNAME m\n*ROWS\n" + ROWS + "* x c2 9\n   \t \n    x c1 1\n*ENDATA\n    y c1 1\nENDATA\nrest\n")
        self.assertEqual(m.columns, ["x", "y"])

    def test_theFirstNRowIsTheObjectiveAndTheOthersAreDropped(self):
        m = read("NAME m\nROWS\n L c1\n N cost\n N other\nCOLUMNS\n    x cost 1 other 7\n    x c1 2\n"
                 "    y other 1\nENDATA\n")
        self.assertEqual((m.objective, m.rows, m.columns), ("cost", [("c1", "L")], ["x", "y"]))
        self.assertEqual(coefficients(m), {"x": {"cost": 1, "c1": 2}, "y": {}})

    def test_theFixedLayoutWithTabsAndCarriageReturnsReadsTheSame(self):
        free = coefficients(read(HEAD + "    x cost 1 c1 -2.5\n    x c3 3\nENDATA\n"))
        fixed = ("NAME          M\r\nROWS\r\n N  cost\r\n L  c1\r\n G  c2\r\n E  c3\r\nCOLUMNS\r\n"
                 "    x         cost               1.0   c1                -2.5\r\n"
                 "    x         c3                   3\r\nENDATA\r\n")
        self.assertEqual(coefficients(read(fixed)), free)
        self.assertEqual(coefficients(read(HEAD + "\tx\tcost\t1\tc1\t-2.5\n\tx\tc3\t3\nENDATA\n")), free)

    def test_namesThatAreNotASCIIOrNotUTF8AreKeptApart(self):
        m = read(b"NAME m\nROWS\n N cost\n L c\xe9\n L c\xe8\n L c\xc2\xa0z\nCOLUMNS\n    x c\xe8 1 c\xc2\xa0z 2\nENDATA\n")
        self.assertEqual(m.entries, [{1: 1, 2: 2}])

    def test_aDamagedFileIsRefused(self):
        for text, part in ((HEAD + "    x c1 1\n", "without ENDATA"), (HEAD + "    x c1\nENDATA\n", "line 8"),
                           (HEAD + "    x c1 1 c2\nENDATA\n", "line 8"), (HEAD + "    x c9 1\nENDATA\n", "not in ROWS"),
                           (HEAD + "    x c1 1 c1 2\nENDATA\n", "two entries"),
                           (HEAD + "    x cost 1\n    x cost 1\nENDATA\n", "two entries"),
                           (HEAD + "    x c1 1\n    y c1 1\n    x c2 1\nENDATA\n", "comes back"),
                           ("ROWS\n N cost\n L a\n G a\nENDATA\n", "given twice"),
                           ("ROWS\n N cost\n X a\nENDATA\n", "line 3"), ("FOO\nENDATA\n", "line 1"),
                           ("NAME m\n x c1 1\nENDATA\n", "line 2")):
            with self.subTest(part):
                self.refused(text, part)

    def test_aNameWithABlankIsRefusedAndNeverMisread(self):
        rows = "ROWS\n N  COST\n L  R1\nCOLUMNS\n"
        for text in ("ROWS\n N  COST\n L  ROW 1\nCOLUMNS\nENDATA\n", rows + "    A B       R1   1.0\nENDATA\n",
                     rows + "    A B C     R1   1.0\nENDATA\n", rows + "    A B       R1   1.0   COST   2.0\nENDATA\n"):
            with self.subTest(text):
                with self.assertRaises(cs.Unreadable):
                    read(text)

    def test_aFileThatCannotBeOpenedAndAWrongCommandLineExit2(self):
        for arguments in (["--dump", HERE], ["--dump", os.path.join(HERE, "no such file")], [], ["--dump"]):
            with self.subTest(arguments):
                done = subprocess.run([sys.executable, "-I", CHECKER] + arguments, capture_output=True, text=True)
                self.assertEqual((done.returncode, done.stdout), (2, ""))
                self.assertNotIn("Traceback", done.stderr)


if __name__ == "__main__":
    unittest.main()
