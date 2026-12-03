#!/usr/bin/env python3
"""The step journal (DEF-12, §13.12). Run as `python3 -I Scripts/step.py [options] <command>`.

It reads the groups, gates and steps of SPECIFICATION-v0.2.md through Scripts/spec-lint.py's
parser and keeps `verification/implementation/STEPS.jsonl`: append-only, one JSON object per
line, tracked in git.

Global options (before the command):
  --journal <path>   the journal (default: verification/implementation/STEPS.jsonl)
  --spec <path>      the specification (default: SPECIFICATION-v0.2.md at the package root)
  --repo <path>      the git repository snapshots are taken in (default: the package root)
  --write-order      rewrite ORDER below from §12.2 and the overview, then exit
  --check-order      exit 1 if ORDER below is not what §12.2 and the overview give

Commands:
  start <id> [--again]       refuse an unknown id, an undone predecessor, an undone needed group,
                             a predecessor whose review is owed, a step already done (unless
                             --again); else append `start` (with a snapshot of the tree, like `done`)
                             and print the group header and the row
  done <id> [--filter <name>] [--no-build]
                             run the standing build of §3.4 (and `swift test --filter <name>`),
                             then append `done` with the seconds since `start` and a snapshot
  review <id> --by <model> --effort <e> --findings <n> --fixed <m>
                             append a `review` line to a step that is done
  row <id>                   print the group header lines and the row of a step
  diff <id> [--group]        print what a reviewer is given (git diff between snapshots)
  status                     the next step, open steps, long steps, open findings, reviews owed

Journal lines (JSON objects, keys in this order; `note` only where a person wrote one):
  {"step": "LU-01.1", "event": "start", "time": "2026-12-03T07:42:26Z",
   "snapshot": "<commit>", "head": "<commit>"}   (the two fields only since the review of DEF-12;
                                                 older lines have none and are still read)
  {"step": "LU-01.1", "event": "done", "time": "…", "seconds": 212, "build": true,
   "filter": "name" (only with --filter), "snapshot": "<commit>", "head": "<commit>"}
  {"step": "LU-01.1", "event": "review", "time": "…", "by": "Opus 5.5", "effort": "high",
   "findings": 2, "fixed": 2}
"""
import argparse
import calendar
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import time

# Loading spec-lint.py must not leave a __pycache__ in the tracked Scripts/ directory.
sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DEFAULT_JOURNAL = os.path.join(ROOT, "verification", "implementation", "STEPS.jsonl")
LIMIT_SECONDS = 480
BUILD = ["swift", "build", "--build-tests", "-Xswiftc", "-warnings-as-errors"]
EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"

