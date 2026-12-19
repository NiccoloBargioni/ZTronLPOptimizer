"""Writes the files of one step of group CUT-12 into a package folder.

usage: python3 -I build.py <1 to 6 | review> <package folder>

Steps 1 to 5 are cut out of loop.swift.in, constants.in and tests.swift.in (blocks
//#if N, //#elif N, //#else, //#endif: kept from step N on) and put on the files in base/, which
are those of the checkout before the group. Step 6 adds the validity test. `review` appends
the tests that the review left. Nothing is written when the folder's files are not the ones
the step starts from.
"""
import ast, pathlib, sys

kit = pathlib.Path(__file__).resolve().parent
what, pkg = sys.argv[1], pathlib.Path(sys.argv[2])
B, T = "Sources/ZTronLPBranchAndBound/", "Tests/ZTronLPBranchAndBoundTests/"


def cut(text, step):
    out, stack = [], []
    for line in text.splitlines(keepends=True):
        s = line.strip()
        if s.startswith("//#if "):
            ok = step >= int(s.split()[1])
            stack.append([ok, ok])
        elif s.startswith("//#elif "):
            ok = not stack[-1][1] and step >= int(s.split()[1])
            stack[-1] = [ok, stack[-1][1] or ok]
        elif s == "//#else":
            stack[-1] = [not stack[-1][1], True]
        elif s == "//#endif":
            stack.pop()
        elif all(a for a, _ in stack):
            out.append(line)
    assert not stack
    return "".join(out)


def rep(text, pairs):
    for a, b in pairs:
        assert text.count(a) == 1, (text.count(a), a)
        text = text.replace(a, b)
    return text


def files(step):
    read = lambda name: (kit / name).read_text()
    if step == 0:
        return {B + "Cuts/CutLoop.swift": read("base/CutLoop.swift.txt"), B + "Constants.swift": read("base/Constants.swift.txt"),
                B + "Cuts/Cuts.swift": read("base/Cuts.swift.txt"), B + "Cuts/GomoryCuts.swift": read("base/GomoryCuts.swift.txt")}
    out = files(0)
    loop = rep(out[B + "Cuts/CutLoop.swift"], [(
        "// cuts as rows, the basis it is solved again from, and that solve.\n",
        "// cuts as rows, the basis it is solved again from, that solve, and the loop itself.\n")])
    out[B + "Cuts/CutLoop.swift"] = loop.rstrip("\n") + "\n" + cut(read("loop.swift.in"), step)
    anchor = "    static let resolveNodeBudgets = 4\n"
    out[B + "Constants.swift"] = rep(out[B + "Constants.swift"], [(anchor, anchor + cut(read("constants.in"), step))])
    if step >= 2:
        out[B + "Cuts/Cuts.swift"] = rep(out[B + "Cuts/Cuts.swift"], ast.literal_eval(read("cuts_edits.txt")))
        out[B + "Cuts/GomoryCuts.swift"] = rep(out[B + "Cuts/GomoryCuts.swift"], ast.literal_eval(read("gomory_edits.txt")))
    out[T + "CutTests+Rounds.swift"] = cut(read("tests.swift.in"), step)
    return out


def check(step):
    for name, text in files(step).items():
        if (pkg / name).read_text() != text:
            sys.exit(f"{name} is not what step {step} leaves: nothing written")


if what == "review":
    check(5)
    new = {}
    for name, part in (("CutTests+ReviewGaps.swift", "append-ReviewGaps.txt"), ("CutReviewFindingTests.swift", "append-CutReviewFindingTests.txt")):
        old, add = (pkg / T / name).read_text(), (kit / part).read_text()
        if not old.endswith("    }\n}\n") or add in old:
            sys.exit(f"{name}: does not end as expected, or has the tests already: nothing written")
        new[T + name] = old[:-2] + add
elif what == "6":
    check(5)
    new = {T + "CutTests+RoundsValidity.swift": (kit / "CutTests+RoundsValidity.swift.txt").read_text()}
else:
    check(int(what) - 1)
    new = files(int(what))
for name, text in new.items():
    if not (pkg / name).exists() or (pkg / name).read_text() != text:
        (pkg / name).write_text(text)
        print("wrote", name)
