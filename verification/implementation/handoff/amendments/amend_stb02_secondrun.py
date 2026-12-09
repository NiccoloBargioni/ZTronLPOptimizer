# Amendment of step STB-02.2 (2026-12-06), made with the step. The orchestrator's; to be put to
# the owner with the step. Nothing of §4.2 and nothing of what the row asks to be built changes:
# the row's check gains the tests that were written beside the one it names, and their filter.
#
# The row's "Do" says two things, "behaviour unchanged" and "`faults` is applied to the second
# engine before it runs", and its check named one test, of the first, through the solve. By the
# owner's rule (a test behind every claim) each of the two has its tests in `SecondRunTests`:
#   - the hook: `theFaultsAreSetOnTheSecondEngineBeforeItRuns` (red against the block as it
#     was, which no hook reached: handoff/redgreen-stb02/stb02.2-red-run.txt);
#   - what the move keeps: the run is made from the basis reached, without scaling, by the
#     strategy's method, with the counters of both runs
#     (`whatComesBackIsTheRunWithoutScalingFromTheBasisReached`) and the warnings of both
#     engines, the first run's first (`theWarningsOfTheFirstRunComeFirst`); it runs under the
#     gate it is handed (`theSecondRunStopsWithTheSolve`); its engine reports to the sink it is
#     handed (`theSecondEngineReportsToTheSinkOfTheSolve`), and the solve hands on its own
#     (`theListenerOfASolveHearsItsSecondRun`).
# `theSecondRunIsStillReached` itself reads the solve, as the row says, and the function handed
# the scaled run's answer.
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

rep("""| `theSecondRunIsStillReached`: `mixedRowLP` (of `ScalingOptimalityTests`) warns "without scaling" and reaches its optimum to 1e-9, both methods; `ScalingOptimalityTests` passes unchanged. | Fable 5.2 · high | no |""",
    """| `theSecondRunIsStillReached`: `mixedRowLP` (of `ScalingOptimalityTests`) warns "without scaling" and reaches its optimum to 1e-9, both methods, through the solve and through the function handed the scaled run's answer; `ScalingOptimalityTests` passes unchanged. `theFaultsAreSetOnTheSecondEngineBeforeItRuns`: with `faults.failingResidualChecks = 3` on `mixedRowLP(k: 20)` the function returns the engine's numerical failure, and without it the optimum. What the move keeps, a test each: the run starts from the basis reached and carries the counters of both runs; the first run's warnings come first; the run stops under the gate it is handed; its engine reports to the sink it is handed, and the solve hands on its own. Filter: `SecondRunTests`. | Fable 5.2 · high | no |""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
