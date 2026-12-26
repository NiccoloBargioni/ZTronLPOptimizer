#!/usr/bin/env python3
"""Records of the repair of §13.17 item 53 (a). Every edit replaces a text that is there once."""
import os, sys
root = sys.argv[1]
def edit(path, pairs):
    full = os.path.join(root, path)
    t = open(full, encoding="utf-8").read()
    for old, new in pairs:
        if t.count(old) != 1:
            raise SystemExit(f"refused in {path}: {t.count(old)} occurrences of {old[:70]!r}")
        t = t.replace(old, new)
    return full, t
REPAIRED = ("**Repaired on 2026-12-22 at the owner's word (\"Yes, continue\", on \"add the live-mark check to `undo(to:)`\"):** "
            "the propagator keeps the heights of the live marks (`mark()` notes its height; `undo(to:)` takes only one of them, "
            "forgets those above it and stops the process for anything else, also for the height of the trail where no mark was "
            "taken and for a spent mark). The three tests pass unchanged and went to `PropagationTests`, with "
            "`anUndoBelowZeroOrAboveTheHeightStopsTheProcess` and `aLiveMarkCanBeUndoneToAndASpentHeightMarkedAgain`; "
            "`handoff/redgreen-prp02/repair-53a/README.md`.")
out = []
out.append(edit("SPECIFICATION-v0.2.md", [
    ("    (a) *High, open: `undo(to:)` does not check that its number is a mark.* Its comment says",
     "    (a) *High, repaired 2026-12-22: `undo(to:)` did not check that its number is a mark.*\n    " + REPAIRED + "\n    As it was found: its comment said"),
    ("**and a number in between that `mark()` never returned is not noticed, against the function's own comment: the high finding of the review, open (§13.17 item 53 (a))**",
     "**and a number in between that `mark()` never returned was not noticed, against the function's own comment: the high finding of the review, repaired on 2026-12-22 with a stack of the live marks (§13.17 item 53 (a))**"),
    ("so the columns changed since a mark are the columns of `trail[mark...]`, each taken once; `undo(to:)` takes only a value that `mark()` returned and does not check it (item 53 (a), open).",
     "so the columns changed since a mark are the columns of `trail[mark...]`, each taken once; `undo(to:)` takes only a live mark, a value that `mark()` returned and that the trail has not been undone below, and stops the process for anything else (item 53 (a), repaired 2026-12-22)."),
    ("because a mark taken with rows queued has them queued again by every `undo(to:)` to it; `undo(to:)` takes only a value that `mark()` returned and does not check it (item 53 (a), open).",
     "because a mark taken with rows queued has them queued again by every `undo(to:)` to it; `undo(to:)` takes only a live mark and stops the process for anything else (item 53 (a), repaired 2026-12-22)."),
]))
out.append(edit("verification/implementation/NOTES.md", [
    ("   the trail has been undone below). The code does not check it, against its own comment:\n   the high finding of the review, open, item 53 (a). `trail.count` is not a mark unless\n   `mark()` was called at that height: an undo to it empties the queue.\n",
     "   the trail has been undone below). Since 2026-12-22 the code checks it (item 53 (a),\n   repaired: a stack of the live marks' heights) and stops the process for anything else.\n   `trail.count` is not a mark unless `mark()` was called at that height.\n"),
    ("item 53 (a), high: no check that the number is a mark; (b), medium: a propagator that never\nmarks keeps the whole trail",
     "item 53 (b), medium: a propagator that never\nmarks keeps the whole trail"),
    ("(e), low: the stale crossing row.\n",
     "(e), low: the stale crossing row. Item 53 (a), the high one, was repaired on 2026-12-22 at the\nowner's word: `handoff/redgreen-prp02/repair-53a/README.md`.\n"),
]))
for full, t in out:
    open(full, "w", encoding="utf-8").write(t)
    print("written:", full)
