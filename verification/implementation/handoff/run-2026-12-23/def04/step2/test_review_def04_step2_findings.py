"""Findings of the review of DEF-04.2 (RHS, RANGES, the objective constant): each test is red
on the kit of step 2 and says by its name what should hold.

    python3 -I <this file>          (DEF04_SCRIPTS: another scripts folder)
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.environ.get("DEF04_SCRIPTS", os.path.join(HERE, "..", "pkg", "Scripts", "miplib"))

# x with cost 1; the rows g: x >= 0, l: x <= 0, e: x = 0 before RHS and RANGES; free2 is a second N row.
HEAD = """NAME t
ROWS
 N cost
 N free2
 G g
 L l
 E e
 E $r
COLUMNS
 x cost 1 g 1
 x l 1 e 1
 x $r 1
"""


class Case(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.folder, True)

    def dump(self, sections, head=HEAD, timeout=None):
        """(exit code, {row or `constant`: its text}, stderr) of `--dump` on head + sections + ENDATA."""
        path = os.path.join(self.folder, "t.mps")
        with open(path, "w", encoding="utf-8") as f:
            f.write(head + sections + "ENDATA\n")
        done = subprocess.run([sys.executable, "-I", os.path.join(SCRIPTS, "check_solution.py"), "--dump", path],
                              capture_output=True, text=True, timeout=timeout)
        return done.returncode, self.read(done.stdout), done.stderr

    @staticmethod
    def read(text):
        lines = {}
        for line in text.splitlines():
            if line.startswith("row "):
                _, name, _, interval = line.split(" ", 3)
                lines[name] = interval
            elif line.startswith("constant "):
                lines["constant"] = line.split()[1]
        return lines

    def row_test(self, old=None, new=None):
        """Whether the row's own test (m2.mps against m2.expected) is green, with `old` replaced
        by `new` in a copy of the checker."""
        with open(os.path.join(SCRIPTS, "check_solution.py"), encoding="utf-8") as f:
            source = f.read()
        if old is not None:
            self.assertEqual(source.count(old), 1, "the mutant's place is not in the checker")
            source = source.replace(old, new)
        path = os.path.join(self.folder, "mutant.py")
        with open(path, "w", encoding="utf-8") as f:
            f.write(source)
        done = subprocess.run([sys.executable, "-I", path, "--dump", os.path.join(SCRIPTS, "selftest", "m2.mps")],
                              capture_output=True, text=True)
        with open(os.path.join(SCRIPTS, "selftest", "m2.expected"), encoding="utf-8") as f:
            expected = f.read()
        return "".join(l + "\n" for l in done.stdout.splitlines() if re.match("(constant|row) ", l)) == expected


class ReviewDEF04Step2FindingTests(Case):
    def test_a_right_hand_side_or_range_on_the_section_line_is_read_or_refused(self):
        # CRITICAL. A line that starts in its first character with RHS or RANGES (a set of that
        # name, not indented) is taken for a section line and its pair is dropped without a word.
        # HiGHS 1.16.1 reads g >= 5; GLPK refuses the file; the checker then accepts x = 0.
        for sections, rows in (("RHS\n s l 10\nRHS g 5\n", "[5, inf)"),
                               ("RHS\n s g 5\nRANGES\nRANGES g 2\n", "[5, 7]")):
            with self.subTest(sections):
                code, read, _ = self.dump(sections)
                self.assertTrue(code == 2 or read.get("g") == rows, f"exit {code}, g {read.get('g')}")

    def test_a_second_set_is_refused_also_when_it_names_other_rows(self):
        # MEDIUM. The file's text says "a second set of right-hand sides is refused and not read
        # over the first"; only a row given twice is. Two sets with different rows are merged.
        for sections in ("RHS\n s1 l 10\n s2 g 5\n", "RHS\n s1 g 1\n s2 cost 9\n", "RANGES\n s1 g 1\n s2 l 9\n"):
            with self.subTest(sections):
                code, read, _ = self.dump(sections)
                self.assertEqual(code, 2, read)

    def test_a_value_with_five_thousand_digits_ends_with_exit_2_or_0_and_no_traceback(self):
        # MEDIUM. Python refuses to convert an integer of more than 4300 digits to or from text:
        # a ValueError, a traceback and exit 1, which is the code of a rejected point.
        for text in ("1e5000", "1e-5000", "0." + "1" * 5000):
            with self.subTest(text[:8]):
                code, _, said = self.dump(f"RHS\n s l {text}\n")
                self.assertIn(code, (0, 2), said[-120:])

    def test_the_rows_test_turns_red_when_a_number_goes_through_a_float(self):
        # MEDIUM. Every value of m2.expected is a dyadic fraction (5/2, 13/4, 7/4), which a double
        # holds exactly: "every number becomes a Fraction from its text" is not tested.
        self.assertFalse(self.row_test('Fraction(text.replace("d", "e").replace("D", "e"))',
                                       'Fraction(float(text.replace("d", "e").replace("D", "e")))'))

    def test_the_rows_test_turns_red_when_a_refusal_of_the_reader_is_taken_out(self):
        # LOW. No file of selftest/ has a row given twice, an unknown row or a value on a second
        # N row in RHS or RANGES.
        twice = ('        if key in target:\n            raise Unreadable(f"{where}: the row {row} is given twice in {section}")\n', "")
        unknown = ('        if not m.is_row(row):\n            raise Unreadable(f"{where}: the row {row} is not in ROWS")\n        key = m.row_index.get(row, OBJECTIVE)',
                   "        if not m.is_row(row):\n            continue\n        key = m.row_index.get(row, OBJECTIVE)")
        dropped = ("        if row in m.dropped:\n            continue\n        if not m.is_row(row):", "        if not m.is_row(row):")
        for name, mutant in (("twice", twice), ("unknown", unknown), ("dropped", dropped)):
            with self.subTest(name):
                self.assertFalse(self.row_test(*mutant))

    def test_a_script_of_the_package_compares_the_dump_with_m2_expected(self):
        # LOW. The comparison was made by hand in the author's log; no script holds it.
        callers = []
        for folder, _, names in os.walk(SCRIPTS):
            for name in names:
                if name.endswith((".sh", ".py")):
                    with open(os.path.join(folder, name), encoding="utf-8", errors="replace") as f:
                        if re.search(r"m2\.expected|\.expected\b", f.read()):
                            callers.append(name)
        self.assertNotEqual(callers, [])

    def test_a_second_value_of_a_dropped_n_row_is_refused(self):
        # LOW. "A row given twice in one of the two sections: exit 2" is not so for an N row after
        # the first (the package's reader refuses it). No verdict depends on it.
        code, _, _ = self.dump("RHS\n s free2 1\n s free2 2\n")
        self.assertEqual(code, 2)

    def test_a_comment_after_two_pairs_may_start_with_the_name_of_a_row(self):
        # LOW. No name can stand after two pairs; the package's reader drops the comment there.
        code, read, said = self.dump("RHS\n s g 5 l 6 $r is another row\n")
        self.assertEqual((code, read.get("g"), read.get("l")), (0, "[5, inf)", "(-inf, 6]"), said)

    def test_an_infinite_right_hand_side_is_read_as_no_bound(self):
        # LOW. The package's reader takes `inf`; step 3 reads it in BOUNDS; RHS refuses it.
        code, read, said = self.dump("RHS\n s l inf\n")
        self.assertEqual((code, read.get("l")), (0, "(-inf, inf)"), said)

    def test_a_huge_exponent_ends_within_ten_seconds(self):
        # LOW. Fraction("1e99999999") builds the integer 10**99999999 (`number`, a line of step 1).
        try:
            self.dump("RHS\n s l 1e99999999\n", timeout=10)
        except subprocess.TimeoutExpired:
            self.fail("no answer after 10 seconds")


if __name__ == "__main__":
    unittest.main()
