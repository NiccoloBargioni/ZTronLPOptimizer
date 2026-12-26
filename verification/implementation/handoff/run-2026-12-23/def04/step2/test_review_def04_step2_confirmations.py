"""Confirmations of the review of DEF-04.2 (RHS, RANGES, the objective constant): what was
checked and found right; green on the kit of step 2.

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


CORPORA = os.path.join(HERE, "..", "pkg", ".corpora")


class ReviewDEF04Step2ConfirmationTests(Case):
    def expect(self, sections, head=HEAD, **rows):
        code, read, said = self.dump(sections, head)
        self.assertEqual(code, 0, said)
        for name, interval in rows.items():
            self.assertEqual(read[name], interval, name)

    def refused(self, sections, line, word):
        code, _, said = self.dump(sections)
        self.assertEqual(code, 2, said)
        self.assertEqual(len(said.splitlines()), 1, said)
        self.assertIn(f"line {line}:", said)
        self.assertIn(word, said)

    def test_the_rows_own_command_gives_m2_expected(self):
        self.assertTrue(self.row_test())

    def test_a_range_of_each_sign_on_each_type_at_values_no_double_holds(self):
        self.expect("RHS\n s g 0.1 l 0.7\n s e -0.1\nRANGES\n s g .3 l 1D-1\n s e -2.5d+0\n",
                    g="[1/10, 2/5]", l="[3/5, 7/10]", e="[-13/5, -1/10]")
        self.expect("RHS\n s g 0.1 l 0.7\n s e -0.1\nRANGES\n s g -.3 l -1D-1\n s e +2.5E0\n",
                    g="[1/10, 2/5]", l="[3/5, 7/10]", e="[-1/10, 12/5]")

    def test_a_range_without_a_right_hand_side_starts_at_zero(self):
        self.expect("RANGES\n s g 1 l 2\n s e -3\n", g="[0, 1]", l="[-2, 0]", e="[-3, 0]")

    def test_a_range_of_zero_or_minus_zero_on_an_equality_is_the_equality(self):
        self.expect("RHS\n s e 1\nRANGES\n s e 0\n", e="[1, 1]")
        self.expect("RHS\n s e 1\nRANGES\n s e -0.0\n", e="[1, 1]")

    def test_the_constant_is_minus_the_objectives_right_hand_side_in_both_senses(self):
        self.expect("RHS\n s g 1 cost -0.3\n", constant="3/10")
        self.expect("RHS\n cost 7\n", HEAD.replace("ROWS\n", "OBJSENSE\n    MAX\nROWS\n"), constant="-7")

    def test_ranges_and_values_on_n_rows_change_nothing(self):
        self.expect("RHS\n s free2 9\nRANGES\n s cost 5 free2 3\n", constant="0", g="[0, inf)", l="(-inf, 0]", e="[0, 0]")

    def test_the_sections_may_come_twice_and_in_any_order(self):
        self.expect("RANGES\n s g 1\nRHS\n s g 5\nRANGES\n s l 2\nRHS\n s l 6\n", g="[5, 6]", l="[4, 6]")

    def test_the_fixed_layout_with_a_blank_set_name(self):
        self.expect("RHS\n    %-8s  %-8s  %12s   %-8s  %12s\n    %-8s  %-8s  %12s\n"
                    % ("", "g", "5.", "l", "6.", "RHS", "e", "-7.E-1"), g="[5, inf)", l="(-inf, 6]", e="[-7/10, -7/10]")

    def test_comments_after_the_pairs_and_a_row_named_with_a_dollar(self):
        self.expect("RHS\n s g 5 $ c\n l 6 $x y z\n $r 4 $ $r 5\nRANGES\n s $r 2 e 3 $ x\n",
                    g="[5, inf)", l="(-inf, 6]", e="[0, 3]", **{"$r": "[4, 6]"})

    def test_malformed_lines_are_refused_with_their_line(self):
        self.refused("RHS\n s1 g 1\n s2 g 9\n", 15, "twice in RHS")
        self.refused("RANGES\n s g 1 g 2\n", 14, "twice in RANGES")
        self.refused("RHS\n s cost 1\n s cost 2\n", 15, "twice in RHS")
        self.refused("RHS\n s zz 5\n", 14, "zz is not in ROWS")
        self.refused("RHS\n s\n", 14, "one or two pairs")
        self.refused("RHS\n s g 5 l 4 e\n", 14, "one or two pairs")
        self.refused("RHS\n s g $5\n", 14, "is not a number")
        for text in ("nan", "1_0", "0x1p3", "1,5", "\u0665", "1e", "--1"):
            self.refused(f"RHS\n s g {text}\n", 14, "is not a number")

    def test_a_value_of_1e30_is_that_number_exactly(self):
        self.expect("RHS\n s l 1e+30\n", l="(-inf, 1" + "0" * 30 + "]")

    def test_the_checker_imports_the_standard_library_only_and_has_no_float(self):
        with open(os.path.join(SCRIPTS, "check_solution.py"), encoding="utf-8") as f:
            source = f.read()
        imported = set(re.findall(r"^\s*(?:import|from) (\w+)", source, re.M))
        self.assertLessEqual(imported, {"re", "sys", "fractions", "json"})
        self.assertEqual(re.findall(r"\bfloat\(|\bmath\.|[\w)] / [\w(]", source), [])

    def test_the_rows_test_turns_red_for_these_mutants(self):
        sign = "return (b, b + r) if r >= 0 else (b + r, b)"
        for old, new in (("return -self.rhs.get(OBJECTIVE", "return self.rhs.get(OBJECTIVE"),
                         ("b + abs(r))", "b + r)"),
                         ("b - abs(r)), b", "b - r), b"),
                         (sign, "return b, b + abs(r)"),
                         (sign, "return b, b"),
                         ("if len(fields) % 2 == 1:\n        fields = fields[1:]  # the set name",
                          "if len(fields) != 4:\n        fields = fields[1:]"),
                         ('target = m.rhs if section == "RHS" else m.ranges', "target = m.rhs"),
                         ("without_comment(fields, 1, m.is_row), where)", "fields, where)")):
            with self.subTest(new):
                self.assertFalse(self.row_test(old, new))

    def test_real_files_read_as_their_text_says(self):
        # The sides of rows from a second reading of the text (from the right end of each line,
        # with Decimal), BOUNDS cut out. 58 files were read so for the report; these are 13.
        import gzip
        import zipfile
        from decimal import Decimal
        from fractions import Fraction
        archive = os.path.join(CORPORA, "miplib2017", "collection.zip")
        folder = os.path.join(CORPORA, "miplib3")
        if not (os.path.exists(archive) and os.path.isdir(folder)):
            self.skipTest("no corpus")
        texts = {}
        with zipfile.ZipFile(archive) as z:
            for name in ("dsbmip", "mod011", "mad", "gt2", "22433"):
                texts[name] = gzip.decompress(z.read(name + ".mps.gz")).decode("latin-1")
        for name in ("egout", "enigma", "flugpl", "lseu", "misc03", "mod008", "p0033", "p0201"):
            with open(os.path.join(folder, name + ".mps"), encoding="latin-1") as f:
                texts[name] = f.read()
        for name, text in texts.items():
            section, objective, kinds, kept = None, None, [], []
            given = {"RHS": {}, "RANGES": {}}
            for line in text.splitlines():
                if line[:1] not in (" ", "\t", "*", ""):
                    section = line.split()[0]
                if section in ("BOUNDS", "ENDATA"):
                    continue
                kept.append(line)
                w = line.split()
                if line[:1] != " " or not w:
                    continue
                if section == "ROWS":
                    if w[0] == "N":
                        objective = objective or w[1]
                    else:
                        kinds.append((w[1], w[0]))
                while section in given and len(w) >= 2:
                    given[section][w[-2]] = Decimal(w[-1])
                    w = w[:-2]
            expected = {"constant": str(Fraction(-given["RHS"].get(objective, Decimal(0))))}
            for row, kind in kinds:
                b, r = Fraction(given["RHS"].get(row, 0)), given["RANGES"].get(row)
                r = None if r is None else Fraction(r)
                low = None if kind == "L" else b
                up = None if kind == "G" else b
                if r is not None and (kind == "G" or kind == "E" and r >= 0):
                    up = b + abs(r)
                elif r is not None:
                    low = b - abs(r)
                expected[row] = ("(-inf" if low is None else f"[{low}") + ", " + ("inf)" if up is None else f"{up}]")
            with self.subTest(name):
                code, read, said = self.dump("", "\n".join(kept) + "\n")
                self.assertEqual(code, 0, said)
                self.assertEqual(read, expected)


if __name__ == "__main__":
    unittest.main()
