"""Mutation runs for the review of CUT-05.8 (finding 1, and the two mutants of finding 5 whose
death the reviewer could not confirm by reading). Scratch copy only.
usage: python3 -I mutants_cut05_8.py <package copy> <out.tsv>"""
import pathlib, re, subprocess, sys
root = pathlib.Path(sys.argv[1]).resolve()
if "scratchpad" not in str(root):
    sys.exit("refused: not a scratch copy")
src = root / "Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift"
original = src.read_text()
MUTANTS = {
 "zeroentry (finding 1: a column left out when its entry is 0, whatever its error)":
  ("if entry == 0 && low == 0 && error == 0 { continue }", "if entry == 0 { continue }"),
 "ownone (finding 5a: the row's own structural column forced to (1, 0, 0))":
  ("let (entry, low, error) = Tableau.measuredDot(rho, column: k, of: a)\n            // Only a coefficient",
   "let (entry, low, error) = k == j ? (1.0, 0.0, 0.0) : Tableau.measuredDot(rho, column: k, of: a)\n            // Only a coefficient"),
 "nobasiclogical (finding 5b: the logicals of other basic columns left out)":
  ("for i in 0..<lp.m where rho[i] != 0 {\n            logical.append((Int32(i), -rho[i], 0, 0))",
   "for i in 0..<lp.m where rho[i] != 0 && (position[n + i] < 0 || n + i == j) {\n            logical.append((Int32(i), -rho[i], 0, 0))"),
}
rows = []
try:
    for name, (old, new) in MUTANTS.items():
        assert original.count(old) == 1, (name, original.count(old))
        src.write_text(original.replace(old, new))
        out = subprocess.run(["swift", "test", "--filter", "ZTronLPBranchAndBoundTests.CutTests"], cwd=root,
                             capture_output=True, text=True).stdout
        failed = sorted(set(re.findall(r"✘ Test (\w+)\(\) (?:failed|recorded)", out)))
        total = re.search(r"Test run with (\d+) tests", out)
        rows.append((name, total.group(1) if total else "build failed?", ", ".join(failed) or "none: SURVIVES"))
        print(rows[-1], flush=True)
finally:
    src.write_text(original)
pathlib.Path(sys.argv[2]).write_text("mutant\ttests run\ttests that fail\n" + "\n".join("\t".join(r) for r in rows) + "\n")
