#!/usr/bin/env python3
"""plancheck: parse fix-plan markdown, validate its work packages, dry-run their edits.

Usage:
  python3 -I plancheck.py [options] FILE.md [FILE.md ...]

The files are processed in the order given; packages are applied in document order.

Options:
  --repo DIR         pristine tree the edits apply to
                     (default: /Users/admin/Documents/ZTronLPOptimizer)
  --list             print the package table (markdown)
  --issues           print one line per issue: id, packages, minutes
  --kinds a,b        apply only packages of these kinds (default: all kinds)
  --upto ID          stop after applying package ID
  --out DIR          write the final content of every touched file under DIR
  --write-into DIR   write the touched files into an existing checkout DIR
  --compare DIR      compare the dry-run result with a checkout DIR: every touched file must be
                     identical there, and the checkout must have no other modified file
  --external-needs   accept `needs` that name packages or issues absent from the given files
  --max-minutes N    upper bound for one package (default 5)

Grammar (all markers start at column 0 and are outside code fences):

  ### XX-NN — Issue title
  **XX-NN.K — Package title** · KIND · N min · needs —            (or: needs XX-NN.K, YY-NN)
  - *Files:* ...
  - *Do:* ...
  **CREATE** `path`            then one fenced block: the whole file
  **APPEND** `path`            then one fenced block: text added at the end of the file
  **DELETE** `path`
  **EDIT** `path`              then one or more pairs:
  **FIND**                       fenced block: text that occurs exactly once in the file
  **REPLACE**                    fenced block: its replacement (empty block = delete the lines)
  **MUTATE** `path`            like EDIT, but temporary: validated, never applied
  - *Done when:* ...

KIND is one of: pin, fix, test, docs, script, gate.
Exit status 0 when there are no errors.
"""

import argparse
import os
import re
import subprocess
import sys

KINDS = ("pin", "fix", "test", "docs", "script", "gate")

ISSUE_RE = re.compile(r"^### (?P<id>[A-Z]{2}-\d{2}) — (?P<title>.+?)\s*$")
PACKAGE_RE = re.compile(
    r"^\*\*(?P<id>[A-Z]{2}-\d{2}\.\d{1,2}) — (?P<title>.+?)\*\* · (?P<kind>[a-z]+) · "
    r"(?P<min>\d+) min · needs (?P<needs>.+?)\s*$"
)
LOOSE_PACKAGE_RE = re.compile(r"^\*\*[A-Z]{2}-\d{2}\.\d{1,2}\b")
HEADING_RE = re.compile(r"^#{1,4} ")
FILE_DIRECTIVE_RE = re.compile(r"^\*\*(?P<op>CREATE|APPEND|DELETE|EDIT|MUTATE)\*\*\s+`(?P<path>[^`]+)`")
PAIR_DIRECTIVE_RE = re.compile(r"^\*\*(?P<op>FIND|REPLACE)\*\*\s*$")
ANY_DIRECTIVE_RE = re.compile(r"^\*\*(CREATE|APPEND|DELETE|EDIT|MUTATE|FIND|REPLACE)\*\*")
FENCE_OPEN_RE = re.compile(r"^(?P<indent>\s*)(?P<fence>`{3,}|~{3,})(?P<info>[^`]*)$")

ALLOWED_ROOTS = (
    "Sources/", "Tests/", "Scripts/", ".github/", "README.md", "HANDBOOK.md",
    "SPECIFICATION-v0.2.md", "Package.swift", "demo/", ".gitignore",
)


class Problem(Exception):
    pass


class Package:
    def __init__(self, pid, title, kind, minutes, needs, source, line):
        self.id = pid
        self.title = title
        self.kind = kind
        self.minutes = minutes
        self.needs = needs
        self.source = source
        self.line = line
        self.ops = []          # (op, path, payload, line)
        self.has = set()       # bullets seen: files, do, done
        self.issue = pid.split(".")[0]

    def touched(self):
        return sorted({path for op, path, _, _ in self.ops if op != "mutate"})


