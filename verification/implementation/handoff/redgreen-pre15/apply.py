"""apply.py <kit id> [<previous kit id>] check|write

Copies the files of a kit into the checkout. Before anything is written, every file of the
kit must be, in the checkout, what it was before the step: the previous kit's copy where the
previous kit has the file, the base copy otherwise, or absent where neither has it. A file of
the previous kit that the kit no longer holds is an error (a step does not take a file back).
"""
import filecmp, pathlib, shutil, sys

S = pathlib.Path("/private/tmp/claude-501/s/665872153694/scratchpad/pre15")
REPO = pathlib.Path("/Users/admin/Documents/ZTronLPOptimizer")
args = sys.argv[1:]
mode = args[-1]
kit = S / "kits" / args[0]
prev = S / "kits" / args[1] if len(args) == 3 else None
assert mode in ("check", "write")
files = [line for line in (kit / "files.txt").read_text().splitlines() if line]
problems, plan = [], []
if prev:
    for f in (prev / "files.txt").read_text().splitlines():
        if f and f not in files:
            problems.append(f"{f}: in {prev.name}, not in {kit.name}")
for f in files:
    top, rest = f.split("/", 1)
    before = None
    if prev and (prev / f).exists():
        before = prev / f
    elif (S / f"base-{top}" / rest).exists():
        before = S / f"base-{top}" / rest
    target = REPO / f
    if before is None:
        if target.exists():
            problems.append(f"{f}: new in the kit, but the checkout has it")
        plan.append((f, "new"))
    else:
        if not target.exists():
            problems.append(f"{f}: missing in the checkout")
        elif not filecmp.cmp(before, target, shallow=False):
            problems.append(f"{f}: the checkout differs from the state before the step")
        plan.append((f, "same" if filecmp.cmp(before, kit / f, shallow=False) else "changed"))
for f, what in plan:
    print(f"{what:8} {f}")
if problems:
    print("\n".join(problems), file=sys.stderr)
    sys.exit(1)
if mode == "write":
    for f, what in plan:
        if what == "same":
            continue
        target = REPO / f
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(kit / f, target)
    print(f"applied {kit.name}: {sum(1 for _, w in plan if w != 'same')} files written")