# The groups and gates in the order of §12.2, then the rest in the overview's order. Written by
# `step.py --write-order` from the specification; Scripts/lint.sh runs `--check-order`.
# ORDER-BEGIN
ORDER = [
    "DEF-12", "BEN-01", "BEN-02", "BEN-03", "DEF-00", "DEF-04", "DEF-13", "PRF-01", "G0",
    "STB-01", "STB-02", "STB-03", "STB-04", "STB-05", "STB-06", "STB-07", "STB-08", "DEF-14",
    "G6", "AUT-01", "UNB-01", "IO-01", "IO-02", "IO-03", "PRF-02", "PRF-03", "PRF-04", "X-01",
    "LU-01", "LU-02", "LU-03", "LU-04", "LU-05", "LU-06", "LU-07", "LU-08", "LU-09", "LU-10",
    "LU-11", "G1", "LU-17", "LU-18", "LU-19", "LU-20", "LU-21", "DEF-08", "SPX-01", "SPX-02",
    "SPX-03", "SPX-04", "SPX-05", "SPX-06", "DEF-03", "CRA-01", "CRA-02", "G7", "X-06",
    "PRP-01", "PRP-02", "FJ-01", "FJ-02", "FJ-03", "FJ-04", "FPR-01", "FPR-02", "HEU-01",
    "HEU-02", "HEU-03", "PMP-01", "PMP-02", "G9", "X-02", "PRE-01", "PRE-02", "PRE-03",
    "PRE-04", "PRE-05", "PRE-06", "PRE-07", "PRE-08", "PRE-09", "PRE-10", "PRE-11", "PRE-12",
    "PRE-13", "PRE-14", "PRE-15", "PRE-16", "PRE-17", "PRE-18", "PRE-19", "PRE-20", "DEF-01",
    "DEF-15", "G3", "PRE-21", "PRE-22", "PRE-23", "PRE-24", "PRE-25", "MPR-01", "MPR-02",
    "MPR-03", "MPR-04", "MPR-05", "CUT-01", "DEF-05", "G4", "PRB-01", "PRB-02", "CUT-02",
    "CUT-03", "CUT-04", "CUT-05", "CUT-06", "CUT-07", "CUT-08", "CUT-09", "CUT-10", "CUT-11",
    "CUT-12", "CUT-13", "CUT-14", "CUT-15", "CUT-16", "CUT-17", "CUT-18", "DEF-02", "G5",
    "CUT-19", "CUT-20", "CUT-21", "CUT-22", "CUT-23", "TRE-01", "TRE-02", "TRE-03", "TRE-04",
    "SUB-01", "SUB-02", "SUB-03", "SYM-01", "SYM-02", "SYM-03", "SYM-04", "DEF-06", "DEF-16",
    "G11", "MEM-01", "MEM-02", "IPM-01", "IPM-02", "DEF-07", "DEF-10", "DEF-11", "G10", "LU-12",
    "LU-13", "LU-14", "LU-15", "LU-16", "DEF-09", "G2", "PAR-01", "PAR-02", "PAR-03", "PAR-04",
    "G8", "G12", "X-03", "X-04", "X-05", "PRF-05",
]
# ORDER-END


def load_lint():
    path = os.path.join(HERE, "spec-lint.py")
    loader = importlib.util.spec_from_file_location("spec_lint", path)
    module = importlib.util.module_from_spec(loader)
    loader.loader.exec_module(module)
    return module


lint = load_lint()


class Die(Exception):
    def __init__(self, message, code=1):
        super().__init__(message)
        self.code = code


# --- the steps ---------------------------------------------------------------------------------

class Entry:
    """A step as step.py knows it: its group, its position, its row."""

    def __init__(self, sid, number, group, cells, line, text, index):
        self.id = sid
        self.number = number
        self.index = index  # position in the group, from 0; a split step's rows are steps of their own
        self.group = group
        self.cells = cells
        self.line = line
        self.text = text  # the row as one table line

    @property
    def review(self):
        cell = self.cells[4].strip()
        return None if cell == "no" else cell


class GroupInfo:
    def __init__(self, group, steps):
        self.id = group.id
        self.title = group.title
        self.needs = group.needs or []
        self.header = group.header
        self.is_gate = group.is_gate
        self.steps = steps


def substitute(text, n):
    return text.replace("G*n*", "G" + n).replace("<n>", n)


def load_spec(path):
    if not os.path.isfile(path):
        raise Die(f"no such specification: {path}", 2)
    spec = lint.parse(path)
    groups = {}
    for gid, group in spec.groups.items():
        steps = []
        if group.is_gate:
            n = gid[1:]
            for k in range(1, lint.gate_step_count(gid) + 1):
                key = f"{gid}.{k}" if gid == "G0" else f"G*n*.{k}"
                row = spec.gate_rows.get(key)
                if row is None:
                    raise Die(f"{path}: the table of §12.3 has no row {key}", 2)
                cells = [substitute(c, n) for c in row.cells]
                cells[0] = f"{gid}.{k}"
                steps.append(Entry(f"{gid}.{k}", k, gid, cells, row.line, "| " + " | ".join(cells) + " |", k - 1))
        else:
            for index, step in enumerate(group.steps):
                steps.append(Entry(step.id, step.number, gid, step.cells, step.line, spec.lines[step.line - 1], index))
        groups[gid] = GroupInfo(group, steps)
    return spec, groups


def derive_order(spec):
    named = list(spec.order_items)
    rest = [gid for gid, _, _, _ in spec.overview if gid not in named]
    return named + [gid for gid in rest if gid not in named]


def order_of(spec, groups):
    order = [gid for gid in ORDER if gid in groups]
    return order + [gid for gid in groups if gid not in order]


