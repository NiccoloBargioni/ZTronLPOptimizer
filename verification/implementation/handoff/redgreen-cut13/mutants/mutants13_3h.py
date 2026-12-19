"""Two more mutants for the test of CUT-13.3, in the scratch copy only."""
import pathlib, re, subprocess, sys
pkg = pathlib.Path(sys.argv[1]).resolve()
if "scratchpad" not in str(pkg):
    sys.exit("the scratch copy only")
SRC = pkg / "Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift"
original = SRC.read_text()
MUTANTS = [
 ("g-skip: the smaller LP is handed its all-logical basis, not the loop's",
  [("""            status: Array(result.basis.status[..<(n + m)]) + binding.map { result.basis.status[n + $0] },
            basic: result.basis.basic.filter { Int($0) < n + m })""",
    """            status: [BasisStatus](repeating: .atLower, count: n)
                + [BasisStatus](repeating: .basic, count: m + binding.count),
            basic: (0..<(m + binding.count)).map { Int32(n + $0) })""")]),
 ("h: every cut goes, binding or not",
  [("        let binding = bindingCuts(of: result, originalRows: m)\n        if binding.count == result.cuts.count { return result }\n",
    "        let binding: [Int] = []\n        if result.cuts.isEmpty { return result }\n")]),
]
lines = []
try:
    for name, pairs in MUTANTS[1:]:
        text = original
        for old, new in pairs:
            assert text.count(old) == 1, (name, old[:50], text.count(old))
            text = text.replace(old, new)
        SRC.write_text(text)
        out = subprocess.run(["swift", "test", "--filter", "ZTronLPBranchAndBoundTests.CutTests"], cwd=pkg,
                             capture_output=True, text=True).stdout
        failed = re.findall(r"Test (\w+)\(\) failed after [\d.]+ seconds with (\d+) issues?", out)
        total = re.search(r"Test run with (\d+) tests? in \d+ suites? (passed|failed)[^\n]*", out)
        lines.append(f"{name}")
        lines.append(f"    {total.group(0) if total else 'no summary line: ' + out[-300:]}")
        for test, issues in sorted(failed):
            lines.append(f"    {test}: {issues}")
        if not failed:
            lines.append("    survived")
finally:
    SRC.write_text(original)
print("\n".join(lines))
