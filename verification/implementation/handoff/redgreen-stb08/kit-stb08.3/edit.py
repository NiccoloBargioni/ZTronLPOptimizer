#!/usr/bin/env python3
"""STB-08.3: python3 -I edit.py <package root> check|tests|stub|final
Test-only step. 'tests' appends append_main.swift to the main suite and creates the findings file from findings_head.swift and append_findings.swift. 'stub' and 'final' change nothing (there is no production
code). It applies to a tree that already holds the kits before it (the later kits append to the
files the earlier ones made). The texts are the sibling files of this folder."""
import os, sys

KIT = os.path.dirname(os.path.abspath(__file__))
ROOT, MODE = sys.argv[1], sys.argv[2]
DIR = os.path.join(ROOT, "Tests/ZTronLPIntegrationTests")
MAIN = os.path.join(DIR, "MIPLIB2017StabilityTests.swift")
FINDINGS = os.path.join(DIR, "MIPLIB2017StabilityFindingTests.swift")
MARK = "// MARK: STB-08.3"
ANCHOR = "}\n#endif\n"  # the end of the suite and of the file
USES_MAIN = True
USES_FINDINGS = True
CREATES_FINDINGS = True

def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()

def write(path, content):
    with open(path, "w", encoding="utf-8") as f:
        f.write(content)

def sibling(name):
    return read(os.path.join(KIT, name))

def problems():
    """What stops the step from applying; empty when it applies."""
    found = []
    targets = ([MAIN] if USES_MAIN else []) + ([FINDINGS] if USES_FINDINGS and not CREATES_FINDINGS else [])
    for path in targets:
        if not os.path.exists(path):
            found.append("%s is not there: the kits before this one are not applied" % path)
            continue
        source = read(path)
        if source.count(ANCHOR) != 1 or not source.endswith(ANCHOR):
            found.append("%s: the closing anchor is not found exactly once at the end" % path)
        if MARK in source:
            found.append("%s: already applied" % path)
    if CREATES_FINDINGS:
        if os.path.exists(FINDINGS):
            found.append("%s exists already" % FINDINGS)
        if not os.path.isdir(DIR):
            found.append("%s is not there" % DIR)
    return found

def append(path, add):
    source = read(path)
    write(path, source[: -len(ANCHOR)] + "\n" + add.strip("\n") + "\n" + ANCHOR)

if MODE == "check":
    found = problems()
    print("check:", "ok" if not found else "FAILED: " + "; ".join(found))
    sys.exit(1 if found else 0)
elif MODE == "tests":
    found = problems()
    assert not found, found
    if USES_MAIN:
        append(MAIN, sibling("append_main.swift"))
    if CREATES_FINDINGS:
        write(FINDINGS, sibling("findings_head.swift") + "\n" + sibling("append_findings.swift").strip("\n") + "\n" + ANCHOR)
    elif USES_FINDINGS:
        append(FINDINGS, sibling("append_findings.swift"))
elif MODE in ("stub", "final"):
    pass
else:
    sys.exit("modes: check tests stub final")
print(MODE, "done")
