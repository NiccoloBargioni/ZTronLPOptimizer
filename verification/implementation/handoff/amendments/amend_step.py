"""A step's record, written in one go: text appended to cells of its row in
SPECIFICATION-v0.2.md, a section appended to NOTES.md, and a note line in the journal.
Used by the run of 2026-12-09 ("Close STB 04.8 up to 08.4"); each use has its own JSON file
beside this script, which holds the texts.

usage: python3 -I amend_step.py <file.json> check | write

The JSON: {"step": "STB-05.1",
           "cells": [{"old": "<end of a cell> | <start of the next>", "add": "<text appended to the first cell>"}, ...],
           "replace": [{"old": "...", "new": "..."}, ...]          (optional; exact, once, in the specification)
           "section": "## <title of the new NOTES.md section>",   (optional)
           "notes": "<its body>",
           "note": "<the journal note>"}                           (optional)
Nothing is written unless every `old` occurs exactly once, no added cell text holds a column
separator, and the notes do not hold the section yet.
"""
import datetime, json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[4]
SPEC = ROOT / "SPECIFICATION-v0.2.md"
NOTES = ROOT / "verification/implementation/NOTES.md"
JOURNAL = ROOT / "verification/implementation/STEPS.jsonl"

if len(sys.argv) != 3 or sys.argv[2] not in ("check", "write"):
    sys.exit("usage: python3 -I amend_step.py <file.json> check | write")
data = json.loads(pathlib.Path(sys.argv[1]).read_text())
spec = SPEC.read_text()
notes = NOTES.read_text()
problems = []
for cell in data.get("cells", []):
    if spec.count(cell["old"]) != 1:
        problems.append(f"{spec.count(cell['old'])} matches: {cell['old'][:70]}")
    if " | " not in cell["old"]:
        problems.append(f"no cell boundary in: {cell['old'][:70]}")
    if "|" in cell["add"]:
        problems.append(f"a column separator in the text added after: {cell['old'][:50]}")
for item in data.get("replace", []):
    if spec.count(item["old"]) != 1:
        problems.append(f"{spec.count(item['old'])} matches: {item['old'][:70]}")
if data.get("section") and data["section"] in notes:
    problems.append("the notes already hold the section")
if problems:
    sys.exit("nothing written:\n  " + "\n  ".join(problems))
if sys.argv[2] == "check":
    sys.exit("check: every anchor found once, nothing written")
for cell in data.get("cells", []):
    head, tail = cell["old"].split(" | ", 1)
    spec = spec.replace(cell["old"], head + cell["add"] + " | " + tail)
for item in data.get("replace", []):
    spec = spec.replace(item["old"], item["new"])
SPEC.write_text(spec)
if data.get("section"):
    NOTES.write_text(notes.rstrip("\n") + "\n\n" + data["section"] + "\n\n" + data["notes"].rstrip("\n") + "\n")
if data.get("note"):
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    with JOURNAL.open("a") as journal:
        journal.write(json.dumps({"step": data["step"], "event": "note", "time": stamp, "text": data["note"]},
                                 ensure_ascii=False) + "\n")
print(f"{data['step']}: specification, notes and journal amended")
