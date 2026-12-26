#!/usr/bin/env python3
"""Applies one group of prepared edits to the package: `apply.py <group> [--dry]`.
Every replacement must match exactly once; with --dry nothing is written."""
import sys, os, importlib.util
PKG = "/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg"
HERE = os.path.dirname(os.path.abspath(__file__))
group, dry = sys.argv[1], "--dry" in sys.argv
spec = importlib.util.spec_from_file_location("edits", os.path.join(HERE, "edits_" + group.replace("-", "_") + ".py"))
mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
texts = {}
def load(rel):
    if rel not in texts:
        with open(os.path.join(PKG, rel)) as f: texts[rel] = f.read()
    return texts[rel]
ok = True
for op in mod.EDITS:
    kind, rel = op[0], op[1]
    if kind == "create":
        if os.path.exists(os.path.join(PKG, rel)): print("EXISTS", rel); ok = False
        with open(os.path.join(HERE, op[2])) as f: texts[rel] = f.read()
    elif kind == "append":
        with open(os.path.join(HERE, op[2])) as f: texts[rel] = load(rel) + f.read()
    elif kind == "replace":
        old, new = op[2], op[3]
        n = load(rel).count(old)
        if n != 1: print("MATCHES", n, rel, repr(old[:70])); ok = False
        else: texts[rel] = texts[rel].replace(old, new)
    else: raise SystemExit("unknown " + kind)
if not ok: raise SystemExit("not applied")
if dry: print("dry run ok:", len(mod.EDITS), "edits in", len(texts), "files"); raise SystemExit(0)
for rel, text in texts.items():
    with open(os.path.join(PKG, rel), "w") as f: f.write(text)
print("applied:", len(mod.EDITS), "edits in", len(texts), "files:", ", ".join(texts))
