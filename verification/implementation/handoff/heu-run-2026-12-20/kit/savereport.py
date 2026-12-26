#!/usr/bin/env python3
"""savereport.py <agent-id> <text the report contains> <out-file>...
Writes the latest hand-back report of that agent that contains the text, taken from this
session's transcript, to each out-file (the harness's two-space indent removed)."""
import json, re, sys
SRC = "/Users/admin/.claude/projects/-Users-admin-Documents-ZTronLPOptimizer/e89f9ce6-1dc0-4817-b880-a6481549d1ea.jsonl"
def strings(o):
    if isinstance(o, str): yield o
    elif isinstance(o, list):
        for x in o: yield from strings(x)
    elif isinstance(o, dict):
        for v in o.values(): yield from strings(v)
aid, mark, outs = sys.argv[1], sys.argv[2], sys.argv[3:]
best = None
for line in open(SRC, encoding="utf-8"):
    if mark not in line or aid not in line: continue
    try: o = json.loads(line)
    except Exception: continue
    for t in strings(o):
        for m in re.finditer(r'<agent-message from="' + aid + r'">\n(.*?)</agent-message>', t, re.S):
            b = m.group(1)
            if mark in b and "This session is being continued" not in b: best = b
if best is None: sys.exit("savereport: not found")
body = "\n".join(l[2:] if l.startswith("  ") else l for l in best.split("\n"))
for p in outs: open(p, "w", encoding="utf-8").write(body)
print("savereport:", body.count("\n"), "lines ->", len(outs), "file(s)")
