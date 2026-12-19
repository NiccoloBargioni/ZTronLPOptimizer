"""Mutation runs for the reviews of the cuts lane. Scratch copy only (refuses the checkout).
One mutant at a time in one source file, the filter ZTronLPBranchAndBoundTests.CutTests, then
the file restored. Writes a table and each run's whole output.
usage: python3 -I mutants.py <package copy> <source path in the package> <mutants.json> <out dir>
mutants.json: [{"name": ..., "old": ..., "new": ...}, ...]; each `old` must occur exactly once."""
import json, pathlib, re, subprocess, sys
root = pathlib.Path(sys.argv[1]).resolve()
if "scratchpad" not in str(root):
    sys.exit("refused: not a scratch copy")
src = root / sys.argv[2]
mutants = json.loads(pathlib.Path(sys.argv[3]).read_text())
out_dir = pathlib.Path(sys.argv[4]); out_dir.mkdir(parents=True, exist_ok=True)
original = src.read_text()
rows = []
try:
    for k, m in enumerate(mutants):
        assert original.count(m["old"]) == 1, (m["name"], original.count(m["old"]))
        src.write_text(original.replace(m["old"], m["new"]))
        run = subprocess.run(["swift", "test", "--filter", "ZTronLPBranchAndBoundTests.CutTests"], cwd=root,
                             capture_output=True, text=True)
        out = run.stdout + run.stderr
        (out_dir / f"mutant-{k + 1}.log").write_text(out)
        failed = sorted(set(re.findall(r"✘ Test (\w+)\(\) (?:failed|recorded)", out)))
        total = re.search(r"Test run with (\d+) tests", out)
        rows.append((m["name"], total.group(1) if total else "did not build", ", ".join(failed) or "none: SURVIVES"))
        print(rows[-1], flush=True)
finally:
    src.write_text(original)
(out_dir / "mutants.tsv").write_text("mutant\ttests run\ttests that fail\n" + "\n".join("\t".join(r) for r in rows) + "\n")
