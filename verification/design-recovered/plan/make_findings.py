#!/usr/bin/env python3
"""Build findings.json (id -> title, severity, label) from VERIFICATION-FINDINGS.md. Read-only on the repo."""
import json, os, re
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "..", "..", "VERIFICATION-FINDINGS.md")
lines = open(SRC, encoding="utf-8").read().split("\n")
labels = {}
for line in lines:
    if line.startswith("| ") and "](#" in line:
        for fid, label in re.findall(r"\[([AB]\d-\d\d)\]\(#[ab]\d-\d\d\) ([^<|]+)", line):
            labels.setdefault(fid, label.strip())
out = {}
for i, line in enumerate(lines):
    m = re.match(r'^#### <a id="[ab]\d-\d\d"></a>([AB]\d-\d\d) · (.*)$', line)
    if not m:
        continue
    fid, title = m.group(1), m.group(2).strip()
    sev = "?"
    for nxt in lines[i + 1:i + 6]:
        s = re.match(r"^- \*\*Severity:\*\* (\w+)", nxt)
        if s:
            sev = s.group(1)
            break
    out[fid] = {"title": title.replace("\\*", "*").replace("\\_", "_"), "severity": sev,
                "label": labels.get(fid, "?")}
json.dump(out, open(os.path.join(HERE, "findings.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
from collections import Counter
print(len(out), Counter(v["severity"] for v in out.values()), Counter(v["label"] for v in out.values()))
