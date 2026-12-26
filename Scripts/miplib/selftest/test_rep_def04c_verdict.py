"""Tests of the second repair of the verdict rules (the group review of DEF-04, findings F5, F6 and F8,
and F9, met during that repair): what an LP engine's answer on the relaxation of an integer model
says about the model, under each kind of reference, and a claim that came with no point. The healthy
cells stand beside the defects, and every cell of the rule is written out in `TABLE`.

    python3 -I <this file>      (DEF04_SCRIPTS: the folder of the scripts)

What decides the cells of a relaxation, for a model P with integer columns and its relaxation R:
every point of P is a point of R, so R without a point leaves P without one, and the optimum of R is
no worse than any point of P; where P is unbounded, so is R; a point of P and a ray of R make P
unbounded (`mi_unbounded_of_point_and_ray` in verification/lean/UnboundedInteger.lean); and R may be
unbounded where P has no point at all (`u4b_infeasible` there: x, y binary, z >= 0 whole, 2x + 2y = 1, min -z).
An optimum of R worse than the value of the reference is therefore a conflict: the answer or the
reference is not exact, and both have happened (`SC35_OPTIMAL`, `SHIFTREG_OPTIMAL`).
"""
import contextlib, importlib.util, io, json, os, shutil, sys, tempfile, unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.abspath(os.environ.get("DEF04_SCRIPTS") or os.path.join(HERE, ".."))
DUAL, IPM, BBDUAL = "Simplex(.dual)", "InteriorPoint()", "BranchAndBound(engine: Simplex(.dual))"
STOPPED = "feasible(stoppedBy: timeLimit)"
CONFLICT = "? (conflict with the reference)"

# Records of real runs, shortened to the fields the verdict reads.
# The first sweep (2026-11-28), of HEAD: the interior point on three models that miplib2017-v37.solu
# has as `=inf=`. On misc04inf both simplex engines of the same sweep have an optimum of the
# same relaxation, 2656.424: "infeasible or unbounded" was wrong there.
INFEASIBLE_MODELS = {
    "misc04inf": (30, {"strategy": IPM, "status": "infeasibleOrUnbounded", "wall": 0.06969024999852991}),
    "control30-5-10-4": (150, {"strategy": IPM, "status": "infeasibleOrUnbounded", "wall": 0.012534791996586137}),
    "neos-3631363-vilnia": (755, {"strategy": IPM, "status": "infeasibleOrUnbounded", "wall": 5.553997707989765}),
}
# supportcase35, a minimization with 576 integer columns, `=best= -448327.524278849`. Its relaxation
# is unbounded (HiGHS 1.16.1: with its presolve, without it, and by its interior point).
SUPPORTCASE35 = ("best", -448327.524278849, "min", 576, True)
# 2026-12-23, label sc35: an "optimum" worse than the known point. The engine is wrong here.
SC35_OPTIMAL = {
    "strategy": DUAL, "status": "optimal", "objective": -76799.99999999997, "bound": -76799.99999999997, "wall": 66.88671929191332,
    "violationBounds": 4.383306835024261e-31, "violationRows": 3.375077994860476e-14, "integrality": 0.33333333333333337,
    "solution": "supportcase35.dual.sol",
    "checker": {"accepted": False, "reasons": ["integrality"], "objective": -76800.0, "bound": 4.383306835024261e-31,
                "row": 3.8e-14, "integrality": 0.33333333333333337, "reported": -76799.99999999997, "status": "optimal"}}
# 2026-11-28, the first sweep, of the tree of that day: the right answer.
SC35_UNBOUNDED = {
    "strategy": DUAL, "status": "unbounded", "wall": 21.19208237499697, "violationBounds": 7.742699949489765e-13,
    "violationRows": 7.238654120556021e-13, "integrality": 0.333333333333816}

# shiftreg5-1, a minimization with 10,608 integer columns, `=opt= 520.2562364680399`; the interior point
# of the first sweep, 2026-11-28. The engine is right here and the reference is not exact: every point of
# the relaxation is worth at least 32552493/62500 = 520.839888 (exact, from the row multipliers of
# HiGHS 1.16.1 rounded to 10 decimals), so no point of the model is worth the reference's value; its own
# point meets the rows to a tolerance only. (A search that gives the true optimum of this model would be
# a "✗": that is for the reference to be corrected, no rule can tell.)
SHIFTREG5_1 = ("opt", 520.2562364680399, "min", 10608, True)
SHIFTREG_OPTIMAL = {
    "strategy": IPM, "status": "optimal", "objective": 520.8398881238346, "bound": 520.8398881238346, "wall": 60.024722667003516,
    "violationBounds": 0, "violationRows": 3.730882269792346e-11, "integrality": 0.4535809944665071}