def order_block(order):
    lines = ["ORDER = ["]
    row = "   "
    for gid in order:
        item = f' "{gid}",'
        if len(row) + len(item) > 96:
            lines.append(row)
            row = "   "
        row += item
    if row.strip():
        lines.append(row)
    lines.append("]")
    return "\n".join(lines)


def write_order(spec):
    path = os.path.abspath(__file__)
    text = open(path, encoding="utf-8").read()
    begin = text.index("# ORDER-BEGIN\n") + len("# ORDER-BEGIN\n")
    end = text.index("# ORDER-END\n")
    new = text[:begin] + order_block(derive_order(spec)) + "\n" + text[end:]
    if new != text:
        open(path, "w", encoding="utf-8").write(new)
    return len(derive_order(spec))


def check_order(spec):
    derived = derive_order(spec)
    if derived == ORDER:
        print(f"order: {len(ORDER)} groups and gates, as §12.2 and the overview give them")
        return 0
    missing = [g for g in derived if g not in ORDER]
    extra = [g for g in ORDER if g not in derived]
    detail = []
    if missing:
        detail.append("missing " + ", ".join(missing))
    if extra:
        detail.append("unknown " + ", ".join(extra))
    if not detail:
        detail.append("a different order")
    print("step.py: ORDER differs from §12.2 and the overview (" + "; ".join(detail) +
          "); run `python3 -I Scripts/step.py --write-order`", file=sys.stderr)
    return 1


# --- the journal -------------------------------------------------------------------------------

def now_text():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def parse_time(text):
    return calendar.timegm(time.strptime(text, "%Y-%m-%dT%H:%M:%SZ"))


class Journal:
    def __init__(self, path):
        self.path = path
        self.events = []
        if os.path.exists(path):
            with open(path, encoding="utf-8") as handle:
                for number, text in enumerate(handle, start=1):
                    if not text.strip():
                        continue
                    try:
                        event = json.loads(text)
                        event["step"], event["event"], event["time"]
                    except (ValueError, KeyError, TypeError):
                        raise Die(f"{path}:{number}: not a journal line", 2)
                    self.events.append(event)

    def append(self, event):
        os.makedirs(os.path.dirname(os.path.abspath(self.path)), exist_ok=True)
        with open(self.path, "a", encoding="utf-8") as handle:
            handle.write(json.dumps(event, ensure_ascii=False) + "\n")
        self.events.append(event)

    def of(self, sid):
        return [e for e in self.events if e["step"] == sid]

    def state(self, sid):
        """'done' if the last start-or-done line of the step is `done`, 'open' if `start`."""
        last = None
        for e in self.of(sid):
            if e["event"] in ("start", "done"):
                last = e["event"]
        return {"done": "done", "start": "open"}.get(last)

    def last_done(self, sid):
        for e in reversed(self.of(sid)):
            if e["event"] == "done":
                return e
        return None

    def last_start(self, sid):
        for e in reversed(self.of(sid)):
            if e["event"] == "start":
                return e
        return None

    def review(self, sid):
        """The latest `review` line after the step's latest `done`, or None."""
        found = None
        for e in self.of(sid):
            if e["event"] == "done":
                found = None
            elif e["event"] == "review":
                found = e
        return found


# --- what may start ----------------------------------------------------------------------------

def find_step(groups, sid):
    for group in groups.values():
        for step in group.steps:
            if step.id == sid:
                return group, step
    raise Die(f"unknown step id {sid}")


def group_done(journal, group):
    """A needed group counts as done when its last step is done (§12.1 "Needs")."""
    return bool(group.steps) and journal.state(group.steps[-1].id) == "done"


def refusals(groups, journal, group, step):
    """Why `step` may not start: a list of messages, empty when it may."""
    out = []
    if step.index > 0:
        prev = group.steps[step.index - 1]
        if journal.state(prev.id) != "done":
            out.append(f"{prev.id} is not done")
        elif prev.review and journal.review(prev.id) is None:
            out.append(f"the review of {prev.id} is not recorded (its row names: {prev.review}); "
                       f"run step.py review {prev.id} --by <model> --effort <e> --findings <n> --fixed <m>")
    else:
        for name in group.needs:
            needed = groups.get(name)
            if needed is None:
                out.append(f"{group.id} needs {name}, which is not a group or gate")
            elif not group_done(journal, needed):
                out.append(f"{group.id} needs {name}, which is not done (its last step {needed.steps[-1].id} is not)")
    return out


