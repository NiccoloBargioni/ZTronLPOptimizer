"""Mutation runs for the test gaps of the review of CUT-05.7 (findings 2, 3, 4, 6).
Runs only in a scratch copy of the package (refuses the checkout). One mutant at a time in
Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift, the filter CutTests, then the file restored.
usage: python3 -I mutants_cut05_7.py <package copy> <out.tsv>"""
import pathlib, re, subprocess, sys
root = pathlib.Path(sys.argv[1]).resolve()
if "ZTronLPOptimizer" in str(root) and "scratchpad" not in str(root):
    sys.exit("refused: not a scratch copy")
src = root / "Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift"
original = src.read_text()
MUTANTS = {
 "noabs1 (finding 2: first loss charged without abs)":
  ("error = sumUpward(error, abs(sumRemainder(rest, remainder, sum: gathered)))",
   "error = sumUpward(error, sumRemainder(rest, remainder, sum: gathered))"),
 "noabs2 (finding 2: second loss charged without abs)":
  ("error = sumUpward(error, abs(sumRemainder(low, gathered, sum: tail)))",
   "error = sumUpward(error, sumRemainder(low, gathered, sum: tail))"),
 "fastsum (finding 3: remainder of the high sum as (high - sum) + product)":
  ("let rest = sumRemainder(high, product, sum: sum)",
   "let rest = (high - sum) + product"),
 "remzero (finding 4: remainder of a product below 2^-968 taken as 0)":
  ("let remainder = (-product).addingProduct(x, y)",
   "let remainder = abs(product) < smallestCertifiedProduct ? 0 : (-product).addingProduct(x, y)"),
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
