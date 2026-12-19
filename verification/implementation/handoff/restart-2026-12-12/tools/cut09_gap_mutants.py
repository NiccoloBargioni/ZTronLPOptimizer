#!/usr/bin/env python3
"""The reviews of steps CUT-09.1 to 09.5: the nine surviving mutants that change what the
cover steps answer, run against the tests that close the gaps (one textual replacement in
KnapsackCoverCuts.swift of a scratch copy; the source is restored after each)."""
import pathlib, re, subprocess, sys
PKG = "/private/tmp/claude-501/s/496794050816/scratchpad/pkgclosing"
SRC = pathlib.Path(PKG + "/Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")
KEY = "let key = (1 - value(of: item, at: x)) / item.weight"
SUFFIX = "after[v] = sumDownward(after[v + 1], k.items[cover[visit[v]]].weight)"
KEPT = "kept = sumDownward(kept, k.items[cover[visit[v]]].weight)"
M = [
 ("CUT-09.1 M4 the key times the weight", KEY, "let key = (1 - value(of: item, at: x)) * item.weight"),
 ("CUT-09.1 M5 the key without the weight", KEY, "let key = (1 - value(of: item, at: x))"),
 ("CUT-09.2 M05 the weights to come summed upward", SUFFIX, "after[v] = Tableau.sumUpward(after[v + 1], k.items[cover[visit[v]]].weight)"),
 ("CUT-09.2 M04 the weights to come summed to nearest", SUFFIX, "after[v] = after[v + 1] + k.items[cover[visit[v]]].weight"),
 ("CUT-09.2 M08 the weights kept summed to nearest", KEPT, "kept = kept + k.items[cover[visit[v]]].weight"),
 ("CUT-09.2 M03 a tie of the visit to the higher position", "return cover[s] != cover[t] ? cover[s] < cover[t] : s < t", "return cover[s] != cover[t] ? cover[s] > cover[t] : s < t"),
 ("CUT-09.3 M7 the scan of the extension begins at position 1", "return k.items.indices.filter { !inCover[$0] && k.items[$0].weight >= heaviest }", "return k.items.indices.dropFirst().filter { !inCover[$0] && k.items[$0].weight >= heaviest }"),
 ("CUT-09.4 M1 a weight of 0 refused", "guard k.items.allSatisfy({ $0.weight >= 0 }) else { return nil }", "guard k.items.allSatisfy({ $0.weight > 0 }) else { return nil }"),
 ("CUT-09.5 M1 a violation of exactly the least kept", "cut.violation(at: x) > minViolation,", "cut.violation(at: x) >= minViolation,"),
]
TESTS = ["theKeyOfTheGreedyCoverDividesByTheWeight", "thePassRoundsEachOfItsSumsDownward", "aTieOfThePassOnOneColumnGoesToTheLowerPosition",
         "theExtensionLooksAtTheFirstItemOfTheRow", "aWeightOfZeroIsNoReasonToRefuse", "aCoverCutViolatedByExactlyTheLeastViolationIsNotKept"]
FILTER = "ZTronLPBranchAndBoundTests.CutTests/(" + "|".join(TESTS) + ")"
pristine = SRC.read_text(); out = []
def run():
    p = subprocess.run(["swift", "test", "--filter", FILTER], cwd=PKG, capture_output=True, text=True, timeout=1200)
    log = p.stdout + p.stderr
    return sorted(set(re.findall(r"✘ Test (\w+)\(\) failed", log))), [l for l in log.splitlines() if "Test run with" in l or ": error:" in l][:2]
try:
    failed, summary = run(); out.append("no mutant: " + (", ".join(failed) or "all pass") + "  " + " ".join(summary))
    for name, old, new in M:
        assert pristine.count(old) == 1, name
        SRC.write_text(pristine.replace(old, new))
        failed, summary = run()
        out.append(name + ": " + ("KILLED by " + ", ".join(failed) if failed else "SURVIVES") + "  " + " ".join(summary)[:110])
finally:
    SRC.write_text(pristine)
out.append("scratch source restored" if SRC.read_text() == pristine else "SCRATCH SOURCE NOT RESTORED")
pathlib.Path(sys.argv[1]).write_text("\n".join(out) + "\n"); print("\n".join(out))