def print_row(groups, group, step):
    for _, text in group.header:
        print(text)
    print()
    print(step.text)


# --- git ---------------------------------------------------------------------------------------

def git(repo, *args, env=None, check=True):
    result = subprocess.run(["git", "-C", repo, *args], capture_output=True, text=True, env=env)
    if check and result.returncode != 0:
        raise Die(f"git {' '.join(args)}: {result.stderr.strip()}")
    return result


def is_git_repo(repo):
    return git(repo, "rev-parse", "--git-dir", check=False).returncode == 0


def take_snapshot(repo, sid, kind):
    """A commit of every file that is not ignored, new files included, built on a temporary
    index: the repository's own index is never touched. `HEAD` itself when the tree is clean.
    Every snapshot stays referenced: under refs/steps/<id>.<kind>-<first 12 of the commit> (kind
    is `start` or `done`), and a `done` also under refs/steps/<id>, the latest. Returns
    (snapshot, head), head being None before the first commit; None when `repo` is not a git
    repository. A failure inside a git repository is a Die."""
    if not is_git_repo(repo):
        return None
    head_result = git(repo, "rev-parse", "--verify", "-q", "HEAD^{commit}", check=False)
    head = head_result.stdout.strip() if head_result.returncode == 0 else None
    with tempfile.TemporaryDirectory(prefix="step-index-") as scratch:
        env = dict(os.environ, GIT_INDEX_FILE=os.path.join(scratch, "index"),
                   GIT_AUTHOR_NAME="step.py", GIT_AUTHOR_EMAIL="step.py@localhost",
                   GIT_COMMITTER_NAME="step.py", GIT_COMMITTER_EMAIL="step.py@localhost")
        git(repo, "add", "-A", env=env)
        tree = git(repo, "write-tree", env=env).stdout.strip()
        head_tree = git(repo, "rev-parse", "HEAD^{tree}", check=False).stdout.strip() if head else None
        if head and tree == head_tree:
            snapshot = head
        else:
            args = ["commit-tree", tree, "-m", f"step {sid} {kind}"]
            if head:
                args[2:2] = ["-p", head]
            snapshot = git(repo, *args, env=env).stdout.strip()
    git(repo, "update-ref", f"refs/steps/{sid}.{kind}-{snapshot[:12]}", snapshot)
    if kind == "done":
        git(repo, "update-ref", f"refs/steps/{sid}", snapshot)
    return snapshot, head


def snapshot_fields(repo, sid, kind):
    """The journal fields of a snapshot; a warning and no fields outside a git repository."""
    taken = take_snapshot(repo, sid, kind)
    if taken is None:
        print(f"step.py: {repo} is not a git repository; no snapshot recorded", file=sys.stderr)
        return {}
    return {"snapshot": taken[0], "head": taken[1]}


# --- commands ----------------------------------------------------------------------------------

def cmd_start(ctx, args):
    group, step = find_step(ctx.groups, args.id)
    state = ctx.journal.state(step.id)
    if state == "done" and not args.again:
        raise Die(f"{step.id} is already done; `start {step.id} --again` redoes it")
    problems = refusals(ctx.groups, ctx.journal, group, step)
    if problems:
        raise Die(f"cannot start {step.id}: " + "; ".join(problems))
    event = {"step": step.id, "event": "start", "time": now_text()}
    event.update(snapshot_fields(ctx.repo, step.id, "start"))
    ctx.journal.append(event)
    print_row(ctx.groups, group, step)
    return 0


def split_rule(sid, seconds):
    return (f"step.py: {sid} took {seconds} s, over {LIMIT_SECONDS} s (8 minutes). §3.4: a step that is not "
            f"done after 8 minutes is stopped and split; the split is recorded in the specification as "
            f"{sid}a, {sid}b.")


def run(command, repo):
    print("+ " + " ".join(command), flush=True)
    try:
        return subprocess.run(command, cwd=repo).returncode
    except FileNotFoundError:
        print(f"step.py: {command[0]} not found", file=sys.stderr)
        return 127


