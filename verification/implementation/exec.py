#!/usr/bin/env python3
"""exec.py: execute the fix plan's work packages, one at a time, against the working tree.

The plan lives in verification/design-recovered/plan/<TRACK>/<ISSUE>.md; its grammar and the
FIND rule (whole lines, exactly one occurrence) are those of plancheck.py, which this script
imports. Unlike plancheck.py, edits apply to the files as they are on disk now, so a hand
correction made after an earlier package is what later FIND blocks are matched against.

  exec.py next [N]             the next N packages that are neither done nor skipped
  exec.py show ID              the package's text, as written in its section
  exec.py issue XX-NN          the section's header table and its package headers
  exec.py apply ID [--force]   apply CREATE/EDIT/APPEND/DELETE (all or nothing); back up first
  exec.py mutate ID [K]        apply the package's MUTATE blocks (all, or only the K-th, 1-based)
  exec.py unmutate ID          restore the files the last mutation of ID touched
  exec.py revert ID            restore every file ID touched to its state before `apply`
  exec.py done ID [note]       record ID done
  exec.py skip ID note         record ID skipped (nothing applied)
  exec.py fail ID note         record ID failed (its edits reverted by hand or with `revert`)
  exec.py note ID text         add a note to ID
  exec.py status               counts, and every package that is not plainly done
"""

import json
import os
import shutil
import sys
import time

REPO = "/Users/admin/Documents/ZTronLPOptimizer"
PLAN = os.path.join(REPO, "verification/design-recovered/plan")
HERE = os.path.join(REPO, "verification/implementation")
STATE = os.path.join(HERE, "state.json")
LOG = os.path.join(HERE, "PROGRESS.md")
BACKUPS = os.path.join(HERE, "backups")
ORDER = "CM IO SXA SXB IPA IPB BBA BBB CPA CPB RTA RTB PI".split()

sys.path.insert(0, PLAN)
import plancheck  # noqa: E402


def section_files():
    files = []
    for track in ORDER:
        folder = os.path.join(PLAN, track)
        if not os.path.isdir(folder):
            continue
        for name in sorted(os.listdir(folder)):
            if len(name) == 8 and name.endswith(".md") and name[2] == "-":
                files.append(os.path.join(folder, name))
    return files


def load_plan():
    issues, packages, errors = plancheck.parse(section_files())
    if errors:
        for error in errors:
            print("PLAN ERROR:", error)
        sys.exit(2)
    return issues, packages


def load_state():
    if os.path.exists(STATE):
        with open(STATE, encoding="utf-8") as handle:
            return json.load(handle)
    return {"packages": {}}


def save_state(state):
    tmp = STATE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as handle:
        json.dump(state, handle, indent=1, sort_keys=True)
    os.replace(tmp, STATE)


def log(line):
    stamp = time.strftime("%Y-%m-%d %H:%M")
    with open(LOG, "a", encoding="utf-8") as handle:
        handle.write(f"- {stamp} {line}\n")


def find_package(packages, pid):
    for package in packages:
        if package.id == pid:
            return package
    print(f"no package {pid}")
    sys.exit(2)


def package_text(package, packages):
    with open(package.source, encoding="utf-8") as handle:
        lines = handle.read().split("\n")
    start = package.line - 1
    same_file = [p.line for p in packages if p.source == package.source and p.line > package.line]
    end = min(same_file) - 1 if same_file else len(lines)
    in_fence = None
    for index in range(start + 1, end):
        text = lines[index]
        match = plancheck.FENCE_OPEN_RE.match(text)
        if in_fence is None and match:
            in_fence = match.group("fence")
            continue
        if in_fence is not None:
            if text.strip().startswith(in_fence[0] * len(in_fence)) and text.strip().strip(in_fence[0]) == "":
                in_fence = None
            continue
        if plancheck.HEADING_RE.match(text):
            end = index
            break
    return "\n".join(lines[start:end]).rstrip() + "\n"


def read(path):
    full = os.path.join(REPO, path)
    if not os.path.isfile(full):
        return None
    with open(full, encoding="utf-8") as handle:
        return handle.read()


def write(path, content):
    full = os.path.join(REPO, path)
    if content is None:
        if os.path.exists(full):
            os.remove(full)
        return
    os.makedirs(os.path.dirname(full) or ".", exist_ok=True)
    with open(full, "w", encoding="utf-8") as handle:
        handle.write(content)


