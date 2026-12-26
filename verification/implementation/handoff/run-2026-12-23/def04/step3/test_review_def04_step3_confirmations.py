"""Confirmations of the review of DEF-04.3 (the BOUNDS reader of check_solution.py): green.

    DEF04_SCRIPTS=<.../Scripts/miplib> python3 -I <this file>
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.abspath(os.environ.get("DEF04_SCRIPTS", os.path.join(HERE, "..", "pkg", "Scripts", "miplib")))
CHECKER = os.path.join(SCRIPTS, "check_solution.py")


def model(bounds, columns=("x", "y"), integer=()):
    """An MPS text with the given BOUNDS lines (a leading blank is added)."""
    text = "NAME p\nROWS\n N cost\n G c1\nCOLUMNS\n"
    for c in columns:
        if c in integer:
            text += " M1 'MARKER' 'INTORG'\n"
        text += f" {c} cost 1 c1 1\n"
        if c in integer:
            text += " M2 'MARKER' 'INTEND'\n"
    return text + "RHS\n rhs c1 1\nBOUNDS\n" + "".join(f" {b}\n" for b in bounds) + "ENDATA\n"


def dump_file(path, checker=CHECKER):
    return subprocess.run([sys.executable, "-I", checker, "--dump", path], capture_output=True, text=True)


def dump(text):
    """(exit code, {column: its interval as printed}, stdout, stderr) of `--dump` on an MPS text."""
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "p.mps")
        with open(path, "w") as f:
            f.write(text)
        r = dump_file(path)
    columns = dict(line.split(" ", 2)[1:] for line in r.stdout.splitlines() if line.startswith("column "))
    return r.returncode, columns, r.stdout, r.stderr


class ReviewDEF04Step3ConfirmationTests(unittest.TestCase):
    maxDiff = None

    def reads(self, bounds, expected, **shape):
        code, columns, _, err = dump(model(bounds, **shape))
        self.assertEqual(code, 0, f"{bounds}: {err}")
        self.assertEqual({k: columns[k] for k in expected}, expected, bounds)

    def refuses(self, bounds, *words, **shape):
        code, _, out, err = dump(model(bounds, **shape))
        self.assertEqual((code, out), (2, ""), bounds)
        self.assertEqual(len(err.splitlines()), 1, err)
        for word in ("line 11",) + words:
            self.assertIn(word, err)

    def test_theRowsTwoCommandsHold(self):
        folder = os.path.join(SCRIPTS, "selftest")
        r = dump_file(os.path.join(folder, "m3.mps"))
        with open(os.path.join(folder, "m3.expected")) as f:
            self.assertEqual([l for l in r.stdout.splitlines() if l.startswith("column ")], f.read().splitlines())
        r = dump_file(os.path.join(folder, "m3-sc.mps"))
        self.assertEqual(r.returncode, 2)
        self.assertIn("line 12", r.stderr)
        self.assertIn("SC", r.stderr)

    def test_everyTypeChangesOnlyWhatItNames(self):
        # from [2, 9], so that a type that does nothing shows (kills: PL no-op, FR lower only, MI clears both)
        base = ["LO B x 2", "UP B x 9"]
        for line, interval in (("UP B x 7", "[2, 7]"), ("LO B x 3", "[3, 9]"), ("FX B x 5", "[5, 5]"),
                               ("FR B x", "(-inf, inf)"), ("MI B x", "(-inf, 9]"), ("PL B x", "[2, inf)"),
                               ("BV B x", "[0, 1] integer"), ("LI B x 3", "[3, 9] integer"), ("UI B x 7", "[2, 7] integer")):
            with self.subTest(line):
                self.reads(base + [line], {"x": interval, "y": "[0, inf)"})

    def test_theDefaultOfAMarkerIntegerColumnAndItsCount(self):
        code, columns, out, _ = dump(model([], integer=("x",)))
        self.assertEqual((code, columns), (0, {"x": "[0, 1] integer", "y": "[0, inf)"}))
        self.assertIn("set to [0, 1]: 1\n", out)
        for line, interval in (("LO B x 2", "[2, inf) integer"), ("PL B x", "[0, inf) integer"),
                               ("MI B x", "(-inf, inf) integer"), ("UP B x inf", "[0, inf) integer"), ("FR B x", "(-inf, inf) integer")):
            with self.subTest(line):
                code, columns, out, _ = dump(model([line], integer=("x",)))
                self.assertEqual((code, columns["x"]), (0, interval))
                self.assertIn("set to [0, 1]: 0\n", out)

    def test_aFileWithoutABoundsSectionGetsTheDefaultToo(self):
        code, columns, _, _ = dump(model([], integer=("x",)).replace("BOUNDS\n", ""))
        self.assertEqual((code, columns["x"]), (0, "[0, 1] integer"))

    def test_anUpperBoundBelowZeroFreesTheLowerBoundOnlyAsTheFirstBoundLine(self):
        self.reads(["UP B x -5"], {"x": "(-inf, -5]"})
        self.reads(["UP B x -5"], {"x": "(-inf, -5] integer"}, integer=("x",))
        self.reads(["UP B x 0"], {"x": "[0, 0]"})
        self.reads(["LO B x -10", "UP B x -5"], {"x": "[-10, -5]"})
        self.reads(["UP B x -5", "LO B x -10"], {"x": "[-10, -5]"})
        self.reads(["MI B x", "UP B x -5"], {"x": "(-inf, -5]"})

    def test_theSpellingsOfInfinityAndTheWrongSide(self):
        for text in ("inf", "+INF", "Infinity"):
            self.reads([f"UP B x {text}"], {"x": "[0, inf)"})
        for text in ("-inf", "-Infinity"):
            self.reads([f"LO B x {text}"], {"x": "(-inf, inf)"})
        self.refuses(["UP B x -inf"], "wrong side")
        self.refuses(["LO B x inf"], "wrong side")
        self.refuses(["FX B x inf"], "not a number")
        self.refuses(["UP B x nan"], "not a number")

    def test_everyOtherTypeAndEveryBrokenLineIsRefusedWithItsLine(self):
        for kind in ("SC", "SI", "BL", "XX"):
            self.refuses([f"{kind} B x 5"], f"bound type {kind}")
        self.refuses(["UP B zz 5"], "zz")
        self.refuses(["FR B zz"], "B")
        self.refuses(["UP B x"])
        self.refuses(["UP B x 4 5"])
        self.refuses(["BV"])

    def test_aLineWithoutASetNameAndADummyNumber(self):
        self.reads(["UP x 4", "MI y"], {"x": "[0, 4]", "y": "(-inf, inf)"})
        self.reads(["BV x 1", "FR B y 0"], {"x": "[0, 1] integer", "y": "(-inf, inf)"})
        self.reads(["UP 1 4"], {"1": "[0, 4]", "4": "[0, inf)"}, columns=("1", "4"))

    def test_numbersAreExact(self):
        self.reads(["LO B x -0.1", "UP B x 1.5D+1"], {"x": "[-1/10, 15]"})
        self.reads(["UP B x 0.10000000000000000000000000000000000001"],
                   {"x": "[0, 10000000000000000000000000000000000001/100000000000000000000000000000000000000]"})
        self.reads(["UP B x 1e20"], {"x": "[0, 100000000000000000000]"})

    def test_dollarsInNamesAndAfterABound(self):
        self.reads(["UP B x 4 $ note", "FR y $ note"], {"x": "[0, 4]", "y": "(-inf, inf)"})
        self.reads(["UP $y 4   $ note"], {"x": "[0, inf)", "$y": "[0, 4]"}, columns=("x", "$y"))
        self.reads(["LI bnd               x$Essen_Dor@1100  0"], {"x$Essen_Dor@1100": "[0, inf) integer"},
                   columns=("x$Essen_Dor@1100",))

    def test_theFixedLayoutWithAndWithoutASetName(self):
        self.reads(["UP BND       x                 4.0", "LO           y                -2.5"],
                   {"x": "[0, 4]", "y": "[-5/2, inf)"})

    def test_theReaderUsesTheStandardLibraryAndNoFloat(self):
        with open(CHECKER) as f:
            code = "".join(f.read().split('"""')[2::2])  # without the doc strings
        self.assertLessEqual(set(re.findall(r"^(?:import|from) (\w+)", code, re.M)), {"re", "sys", "fractions", "json"})
        reader = code[:code.index("def dump(")]
        self.assertIsNone(re.search(r"\bfloat\(|\bmath\.|\bround\(|[0-9]\.[0-9]|\w / \w", reader))


if __name__ == "__main__":
    unittest.main()
