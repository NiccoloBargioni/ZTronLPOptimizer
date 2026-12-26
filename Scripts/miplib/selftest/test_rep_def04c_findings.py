"""Findings met during the second repair of the verdict rules (test_rep_def04c_verdict.py), outside
its brief and not repaired. Each test fails as the scripts are and is named by what should hold.

    python3 -I <this file>      (DEF04_SCRIPTS: the folder of the scripts)
"""
import importlib.util, os, sys, unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.abspath(os.environ.get("DEF04_SCRIPTS") or os.path.join(HERE, ".."))
spec = importlib.util.spec_from_file_location("verdict", os.path.join(SCRIPTS, "verdict.py"))
verdicts = importlib.util.module_from_spec(spec)
spec.loader.exec_module(verdicts)


class RepDEF04cFindingTests(unittest.TestCase):

    def test_an_answer_that_no_reference_judges_is_not_marked_as_a_contradiction(self):
        """Low: no stored record has one. Without a value or a proof in the reference (`=unkn=`),
        `infeasible`, `unbounded` and `infeasibleOrUnbounded` read "✗" in the cell, while their
        category is `unchecked` and no count has them as wrong. Repair seen: the mark by the
        category, "?"."""
        for status in ("infeasible", "unbounded", "infeasibleOrUnbounded"):
            for lp_engine in (False, True):
                text, category = verdicts.verdict({"status": status, "wall": 1.0}, verdicts.Reference("unkn", None, "min", 5, lp_engine), None)
                self.assertEqual(category, "unchecked")
                self.assertNotIn("✗", text)

    def test_a_proven_optimum_is_not_accused_where_the_reference_is_not_exact(self):
        """Low: no stored record has one. miplib2017-v37.solu has shiftreg5-1 as `=opt=
        520.2562364680399`, and every exact point of its relaxation is worth at least 520.839888
        (see `SHIFTREG_OPTIMAL` in test_rep_def04c_verdict.py). A search that returned a point of
        that value would have a proven optimum, and the cell says "✗". Repairs seen: a corrected
        reference for such an instance beside the .solu file; or, within one run, no "✗" on the
        reference alone where an LP engine has a conflict with it."""
        record = {"status": "optimal", "wall": 1.0, "objective": 520.839888, "violationBounds": 0, "violationRows": 0, "integrality": 0,
                  "checker": {"accepted": True, "reasons": [], "objective": 520.839888}}
        text, category = verdicts.verdict(record, verdicts.Reference("opt", 520.2562364680399, "min", 10608, False), record["checker"])
        self.assertNotIn("✗", text)
        self.assertNotEqual(category, "wrong")


if __name__ == "__main__":
    unittest.main()
