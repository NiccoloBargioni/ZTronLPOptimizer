# Second amendment of the check of row STB-02.2 (2026-12-06), after the owner's "Document this
# with a test case". The orchestrator's. Nothing of §4.2 and nothing of what the row builds
# changes.
#
# The step's report had listed one thing as seen by no test: that `solveReduced` hands its
# second run the gate of its first run and not one of its own. The test asked for shows it, so
# the row's check names it: `theTimeLimitOfASolveHoldsForItsSecondRun` (a listener holds the
# solve between its two runs until the time limit has passed; the second run is stopped by it)
# and, at the function, `onlyTheDeadlineTellsTheGateOfTheSolveFromAnother`.
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

rep("""the first run's warnings come first; the run stops under the gate it is handed; its engine reports to the sink it is handed, and the solve hands on its own. Filter: `SecondRunTests`. |""",
    """the first run's warnings come first; the run stops under the gate it is handed, and the solve hands on its own (`theTimeLimitOfASolveHoldsForItsSecondRun`: a listener holds the solve between its two runs until the time limit has passed, and the second run is stopped by it); its engine reports to the sink and has the resources of the context it is handed, and the solve hands on its own. Filter: `SecondRunTests`. |""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
