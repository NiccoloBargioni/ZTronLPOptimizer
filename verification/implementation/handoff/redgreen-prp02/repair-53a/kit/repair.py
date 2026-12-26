#!/usr/bin/env python3
"""The repair of the review's finding 1 of PRP-02 (§13.17 item 53 (a)): `undo(to:)` takes
only a live mark. Owner, 2026-12-22: "Yes, continue" on "add the live-mark check to `undo(to:)`".

    python3 -I repair.py <package root> source     # Propagation.swift: the stack of live marks
    python3 -I repair.py <package root> tests      # the three exit tests leave the finding suite

Every edit replaces a text that is there exactly once; otherwise nothing is written.
"""
import os
import sys

root, what = sys.argv[1], sys.argv[2]
SOURCE = "Sources/ZTronLPCore/Model/Propagation.swift"
TESTS = "Tests/ZTronLPCoreTests/PropagationTests.swift"
FINDINGS = "Tests/ZTronLPCoreTests/PropagationReviewFindingTests.swift"


def read(path):
    return open(os.path.join(root, path), encoding="utf-8").read()


def once(text, old, new, what):
    if text.count(old) != 1:
        raise SystemExit(f"refused ({what}): {text.count(old)} occurrences of {old[:70]!r}")
    return text.replace(old, new)


def between(text, start, end, what):
    """The text from `start` up to `end` (not included), each there once after `start`."""
    if text.count(start) != 1:
        raise SystemExit(f"refused ({what}): the start is there {text.count(start)} times")
    i = text.index(start)
    j = text.index(end, i)
    return text[i:j]


if what == "source":
    t = read(SOURCE)
    t = once(t, """    private var savedQueues: [(height: Int, rows: [Int])] = []
""", """    private var savedQueues: [(height: Int, rows: [Int])] = []
    /// The heights of the marks that can still be undone to, ascending and each once:
    /// `mark()` notes its height, `undo(to:)` takes only one of them and forgets those above
    /// it. A mark whose height the trail has been undone below is spent (the review of the
    /// group, finding 1, repaired 2026-12-22).
    private var liveMarks: [Int] = []
""", "the state")
    t = once(t, """    /// `undo(to:)` has to leave them queued. That is why the function is mutating. With an
    /// empty queue, the case after `.consistent`, nothing is saved and nothing changes. Of
""", """    /// `undo(to:)` has to leave them queued. That is why the function is mutating. With an
    /// empty queue, the case after `.consistent`, no queue is saved. Either way the height is
    /// noted as a live mark, which is what `undo(to:)` asks for. Of
""", "the comment of mark()")
    t = once(t, """        let height = trail.count
        if !queue.isEmpty && savedQueues.last?.height != height {
            savedQueues.append((height, queue.rows))
        }
        return height
""", """        let height = trail.count
        if liveMarks.last != height { liveMarks.append(height) }
        if !queue.isEmpty && savedQueues.last?.height != height {
            savedQueues.append((height, queue.rows))
        }
        return height
""", "mark()")
    t = once(t, """    /// - Parameter mark: A value that `mark()` returned and that is not above the height of
    ///   the trail (a mark is spent once the trail has been undone below it). Anything else
    ///   stops the process: it is a mistake of the caller's that no answer would repair.
    public mutating func undo(to mark: Int) {
        precondition(
            mark >= 0 && mark <= trail.count,
            "LinearPropagator.undo: \\(mark) is not a mark of this trail (its height is \\(trail.count))")
""", """    /// - Parameter mark: A value that `mark()` returned and that is still live: a mark is
    ///   spent once the trail has been undone below its height. The propagator keeps the
    ///   heights of the live marks, and anything else stops the process, also a height of
    ///   the trail at which no mark was taken: it is a mistake of the caller's that no answer
    ///   would repair, and an undo to such a number would lose the rows that were queued
    ///   there. The mark itself stays live, and so do the marks below it.
    public mutating func undo(to mark: Int) {
        // The live marks ascend, and the one asked for is the last or close to it: the
        // search starts at the end.
        guard let index = liveMarks.lastIndex(of: mark) else {
            preconditionFailure(
                "LinearPropagator.undo: \\(mark) is not a live mark of this trail (its height is \\(trail.count))")
        }
        liveMarks.removeSubrange((index + 1)...)
""", "undo(to:)")
    open(os.path.join(root, SOURCE), "w", encoding="utf-8").write(t)
    print("written:", SOURCE)

elif what == "tests":
    f = read(FINDINGS)
    start = "    /// Finding 1 (high), a sentence of `undo(to:)` that the code does not keep:"
    end = "    /// Finding 2 (medium):"
    moved = between(f, start, end, "the three tests")
    if moved.count("@Test func") != 3:
        raise SystemExit("refused: not three tests between the marks")
    f = once(f, moved, "", "the tests in the finding suite")
    f = once(f, "// The findings of the review of group PRP-02 (2026-12-19; one high, one medium, one low) are in\n// a section of their own at the end of the file, with their report named there.\n",
             "// The findings of the review of group PRP-02 (2026-12-19) that are open, one medium and one\n// low, are in a section of their own at the end of the file, with their report named there.\n// Its high finding was repaired on 2026-12-22, and its three tests went to `PropagationTests`.\n",
             "the header of the finding suite")
    # The tests as they were, but for the type that owns `chain()` and for the sentence that
    # said they fail.
    body = moved.replace("PropagationReviewFindingTests.chain()", "PropagationTests.chain()")
    if body.count("PropagationTests.chain()") != 3:
        raise SystemExit("refused: the three calls of chain()")
    body = body.replace("    /// FAILS: the call returns.", "    /// Before the repair the call returned:")
    body = body.replace("    /// FAILS: the call returns, and", "    /// Before the repair the call returned, and")
    body = body.replace("    /// FAILS: the call returns, with", "    /// Before the repair the call returned, with")
    if "FAILS" in body:
        raise SystemExit("refused: a FAILS sentence is left")
    t = read(TESTS)
    if "PRP-02: the repair of the review's finding 1" in t:
        raise SystemExit("refused: the tests are there already")
    extra = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "extra.swift"), encoding="utf-8").read()
    t = t.rstrip("\n") + "\n" + """
// MARK: - PRP-02: the repair of the review's finding 1 (live marks, 2026-12-22)
//
// `undo(to:)` takes only a live mark (§13.17 item 53 (a)). The first three tests are the ones
// that failed on purpose in `PropagationReviewFindingTests` from 2026-12-19 until the repair;
// their assertions are unchanged.

extension PropagationTests {
""" + body.rstrip("\n") + "\n\n" + extra.rstrip("\n") + "\n}\n"
    open(os.path.join(root, FINDINGS), "w", encoding="utf-8").write(f)
    open(os.path.join(root, TESTS), "w", encoding="utf-8").write(t)
    print("written:", FINDINGS)
    print("written:", TESTS)
else:
    raise SystemExit(__doc__)