def tokenize(path):
    """Yields ('line', lineno, text) and ('block', lineno, info, content)."""
    with open(path, encoding="utf-8") as handle:
        lines = handle.read().split("\n")
    i = 0
    while i < len(lines):
        text = lines[i]
        match = FENCE_OPEN_RE.match(text)
        if match:
            indent = match.group("indent")
            fence = match.group("fence")
            info = match.group("info").strip()
            close = re.compile(r"^\s*" + re.escape(fence[0]) + "{" + str(len(fence)) + r",}\s*$")
            body = []
            j = i + 1
            closed = False
            while j < len(lines):
                if close.match(lines[j]):
                    closed = True
                    break
                line = lines[j]
                if indent and line.startswith(indent):
                    line = line[len(indent):]
                body.append(line)
                j += 1
            if not closed:
                raise Problem(f"{path}:{i + 1}: code fence is never closed")
            yield ("block", i + 1, info, "\n".join(body))
            i = j + 1
            continue
        yield ("line", i + 1, text)
        i += 1


def parse(paths):
    issues = {}       # id -> (title, source, line)
    packages = []
    errors = []
    for path in paths:
        current = None
        pending = None    # ('create'|'append', path, line) or ('find'|'replace', line)
        edit = None       # [op, path, pairs, line]
        find_text = None

        def close_edit():
            nonlocal edit, find_text
            if edit is not None:
                op, target, pairs, line = edit
                if find_text is not None:
                    errors.append(f"{path}:{line}: FIND without REPLACE in {op.upper()} of {target}")
                if not pairs:
                    errors.append(f"{path}:{line}: {op.upper()} of {target} has no FIND/REPLACE pair")
                else:
                    current.ops.append((op, target, pairs, line))
            edit = None
            find_text = None

        try:
            tokens = list(tokenize(path))
        except Problem as problem:
            errors.append(str(problem))
            continue
        for token in tokens:
            if token[0] == "block":
                _, lineno, _info, content = token
                if pending is None:
                    continue
                kind = pending[0]
                if kind in ("create", "append"):
                    current.ops.append((kind, pending[1], content, pending[2]))
                elif kind == "find":
                    find_text = content
                elif kind == "replace":
                    edit[2].append((find_text, content))
                    find_text = None
                pending = None
                continue
            _, lineno, text = token
            if pending is not None and text.strip() != "":
                errors.append(f"{path}:{lineno}: expected a code block after the directive on line {pending[-1]}")
                pending = None
            issue = ISSUE_RE.match(text)
            if issue:
                if current is not None:
                    close_edit()
                current = None
                if issue.group("id") in issues:
                    errors.append(f"{path}:{lineno}: issue {issue.group('id')} is defined twice")
                issues[issue.group("id")] = (issue.group("title"), path, lineno)
                continue
            header = PACKAGE_RE.match(text)
            if header:
                if current is not None:
                    close_edit()
                needs_text = header.group("needs").strip()
                needs = [] if needs_text in ("—", "-", "–", "none") else [n.strip() for n in needs_text.split(",")]
                current = Package(
                    header.group("id"), header.group("title"), header.group("kind"),
                    int(header.group("min")), needs, path, lineno)
                packages.append(current)
                continue
            if LOOSE_PACKAGE_RE.match(text):
                errors.append(f"{path}:{lineno}: looks like a package header but does not match the grammar: {text[:90]}")
                continue
            if HEADING_RE.match(text):
                if current is not None:
                    close_edit()
                current = None
                continue
            if current is None:
                if ANY_DIRECTIVE_RE.match(text):
                    errors.append(f"{path}:{lineno}: directive outside a package")
                continue
            if text.startswith("- *Files:*"):
                current.has.add("files")
            elif text.startswith("- *Do:*"):
                current.has.add("do")
            elif text.startswith("- *Done when:*"):
                current.has.add("done")
            directive = FILE_DIRECTIVE_RE.match(text)
            if directive:
                close_edit()
                op = directive.group("op").lower()
                target = directive.group("path").strip()
                if op in ("create", "append"):
                    pending = (op, target, lineno)
                elif op == "delete":
                    current.ops.append(("delete", target, None, lineno))
                else:
                    edit = [op, target, [], lineno]
                continue
            pair = PAIR_DIRECTIVE_RE.match(text)
            if pair:
                which = pair.group("op").lower()
                if edit is None:
                    errors.append(f"{path}:{lineno}: {which.upper()} outside an EDIT or MUTATE")
                    continue
                if which == "find":
                    if find_text is not None:
                        errors.append(f"{path}:{lineno}: two FIND blocks in a row")
                    pending = ("find", lineno)
                else:
                    if find_text is None:
                        errors.append(f"{path}:{lineno}: REPLACE without a FIND before it")
                        continue
                    pending = ("replace", lineno)
                continue
            if ANY_DIRECTIVE_RE.match(text):
                errors.append(f"{path}:{lineno}: malformed directive: {text[:90]}")
        if current is not None:
            close_edit()
        if pending is not None:
            errors.append(f"{path}: the last directive (line {pending[-1]}) has no code block")
    return issues, packages, errors


