#!/usr/bin/env python3
"""STB-08.1: python3 -I edit.py <package root> check|tests|stub|final
Texts are the sibling files tests1.swift, corpus_stub.swift, corpus_final.swift."""
import os, sys

KIT = os.path.dirname(os.path.abspath(__file__))
ROOT, MODE = sys.argv[1], sys.argv[2]
DIR = os.path.join(ROOT, "Tests/ZTronLPIntegrationTests")
TESTS = os.path.join(DIR, "MIPLIB2017StabilityTests.swift")
CORPUS = os.path.join(DIR, "MIPLIB2017Corpus.swift")

def text(name):
    with open(os.path.join(KIT, name), encoding="utf-8") as f:
        return f.read()

def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()

def write(path, content):
    with open(path, "w", encoding="utf-8") as f:
        f.write(content)

if MODE == "check":
    ok = os.path.isdir(DIR) and not os.path.exists(TESTS) and not os.path.exists(CORPUS)
    print("check:", "ok (directory there, both files new)" if ok else "FAILED (directory missing or a file already exists)")
    sys.exit(0 if ok else 1)
elif MODE == "tests":
    assert not os.path.exists(TESTS), "tests file already exists"
    write(TESTS, text("tests1.swift"))
elif MODE == "stub":
    assert not os.path.exists(CORPUS), "helper file already exists"
    write(CORPUS, text("corpus_stub.swift"))
elif MODE == "final":
    assert read(CORPUS) == text("corpus_stub.swift"), "the helper is not the stub"
    write(CORPUS, text("corpus_final.swift"))
else:
    sys.exit("modes: check tests stub final")
print(MODE, "done")
