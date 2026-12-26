#!/usr/bin/env python3
"""Group PRP-02 (trail and undo): each step's own cut of the three files, from the baseline.

    python3 -I prp02.py <package root> <step 0..4> [--stub] [--tests <0..4>] [--check]

Step 0 is the baseline (the files as they were before the group). `--stub` gives the step's
interface with empty answers, for the red run (steps 1 and 2; step 3 has no new interface and
its red run is step 2's source; step 4 is a test alone, by the row's agent, and its source is
step 3's). `--tests k` writes the tests of steps 1..k (default: the
step's own number). The script refuses unless each file under the root is one of the states it
can produce itself, so it never writes over a file that someone else has changed.
`4 --settled` writes the source of step 4 with two doc comments reworded after the review.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE = "Sources/ZTronLPCore/Model/Propagation.swift"
ACTIVITY = "Sources/ZTronLPCore/Model/RowActivity.swift"
TESTS = "Tests/ZTronLPCoreTests/PropagationTests.swift"


def base(path):
    return open(os.path.join(HERE, "base", os.path.basename(path)), encoding="utf-8").read()


def block(name):
    return open(os.path.join(HERE, "blocks", name), encoding="utf-8").read()


def once(text, old, new, what):
    count = text.count(old)
    if count != 1:
        raise SystemExit(f"{what}: {count} occurrences of {old[:60]!r}")
    return text.replace(old, new)


def settled(text):
    """Two doc comments reworded after the group's review (findings 3 and 5): comment lines only."""
    text = once(text, block("settled-mark.old"), block("settled-mark.new"), "comment of mark()")
    return once(text, block("settled-undo.old"), block("settled-undo.new"), "comment of undo(to:)")


def source(step, stub):
    text = base(SOURCE)
    if step == 0:
        return text
    full = step if not stub else step - 1  # what is really built
    # The file's header, the type's comment and the comment of `crossingRow`: from step 2 on,
    # where `undo(to:)` exists.
    if step >= 2:
        text = once(text, block("header.old"), block("header.new"), "header")
        text = once(text, block("doc.old"), block("doc.new"), "type comment")
        text = once(text, block("crossing.old"), block("crossing.new"), "crossing comment")
    # The stored properties.
    state = block("state.swift") if full < 3 else block("state3.swift")
    text = once(text, "    private var crossingRow: Int?\n", "    private var crossingRow: Int?\n" + state, "state")
    # `install`: the trail is pushed from step 1 on, the activities are saved from step 3 on.
    if full >= 1:
        text = once(text, block("install.old"), block("install3.swift") if full >= 3 else block("install1.swift"),
                    "install")
        text = once(text, "        return .consistent\n", block("consistent.swift"), "propagate")
    # `mark` (step 1) and `undo` (step 2; its stub does nothing; step 3 writes activities back).
    section = block("mark.swift")
    if step >= 2:
        if stub and step == 2:
            section += block("undo-stub.swift")
        elif full >= 3:
            section += block("undo3.swift")
        else:
            section += block("undo2.swift")
    text = once(text, "    // MARK: - Bounds given by the caller\n",
                section + "    // MARK: - Bounds given by the caller\n", "trail section")
    if full >= 2:
        text = once(text, block("queue.old"), block("queue.new"), "queue")
    return text


def activity(step, stub):
    text = base(ACTIVITY)
    full = step if not stub else step - 1
    if full >= 3:
        text = once(text, "    // MARK: - Equality\n", block("activity.swift") + "    // MARK: - Equality\n", "activity")
    return text


def tests(upto):
    text = base(TESTS)
    if upto == 0:
        return text
    text = once(text, "import Testing\n@testable import ZTronLPCore\n",
                "import Testing\nimport ZTronLPTestSupport\n@testable import ZTronLPCore\n", "imports")
    body = block("tests-head.swift")
    for k in range(1, upto + 1):
        body += block(f"tests{k}.swift")
    return text.rstrip("\n") + "\n\n" + body + "}\n"


def states():
    out = {SOURCE: set(), ACTIVITY: set(), TESTS: set()}
    for step in range(0, 5):
        for stub in (False, True):
            if stub and step not in (1, 2):
                continue
            out[SOURCE].add(source(step, stub))
            out[ACTIVITY].add(activity(step, stub))
    out[SOURCE].add(settled(source(4, False)))
    for upto in range(0, 5):
        out[TESTS].add(tests(upto))
    return out


def main() -> int:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) < 2:
        print(__doc__)
        return 2
    root, step = args[0], int(args[1])
    stub = "--stub" in sys.argv
    check = "--check" in sys.argv
    upto = step
    if "--tests" in sys.argv:
        upto = int(sys.argv[sys.argv.index("--tests") + 1])
        args.remove(str(upto)) if str(upto) in args[2:] else None
    wanted = {SOURCE: source(step, stub), ACTIVITY: activity(step, stub), TESTS: tests(upto)}
    if "--settled" in sys.argv:  # step 4 with the two comments of the review; the tests are settle.py's
        if step != 4 or stub:
            raise SystemExit("--settled goes with step 4")
        wanted = {SOURCE: settled(source(4, False))}
    known = states()
    for path, text in wanted.items():
        now = open(os.path.join(root, path), encoding="utf-8").read()
        if now not in known[path] and now != text:
            print(f"refused: {path} under {root} is in none of the group's states")
            return 1
    if check:
        print("every file is in a known state; nothing written")
        return 0
    for path, text in wanted.items():
        full = os.path.join(root, path)
        if open(full, encoding="utf-8").read() != text:
            open(full, "w", encoding="utf-8").write(text)
            print("written:", path)
    print(f"state: step {step}{' (stub)' if stub else ''}{' with the comments of the review' if '--settled' in sys.argv else f', tests of steps 1..{upto}'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