def validate(issues, packages, external_needs, max_minutes):
    errors = []
    warnings = []
    seen = {}
    for package in packages:
        where = f"{package.source}:{package.line}: {package.id}"
        if package.id in seen:
            errors.append(f"{where}: defined twice (first at line {seen[package.id]})")
        seen[package.id] = package.line
        if package.kind not in KINDS:
            errors.append(f"{where}: unknown kind '{package.kind}' (one of {', '.join(KINDS)})")
        if not 1 <= package.minutes <= max_minutes:
            errors.append(f"{where}: {package.minutes} min is outside 1..{max_minutes}")
        for bullet, label in (("files", "*Files:*"), ("do", "*Do:*"), ("done", "*Done when:*")):
            if bullet not in package.has:
                errors.append(f"{where}: missing the '- {label}' bullet")
        if package.issue not in issues:
            errors.append(f"{where}: no '### {package.issue} — …' heading before it")
        for op, path, _, line in package.ops:
            if not path.startswith(ALLOWED_ROOTS) or ".." in path.split("/") or path.startswith("/"):
                errors.append(f"{package.source}:{line}: {package.id}: path '{path}' is outside the package tree")
        if package.kind == "pin":
            for path in package.touched():
                if not path.startswith("Tests/") and not path.startswith("Sources/ZTronLPTestSupport/"):
                    errors.append(f"{where}: a pin package may only touch tests, not {path}")
        if package.kind != "gate" and not package.ops:
            warnings.append(f"{where}: no CREATE/EDIT/APPEND/DELETE directive (prose-only package)")
        added = 0
        for op, _, payload, _ in package.ops:
            if op in ("create", "append"):
                added += payload.count("\n") + 1
            elif op == "edit":
                added += sum(replace.count("\n") + 1 for _, replace in payload if replace)
        if added > 160:
            warnings.append(f"{where}: {added} lines written in one package; consider splitting")
    order = {package.id: index for index, package in enumerate(packages)}
    by_issue = {}
    for package in packages:
        by_issue.setdefault(package.issue, []).append(package.id)
    for package in packages:
        where = f"{package.source}:{package.line}: {package.id}"
        for need in package.needs:
            if need in order:
                if order[need] >= order[package.id]:
                    errors.append(f"{where}: needs {need}, which comes later")
            elif need in by_issue:
                if any(order[other] >= order[package.id] for other in by_issue[need]):
                    errors.append(f"{where}: needs issue {need}, whose packages are not all earlier")
            elif re.fullmatch(r"[A-Z]{2}-\d{2}(\.\d{1,2})?|G\d+", need):
                if not external_needs:
                    errors.append(f"{where}: needs {need}, which is not in the given files (use --external-needs)")
            else:
                errors.append(f"{where}: cannot read the need '{need}'")
    for issue in issues:
        if issue not in by_issue:
            warnings.append(f"issue {issue} has no package")
    return errors, warnings


class Tree:
    def __init__(self, root):
        self.root = root
        self.overlay = {}

    def exists(self, path):
        if path in self.overlay:
            return self.overlay[path] is not None
        return os.path.isfile(os.path.join(self.root, path))

    def read(self, path):
        if path in self.overlay:
            return self.overlay[path]
        with open(os.path.join(self.root, path), encoding="utf-8") as handle:
            return handle.read()

    def write(self, path, content):
        self.overlay[path] = content


def line_of(content, index):
    return content.count("\n", 0, index) + 1


