#!/usr/bin/env python3
"""Generates IP-0N.md from work/tpl/IP-0N.md by expanding directives.

Directives (each alone on a line):
  {{CREATE path}}                   **CREATE** block with the clone's file
  {{CREATEPIN path f1 f2 ...}}      the same, with the bodies of the named tests wrapped
  {{UNWRAP path f1 f2 ...}}         **EDIT** block: FIND wrapped test, REPLACE unwrapped test
The known-issue comments of the wrappers are in WRAP below.
"""
import os
import re
import sys

SP = "/private/tmp/claude-501/-Users-admin--claude-spares-spare-MLHkY0/86d7a3ac-5b6c-42ff-878f-01dfa91cbec8/scratchpad"
CLONE = os.path.join(SP, "proto/IPA")
OUT = os.path.join(SP, "plan/IPA")
TPL = os.path.join(OUT, "work/tpl")

WRAP = {
    "crossoverLiteReportsTheVerdictOfItsSimplex":
        "A3-01, B3-01: the interior solution is returned as optimal against the verdict of crossover's simplex",
    "anImprovingEmptyColumnDoesNotMakeAnInfeasibleModelUnbounded":
        "A3-01: with an improving empty column the same point makes the answer unbounded",
    "theSimplexFinishesWhatTheIterationCouldNot":
        "A3-03: complementarity closed with a large residual is answered infeasibleOrUnbounded",
    "withoutCrossoverTheFailureIsNamed#NonConvergenceTests":
        "A3-03: complementarity closed with a large residual is answered infeasibleOrUnbounded",
    "anInfeasibleModelGetsTheVerdictOfTheSimplex":
        "A3-03: the run is not handed to the simplex, which would decide it",
    "theSimplexSolvesWhatIsTooLargeForTheIteration":
        "B3-03: an iterate beyond 1e12 is answered infeasibleOrUnbounded before the first step",
    "withoutCrossoverTheFailureIsNamed#LargeMagnitudeTests":
        "B3-03: an iterate beyond 1e12 is answered infeasibleOrUnbounded before the first step",
    "anUnboundedModelGetsTheVerdictOfTheSimplex":
        "B3-03: the run is not handed to the simplex, which would decide it",
}


def read(rel):
    with open(os.path.join(CLONE, rel), encoding="utf-8") as handle:
        return handle.read()


def span(lines, name):
    """Line range [start, end] of test `name`: its signature line to its closing brace."""
    start = next(i for i, line in enumerate(lines) if re.search(r"\bfunc " + re.escape(name) + r"\(", line))
    assert lines[start].rstrip().endswith("{"), lines[start]
    end = next(i for i in range(start + 1, len(lines)) if lines[i] == "    }")
    return start, end


def comment_for(name, path):
    suite = os.path.basename(path).replace(".swift", "")
    return WRAP.get(name + "#" + suite) or WRAP[name]


def wrapped(lines, name, path):
    start, end = span(lines, name)
    body = lines[start + 1:end]
    new = ['        await withKnownIssue("' + comment_for(name, path) + '") {']
    new += [("    " + line) if line.strip() else line for line in body]
    new += ["        }"]
    return lines[:start + 1] + new + lines[end:]


def fence(text, info="swift"):
    ticks = "```"
    while ticks in text:
        ticks += "`"
    return ticks + info + "\n" + text.rstrip("\n") + "\n" + ticks


def expand(match_line):
    parts = match_line.strip()[2:-2].split()
    op, path, names = parts[0], parts[1], parts[2:]
    text = read(path)
    lines = text.rstrip("\n").split("\n")
    if op == "CREATE":
        return "**CREATE** `" + path + "`\n" + fence(text)
    if op == "CREATEPIN":
        for name in names:
            lines = wrapped(lines, name, path)
        return "**CREATE** `" + path + "`\n" + fence("\n".join(lines) + "\n")
    if op == "UNWRAP":
        out = ["**EDIT** `" + path + "`"]
        for name in names:
            start, end = span(lines, name)
            plain = lines[start:end + 1]
            pin = wrapped(lines, name, path)
            pstart, pend = span(pin, name)
            out.append("**FIND**\n" + fence("\n".join(pin[pstart:pend + 1])))
            out.append("**REPLACE**\n" + fence("\n".join(plain)))
        return "\n".join(out)
    raise SystemExit("unknown directive " + op)


def main():
    for name in sorted(os.listdir(TPL)):
        if not name.endswith(".md"):
            continue
        with open(os.path.join(TPL, name), encoding="utf-8") as handle:
            source = handle.read().split("\n")
        result = [expand(line) if line.startswith("{{") and line.rstrip().endswith("}}") else line for line in source]
        with open(os.path.join(OUT, name), "w", encoding="utf-8") as handle:
            handle.write("\n".join(result))
        print("wrote", name)


if __name__ == "__main__":
    sys.exit(main())