# The whole rule, for a point the checker accepts: the answer, then the cell of a search (or of an LP
# engine on a model without integer columns) and the cell of a relaxation. A value of a reference is
# 100; "better" and "worse" are 7 from it in the model's sense.
TABLE = {
    "opt": {
        ("optimal", "equal"): ("✓", "✓ bound"), ("optimal", "better"): ("✗", "✓ bound"), ("optimal", "worse"): ("✗", CONFLICT),
        (STOPPED, "equal"): ("⏱", "⏱"), (STOPPED, "better"): ("✗", "⏱"), (STOPPED, "worse"): ("⏱", "⏱"),
        ("infeasible", None): ("✗", "✗"), ("unbounded", None): ("✗", "✗"), ("infeasibleOrUnbounded", None): ("✗", "✗")},
    "best": {
        ("optimal", "equal"): ("≈", "✓ bound"), ("optimal", "better"): ("↑", "✓ bound"), ("optimal", "worse"): ("✗", CONFLICT),
        (STOPPED, "equal"): ("⏱", "⏱"), (STOPPED, "better"): ("⏱", "⏱"), (STOPPED, "worse"): ("⏱", "⏱"),
        ("infeasible", None): ("✗", "✗"), ("unbounded", None): ("✗", "↑"), ("infeasibleOrUnbounded", None): ("✗", "↑")},
    "inf": {
        ("optimal", "equal"): ("✗", "?"), (STOPPED, "equal"): ("✗", "?"),
        ("infeasible", None): ("✓", "✓"), ("unbounded", None): ("✗", "?"), ("infeasibleOrUnbounded", None): ("✓", "?")},
    "unbd": {
        ("optimal", "equal"): ("✗", "✗"), (STOPPED, "equal"): ("?", "?"),
        ("infeasible", None): ("✗", "✗"), ("unbounded", None): ("✓", "✓"), ("infeasibleOrUnbounded", None): ("✓", "✓")},
    "unkn": {("optimal", "equal"): ("?", "?"), (STOPPED, "equal"): ("?", "?")},
}
CATEGORY = {"✓": "ok", "✓ bound": "ok", "≈": "ok", "✗": "wrong", CONFLICT: "conflict", "⏱": "stopped", "↑": "claim", "?": "unchecked"}


def module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