def explain_missing(content, find):
    """A hint for a FIND that does not occur."""
    first = next((line for line in find.split("\n") if line.strip()), "")
    hits = [n + 1 for n, line in enumerate(content.split("\n")) if line.strip() == first.strip()]
    squeezed = re.sub(r"\s+", " ", find).strip()
    if squeezed and squeezed in re.sub(r"\s+", " ", content):
        return "the text occurs with different whitespace (indentation, line breaks or trailing spaces)"
    if hits:
        return f"its first line occurs at line(s) {', '.join(map(str, hits[:6]))}, but the block as a whole does not"
    return f"not even its first line occurs: {first.strip()[:80]!r}"


def apply_pairs(content, pairs, label, errors, mutate):
    for find, replace in pairs:
        if find == "":
            errors.append(f"{label}: empty FIND block")
            continue
        # A FIND block is whole lines: it must start at a line start and end at a line end.
        starts = []
        at = content.find(find)
        while at != -1:
            end = at + len(find)
            if (at == 0 or content[at - 1] == "\n") and (end == len(content) or content[end] == "\n"):
                starts.append(at)
            at = content.find(find, at + 1)
        if len(starts) != 1:
            if not starts and content.count(find) > 0:
                errors.append(
                    f"{label}: FIND occurs only as part of a line, not as whole lines "
                    f"(check the indentation of its first line and the end of its last line)")
            elif not starts:
                errors.append(f"{label}: FIND occurs 0 times; {explain_missing(content, find)}")
            else:
                lines = ", ".join(str(line_of(content, s)) for s in starts[:6])
                errors.append(f"{label}: FIND occurs {len(starts)} times (lines {lines}); add context")
            continue
        if find == replace:
            errors.append(f"{label}: FIND and REPLACE are identical")
            continue
        if mutate:
            continue
        start = starts[0]
        end = start + len(find)
        if replace == "" and content[end:end + 1] == "\n":
            end += 1
        content = content[:start] + replace + content[end:]
    return content


def dry_run(packages, repo, kinds, upto, external_needs):
    tree = Tree(repo)
    errors = []
    applied = set()
    skipped = []
    by_issue = {}
    for package in packages:
        by_issue.setdefault(package.issue, []).append(package.id)
    known = {package.id for package in packages}
    for package in packages:
        wanted = package.kind in kinds
        if wanted:
            for need in package.needs:
                if need in known:
                    if need not in applied:
                        wanted = False
                elif need in by_issue:
                    if any(other not in applied for other in by_issue[need]):
                        wanted = False
        if not wanted:
            skipped.append(package.id)
            if upto == package.id:
                break
            continue
        for op, path, payload, line in package.ops:
            label = f"{package.source}:{line}: {package.id}: {op.upper()} {path}"
            if op == "create":
                if tree.exists(path):
                    errors.append(f"{label}: the file exists already")
                    continue
                tree.write(path, payload if payload.endswith("\n") else payload + "\n")
            elif op == "append":
                if not tree.exists(path):
                    errors.append(f"{label}: the file does not exist")
                    continue
                content = tree.read(path)
                if not content.endswith("\n"):
                    content += "\n"
                tree.write(path, content + payload + ("" if payload.endswith("\n") else "\n"))
            elif op == "delete":
                if not tree.exists(path):
                    errors.append(f"{label}: the file does not exist")
                    continue
                tree.write(path, None)
            else:
                if not tree.exists(path):
                    errors.append(f"{label}: the file does not exist")
                    continue
                content = apply_pairs(tree.read(path), payload, label, errors, mutate=(op == "mutate"))
                if op == "edit":
                    tree.write(path, content)
        applied.add(package.id)
        if upto == package.id:
            break
    return tree, errors, applied, skipped


def write_tree(tree, destination):
    for path, content in sorted(tree.overlay.items()):
        full = os.path.join(destination, path)
        if content is None:
            if os.path.exists(full):
                os.remove(full)
            continue
        os.makedirs(os.path.dirname(full) or ".", exist_ok=True)
        with open(full, "w", encoding="utf-8") as handle:
            handle.write(content)


