#!/usr/bin/env python3
"""The settlement of the review of PRP-02: tests only. Appends `gaps.swift` to PropagationTests.swift
and `findings.swift` to PropagationReviewFindingTests.swift under <package root>. Refuses unless
each file ends as it did after step 4 (or already has the block: then it leaves it)."""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
root = sys.argv[1]
for path, name, mark in (
    ("Tests/ZTronLPCoreTests/PropagationTests.swift", "gaps.swift", "// MARK: - PRP-02: the closing review of the group"),
    ("Tests/ZTronLPCoreTests/PropagationReviewFindingTests.swift", "findings.swift", "// MARK: - Group PRP-02: the trail and undo"),
):
    full = os.path.join(root, path)
    text = open(full, encoding="utf-8").read()
    block = open(os.path.join(here, name), encoding="utf-8").read()
    if mark in text:
        head = text[: text.index(mark)].rstrip("\n") + "\n"
    else:
        head = text
    if not head.endswith("}\n"):
        raise SystemExit(f"refused: {path} does not end with a closing brace")
    new = head + block
    if new != text:
        open(full, "w", encoding="utf-8").write(new)
        print("written:", path)
    else:
        print("unchanged:", path)