def cmd_done(ctx, args):
    group, step = find_step(ctx.groups, args.id)
    state = ctx.journal.state(step.id)
    if state == "done":
        raise Die(f"{step.id} is already done")
    if state is None:
        raise Die(f"{step.id} was not started; run `step.py start {step.id}` first")
    if not args.no_build:
        if run(BUILD, ctx.repo) != 0:
            raise Die(f"the standing build failed; {step.id} is not recorded as done")
        if args.filter:
            if run(["swift", "test", "--filter", args.filter], ctx.repo) != 0:
                raise Die(f"swift test --filter {args.filter} failed; {step.id} is not recorded as done")
    seconds = int(round(time.time() - parse_time(ctx.journal.last_start(step.id)["time"])))
    event = {"step": step.id, "event": "done", "time": now_text(), "seconds": seconds,
             "build": not args.no_build}
    if args.filter:
        event["filter"] = args.filter
    event.update(snapshot_fields(ctx.repo, step.id, "done"))
    ctx.journal.append(event)
    print(f"{step.id} done in {seconds} s")
    if seconds > LIMIT_SECONDS:
        print(split_rule(step.id, seconds))
    return 0


def cmd_review(ctx, args):
    group, step = find_step(ctx.groups, args.id)
    if ctx.journal.state(step.id) != "done":
        raise Die(f"{step.id} is not done; a review follows a passed check")
    if args.findings < 0 or args.fixed < 0 or args.fixed > args.findings:
        raise Die("--fixed must be between 0 and --findings")
    ctx.journal.append({"step": step.id, "event": "review", "time": now_text(), "by": args.by,
                        "effort": args.effort, "findings": args.findings, "fixed": args.fixed})
    left = args.findings - args.fixed
    print(f"review of {step.id} recorded: {args.findings} findings, {args.fixed} fixed, {left} open")
    return 0


def cmd_row(ctx, args):
    group, step = find_step(ctx.groups, args.id)
    print_row(ctx.groups, group, step)
    return 0


def base_of_group(ctx, group):
    """The tree before the group's first step: the snapshot of the first `start` of that step.
    A `start` line without one (written before `start` took snapshots) falls back to the
    snapshot of the `done` line right before it in the journal, whatever its group, and then
    to the `head` the group's earliest `done` line recorded."""
    events = ctx.journal.events
    first = group.steps[0].id
    index = next((i for i, e in enumerate(events) if e["step"] == first and e["event"] == "start"), None)
    if index is None:
        raise Die(f"{first} was never started")
    if events[index].get("snapshot"):
        return events[index]["snapshot"]
    before = next((e for e in reversed(events[:index]) if e["event"] == "done"), None)
    if before is not None and before.get("snapshot"):
        return before["snapshot"]
    ids = {s.id for s in group.steps}
    for event in events:
        if event["event"] == "done" and event["step"] in ids and "snapshot" in event:
            return event.get("head") or EMPTY_TREE
    raise Die(f"no snapshot recorded for any step of {group.id}")


def cmd_diff(ctx, args):
    group, step = find_step(ctx.groups, args.id)
    done = ctx.journal.last_done(step.id)
    if done is None or "snapshot" not in done:
        raise Die(f"{step.id} has no snapshot in the journal")
    earlier = group.steps[:step.index]
    if args.group:
        base = base_of_group(ctx, group)
    else:
        base = None
        for prior in reversed(earlier):
            snap = (ctx.journal.last_done(prior.id) or {}).get("snapshot")
            if snap and ctx.journal.review(prior.id) is not None:
                base = snap
                break
        if base is None and earlier:
            base = (ctx.journal.last_done(earlier[-1].id) or {}).get("snapshot")
        if base is None:
            base = base_of_group(ctx, group)
    sys.stdout.flush()
    return subprocess.run(["git", "-C", ctx.repo, "diff", base, done["snapshot"]]).returncode