def compare(tree, checkout):
    problems = []
    for path, content in sorted(tree.overlay.items()):
        full = os.path.join(checkout, path)
        if content is None:
            if os.path.exists(full):
                problems.append(f"{path}: the plan deletes it, the checkout still has it")
            continue
        if not os.path.isfile(full):
            problems.append(f"{path}: the plan writes it, the checkout does not have it")
            continue
        with open(full, encoding="utf-8") as handle:
            actual = handle.read()
        if actual != content:
            ours = content.split("\n")
            theirs = actual.split("\n")
            at = next((i for i, (a, b) in enumerate(zip(ours, theirs)) if a != b), min(len(ours), len(theirs)))
            plan_line = ours[at] if at < len(ours) else "<end of file>"
            checkout_line = theirs[at] if at < len(theirs) else "<end of file>"
            problems.append(
                f"{path}: differs from the checkout, first at line {at + 1}\n"
                f"      plan:     {plan_line[:110]}\n      checkout: {checkout_line[:110]}")
    try:
        status = subprocess.run(
            ["git", "-C", checkout, "status", "--porcelain", "--untracked-files=all"],
            capture_output=True, text=True, check=True).stdout
    except (OSError, subprocess.CalledProcessError) as failure:
        problems.append(f"could not read git status of {checkout}: {failure}")
        status = ""
    for row in status.split("\n"):
        if not row.strip():
            continue
        path = row[3:].strip().strip('"')
        if " -> " in path:
            path = path.split(" -> ")[1]
        if path.startswith(".build/") or path.startswith(".swiftpm/"):
            continue
        if path not in tree.overlay:
            problems.append(f"{path}: modified in the checkout ({row[:2].strip()}) but no package touches it")
    return problems


def main():
    parser = argparse.ArgumentParser(description="Validate and dry-run fix-plan work packages.")
    parser.add_argument("files", nargs="+")
    parser.add_argument("--repo", default="/Users/admin/Documents/ZTronLPOptimizer")
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--issues", action="store_true")
    parser.add_argument("--kinds", default=",".join(KINDS))
    parser.add_argument("--upto")
    parser.add_argument("--out")
    parser.add_argument("--write-into", dest="write_into")
    parser.add_argument("--compare")
    parser.add_argument("--external-needs", action="store_true")
    parser.add_argument("--max-minutes", type=int, default=5)
    arguments = parser.parse_args()

    kinds = {k.strip() for k in arguments.kinds.split(",") if k.strip()}
    unknown = kinds - set(KINDS)
    if unknown:
        print(f"unknown kind(s): {', '.join(sorted(unknown))}", file=sys.stderr)
        return 2

    issues, packages, errors = parse(arguments.files)
    more, warnings = validate(issues, packages, arguments.external_needs, arguments.max_minutes)
    errors += more
    if arguments.upto and arguments.upto not in {p.id for p in packages}:
        errors.append(f"--upto {arguments.upto}: no such package")
    tree, run_errors, applied, skipped = dry_run(
        packages, arguments.repo, kinds, arguments.upto, arguments.external_needs)
    errors += run_errors

    if arguments.list:
        print("| ID | Package | Kind | Min | Needs |")
        print("|---|---|---|---:|---|")
        for package in packages:
            needs = ", ".join(package.needs) if package.needs else "—"
            print(f"| {package.id} | {package.title} | {package.kind} | {package.minutes} | {needs} |")
        print()
    if arguments.issues:
        for issue, (title, _, _) in issues.items():
            mine = [p for p in packages if p.issue == issue]
            print(f"{issue}\t{len(mine)} packages\t{sum(p.minutes for p in mine)} min\t{title}")
        print()

    for warning in warnings:
        print(f"warning: {warning}")
    for error in errors:
        print(f"ERROR: {error}")

    if not errors:
        if arguments.out:
            write_tree(tree, arguments.out)
            print(f"wrote {len(tree.overlay)} file(s) under {arguments.out}")
        if arguments.write_into:
            write_tree(tree, arguments.write_into)
            print(f"wrote {len(tree.overlay)} file(s) into {arguments.write_into}")
    if arguments.compare:
        if errors:
            print("compare skipped: fix the errors above first")
        else:
            problems = compare(tree, arguments.compare)
            for problem in problems:
                print(f"MISMATCH: {problem}")
            if problems:
                errors.append("compare failed")
            else:
                print(f"compare: the dry-run result equals {arguments.compare} ({len(tree.overlay)} file(s))")

    minutes = sum(p.minutes for p in packages)
    print(
        f"{len(issues)} issue(s), {len(packages)} package(s), {minutes} min; "
        f"applied {len(applied)}, skipped {len(skipped)}; "
        f"{len(tree.overlay)} file(s) touched; {len(errors)} error(s), {len(warnings)} warning(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
