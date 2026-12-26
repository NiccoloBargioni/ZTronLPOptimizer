#!/usr/bin/env python3
"""Lint of the specification file (DEF-12, §13.12). Run as `python3 -I Scripts/spec-lint.py [file]`.

The default file is SPECIFICATION-v0.2.md at the package root. One line per problem, as
`spec-lint: <file>:<line>: <message>`; exit 1 if there is one, 0 if none, 2 on a usage error.

What it checks:
  - §12.4: every group or gate is a `#####` heading `<id> — <title>` with a `*Needs:*` field;
    a group has a table whose rows are `<id>.1` to `<id>.k` without gaps and have five cells;
    a gate has a `*Steps:*` line instead of a table (its steps are in the table of §12.3)
    (a split step, §3.4, has rows `<id>.3a`, `<id>.3b`… without gaps and counts once; a raw `|` inside
    a code span of a row is a problem, GitHub splits the cell there)
  - needs: every name is a group or gate of the overview table of §12.1; the overview and
    §12.4 list the same ids with the same needs; the graph of needs has no cycle
  - references: every `§n` or `§n.m` not preceded by "v0.1" or "README" names a heading of
    the file; no section number is used twice; every group, gate or step id in the text exists

Scripts/step.py reads the file through this module's `parse()`, so both agree on its shape.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_SPEC = os.path.join(ROOT, "SPECIFICATION-v0.2.md")

CELLS = 5
GROUP_ID = r"(?:[A-Z]{1,4}-\d{2}|G\d{1,2})"
HEADING_RE = re.compile(r"^(#{2,4}) (\d+(?:\.\d+)*)\.? ")
GROUP_HEADING_RE = re.compile(r"^##### (\S+) — (.*)$")
ID_REF_RE = re.compile(r"(?<![A-Za-z0-9_\-.*])([A-Z]{1,4}-\d{2}|G\d{1,2})(?:\.(\d+)([a-z]?))?(?![A-Za-z0-9_\-])")
SECTION_REF_RE = re.compile(r"§(\d+(?:\.\d+)*)")
STEP_ROW_ID_RE = re.compile(r"^(\S+)\.(\d+)([a-z]?)$")
FENCE_RE = re.compile(r"^\s*```")


class Group:
    def __init__(self, gid, title, line):
        self.id = gid
        self.title = title
        self.line = line
        self.is_gate = re.fullmatch(r"G\d+", gid) is not None
        self.needs = None  # list of names, or None when the field is missing
        self.needs_line = line
        self.header = []  # (line number, text) of the *Files:*, *Steps:*, *Note:* ... lines
        self.steps = []  # Step, in the order of the table
        self.has_table = False

    @property
    def step_count(self):
        """Steps of the group; a split step (rows 3a, 3b…) counts once."""
        return len({s.number for s in self.steps})


class Step:
    def __init__(self, sid, number, line, cells, letter=""):
        self.id = sid
        self.number = number
        self.letter = letter  # "a", "b"... for a split step (§3.4: LU-04.3a, LU-04.3b)
        self.line = line
        self.cells = cells

    @property
    def review(self):
        """The fifth cell, or None if the row names no review."""
        text = self.cells[4].strip() if len(self.cells) >= CELLS else "no"
        return None if text == "no" else text


class Spec:
    def __init__(self, path):
        self.path = path
        self.lines = []
        self.problems = []  # (line, message)
        self.sections = {}  # number -> [line, ...]
        self.groups = {}  # id -> Group, in §12.4 order
        self.overview = []  # (id, needs, steps, line), in the overview's order
        self.overview_line = {}
        self.gate_rows = {}  # template step id ("G0.1", "G*n*.1") -> Step (§12.3)
        self.order_items = []  # ids named by §12.2, in order (ranges expanded)
        self.resolved = 0

    def problem(self, line, message):
        self.problems.append((line, message))


def split_row(text):
    """The cells of a table row: split on `|` outside backticks and not escaped by a backslash."""
    text = text.strip()
    if text.startswith("|"):
        text = text[1:]
    if text.endswith("|") and not text.endswith("\\|"):
        text = text[:-1]
    cells, current, in_code, i = [], [], False, 0
    while i < len(text):
        ch = text[i]
        if ch == "\\" and i + 1 < len(text) and text[i + 1] == "|":
            current.append("|")
            i += 2
            continue
        if ch == "`":
            in_code = not in_code
        if ch == "|" and not in_code:
            cells.append("".join(current).strip())
            current = []
        else:
            current.append(ch)
        i += 1
    cells.append("".join(current).strip())
    return cells


def raw_pipes_in_code(text):
    """How many unescaped `|` stand inside a code span of a table row (GitHub splits there)."""
    body = text.strip()[1:]
    count, in_code, i = 0, False, 0
    while i < len(body):
        ch = body[i]
        if ch == "\\" and i + 1 < len(body) and body[i + 1] == "|":
            i += 2
            continue
        if ch == "`":
            in_code = not in_code
        elif ch == "|" and in_code:
            count += 1
        i += 1
    return count


def parse_needs(text):
    """The names of a `*Needs:*` field; `nothing` and `—` are the empty list."""
    text = text.strip().rstrip(".").strip()
    if text in ("nothing", "—", "-", ""):
        return []
    return [name.strip() for name in text.split(",") if name.strip()]


def is_separator(cells):
    return all(re.fullmatch(r":?-{3,}:?", c) for c in cells if c) and any(cells)


def section_bounds(spec, number):
    """First and last line index (0-based, end exclusive) of the section with this number."""
    start = None
    level = None
    for index, text in enumerate(spec.lines):
        match = HEADING_RE.match(text)
        if match:
            if start is not None and len(match.group(1)) <= level:
                return start, index
            if start is None and match.group(2) == number:
                start, level = index, len(match.group(1))
    return (start, len(spec.lines)) if start is not None else (None, None)


def parse(path):
    spec = Spec(path)
    with open(path, encoding="utf-8") as handle:
        spec.lines = handle.read().split("\n")
    lines = spec.lines

    # Section headings (outside code fences).
    fenced = False
    for index, text in enumerate(lines):
        if FENCE_RE.match(text):
            fenced = not fenced
            continue
        if fenced:
            continue
        match = HEADING_RE.match(text)
        if match:
            spec.sections.setdefault(match.group(2), []).append(index + 1)

    parse_overview(spec)
    parse_gate_rows(spec)
    parse_groups(spec)
    parse_order(spec)
    return spec


def parse_overview(spec):
    start, end = section_bounds(spec, "12.1")
    if start is None:
        spec.problem(1, "no heading for §12.1 (the overview)")
        return
    for index in range(start, end):
        text = spec.lines[index]
        if not text.startswith("|"):
            continue
        cells = split_row(text)
        if cells[0] in ("ID", "") or cells[0].startswith("**") or is_separator(cells):
            continue
        if len(cells) != 6:
            spec.problem(index + 1, f"overview row of {len(cells)} cells, not 6: {cells[0]}")
            continue
        gid = cells[0]
        if not re.fullmatch(GROUP_ID, gid):
            spec.problem(index + 1, f"overview row with a malformed id: {gid}")
            continue
        if gid in spec.overview_line:
            spec.problem(index + 1, f"overview lists {gid} twice (first on line {spec.overview_line[gid]})")
            continue
        try:
            steps = int(cells[2])
        except ValueError:
            spec.problem(index + 1, f"overview row {gid}: steps is not a number: {cells[2]}")
            steps = None
        spec.overview.append((gid, parse_needs(cells[4]), steps, index + 1))
        spec.overview_line[gid] = index + 1


def parse_gate_rows(spec):
    """The rows of the table of §12.3: G0.1, G0.2 and the templates G*n*.1 to G*n*.3."""
    start, end = section_bounds(spec, "12.3")
    if start is None:
        spec.problem(1, "no heading for §12.3 (the gates)")
        return
    for index in range(start, end):
        text = spec.lines[index]
        if not text.startswith("|"):
            continue
        cells = split_row(text)
        match = re.match(r"^(G\d+\.\d+|G\*n\*\.\d+)\b", cells[0])
        if not match:
            continue
        if len(cells) != CELLS:
            spec.problem(index + 1, f"row {match.group(1)} has {len(cells)} cells, not {CELLS}")
            continue
        spec.gate_rows[match.group(1)] = Step(match.group(1), int(match.group(1).rsplit(".", 1)[1]), index + 1, cells)


def parse_groups(spec):
    start, end = section_bounds(spec, "12.4")
    if start is None:
        spec.problem(1, "no heading for §12.4 (the steps)")
        return
    group = None
    fenced = False
    for index in range(start, end):
        text = spec.lines[index]
        number = index + 1
        if FENCE_RE.match(text):
            fenced = not fenced
        if fenced:
            continue
        if text.startswith("#####"):
            match = GROUP_HEADING_RE.match(text)
            if not match or not re.fullmatch(GROUP_ID, match.group(1)):
                spec.problem(number, f"group heading is not `##### <id> — <title>`: {text[:60]}")
                group = None
                continue
            gid = match.group(1)
            if gid in spec.groups:
                spec.problem(number, f"group {gid} appears twice (first on line {spec.groups[gid].line})")
            group = Group(gid, match.group(2), number)
            spec.groups.setdefault(gid, group)
            continue
        if text.startswith("#"):
            group = None  # a heading of a higher level ends the group
            continue
        if group is None:
            continue
        field = re.match(r"^\*(Files|Steps|Note|Design|Postsolve):\*", text)
        if field and not text.startswith("|"):
            group.header.append((number, text))
            needs = re.search(r"\*Needs:\*\s*(.*)$", text)
            if needs:
                group.needs = parse_needs(needs.group(1))
                group.needs_line = number
            continue
        if text.startswith("|"):
            parse_group_row(spec, group, number, text)

    for group in spec.groups.values():
        check_group(spec, group)


def parse_group_row(spec, group, number, text):
    cells = split_row(text)
    if cells[0] == "Step" or is_separator(cells):
        group.has_table = True
        return
    group.has_table = True
    for _ in range(raw_pipes_in_code(text)):
        spec.problem(number, f"row {cells[0]}: a raw `|` inside a code span splits the cell in GitHub markdown; write `\\|`")
    match = STEP_ROW_ID_RE.match(cells[0])
    if not match or match.group(1) != group.id:
        spec.problem(number, f"row of group {group.id} does not start with a step id `{group.id}.<k>`: {cells[0][:40]}")
        return
    if len(cells) != CELLS:
        spec.problem(number, f"row {cells[0]} has {len(cells)} cells, not {CELLS}")
        return
    group.steps.append(Step(cells[0], int(match.group(2)), number, cells, match.group(3)))


def check_group(spec, group):
    if group.needs is None:
        spec.problem(group.line, f"group {group.id} has no `*Needs:*` field")
    if group.is_gate:
        if group.has_table or group.steps:
            spec.problem(group.line, f"gate {group.id} has a table: its steps are the rows of §12.3")
        if not any(text.startswith("*Steps:*") for _, text in group.header):
            spec.problem(group.line, f"gate {group.id} has no `*Steps:*` line")
        return
    if not any(text.startswith("*Files:*") for _, text in group.header):
        spec.problem(group.line, f"group {group.id} has no `*Files:*` line")
    if not group.steps:
        spec.problem(group.line, f"group {group.id} has no step rows")
        return
    rows, i, expected = group.steps, 0, 1
    while i < len(rows):
        row = rows[i]
        if row.number != expected:
            spec.problem(row.line, f"group {group.id}: expected step {group.id}.{expected}, found {row.id}")
            break
        if not row.letter:
            i += 1
        else:  # a split step: rows a, b, c... without gaps, and never next to a plain row
            j = i
            while j < len(rows) and rows[j].number == expected and rows[j].letter:
                if rows[j].letter != chr(ord("a") + j - i):
                    spec.problem(rows[j].line, f"group {group.id}: expected step {group.id}.{expected}{chr(ord('a') + j - i)}, found {rows[j].id}")
                    return
                j += 1
            if j - i < 2:
                spec.problem(row.line, f"group {group.id}: step {row.id} is a split of one row; a split has rows a, b…")
                return
            if j < len(rows) and rows[j].number == expected:
                spec.problem(rows[j].line, f"group {group.id}: step {group.id}.{expected} has both a plain row and lettered rows")
                return
            i = j
        expected += 1


def gate_step_count(gid):
    return 2 if gid == "G0" else 3


def parse_order(spec):
    """The ids that §12.2 names, in order. `A to B` is every id from A to B in the overview."""
    start, end = section_bounds(spec, "12.2")
    if start is None:
        spec.problem(1, "no heading for §12.2 (the order)")
        return
    text = "\n".join(spec.lines[start + 1:end])
    text = re.sub(r"§\d+(?:\.\d+)*", " ", text)
    ids = [gid for gid, _, _, _ in spec.overview]
    tokens = list(re.finditer(r"(?<![A-Za-z0-9_\-])(" + GROUP_ID + r")(?![A-Za-z0-9_\-]|\.\d)", text))
    items = []
    i = 0
    while i < len(tokens):
        first = tokens[i].group(1)
        if i + 1 < len(tokens) and re.fullmatch(r"\s+to\s+", text[tokens[i].end():tokens[i + 1].start()]):
            last = tokens[i + 1].group(1)
            if first in ids and last in ids and ids.index(first) <= ids.index(last):
                items.extend(ids[ids.index(first):ids.index(last) + 1])
            else:
                spec.problem(start + 1, f"§12.2: the range {first} to {last} is not in the overview's order")
            i += 2
        else:
            items.append(first)
            i += 1
    seen = set()
    for item in items:
        if item not in seen:
            spec.order_items.append(item)
            seen.add(item)


def check_all(spec):
    check_overview_and_groups(spec)
    cycle_free = check_cycles(spec)
    check_references(spec)
    return cycle_free


def check_overview_and_groups(spec):
    overview = {gid: (needs, steps, line) for gid, needs, steps, line in spec.overview}
    known = set(overview) | set(spec.groups)
    for gid, (needs, steps, line) in overview.items():
        if gid not in spec.groups:
            spec.problem(line, f"{gid} is in the overview but has no heading in §12.4")
    for gid, group in spec.groups.items():
        if gid not in overview:
            spec.problem(group.line, f"{gid} is in §12.4 but not in the overview of §12.1")
            continue
        needs, steps, line = overview[gid]
        if group.needs is not None and sorted(group.needs) != sorted(needs):
            spec.problem(group.needs_line, f"{gid}: Needs differ between §12.4 ({', '.join(group.needs) or 'nothing'}) and the overview line {line} ({', '.join(needs) or 'nothing'})")
        count = gate_step_count(gid) if group.is_gate else group.step_count
        if steps is not None and steps != count and (group.is_gate or group.steps):
            spec.problem(line, f"{gid}: the overview says {steps} steps, there are {count}")
    for gid, group in spec.groups.items():
        for name in group.needs or []:
            if name not in overview:
                spec.problem(group.needs_line, f"{gid}: Needs names {name}, which is not a group or gate of the overview")
            elif name == gid:
                spec.problem(group.needs_line, f"{gid}: Needs names itself")
    for gid, needs, steps, line in spec.overview:
        for name in needs:
            if name not in overview:
                spec.problem(line, f"{gid}: the overview's Needs names {name}, which is not in the overview")
    for item in spec.order_items:
        if item not in known:
            spec.problem(1, f"§12.2 names {item}, which is not a group or gate")
    for gid in overview:
        if gid not in spec.order_items:
            pass  # a group §12.2 does not name goes after the named ones (step.py's ORDER)
    for key in ("G0.1", "G0.2", "G*n*.1", "G*n*.2", "G*n*.3"):
        if key not in spec.gate_rows:
            spec.problem(1, f"the table of §12.3 has no row {key}")


def check_cycles(spec):
    graph = {gid: [n for n in (group.needs or []) if n in spec.groups] for gid, group in spec.groups.items()}
    state = {}
    cycles = []

    def visit(node, path):
        state[node] = 1
        for nxt in graph.get(node, []):
            if state.get(nxt) == 1:
                cycles.append(path[path.index(nxt):] + [nxt])
            elif nxt not in state:
                visit(nxt, path + [nxt])
        state[node] = 2

    sys.setrecursionlimit(10000)
    for node in graph:
        if node not in state:
            visit(node, [node])
    for cycle in cycles:
        spec.problem(spec.groups[cycle[0]].needs_line, "cycle in needs: " + " -> ".join(cycle))
    return not cycles


def check_references(spec):
    for number, lines in spec.sections.items():
        if len(lines) > 1:
            spec.problem(lines[1], f"section number {number} is used twice (lines {', '.join(str(n) for n in lines)})")
    step_counts = {gid: (gate_step_count(gid) if g.is_gate else g.step_count) for gid, g in spec.groups.items()}
    fenced = False
    for index, text in enumerate(spec.lines):
        number = index + 1
        if FENCE_RE.match(text):
            fenced = not fenced
            continue
        if fenced:
            continue
        for match in SECTION_REF_RE.finditer(text):
            before = text[:match.start()].rstrip()
            if re.search(r"(v0\.1|README)(?:'s)?$", before):
                continue
            if match.group(1) in spec.sections:
                spec.resolved += 1
            else:
                spec.problem(number, f"reference §{match.group(1)} names no heading of the file")
        for match in ID_REF_RE.finditer(text):
            gid, step = match.group(1), match.group(2)
            if gid not in spec.groups:
                spec.problem(number, f"{match.group(0)}: no group or gate {gid}")
            elif step is not None and not (1 <= int(step) <= step_counts[gid]):
                spec.problem(number, f"{match.group(0)}: group {gid} has {step_counts[gid]} steps")
            else:
                spec.resolved += 1


def report(spec, out=sys.stdout):
    for line, message in sorted(spec.problems):
        print(f"spec-lint: {spec.path}:{line}: {message}", file=out)


def main(argv):
    args = argv[1:]
    if len(args) > 1 or (args and args[0] in ("-h", "--help")):
        print("usage: spec-lint.py [file]", file=sys.stderr)
        return 2
    path = args[0] if args else DEFAULT_SPEC
    if not os.path.isfile(path):
        print(f"spec-lint: no such file: {path}", file=sys.stderr)
        return 2
    spec = parse(path)
    acyclic = check_all(spec)
    report(spec)
    groups = [g for g in spec.groups.values() if not g.is_gate]
    gates = [g for g in spec.groups.values() if g.is_gate]
    steps = sum(g.step_count for g in groups) + sum(gate_step_count(g.id) for g in gates)
    print(f"read {len(groups)} groups and {len(gates)} gates, {steps} steps")
    if acyclic:
        print("needs: acyclic")
    print(f"references: {spec.resolved} resolved")
    if spec.problems:
        print(f"spec-lint: {len(spec.problems)} problems", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