def cmd_status(ctx, args):
    journal, groups = ctx.journal, ctx.groups
    order = order_of(ctx.spec, groups)
    steps = [s for gid in order for s in groups[gid].steps]
    done = [s for s in steps if journal.state(s.id) == "done"]
    print(f"steps done: {len(done)} of {len(steps)}")

    nxt = None
    startable = None
    for gid in order:
        group = groups[gid]
        undone = [s for s in group.steps if journal.state(s.id) != "done"]
        if not undone:
            continue
        step = undone[0]
        problems = refusals(groups, journal, group, step)
        if nxt is None:
            nxt = (group, step, problems)
        if not problems:
            startable = (group, step)
            break
    if nxt is None:
        print("next: nothing, every step is done")
    else:
        group, step, problems = nxt
        print(f"next: {step.id}  ({group.title})")
        if problems:
            print("  blocked: " + "; ".join(problems))
            if startable:
                print(f"next startable: {startable[1].id}  ({startable[0].title})")

    opened = [s for s in steps if journal.state(s.id) == "open"]
    if opened:
        print("open (started, not done):")
        for s in opened:
            print(f"  {s.id}  since {journal.last_start(s.id)['time']}")

    long_steps = [(s, journal.last_done(s.id)) for s in done]
    long_steps = [(s, d) for s, d in long_steps if d.get("seconds", 0) > LIMIT_SECONDS]
    print(f"steps over {LIMIT_SECONDS} s:" + ("" if long_steps else " none"))
    for s, d in long_steps:
        print(f"  {s.id}  {d['seconds']} s")

    findings = []
    for s in steps:
        review = journal.review(s.id) if journal.state(s.id) == "done" else None
        if review and review["findings"] > review["fixed"]:
            findings.append((s, review))
    print("review findings still open:" + ("" if findings else " none"))
    for s, r in findings:
        print(f"  {s.id}  {r['findings'] - r['fixed']} open of {r['findings']} ({r['by']} · {r['effort']})")

    owed = [s for s in done if s.review and journal.review(s.id) is None]
    print("reviews owed:" + ("" if owed else " none"))
    for s in owed:
        print(f"  {s.id}  ({s.review})")
    return 0


# --- main --------------------------------------------------------------------------------------

class Context:
    pass


def build_parser():
    parser = argparse.ArgumentParser(prog="step.py", description="The step journal (DEF-12).")
    parser.add_argument("--journal", default=DEFAULT_JOURNAL)
    parser.add_argument("--spec", default=lint.DEFAULT_SPEC)
    parser.add_argument("--repo", default=ROOT)
    parser.add_argument("--write-order", action="store_true")
    parser.add_argument("--check-order", action="store_true")
    sub = parser.add_subparsers(dest="command")
    p = sub.add_parser("start")
    p.add_argument("id")
    p.add_argument("--again", action="store_true")
    p = sub.add_parser("done")
    p.add_argument("id")
    p.add_argument("--filter")
    p.add_argument("--no-build", action="store_true")
    p = sub.add_parser("review")
    p.add_argument("id")
    p.add_argument("--by", required=True)
    p.add_argument("--effort", required=True)
    p.add_argument("--findings", type=int, required=True)
    p.add_argument("--fixed", type=int, required=True)
    p = sub.add_parser("row")
    p.add_argument("id")
    p = sub.add_parser("diff")
    p.add_argument("id")
    p.add_argument("--group", action="store_true")
    sub.add_parser("status")
    return parser


COMMANDS = {"start": cmd_start, "done": cmd_done, "review": cmd_review, "row": cmd_row,
            "diff": cmd_diff, "status": cmd_status}


def main(argv):
    parser = build_parser()
    args = parser.parse_args(argv[1:])
    try:
        if args.write_order or args.check_order:
            spec = lint.parse(args.spec) if os.path.isfile(args.spec) else None
            if spec is None:
                raise Die(f"no such specification: {args.spec}", 2)
            if args.write_order:
                print(f"ORDER written: {write_order(spec)} groups and gates")
                return 0
            return check_order(spec)
        if not args.command:
            parser.print_usage(sys.stderr)
            return 2
        ctx = Context()
        ctx.spec, ctx.groups = load_spec(args.spec)
        ctx.journal = Journal(args.journal)
        ctx.repo = os.path.abspath(args.repo)
        return COMMANDS[args.command](ctx, args)
    except Die as error:
        print(f"step.py: {error}", file=sys.stderr)
        return error.code


if __name__ == "__main__":
    sys.exit(main(sys.argv))
