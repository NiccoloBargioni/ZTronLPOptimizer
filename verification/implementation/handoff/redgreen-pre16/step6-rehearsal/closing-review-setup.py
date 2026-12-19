"""setup-group.py: the folder of the closing review of group PRE-16.
pkg = a copy of the checkout's package (Sources, Tests, Package files, Scripts) after step 6;
before/ (the state before step 1), after/, group.diff, step6.diff, spec.md, notes.md, the
proofs, the author's files, the five step reviews, the red lists."""
import pathlib, shutil, subprocess, sys
S = pathlib.Path("/private/tmp/claude-501/s/665872153694/scratchpad/pre16")
R = pathlib.Path("/Users/admin/Documents/ZTronLPOptimizer")
D = S / "review" / "group"
if D.exists(): sys.exit(f"{D} exists")
(D / "pkg").mkdir(parents=True)
for name in ("Package.swift", "Package.resolved", "README.md"):
    if (R / name).exists(): shutil.copy(R / name, D / "pkg" / name)
for sub in ("Sources", "Tests", "Scripts"):
    subprocess.run(["cp", "-Rc", str(R / sub), str(D / "pkg" / sub)], check=True)
# The build folder of the rehearsal copy, cloned: the dependencies are there (no fetch).
subprocess.run(["cp", "-Rc", str(S / "review" / "step5" / "pkg" / ".build"), str(D / "pkg" / ".build")], check=True)
kit = S / "kits" / "PRE-16.6"
files = [f for f in (kit / "files.txt").read_text().splitlines() if f]
(D / "before").mkdir(); (D / "after").mkdir()
group, step6 = [], []
for f in files:
    top, rest = f.split("/", 1)
    name = f.replace("/", "__")
    assert (R / f).read_bytes() == (kit / f).read_bytes(), f"{f}: the checkout is not the kit of step 6"
    shutil.copy(R / f, D / "after" / name)
    before = S / f"base-{top}" / rest
    shutil.copy(before, D / "before" / name)
    group.append(subprocess.run(["diff", "-u", str(before), str(R / f)], capture_output=True, text=True).stdout)
    step6.append(subprocess.run(["diff", "-u", str(S / "kits" / "PRE-16.5" / f), str(R / f)], capture_output=True, text=True).stdout)
(D / "group.diff").write_text("".join(group))
(D / "step6.diff").write_text("".join(step6))
spec = (R / "SPECIFICATION-v0.2.md").read_text().splitlines()
def section(start, stop):
    i = next(n for n, l in enumerate(spec) if l.startswith(start))
    j = next(n for n, l in enumerate(spec) if n > i and l.startswith(stop))
    return spec[i:j]
out = ["# Extract of SPECIFICATION-v0.2.md for the closing review of PRE-16 (state of 2026-12-14)", ""]
out += ["## §7.2, rule P8", ""] + section("**P8 — Duplicate columns**", "**Rules already in v0.1**")
out += ["", "## §7.4 to §7.6", ""] + section("### 7.4 Order and limits", "### 7.7 ")
out += ["", "## The rows of PRE-15 and PRE-16", ""] + section("##### PRE-15 ", "##### PRE-17 ")
out += ["", "## Open questions 28 and 35 to 37 (§13.17)", ""] + section("28. ", "29. ") + [""] + section("35. **Which pairs of duplicate columns are fixed", "## Appendix A")
(D / "spec.md").write_text("\n".join(out) + "\n")
notes = (R / "verification/implementation/NOTES.md").read_text().splitlines()
def note(start):
    i = next(n for n, l in enumerate(notes) if l.startswith(start))
    j = next((n for n, l in enumerate(notes) if n > i and l.startswith("## ")), len(notes))
    return notes[i:j]
picked = []
for start in ("## Duplicate columns, the merge and its postsolve (PRE-16", "## Duplicate columns, detection and domination (PRE-15",
              "## Implied free columns (PRE-12", "## Free column singletons (PRE-11", "## `PresolveWorkspace` (PRE-01"):
    picked += note(start) + [""]
(D / "notes.md").write_text("\n".join(picked) + "\n")
H = R / "verification/implementation/handoff"
(D / "author").mkdir()
for name in ("exact-merged-columns.py", "exact-merged-columns.out.txt", "author-brief.md", "author-report-part1.md", "author-continue-message.md", "author-report-part2.md"):
    if (H / "redgreen-pre16" / name).exists(): shutil.copy(H / "redgreen-pre16" / name, D / "author" / name)
shutil.copy(R / "verification/lean/DuplicateColumnsMerge.lean", D / "DuplicateColumnsMerge.lean")
shutil.copy(R / "verification/lean/ImpliedFreeColumns.lean", D / "ImpliedFreeColumns.lean")
shutil.copy(H / "redgreen-pre16" / "lean-agent-report.md", D / "lean-report.md")
(D / "step-reviews").mkdir()
for k in range(1, 6):
    src = H / "review-pre16" / f"PRE-16.{k}"
    dst = D / "step-reviews" / f"PRE-16.{k}"
    dst.mkdir()
    shutil.copy(src / "report.md", dst / "report.md")
    for sub in ("findings", "gaps", "mutants"):
        if (src / sub).exists(): shutil.copytree(src / sub, dst / sub)
for sub in ("findings", "gaps", "mutants", "logs", "confirmations"): (D / sub).mkdir()
shutil.copy(H / "review-pre16" / "session-whole-suite-red.txt", D / "logs" / "whole-before-step6.red.txt")
if len(sys.argv) > 1: shutil.copy(sys.argv[1], D / "logs" / "whole-with-the-group.red.txt")
shutil.copy(S / "review" / "group-prep" / "brief.md", D / "brief.md")
print(f"group: {len(files)} files, group.diff {sum(len(d.splitlines()) for d in group)} lines, step6.diff {sum(len(d.splitlines()) for d in step6)} lines, spec extract {len(out)} lines, notes {len(picked)} lines")
