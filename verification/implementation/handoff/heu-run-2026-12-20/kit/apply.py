#!/usr/bin/env python3
"""apply.py <step-id> <filter> [--marker "<MARK line text>"] [--release-note TEXT]

Applies one finished step from <heu>/steps/<id>/files to the checkout, inside the step journal:
  step.py start <id>  ->  copy the step's files  ->  swift test --filter <filter>  ->
  step.py done <id> --no-build --filter <filter>
It refuses to overwrite a file of the checkout that is not in the state this script last wrote
(another session may have edited it). `Constants.swift` is never copied whole: only the lane's
own section (from its `// MARK:` line to the next `// MARK:` or the enum's closing brace) is
put into the checkout's file.

Run as: python3 -I apply.py ...   Exit 0 only when the step is recorded as done.
"""
import hashlib
import os
import shutil
import subprocess
import sys
import time

HEU = "/private/tmp/claude-501/s/225754098142/scratchpad/heu"
REPO = "/Users/admin/Documents/ZTronLPOptimizer"
CONSTANTS = "Sources/ZTronLPBranchAndBound/Constants.swift"
APPLIED = os.path.join(HEU, "kit", "applied")


def sha(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def die(msg):
    print("apply: " + msg, file=sys.stderr)
    sys.exit(1)


def section(text, marker):
    """The lines of the section opened by `marker`, without trailing blank lines; None if absent."""
    lines = text.split("\n")
    start = None
    for i, line in enumerate(lines):
        if line.strip() == marker:
            start = i
            break
    if start is None:
        return None
    end = len(lines)
    for i in range(start + 1, len(lines)):
        s = lines[i]
        if s.strip().startswith("// MARK:") or s == "}":
            end = i
            break
    block = lines[start:end]
    while block and block[-1].strip() == "":
        block.pop()
    return block


def put_section(text, marker, block):
    """`text` with the section of `marker` replaced by `block`, or `block` inserted before the
    last line that is exactly `}` (the enum's closing brace)."""
    lines = text.split("\n")
    old = section(text, marker)
    if old is not None:
        start = next(i for i, line in enumerate(lines) if line.strip() == marker)
        return "\n".join(lines[:start] + block + lines[start + len(old):])
    close = max(i for i, line in enumerate(lines) if line == "}")
    head = lines[:close]
    while head and head[-1].strip() == "":
        head.pop()
    return "\n".join(head + [""] + block + lines[close:])


def main(argv):
    if len(argv) < 2:
        die("usage: apply.py <step-id> <filter> [--marker TEXT] [--from SNAPSHOT-ID] [--again]")
    step, flt = argv[0], argv[1]
    marker = None
    if "--marker" in argv:
        marker = argv[argv.index("--marker") + 1]
    snap = argv[argv.index("--from") + 1] if "--from" in argv else step
    again = ["--again"] if "--again" in argv else []
    src = os.path.join(HEU, "steps", snap, "files")
    if not os.path.isdir(src):
        die(f"no snapshot {src}")
    files = []
    for root, _, names in os.walk(src):
        for name in names:
            files.append(os.path.relpath(os.path.join(root, name), src))
    files.sort()

    # 1. Refuse before anything is written.
    plan = []
    for rel in files:
        dst = os.path.join(REPO, rel)
        mine = os.path.join(APPLIED, rel)
        if rel == CONSTANTS:
            if marker is None:
                lane_text = open(os.path.join(src, rel)).read()
                base_text = open(os.path.join(HEU, "kit", "base", "Constants.swift")).read()
                if lane_text != base_text:
                    die(f"{rel} differs from the base and no --marker was given")
                continue
            block = section(open(os.path.join(src, rel)).read(), marker)
            if block is None:
                continue  # the lane has no section yet
            plan.append((rel, "section", block))
            continue
        if os.path.exists(dst):
            if not os.path.exists(mine) or sha(dst) != sha(mine):
                die(f"{rel} exists in the checkout and is not what this script last wrote there")
        plan.append((rel, "copy", None))

    # 2. Open the step.
    r = subprocess.run(["python3", "-I", "Scripts/step.py", "start", step] + again, cwd=REPO,
                       capture_output=True, text=True)
    if r.returncode != 0:
        die("step.py start: " + (r.stderr.strip() or r.stdout.strip()))
    t0 = time.time()

    # 3. Write.
    for rel, kind, block in plan:
        dst = os.path.join(REPO, rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        if kind == "copy":
            shutil.copyfile(os.path.join(src, rel), dst)
            mine = os.path.join(APPLIED, rel)
            os.makedirs(os.path.dirname(mine), exist_ok=True)
            shutil.copyfile(dst, mine)
        else:
            text = open(dst).read()
            new = put_section(text, marker, block)
            if new != text:
                with open(dst, "w") as f:
                    f.write(new)
        print(f"apply: {kind:7} {rel}")

    # 4. The step's check, in the checkout.
    log = os.path.join(HEU, "steps", snap, "checkout-green.log")
    with open(log, "w") as f:
        r = subprocess.run(["swift", "test", "--filter", flt], cwd=REPO, stdout=f, stderr=subprocess.STDOUT)
    tail = subprocess.run(["tail", "-n", "4", log], capture_output=True, text=True).stdout
    print(tail.rstrip())
    if r.returncode != 0:
        die(f"swift test --filter {flt} failed in the checkout (exit {r.returncode}); the step is left open. Log: {log}")

    # 5. Close the step.
    r = subprocess.run(["python3", "-I", "Scripts/step.py", "done", step, "--no-build", "--filter", flt],
                       cwd=REPO, capture_output=True, text=True)
    print((r.stdout + r.stderr).strip())
    if r.returncode != 0:
        die("step.py done failed")
    print(f"apply: {step} applied and closed, {int(time.time() - t0)} s after start")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
