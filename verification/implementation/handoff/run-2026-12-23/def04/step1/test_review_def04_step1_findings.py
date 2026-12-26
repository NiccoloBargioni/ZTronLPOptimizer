"""Findings of the review of row DEF-04.1 (the reader's part 1): one bare failing test each.

    python3 -I test_review_def04_step1_findings.py        (`-I -m unittest <file>` does not find it: -I leaves this folder off the path)
    DEF04_SCRIPTS=<folder of check_solution.py> selects other scripts.
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.environ.get("DEF04_SCRIPTS", os.path.join(HERE, "..", "pkg", "Scripts", "miplib"))
HEAD = "NAME m\nROWS\n N  cost\n L  c1\n G  c2\nCOLUMNS\n"


def dump(text, timeout=30, scripts=SCRIPTS):
    """(exit code or 'time-out', stdout lines, stderr lines) of --dump on a file with `text`."""
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "model.mps")
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        try:
            done = subprocess.run([sys.executable, "-I", os.path.join(scripts, "check_solution.py"), "--dump", path],
                                  capture_output=True, text=True, timeout=timeout)
        except subprocess.TimeoutExpired:
            return "time-out", [], []
    return done.returncode, done.stdout.splitlines(), done.stderr.splitlines()


def selftests_pass(scripts):
    """Whether every self-test the scripts' folder has is green: the counts of row 1's command,
    the .expected files of rows 2 and 3 and selftest-check.sh, as far as they exist."""
    folder = os.path.join(scripts, "selftest")

    def lines(model):
        return subprocess.run([sys.executable, "-I", os.path.join(scripts, "check_solution.py"), "--dump",
                               os.path.join(folder, model)], capture_output=True, text=True).stdout.splitlines()

    said = lines("m1.mps")
    if not all(line in said for line in ("rows 3", "columns 4 (2 integer)", "entries 9")):
        return False
    for name in sorted(os.listdir(folder)):
        if name.endswith(".expected"):
            with open(os.path.join(folder, name)) as f:
                said = lines(name.replace(".expected", ".mps"))
                if not all(line in said for line in f.read().splitlines()):
                    return False
    script = os.path.join(scripts, "selftest-check.sh")
    return not os.path.exists(script) or subprocess.run(["bash", script], capture_output=True).returncode == 0


class ReviewDEF04Step1FindingTests(unittest.TestCase):
    # medium
    def test_aNumberOfMoreThan4300DigitsIsReadOrEndsWithExit2(self):
        """Python's limit on int(text) raises ValueError, which main does not catch: a traceback
        and exit 1, the code that means "rejected" from row DEF-04.5 on."""
        code, _, err = dump(HEAD + "    x  c1  0." + "3" * 5000 + "\nENDATA\n")
        self.assertIn(code, (0, 2), err[-1:])
        self.assertLessEqual(len(err), 1, "one line on stderr")

    # medium
    def test_aReaderThatLosesTheSenseTurnsASelftestRed(self):
        """OBJSENSE is in the row; no self-test compares the sense that was read, and the store
        of row DEF-04.8 takes "better" from it."""
        survivors = []
        for name, old, new in (
                ("MAX read as min", '"MAX": "max", "MAXIMIZE": "max"', '"MAX": "min", "MAXIMIZE": "min"'),
                ("the word on the section line ignored", "if len(fields) > 1:\n                        m.sense",
                 "if False:\n                        m.sense")):
            with tempfile.TemporaryDirectory() as folder:
                shutil.copytree(os.path.join(SCRIPTS, "selftest"), os.path.join(folder, "selftest"))
                if os.path.exists(os.path.join(SCRIPTS, "selftest-check.sh")):
                    shutil.copy(os.path.join(SCRIPTS, "selftest-check.sh"), folder)
                with open(os.path.join(SCRIPTS, "check_solution.py")) as f:
                    source = f.read()
                self.assertEqual(source.count(old), 1, f"premise: the text of the mutant '{name}'")
                with open(os.path.join(folder, "check_solution.py"), "w") as f:
                    f.write(source.replace(old, new))
                if selftests_pass(folder):
                    survivors.append(name)
        self.assertEqual(survivors, [])

    # low
    def test_aCommentAfterTwoPairsMayStartWithTheNameOfARow(self):
        """After two pairs no name can stand, so a `$` field there is a comment whatever its text
        (MPSFormat.droppingComment, COLUMNS position 5). The reader keeps it as a row's name and
        refuses the line."""
        code, out, err = dump("NAME m\nROWS\n N cost\n L c1\n G c2\n L $r\nCOLUMNS\n"
                              "    x  c1  1  c2  2  $r has no entry\nENDATA\n")
        self.assertEqual(code, 0, err)
        self.assertIn("entries 2", out)

    # low
    def test_aHugeExponentIsRefusedAndNotExpanded(self):
        """`1e30000000` is expanded to an integer of 30 million digits (more than 10 s of CPU;
        an exponent ten times larger takes the memory too)."""
        code, _, err = dump(HEAD + "    x  c1  1e30000000\nENDATA\n", timeout=12)
        self.assertEqual(code, 2, err)

    # low
    def test_theFixedLayoutIsReadWhereANameHoldsABlank(self):
        """§13.4 asks for "fixed and free format"; the package reads this file by its columns."""
        code, out, err = dump("NAME          FIXED\nROWS\n N  COST\n L  ROW 1\nCOLUMNS\n"
                              "    COL 1     COST               1.0   ROW 1              2.0\nENDATA\n")
        self.assertEqual(code, 0, err)
        self.assertIn("entries 1", out)

    # low
    def test_theSectionOBJSECTIsRead(self):
        """§13.4 asks for "the sections the package reads"; MPSFormat reads OBJSECT (the name of
        the objective row)."""
        code, out, err = dump("NAME m\nOBJSECT\n    second\nROWS\n N first\n N second\n L c1\nCOLUMNS\n"
                              "    x  first  1  second  2\n    x  c1  1\nENDATA\n")
        self.assertEqual(code, 0, err)
        self.assertIn("objective second", out)


if __name__ == "__main__":
    unittest.main()
