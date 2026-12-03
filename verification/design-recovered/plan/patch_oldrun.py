#!/usr/bin/env python3
"""One-off: complete the six sections recovered from the interrupted 2026-11-22 run.
Fills the @@…@@ placeholders of BB-12/BB-14 from the recovered drafts and labels run evidence."""
import os
HERE = os.path.dirname(os.path.abspath(__file__))
PROTO = os.path.join(HERE, "..", "proto", "BBB", "Tests")

def rd(p): return open(p, encoding="utf-8").read()
def wr(p, t): open(p, "w", encoding="utf-8").write(t)
def once(text, old, new, name):
    assert text.count(old) == 1, (name, old[:50], text.count(old))
    return text.replace(old, new)

OLD = ("by the interrupted run of 2026-11-22 (a clone of 3130157, debug); not repeated when "
       "the plan was completed, which built and ran nothing")

# --- "Reproduced here" rows ---------------------------------------------------------------
for rel in ("CM/CM-01.md", "BBB/BB-12.md", "BBB/BB-14.md", "RTB/RT-04.md", "RTB/RT-05.md", "RTB/RT-06.md"):
    p = os.path.join(HERE, rel)
    t = rd(p)
    t = once(t, "| Reproduced here | yes: on 3130157 (debug) ", "| Reproduced here | yes, " + OLD + ": ", rel)
    wr(p, t)

# --- evidence items of CM-01, RT-04/05/06 ----------------------------------------------------
p = os.path.join(HERE, "CM/CM-01.md"); t = rd(p)
t = once(t, "10. **Evidence from the scratch run** (clone of 3130157, debug, `-j 4`).",
         "10. **Evidence from the scratch run** (the interrupted run of 2026-11-22: clone of 3130157,\n"
         "    debug, `-j 4`; not repeated when the plan was completed).", "CM-01")
wr(p, t)
for rel in ("RTB/RT-04.md", "RTB/RT-05.md", "RTB/RT-06.md"):
    p = os.path.join(HERE, rel); t = rd(p)
    t = once(t, "10. **Evidence from the scratch run.** See the commands under each package; the final lines\n"
                "    are in `SUMMARY.md`.",
             "10. **Evidence from the scratch run.** The packages were executed in a clone by the interrupted\n"
             "    run of 2026-11-22, with the commands under each package; that run's record of the final\n"
             "    lines was lost with it, and nothing was built or run when the plan was completed. The\n"
             "    executor's \"done when\" commands are the evidence.", rel)
    wr(p, t)

def create_block(path, source):
    body = rd(source)
    if not body.endswith("\n"):
        body += "\n"
    assert "```" not in body
    return f"**CREATE** `{path}`\n```swift\n{body}```"

# --- BB-12 ---------------------------------------------------------------------------------
p = os.path.join(HERE, "BBB/BB-12.md"); t = rd(p)
t = once(t, "@@TIME@@", "not timed (the run that built the suite was interrupted before it recorded the figure)", "BB-12")
t = once(t, "@@EVIDENCE@@",
         "The suite of BB-12.1 was written and built against 3130157 by the interrupted run of\n"
         "    2026-11-22; its output was not recorded, and nothing was built or run when the plan was\n"
         "    completed. To watch: `withAZeroGapTheBoundEqualsTheObjective` compares `bound` and\n"
         "    `objectiveValue` exactly, and BB-05 (applied before this package) changes how a completed\n"
         "    search with a non-lattice objective reports its bound (the least bound that pruned nodes\n"
         "    handed over). With a gap of zero no pruned node is expected to hold a bound better than\n"
         "    the incumbent, so the equality is expected to hold; this was argued, not observed. If it\n"
         "    fails by a rounding-size difference, stop and report (§3.5); do not loosen the test.", "BB-12")
t = once(t, "@@CREATE@@", create_block("Tests/ZTronLPOptimizerTests/BoundContractTests.swift",
         os.path.join(PROTO, "ZTronLPOptimizerTests", "BoundContractTests.swift")), "BB-12")
wr(p, t)

# --- BB-14 ---------------------------------------------------------------------------------
p = os.path.join(HERE, "BBB/BB-14.md"); t = rd(p)
t = once(t, "@@MUTATION@@", "with it the first test fails at its first model, `.unbounded` where\n"
         "  `.infeasibleOrUnbounded` is expected (seen by the interrupted run of 2026-11-22; its output\n"
         "  was not recorded).", "BB-14")
t = once(t, "@@TIME@@", "not timed (the run that built the suite was interrupted before it recorded the figure)", "BB-14")
t = once(t, "@@EVIDENCE@@",
         "The suite of BB-14.1 was written and built against 3130157 by the interrupted run of\n"
         "    2026-11-22; its output was not recorded, and nothing was built or run when the plan was\n"
         "    completed. To watch: the `BranchAndBound(engine: InteriorPoint())` line. After IP-03 the\n"
         "    default interior point answers an unbounded LP with its finishing simplex's `.unbounded`,\n"
         "    which reaches the same `case .unbounded` of the root; that the line still passes was\n"
         "    argued, not observed. If it fails, stop and report (§3.5).", "BB-14")
t = once(t, "@@CREATE@@", create_block("Tests/ZTronLPBranchAndBoundTests/UnboundedRelaxationTests.swift",
         os.path.join(PROTO, "ZTronLPBranchAndBoundTests", "UnboundedRelaxationTests.swift")), "BB-14")
wr(p, t)
print("patched")
