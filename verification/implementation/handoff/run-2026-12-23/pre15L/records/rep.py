# rep.py: exact replacements in files of the kit; each old text must occur exactly once.
# Usage: python3 -I rep.py <edits.py>   where edits.py defines EDITS = [(relative path, old, new), ...]
import sys, runpy, pathlib
K = pathlib.Path('/private/tmp/claude-501/s/509051758066/scratchpad/pre15L/kit')
edits = runpy.run_path(sys.argv[1])['EDITS']
texts = {}
bad = 0
for i, (rel, old, new) in enumerate(edits):
    p = K / rel
    t = texts.get(rel)
    if t is None:
        t = p.read_text()
    n = t.count(old)
    if n != 1:
        print(f"edit {i} of {rel}: the old text occurs {n} times: {old[:90]!r}")
        bad += 1
        texts[rel] = t
        continue
    texts[rel] = t.replace(old, new)
if bad:
    print(f"NOTHING WRITTEN: {bad} edit(s) do not apply")
    sys.exit(1)
for rel, t in texts.items():
    (K / rel).write_text(t)
print(f"{len(edits)} edits written to {len(texts)} file(s)")
