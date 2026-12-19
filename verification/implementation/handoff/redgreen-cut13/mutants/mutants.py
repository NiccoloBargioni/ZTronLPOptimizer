"""Mutants of CutLoop.swift for group CUT-13, run in the scratch copy only.
usage: python3 -I mutants.py <scratch package>   (refuses the checkout)"""
import pathlib, re, subprocess, sys
pkg = pathlib.Path(sys.argv[1]).resolve()
if "scratchpad" not in str(pkg):
    sys.exit("the scratch copy only")
SRC = pkg / "Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift"
original = SRC.read_text()
MUTANTS = [
 ("a: the slack cuts are kept and the binding ones go",
  [("        let binding = bindingCuts(of: result, originalRows: m)\n",
    "        let binding = (m..<result.lp.m).filter { result.basis.status[n + $0] == .basic }\n")]),
 ("b: the kept logicals get the statuses of the first cut rows",
  [("+ binding.map { result.basis.status[n + $0] },", "+ binding.indices.map { result.basis.status[n + m + $0] },")]),
 ("c: no dropping after a stop",
  [("        } catch is StopSignal {\n            // The rounds that finished stand (§3.2).\n        }",
    "        } catch is StopSignal {\n            stalled = -1\n        }"),
   ("        if !keepingSlackCuts { result = droppingSlackCuts(result, original: lp) }",
    "        if !keepingSlackCuts && stalled != -1 { result = droppingSlackCuts(result, original: lp) }")]),
 ("d: the slack cuts are dropped after every round",
  [("            for cut in chosen { result.summary.count(cut.family, applied: 1) }\n",
    "            for cut in chosen { result.summary.count(cut.family, applied: 1) }\n            if !keepingSlackCuts && !result.infeasible { result = droppingSlackCuts(result, original: lp) }\n")]),
 ("e: an infeasible result is dropped from like any other",
  [("        if result.infeasible { return result }\n", "")]),
 ("f: the list of basic columns keeps the logicals that went",
  [("            basic: result.basis.basic.filter { Int($0) < n + m })", "            basic: result.basis.basic)")]),
]
lines = []
try:
    for name, pairs in MUTANTS:
        text = original
        for old, new in pairs:
            assert text.count(old) == 1, (name, old[:50], text.count(old))
            text = text.replace(old, new)
        SRC.write_text(text)
        out = subprocess.run(["swift", "test", "--filter", "ZTronLPBranchAndBoundTests.CutTests"], cwd=pkg,
                             capture_output=True, text=True).stdout
        failed = re.findall(r"Test (\w+)\(\) failed after [\d.]+ seconds with (\d+) issues?", out)
        total = re.search(r"Test run with (\d+) tests? in \d+ suites? (passed|failed)[^\n]*", out)
        crash = "error: Exited with" in out or "Fatal error" in out
        lines.append(f"{name}")
        lines.append(f"    {total.group(0) if total else 'no summary line'}{' (a crash)' if crash else ''}")
        for test, issues in sorted(failed):
            lines.append(f"    {test}: {issues}")
        if not failed:
            lines.append("    survived")
finally:
    SRC.write_text(original)
print("\n".join(lines))
