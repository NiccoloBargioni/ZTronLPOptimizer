"""Findings of the review of DEF-04.3 (the BOUNDS reader of check_solution.py): one bare failing
test per finding, red until it is repaired.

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


def failures_of_the_steps_own_checks(scripts):
    """What the group's own expectations say about the checker in the folder `scripts`: every
    `selftest/<m>.expected` against the dump of `<m>.mps` (the lines of the kinds the expected
    file has), the three lines of row DEF-04.1 on m1, the SC file, and selftest-check.sh where
    the folder has it."""
    checker, folder, failed = os.path.join(scripts, "check_solution.py"), os.path.join(scripts, "selftest"), []
    for name in sorted(os.listdir(folder)):
        if name.endswith(".expected"):
            with open(os.path.join(folder, name)) as f:
                expected = f.read().splitlines()
            kinds = {line.split()[0] for line in expected}
            got = dump_file(os.path.join(folder, name[:-len(".expected")] + ".mps"), checker).stdout.splitlines()
            if [line for line in got if line.split()[0] in kinds] != expected:
                failed.append(name)
    got = dump_file(os.path.join(folder, "m1.mps"), checker).stdout.splitlines()
    if not {"rows 3", "columns 4 (2 integer)", "entries 9"} <= set(got):
        failed.append("m1, the lines of row DEF-04.1")
    r = dump_file(os.path.join(folder, "m3-sc.mps"), checker)
    if r.returncode != 2 or "line 12" not in r.stderr:
        failed.append("m3-sc")
    script = os.path.join(scripts, "selftest-check.sh")
    if os.path.exists(script) and subprocess.run(["bash", script], capture_output=True).returncode != 0:
        failed.append("selftest-check.sh")
    return failed


class ReviewDEF04Step3FindingTests(unittest.TestCase):
    maxDiff = None

    def checks_of_a_mutant(self, old, new):
        with tempfile.TemporaryDirectory() as folder:
            scripts = os.path.join(folder, "miplib")
            shutil.copytree(SCRIPTS, scripts, ignore=shutil.ignore_patterns(".build", "Sources"))
            path = os.path.join(scripts, "check_solution.py")
            with open(path) as f:
                source = f.read()
            self.assertEqual(source.count(old), 1, "the mutated line is not in the checker as reviewed")
            self.assertEqual(failures_of_the_steps_own_checks(scripts), [], "the unchanged checker must pass")
            with open(path, "w") as f:
                f.write(source.replace(old, new))
            return failures_of_the_steps_own_checks(scripts)

    def test_theGroupsChecksNoticeWhenTheDefaultOfMarkerIntegerColumnsIsGone(self):
        # high: without the default a binary of a1c1s1, qap10 or eil33-2 may be 2, and nothing turns red
        self.assertNotEqual(self.checks_of_a_mutant("for j in m.integer - m.bounded:", "for j in ():"), [],
                            "the default [0, 1] can be deleted and every check of the group stays green")

    def test_aSecondSetOfBoundsIsNotReadOverTheFirst(self):
        # medium: set B1 says x <= 4; the reader of RHS refuses the same situation
        code, columns, _, _ = dump(model(["UP B1 x 4", "UP B2 x 10"]))
        self.assertTrue(code == 2 or columns.get("x") == "[0, 4]", f"exit {code}, x is {columns.get('x')}")

    def test_theStepsCheckNoticesWhenPLDoesNothing(self):
        # medium: m3's `pl` has no upper bound before its PL line
        self.assertNotEqual(self.checks_of_a_mutant('elif kind == "PL":\n        m.upper[j] = None',
                                                    'elif kind == "PL":\n        pass'), [])

    def test_theStepsCheckNoticesWhenFRLeavesTheUpperBound(self):
        # medium: m3's `fr` has no upper bound before its FR line
        self.assertNotEqual(self.checks_of_a_mutant("m.lower[j] = m.upper[j] = None", "m.lower[j] = None"), [])

    def test_theHeadersSentenceOnUpperBoundsBelowZeroHoldsForUI(self):
        # medium (a false sentence): "An upper bound below zero that is the first bound line of its
        # column also removes the lower bound 0"; UI "sets its upper bound" and does not remove it
        with open(CHECKER) as f:
            text = " ".join(f.read().split('"""')[1].split())
        code, columns, _, _ = dump(model(["UI B x -5"]))
        says = "An upper bound below zero that is the first bound line of its column also removes the lower bound 0" in text
        self.assertTrue(not says or columns.get("x") == "(-inf, -5] integer", f"exit {code}, x is {columns.get('x')}")

    def test_aFreeBoundWhoseThirdFieldIsNeitherAColumnNorANumberIsRefused(self):
        # low: `FR x zz` is a set x and a column zz that COLUMNS does not have; it frees x
        code, columns, _, _ = dump(model(["FR x zz"]))
        self.assertEqual(code, 2, f"x is {columns.get('x')}")

    def test_aCommentAfterAFullBoundMayStartWithTheNameOfAColumn(self):
        # low: no name belongs after the number; the package's reader documents and drops this comment
        code, columns, _, err = dump(model(["UP B x 4 $y note"], columns=("x", "$y")))
        self.assertEqual((code, columns.get("x")), (0, "[0, 4]"), err)

    def test_aSetNameMayStartWithADollar(self):
        # low: field 2 is no place of a comment; the package's reader and HiGHS read the bound
        code, columns, _, err = dump(model(["UP $B x 4"]))
        self.assertEqual((code, columns.get("x")), (0, "[0, 4]"), err)

    def test_aBoundOfMoreDigitsThanPythonPrintsIsNoTraceback(self):
        # low: exit 1 is "rejected" from step 5 on; a file is read (0) or refused with a line (2)
        code, _, _, err = dump(model(["UP B x 1e5000"]))
        self.assertTrue(code in (0, 2) and "Traceback" not in err, f"exit {code}: {err[-200:]}")


if __name__ == "__main__":
    unittest.main()