def compute(package, ops):
    """Applies ops to the on-disk files in memory. Returns (overlay, errors)."""
    overlay = {}
    errors = []

    def current(path):
        return overlay[path] if path in overlay else read(path)

    for op, path, payload, line in ops:
        label = f"{package.id}: {op.upper()} {path} (plan line {line})"
        if op == "create":
            if current(path) is not None:
                errors.append(f"{label}: the file exists already")
                continue
            overlay[path] = payload if payload.endswith("\n") else payload + "\n"
        elif op == "append":
            content = current(path)
            if content is None:
                errors.append(f"{label}: the file does not exist")
                continue
            if not content.endswith("\n"):
                content += "\n"
            overlay[path] = content + payload + ("" if payload.endswith("\n") else "\n")
        elif op == "delete":
            if current(path) is None:
                errors.append(f"{label}: the file does not exist")
                continue
            overlay[path] = None
        else:  # edit or mutate
            content = current(path)
            if content is None:
                errors.append(f"{label}: the file does not exist")
                continue
            overlay[path] = plancheck.apply_pairs(content, payload, label, errors, mutate=False)
    return overlay, errors


def backup(tag, paths):
    folder = os.path.join(BACKUPS, tag)
    if os.path.isdir(folder):
        shutil.rmtree(folder)
    os.makedirs(folder)
    manifest = {}
    for path in paths:
        content = read(path)
        manifest[path] = content is not None
        if content is not None:
            target = os.path.join(folder, "files", path)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            with open(target, "w", encoding="utf-8") as handle:
                handle.write(content)
    with open(os.path.join(folder, "manifest.json"), "w", encoding="utf-8") as handle:
        json.dump(manifest, handle, indent=1)


def restore(tag):
    folder = os.path.join(BACKUPS, tag)
    manifest_path = os.path.join(folder, "manifest.json")
    if not os.path.exists(manifest_path):
        print(f"no backup for {tag}")
        sys.exit(2)
    with open(manifest_path, encoding="utf-8") as handle:
        manifest = json.load(handle)
    for path, existed in manifest.items():
        if existed:
            with open(os.path.join(folder, "files", path), encoding="utf-8") as handle:
                write(path, handle.read())
        else:
            write(path, None)
        print(f"restored {path}" + ("" if existed else " (deleted: it did not exist)"))