class RepDEF04cVerdictTests(unittest.TestCase):

    def setUp(self):
        self.v = module("verdict", os.path.join(SCRIPTS, "verdict.py"))
        self.panel = module("panel", os.path.join(SCRIPTS, "run-panel.py"))

    def record(self, status, objective=None, point=True, checker="accepted", **more):
        """A record as the runner writes it; `checker`: "accepted", a list of reasons, None (never asked)."""
        r = {"status": status, "wall": 1.0, **more}
        if objective is not None:
            r["objective"] = objective
        if point:
            r.update(violationBounds=0, violationRows=0, integrality=0)
            if checker is not None:
                r["checker"] = {"accepted": checker == "accepted", "reasons": [] if checker == "accepted" else checker, "objective": objective}
        return r

    def judged(self, record, kind, value=None, sense="min", integers=5, lp_engine=True):
        """(the cell without the seconds, category, the class count) of one record."""
        text, category = self.v.verdict(record, self.v.Reference(kind, value, sense, integers, lp_engine), record.get("checker"))
        return text.rsplit(" ", 1)[0], category, self.panel.bucket(record, category, lp_engine, integers)

    # The whole table.

    def test_everyCellOfTheRuleIsTheOneOfTheTable(self):
        seen = 0
        for sense in ("min", "max"):
            step = 7 if sense == "max" else -7
            for kind, row in TABLE.items():
                value = 100.0 if kind in ("opt", "best") else None
                for (status, relation), (own, relaxed) in row.items():
                    objective = None if relation is None else 100.0 + {"equal": 0, "better": step, "worse": -step}[relation]
                    for integers, lp_engine, mark in ((5, False, own), (0, False, own), (0, True, own), (5, True, relaxed)):
                        said = status if objective is None else f"{objective:g}"
                        for point in ((True,) if objective is not None else (True, False)):
                            got = self.judged(self.record(status, objective, point), kind, value, sense, integers, lp_engine)
                            self.assertEqual(got[:2], (f"{said} {mark}", CATEGORY[mark]), (kind, status, relation, sense, integers, lp_engine))
                            seen += 1
        self.assertEqual(seen, 2 * 4 * (18 + 2 * 12))  # senses, who answers, answers with an objective and without

    # F5: a relaxation without a best point, of a model without a point.

    def test_anUnboundedRelaxationOfAModelProvedInfeasibleIsNotJudged(self):
        for sense in ("min", "max"):
            for point in (True, False):  # the simplex returns the vertex its ray starts from
                got = self.judged(self.record("unbounded", point=point), "inf", sense=sense)
                self.assertEqual(got, ("unbounded ?", "unchecked", "nothing"))

    def test_unboundedOnAModelWithoutAPointStaysAContradictionWhereItIsAnAnswerOnTheModel(self):
        """A search answers for the model itself, and so does an LP engine on a model without integer
        columns: "unbounded" claims that it has points."""
        for integers, lp_engine in ((5, False), (0, False), (0, True)):
            self.assertEqual(self.judged(self.record("unbounded"), "inf", integers=integers, lp_engine=lp_engine)[:2], ("unbounded ✗", "wrong"))

    # F9: "infeasible or unbounded" of a relaxation says nothing about a model proved infeasible.

    def test_infeasibleOrUnboundedOfARelaxationIsNoTickOnAModelProvedInfeasible(self):
        for name, (integers, record) in INFEASIBLE_MODELS.items():
            got = self.judged(record, "inf", integers=integers)
            self.assertEqual(got, ("infeasibleOrUnbounded ?", "unchecked", "nothing"), name)

    def test_anInfeasibleRelaxationProvesTheModelInfeasibleAndKeepsItsTick(self):
        """Healthy: a relaxation without a point leaves the model without one, so this answer of an
        LP engine is one about the model, and the reference confirms it."""
        self.assertEqual(self.judged(self.record("infeasible"), "inf"), ("infeasible ✓", "ok", "solved"))
        self.assertEqual(self.judged(self.record("infeasible"), "opt", 100.0)[:2], ("infeasible ✗", "wrong"))

    def test_infeasibleOrUnboundedKeepsItsTickWhereTheReferenceProvesIt(self):
        """Healthy: of a search on a model proved infeasible, and of either on one proved unbounded
        (the relaxation of an unbounded model is unbounded)."""
        self.assertEqual(self.judged(self.record("infeasibleOrUnbounded"), "inf", lp_engine=False)[1], "ok")
        for lp_engine in (True, False):
            self.assertEqual(self.judged(self.record("infeasibleOrUnbounded"), "unbd", lp_engine=lp_engine)[1], "ok")

    # F6: the optimum of a relaxation, and the value of a point of the model.

    def test_aRelaxationsOptimumWorseThanTheReferenceIsAConflictAndNoTick(self):
        """Neither "✓ bound" nor "✗": one of the two is not exact, and the rule cannot tell which."""
        for kind in ("best", "opt"):
            for sense, worse in (("min", 107.0), ("max", 93.0)):
                for checker in (["integrality"], "accepted", None):
                    got = self.judged(self.record("optimal", worse, checker=checker), kind, 100.0, sense)
                    self.assertEqual(got, (f"{worse:g} {CONFLICT}", "conflict", "conflict"))
            # at the limit of the rule, 1e-4 * max(1, |v|) + 1e-6, and with a value below 0
            for value, limit in ((100.0, 1e-2 + 1e-6), (0.5, 1e-4 + 1e-6), (-3000.0, 0.3 + 1e-6)):
                for sense, sign in (("min", 1), ("max", -1)):
                    for part, category in ((0.99, "ok"), (1.01, "conflict")):
                        got = self.judged(self.record("optimal", value + sign * part * limit), kind, value, sense)
                        self.assertEqual(got[1], category, (kind, value, sense, part))

    def test_theRelaxationOfSupportcase35WasNoBoundInARealRun(self):
        """Defect: the record that the false tick covered, -76800 for the relaxation of a
        minimization that has a point worth -448327.52. The fault is the engine's."""
        self.assertEqual(self.judged(SC35_OPTIMAL, *SUPPORTCASE35), (f"-76800 {CONFLICT}", "conflict", "conflict"))

    def test_theRightRelaxationOfShiftreg51IsNotAccused(self):
        """Healthy: the same mark, and no "✗": the fault is the reference's."""
        self.assertEqual(self.judged(SHIFTREG_OPTIMAL, *SHIFTREG5_1), (f"520.84 {CONFLICT}", "conflict", "conflict"))

    def test_aConflictStaysOneWhereNobodyCheckedThePointAndARejectedPointIsWrong(self):
        for checker, mark in ((None, ""), ({"error": "boom", "exit": 1}, " (point not checked)"),
                              ({"error": "the model m.mps line 3", "exit": 2, "unread": "model"}, " (model not read)")):
            record = {**self.record("optimal", 107.0, checker=None), **({"checker": checker} if checker else {})}
            self.assertEqual(self.judged(record, "best", 100.0), (f"107 {CONFLICT}{mark}", "conflict", "conflict"))
        self.assertEqual(self.judged(self.record("optimal", 107.0, checker=["row"]), "best", 100.0), ("107 ✗ point", "wrong", "wrong"))

    def test_aRelaxationsOptimumNoWorseThanAKnownPointKeepsItsTick(self):
        """Healthy: a relaxation may be as good as the best known point, or better."""
        for sense, better in (("min", 93.0), ("max", 107.0)):
            for value in (better, 100.0):
                got = self.judged(self.record("optimal", value, checker=["integrality"]), "best", 100.0, sense)
                self.assertEqual(got, (f"{value:g} ✓ bound", "ok", "bound"))

    # The other place where a best-known value is not a proven optimum: a relaxation without a best point.

    def test_anUnboundedRelaxationBesideAKnownPointIsAClaimToCheck(self):
        """A point of the model and an unbounded relaxation make the model unbounded: better than
        every known value, which no best-known value contradicts. The record is the right answer
        of a real run, and it was a "✗" beside the two wrong optima that were "✓ bound". With a point
        known, "infeasible or unbounded" says the same."""
        self.assertEqual(self.judged(SC35_UNBOUNDED, *SUPPORTCASE35), ("unbounded ↑", "claim", "nothing"))
        self.assertEqual(self.judged(self.record("infeasibleOrUnbounded", point=False), "best", 100.0), ("infeasibleOrUnbounded ↑", "claim", "nothing"))

    def test_anUnboundedRelaxationBesideAProvenOptimumStaysAContradiction(self):
        """A model with an optimum has a point, so its relaxation has no ray."""
        for status in ("unbounded", "infeasibleOrUnbounded"):
            for sense in ("min", "max"):
                self.assertEqual(self.judged(self.record(status), "opt", 100.0, sense)[:2], (f"{status} ✗", "wrong"))

    def test_anUnboundedRelaxationCountsAsSolvedOnlyWhereTheModelIsUnbounded(self):
        """It gives no bound on the model and does not decide it: neither `solved` nor `bound`."""
        self.assertEqual(self.judged(self.record("unbounded"), "unbd"), ("unbounded ✓", "ok", "solved"))
        self.assertEqual(self.judged(self.record("unbounded"), "unkn")[1:], ("unchecked", "nothing"))
        self.assertEqual(self.judged(self.record("unbounded"), "unbd", lp_engine=False), ("unbounded ✓", "ok", "solved"))
        self.assertEqual(self.judged(self.record("unbounded"), "unbd", integers=0), ("unbounded ✓", "ok", "solved"))

    # F8: an answer that claims a point and has none.

    def test_aClaimThatCameWithNoPointIsNotJudgedByItsObjective(self):
        for kind, row in TABLE.items():
            value = 100.0 if kind in ("opt", "best") else None
            for (status, relation), marks in row.items():
                if relation is None:
                    continue
                objective = 100.0 + {"equal": 0, "better": -7, "worse": 7}[relation]
                for lp_engine, mark in zip((False, True), marks):
                    got = self.judged(self.record(status, objective, point=False), kind, value, lp_engine=lp_engine)
                    if CATEGORY[mark] in ("wrong", "conflict"):  # each stays what it is
                        self.assertEqual(got, (f"{objective:g} {mark} (no point)", CATEGORY[mark], CATEGORY[mark]), (kind, status, relation, lp_engine))
                    else:
                        self.assertEqual(got, (f"{objective:g} ? (no point)", "unchecked", "unchecked"), (kind, status, relation, lp_engine))

    def test_aClaimWithNeitherPointNorObjectiveIsNotCountedAsSolved(self):
        self.assertEqual(self.judged(self.record("optimal", point=False), "opt", 100.0, lp_engine=False), ("— optimal (no point)", "noanswer", "unchecked"))

    def test_anAnswerThatClaimsNoPointNeedsNone(self):
        """Healthy: these answers are right without a point, and keep their cells and counts."""
        for status, kind in (("infeasible", "inf"), ("unbounded", "unbd")):
            self.assertEqual(self.judged(self.record(status, point=False), kind, lp_engine=False), (f"{status} ✓", "ok", "solved"))
        self.assertEqual(self.judged(self.record(f"noSolution(stoppedBy: timeLimit)", point=False), "opt", 1.0), ("— noSolution", "noanswer", "nothing"))
        self.assertEqual(self.judged({"error": "killed", "wall": 1.0}, "opt", 1.0), ("— killed", "noanswer", "nothing"))

    def test_aRecordWithAPointKeepsItsTickWhoeverJudgedIt(self):
        """Healthy: a point the checker accepted, and one it was never asked about (a record of a
        run from before there was a checker)."""
        for checker in ("accepted", None):
            self.assertEqual(self.judged(self.record("optimal", 100.0, checker=checker), "opt", 100.0, lp_engine=False), ("100 ✓", "ok", "solved"))

    # The summary.

    def summary(self, *runs):
        """The summary of a run file with one instance per (record, kind, value, integers)."""
        folder = tempfile.mkdtemp(prefix="def04c-")
        self.addCleanup(shutil.rmtree, folder, True)
        path = os.path.join(folder, "t.jsonl")
        with open(path, "w", encoding="utf-8") as f:
            for k, (record, _, _, integers) in enumerate(runs):
                name = {"instance": f"m{k}", "class": "guard"}
                f.write(json.dumps({**name, "phase": "read", "rows": 1, "columns": 2, "integers": integers, "sense": "min"}) + "\n")
                f.write(json.dumps({**name, "strategy": BBDUAL, **record}) + "\n")
        self.panel.solu = lambda: {f"m{k}": (kind, value) for k, (_, kind, value, _) in enumerate(runs)}
        with contextlib.redirect_stderr(io.StringIO()):
            return self.panel.summary(path, "t")

    def test_theSummaryCountsAClaimWithoutAPointAsNotCheckedAndSaysWhatItMeans(self):
        out = self.summary((self.record("optimal", 100.0), "opt", 100.0, 5), (self.record("optimal", 100.0, point=False), "opt", 100.0, 5))
        self.assertIn("| guard | solved 1, bound 0, point 0, nothing 0, ✗ 0, not checked 1 |", out)
        self.assertIn("| 100 ? (no point) 1.0s |", out)
        self.assertEqual(len([l for l in out.splitlines() if l.startswith("(no point):")]), 1)

    def test_theSummaryOfTheRealRecordsTicksNoneOfThemAndCountsTheConflictsApart(self):
        """The three models proved infeasible, supportcase35 (the wrong answer and the right one)
        and shiftreg5-1, in one column: no "✓" beside a wrong answer or an unproved one, no "✗"
        beside a right one, and the class counts say neither `solved` nor `bound`."""
        real = [({**record, "strategy": DUAL}, "inf", None, integers) for integers, record in INFEASIBLE_MODELS.values()]
        real += [({**record, "strategy": DUAL}, *reference[:2], reference[3]) for record, reference in (
            (SC35_OPTIMAL, SUPPORTCASE35), (SC35_UNBOUNDED, SUPPORTCASE35), (SHIFTREG_OPTIMAL, SHIFTREG5_1))]
        out = self.summary(*real)
        self.assertIn("| guard | solved 0, bound 0, point 0, nothing 4, ✗ 0, conflict 2 |", out)
        self.assertNotIn("✓", out)
        self.assertEqual(out.count("✗"), 1)  # the count's own
        self.assertIn(f"-76800 {CONFLICT} 66.9s", out)
        self.assertIn(f"520.84 {CONFLICT} 60.0s", out)
        self.assertIn("unbounded ↑ 21.2s", out)
        self.assertEqual(out.count("infeasibleOrUnbounded ? "), 3)
        self.assertEqual(len([l for l in out.splitlines() if l.startswith("(conflict with the reference):")]), 1)

    def test_aSummaryWithoutAConflictSaysNothingOfOne(self):
        out = self.summary((self.record("optimal", 100.0), "opt", 100.0, 5))
        self.assertIn("| guard | solved 1, bound 0, point 0, nothing 0, ✗ 0 |", out)
        self.assertNotIn("conflict", out)

    # compare.py: the regressions between two runs.

    def regressions(self, before, after, kind="best", value=100.0, integers=5):
        """(exit code, the lines under "Regressions") of compare.py on two runs of one record each."""
        folder = tempfile.mkdtemp(prefix="def04c-")
        self.addCleanup(shutil.rmtree, folder, True)
        for label, record in (("a", before), ("b", after)):
            with open(os.path.join(folder, label + ".jsonl"), "w", encoding="utf-8") as f:
                name = {"instance": "m", "class": "guard"}
                f.write(json.dumps({**name, "phase": "read", "rows": 1, "columns": 2, "integers": integers, "sense": "min"}) + "\n")
                f.write(json.dumps({**name, "strategy": DUAL, **record}) + "\n")
        compare = module("compare", os.path.join(SCRIPTS, "compare.py"))
        self.panel.PANEL_DIR, self.panel.solu = folder, lambda: {"m": (kind, value)}
        compare.load_run_panel = lambda: self.panel
        said = io.StringIO()
        with contextlib.redirect_stdout(said):
            code = compare.main(["compare.py", "a", "b"])
        lines = said.getvalue().splitlines()
        return code, [l for l in lines[next(k for k, l in enumerate(lines) if l.startswith("### Regressions")) + 1:] if l]

    def test_aConflictThatOnlyTheSecondRunHasIsListedOnceByTheComparison(self):
        """Defect: `Simplex(.dual)` on supportcase35 went from the right "unbounded" to the wrong
        optimum, and the comparison had nothing to say. From a bound it is one line, not two."""
        conflict = f"- m dual: only in B: 107 {CONFLICT} 1.0s"
        for before in (self.record("unbounded"), self.record("noSolution(stoppedBy: timeLimit)", point=False), self.record("optimal", 93.0)):
            self.assertEqual(self.regressions(before, self.record("optimal", 107.0)), (1, [conflict]))

    def test_aConflictOfBothRunsIsNoRegression(self):
        """Healthy: shiftreg5-1 has it in every run that ends with the right relaxation."""
        self.assertEqual(self.regressions(SHIFTREG_OPTIMAL, SHIFTREG_OPTIMAL, *SHIFTREG5_1[:2]), (0, ["(none)"]))
        self.assertEqual(self.regressions(self.record("optimal", 93.0), self.record("optimal", 93.0)), (0, ["(none)"]))

    # Twins of three older tests that expect "wrong" of a conflict (they are left as they are, red):
    # every other line of them is here too, for a red test guards nothing.

    def test_twin_aRelaxationsOptimumBeyondAKnownPointIsNotATick(self):
        """Twin of `test_a_relaxations_optimum_beyond_a_known_point_is_not_a_tick` (the finding of
        the group review), whose last line wants the category "wrong". shiftreg5-1 refutes that:
        its record is right and stands beyond the reference."""
        text, category = self.judged(self.record("optimal", 107.0, checker=["integrality"]), "best", 100.0)[:2]
        self.assertNotIn("✓", text)
        self.assertEqual(category, "conflict", text)

    def test_twin_aHealthyAnswerKeepsItsTickUnderEveryReference(self):
        """Twin of `test_a_healthy_answer_keeps_its_tick_under_every_reference` (a confirmation of
        the group review): every line of it, the one for a relaxation worse than a proven
        optimum corrected from ("107 ✗ bound", "wrong")."""
        def cell(kind, value, status, objective=None, lp_engine=False, answer="accepted", sense="min", point=True):
            return self.judged(self.record(status, objective, point, answer), kind, value, sense, 5, lp_engine)[:2]
        for sense in ("min", "max"):
            self.assertEqual(cell("opt", 100.0, "optimal", 100.0, sense=sense), ("100 ✓", "ok"))
            self.assertEqual(cell("opt", 100.0, "optimal", 100.0 + 9e-3, sense=sense)[1], "ok")  # 1e-4 relative
            self.assertEqual(cell("best", 100.0, "optimal", 100.0, sense=sense), ("100 ≈", "ok"))
            better = 93.0 if sense == "min" else 107.0
            self.assertEqual(cell("best", 100.0, "optimal", better, sense=sense)[1], "claim")
            self.assertEqual(cell("opt", 100.0, STOPPED, 200.0 - better, sense=sense)[1], "stopped")
            self.assertEqual(cell("unkn", None, "optimal", 100.0, sense=sense)[1], "unchecked")
            self.assertEqual(cell("unbd", None, STOPPED, 100.0, sense=sense)[1], "unchecked")
        self.assertEqual(cell("inf", None, "infeasible", point=False), ("infeasible ✓", "ok"))
        self.assertEqual(cell("inf", None, "infeasibleOrUnbounded", point=False)[1], "ok")
        self.assertEqual(cell("unbd", None, "unbounded", point=False), ("unbounded ✓", "ok"))
        self.assertEqual(cell("unbd", None, "infeasibleOrUnbounded", point=False)[1], "ok")
        self.assertEqual(cell("opt", 100.0, "optimal", 93.0, lp_engine=True, answer=["integrality"]), ("93 ✓ bound", "ok"))
        self.assertEqual(cell("opt", 100.0, "optimal", 107.0, lp_engine=True, answer=["integrality"]), (f"107 {CONFLICT}", "conflict"))
        self.assertEqual(cell("inf", None, "optimal", 93.0, lp_engine=True, answer=["integrality"])[1], "unchecked")

    def test_twin_theRulesOfBEN016(self):
        """Twin of `test_the_rules_of_ben_01_6` (a confirmation of the review of step 7), its line
        for a relaxation worse than a proven optimum corrected from "wrong"."""
        def record(status, objective=None, **more):
            r = {"status": status, "violationBounds": 0, "violationRows": 0, "integrality": 0, **more}
            return r if objective is None else {**r, "objective": objective}
        def refused(*reasons):
            return {"accepted": False, "reasons": list(reasons)}
        good = {"accepted": True, "reasons": []}
        opt, relaxation = ("opt", 1000.0, "min", 1, False), ("opt", 1000.0, "min", 1, True)
        cases = [  # record, reference, checker, category
            (record("optimal", 1000.09), opt, good, "ok"), (record("optimal", 1000.11), opt, good, "wrong"),
            (record("feasible(x)", 999.0), opt, good, "wrong"), (record("feasible(x)", 1001.0), opt, good, "stopped"),
            (record("feasible(x)", 1001.0), ("opt", 1000.0, "max", 1, False), good, "wrong"),
            (record("optimal", 999.0), ("best", 1000.0, "min", 1, False), good, "claim"),
            (record("optimal", 1000.0), ("best", 1000.0, "min", 1, False), good, "ok"),
            (record("optimal", 5.0), ("unkn", None, "min", 1, False), good, "unchecked"),
            ({"status": "infeasible"}, ("inf", None, "min", 1, False), None, "ok"),
            ({"status": "infeasible"}, ("opt", 1.0, "min", 1, False), None, "wrong"),
            ({"status": "unbounded"}, ("unbd", None, "min", 1, False), None, "ok"),
            ({"status": "noSolution(x)"}, ("opt", 1.0, "min", 1, False), None, "noanswer"),
            ({"error": "killed"}, ("opt", 1.0, "min", 1, False), None, "noanswer"), (None, ("opt", 1.0, "min", 1, False), None, "missing"),
            (record("optimal", 900.0), relaxation, refused("integrality"), "ok"),
            (record("optimal", 1001.0), relaxation, refused("integrality"), "conflict"),  # was "wrong"
            (record("optimal", 900.0), relaxation, refused("row", "integrality"), "wrong"),
            (record("optimal", 1000.0, violationRows=1.0), opt, good, "ok"),
            (record("optimal", 1000.0, violationRows=2e-5), opt, None, "wrong"), (record("optimal", 1000.0, violationRows=-1), opt, None, "wrong"),
            (record("optimal", 1000.0, integrality=2e-5), opt, None, "wrong"), (record("optimal", 1000.0, violationRows=1e-6), opt, None, "ok")]
        for reason in ("bound", "row", "integrality", "objective", "unknown name", "missing column"):
            cases += [(record(status, 1000.0), opt, refused(reason), "wrong") for status in ("optimal", "feasible(x)")]
        for r, reference, checker, category in cases:
            self.assertEqual(self.v.verdict(r, self.v.Reference(*reference), checker)[1], category, (r, reference, checker))


if __name__ == "__main__":
    unittest.main()
