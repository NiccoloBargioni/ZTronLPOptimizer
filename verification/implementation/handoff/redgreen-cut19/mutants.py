#!/usr/bin/env python3
"""Runs the mutants of a review of group CUT-19 in the scratch copy: each is one change to a
source file; the group's filter is run with it, and the tests that fail are listed. A gap is
closed when a mutant fails only tests written after the review (those of
MIRCutTests+ReviewGaps.swift), i.e. every older test passes with it.
usage: python3 -I mutants.py <table.json> <out.txt>
The table: {"file": "<path in the package>", "new": ["<test names written after the review>"],
            "mutants": [{"name": "...", "old": "...", "new": "..."}]}"""
import json, re, subprocess, sys
PKG = "/private/tmp/claude-501/s/102467468737/scratchpad/pkg"
table = json.load(open(sys.argv[1]))
path = f"{PKG}/{table['file']}"
original = open(path).read()
lines = []
try:
    for m in table["mutants"]:
        assert original.count(m["old"]) == 1, (m["name"], original.count(m["old"]))
        open(path, "w").write(original.replace(m["old"], m["new"]))
        run = subprocess.run(["swift", "test", "--filter", "ZTronLPBranchAndBoundTests.MIRCutTests"],
                             cwd=PKG, capture_output=True, text=True)
        out = re.sub(r"\x1b\[[0-9;]*m", "", run.stdout + run.stderr)
        failed = sorted(set(re.findall(r"✘ Test (\w+)\(\) failed", out)))
        crashed = "error: Exited with" in out or "unexpected signal" in out or "Fatal error" in out
        built = "Test run with" in out or crashed or bool(re.search(r"Test \w+\(\) started", out))
        old_failed = [f for f in failed if f not in table["new"]]
        verdict = ("DID NOT BUILD" if not built else
                   "killed by a crash of the test process" if crashed and not failed else
                   "SURVIVES" if not failed and not crashed else
                   "killed by the new tests alone" if not old_failed else
                   "killed, older tests fail too: " + ", ".join(old_failed))
        lines.append(f"{m['name']}\n    exit {run.returncode}; failing: {', '.join(failed) or 'none'}"
                     f"{'; the process crashed' if crashed else ''}\n    {verdict}")
        print(lines[-1], flush=True)
finally:
    open(path, "w").write(original)
open(sys.argv[2], "w").write("\n".join(lines) + "\n")