def needs_status(package, packages, state):
    by_issue = {}
    for other in packages:
        by_issue.setdefault(other.issue, []).append(other.id)
    missing = []
    for need in package.needs:
        ids = by_issue.get(need, [need]) if "." not in need else [need]
        for pid in ids:
            status = state["packages"].get(pid, {}).get("status")
            if status != "done":
                missing.append(f"{pid} ({status or 'not done'})")
    return missing


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    command = argv[1]
    issues, packages = load_plan()
    state = load_state()
    entries = state["packages"]

    if command == "next":
        count = int(argv[2]) if len(argv) > 2 else 1
        shown = 0
        for package in packages:
            status = entries.get(package.id, {}).get("status")
            if status in ("done", "skipped", "failed"):
                continue
            print(f"{package.id}\t{package.kind}\t{package.minutes} min\t{status or '-'}\t{package.title}")
            shown += 1
            if shown >= count:
                break
        if shown == 0:
            print("nothing left")
        return 0

    if command == "show":
        package = find_package(packages, argv[2])
        print(f"[{os.path.relpath(package.source, PLAN)}:{package.line}]")
        print(package_text(package, packages))
        missing = needs_status(package, packages, state)
        if missing:
            print("NEEDS NOT DONE:", ", ".join(missing))
        return 0

    if command == "brief":
        # Header, bullets and directive lines only (no code blocks), for one or more packages.
        for pid in argv[2:]:
            package = find_package(packages, pid)
            text = package_text(package, packages)
            in_fence = None
            keep = []
            bullet = False
            for row in text.split("\n"):
                match = plancheck.FENCE_OPEN_RE.match(row)
                if in_fence is None and match:
                    in_fence = match.group("fence")
                    continue
                if in_fence is not None:
                    if row.strip().startswith(in_fence) and row.strip().strip(in_fence[0]) == "":
                        in_fence = None
                    continue
                if row.startswith("**") or row.startswith("- *"):
                    keep.append(row)
                    bullet = row.startswith("- *")
                elif bullet and row.startswith("  "):
                    keep.append(row)
                else:
                    bullet = False
            status = entries.get(package.id, {}).get("status", "-")
            print(f"[{status}] " + "\n".join(keep))
            missing = needs_status(package, packages, state)
            if missing:
                print("NEEDS NOT DONE:", ", ".join(missing))
            print()
        return 0

    if command == "issue":
        issue = argv[2]
        title, source, line = issues[issue]
        with open(source, encoding="utf-8") as handle:
            lines = handle.read().split("\n")
        print(f"[{os.path.relpath(source, PLAN)}]")
        index = line - 1
        print(lines[index])
        index += 1
        while index < len(lines) and not lines[index].startswith("####"):
            print(lines[index])
            index += 1
        for package in packages:
            if package.issue == issue:
                status = entries.get(package.id, {}).get("status", "-")
                print(f"  {package.id} [{status}] {package.kind} · {package.minutes} min · needs "
                      f"{', '.join(package.needs) or '—'} · {package.title}")
        return 0

    if command in ("apply", "mutate"):
        package = find_package(packages, argv[2])
        if command == "apply":
            ops = [op for op in package.ops if op[0] != "mutate"]
            status = entries.get(package.id, {}).get("status")
            if status in ("applied", "done") and "--force" not in argv:
                print(f"{package.id} is already {status}; use --force to apply again")
                return 2
            missing = needs_status(package, packages, state)
            if missing:
                print("warning: needs not done:", ", ".join(missing))
            tag = package.id
        else:
            ops = [op for op in package.ops if op[0] == "mutate"]
            if len(argv) > 3:
                k = int(argv[3])
                ops = ops[k - 1:k]
            if not ops:
                print(f"{package.id} has no MUTATE block")
                return 2
            ops = [("edit",) + tuple(op[1:]) for op in ops]
            tag = package.id + ".mutation"
        overlay, errors = compute(package, ops)
        if errors:
            for error in errors:
                print("ERROR:", error)
            print("nothing written")
            return 1
        backup(tag, sorted(overlay))
        for path, content in sorted(overlay.items()):
            write(path, content)
            print(("deleted " if content is None else "wrote ") + path)
        if command == "apply":
            entries[package.id] = {"status": "applied", "notes": entries.get(package.id, {}).get("notes", []),
                                   "files": sorted(overlay), "time": time.strftime("%Y-%m-%d %H:%M")}
            save_state(state)
        text = package_text(package, packages)
        for row in text.split("\n"):
            if row.startswith("- *Done when:*") or (row.startswith("  ") and "Done when" in text and False):
                pass
        done = text[text.find("- *Done when:*"):] if "- *Done when:*" in text else ""
        if command == "apply" and done:
            print(done.strip())
        return 0

    if command == "unmutate":
        restore(argv[2] + ".mutation")
        return 0

    if command == "revert":
        restore(argv[2])
        entries.setdefault(argv[2], {})["status"] = "reverted"
        save_state(state)
        return 0

    if command in ("done", "skip", "fail", "note"):
        package = find_package(packages, argv[2])
        text = " ".join(argv[3:]).strip()
        entry = entries.setdefault(package.id, {"notes": []})
        entry.setdefault("notes", [])
        if text:
            entry["notes"].append(text)
        if command != "note":
            entry["status"] = {"done": "done", "skip": "skipped", "fail": "failed"}[command]
            entry["time"] = time.strftime("%Y-%m-%d %H:%M")
            log(f"**{package.id}** {entry['status']} ({package.kind}) {package.title}" + (f" — {text}" if text else ""))
        else:
            log(f"{package.id} note — {text}")
        save_state(state)
        return 0

    if command == "status":
        counts = {}
        for package in packages:
            status = entries.get(package.id, {}).get("status", "todo")
            counts[status] = counts.get(status, 0) + 1
        print(", ".join(f"{k}: {v}" for k, v in sorted(counts.items())), f"(of {len(packages)})")
        for package in packages:
            entry = entries.get(package.id)
            if not entry:
                continue
            if entry.get("status") != "done" or entry.get("notes"):
                notes = " | ".join(entry.get("notes", []))
                print(f"  {package.id} {entry.get('status')}: {notes}")
        return 0

    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
