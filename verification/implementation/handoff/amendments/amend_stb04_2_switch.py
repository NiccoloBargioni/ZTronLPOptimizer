"""STB-04.2, the switch built at the owner's word (2026-12-08): the row's "Built" text, item 15
of §13.17 and Appendix A. Run once from the repository root: python3 -I <this file>."""
import pathlib

p = pathlib.Path("SPECIFICATION-v0.2.md")
s = p.read_text()
WORD = ("\"build both, adding an enumeration parameter that switches between them, and then pick the row as "
        "default, and we will test what works best later\"")


def once(old, new):
    global s
    assert s.count(old) == 1, (s.count(old), old[:70])
    s = s.replace(old, new)


once(
    "an answer of `.infeasible` has a point and no violation (open, §13.17 item 15). ",
    "an answer of `.infeasible` has a point and no violation (open, §13.17 item 15). At the owner's word "
    "(2026-12-08, " + WORD + "): both readings are built behind `enum Simplex.InfeasiblePointViolation` "
    "(`omitted`, the default, the row's test; `measured`, the row's first sentence), the "
    "`infeasiblePointViolation:` parameter of `Simplex.init`, last, and of `postsolved`, default `.omitted`. ",
)
once(
    "Closed with `--no-build`: the build with warnings as errors was not run. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |",
    "Closed with `--no-build`: the build with warnings as errors was not run. For the switch, two tests more, "
    "written first (6 tests now): `onRequestAnInfeasibleAnswerCarriesTheViolationOfItsPoint`, red against the "
    "switch's interface with its body missing (2 expectations, `handoff/redgreen-stb04/stb04.2-switch-red.txt`), "
    "and `theSwitchDefaultsToTheRowAndLeavesTheOtherAnswersAlone`, green before and after (a control); with the "
    "switch 6 of 6, `ZTronLPSimplexTests` 202 tests, failing only in `CheckedDualBoundFindingTests` as before, "
    "`ZTronLPInteriorPointTests` 77 pass; closed again with `--no-build`. "
    "| Fable 5.2 · xhigh | Opus 5.5 · high, this step |",
)
once(
    """    sentence "`nil` without a primal solution" would then change. Not decided.""",
    """    sentence "`nil` without a primal solution" would then change.
    The owner, 2026-12-08: """ + WORD + """.
    Built that day: `enum Simplex.InfeasiblePointViolation` with `.omitted` (the default: the
    row's test) and `.measured` (the row's first sentence;
    `onRequestAnInfeasibleAnswerCarriesTheViolationOfItsPoint`), set by the
    `infeasiblePointViolation:` parameter of `Simplex.init`. The switch reaches answers of
    `.infeasible` only (`theSwitchDefaultsToTheRowAndLeavesTheOtherAnswersAlone`). The interior
    point's own call of `Simplex.postsolved` and the engines of STB-04.3 take the default.
    To decide, on measurements that no step designs yet: which setting stays, and whether the
    switch does.""",
)
once(
    "`struct WarmStartReport`, `SimplexAnalysis.warmStart` |",
    "`struct WarmStartReport`, `SimplexAnalysis.warmStart`; `enum Simplex.InfeasiblePointViolation { omitted, "
    "measured }`, `Simplex.infeasiblePointViolation` and the `infeasiblePointViolation:` initializer parameter "
    "(STB-04.2; §13.17 item 15) |",
)
p.write_text(s)
