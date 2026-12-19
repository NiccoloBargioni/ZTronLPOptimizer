"""setup-group-2.py: the folder of the closing review of group PRE-16, after the rule on bounds
that cross and step 16.6 were applied to the checkout (2026-12-14).
pkg = a copy of the checkout's package; crossing.diff (the rule alone), step6.diff (the step
alone), group.diff (before step 1 to now); spec.md, notes.md, the proofs, the HiGHS runs, the
author's files, the five step reviews, the red lists."""
import pathlib, shutil, subprocess, sys, tempfile
S = pathlib.Path("/private/tmp/claude-501/s/665872153694/scratchpad")
R = pathlib.Path("/Users/admin/Documents/ZTronLPOptimizer")
H = R / "verification/implementation/handoff"
K = H / "redgreen-pre16" / "step6-kit"
C = H / "redgreen-crossed-bounds"
D = S / "pre16" / "review" / "group"
if D.exists(): sys.exit(f"{D} exists")
(D / "pkg").mkdir(parents=True)
for name in ("Package.swift", "Package.resolved", "README.md"):
    if (R / name).exists(): shutil.copy(R / name, D / "pkg" / name)
for sub in ("Sources", "Tests", "Scripts"):
    subprocess.run(["cp", "-Rc", str(R / sub), str(D / "pkg" / sub)], check=True)
subprocess.run(["cp", "-Rc", str(S / "pre16/review/step5/pkg/.build"), str(D / "pkg" / ".build")], check=True)

kit = [f for f in (K / "files.txt").read_text().splitlines() if f]
for f in kit: assert (R / f).read_bytes() == (K / "after" / f).read_bytes(), f"{f}: the checkout is not the kit of step 6"

# The state after the rule and before step 6: the kit's before/ for its files, the checkout for the rest.
scripts = ["crossed-edits.py", "crossed-edits-2.py", "test-edits.py", "test-edits-2.py", "test-edits-3.py"]
def pairs_of(script):
    # The script is run with its own `edit` replaced by one that only records the pairs.
    got = []
    src = (S / "crossed" / script).read_text().replace("def edit(", "def _edit_of_the_script(")
    ns = {"edit": lambda rel, pairs: got.append((rel, pairs))}
    argv = sys.argv; sys.argv = [script, str(R), "check"]
    try: exec(src, ns)
    finally: sys.argv = argv
    return got
edits = [(s, pairs_of(s)) for s in scripts]
touched = []
for _, got in edits:
    for rel, _ in got:
        if rel not in touched: touched.append(rel)
new_files = ["Tests/ZTronLPCoreTests/CrossedBoundsRuleTests.swift", "Tests/ZTronLPSimplexTests/CrossedBoundsEngineTests.swift"]
T = pathlib.Path(tempfile.mkdtemp(dir=S / "crossed"))
def after_rule(rel): return (K / "before" / rel) if rel in kit else (R / rel)
text = {rel: after_rule(rel).read_text() for rel in touched}
before_rule = dict(text)
for _, got in reversed(edits):
    for rel, pairs in reversed(got):
        s = before_rule[rel]
        for old, new in reversed(pairs):
            assert s.count(new) == 1, f"{rel}: cannot undo {new[:60]!r}"
            s = s.replace(new, old)
        before_rule[rel] = s
# Check: the edits applied forwards give the state after the rule again.
again = dict(before_rule)
for _, got in edits:
    for rel, pairs in got:
        s = again[rel]
        for old, new in pairs:
            assert s.count(old) == 1, f"{rel}: forward check"
            s = s.replace(old, new)
        again[rel] = s
assert again == text, "the state before the rule is not reconstructed exactly"

def diff(a, b, la, lb):
    return subprocess.run(["diff", "-u", "--label", la, "--label", lb, str(a), str(b)], capture_output=True, text=True).stdout
crossing = []
(D / "crossing").mkdir()
for rel in touched:
    a = T / rel.replace("/", "__"); a.write_text(before_rule[rel])
    crossing.append(diff(a, after_rule(rel), "before-the-rule/" + rel, "with-the-rule/" + rel))
for rel in new_files:
    crossing.append(diff("/dev/null", R / rel, "/dev/null", "with-the-rule/" + rel))
(D / "crossing.diff").write_text("".join(crossing))
step6 = [diff(K / "before" / f, K / "after" / f, "before-step-6/" + f, "after-step-6/" + f) for f in kit]
(D / "step6.diff").write_text("".join(step6))
(D / "before").mkdir(); (D / "after").mkdir()
group = []
for f in list(dict.fromkeys(kit + touched + new_files)):
    top, rest = f.split("/", 1)
    name = f.replace("/", "__")
    shutil.copy(R / f, D / "after" / name)
    base = S / "pre16" / f"base-{top}" / rest
    if base.exists():
        shutil.copy(base, D / "before" / name)
        group.append(diff(base, R / f, "before-step-1/" + f, "now/" + f))
    else:
        group.append(diff("/dev/null", R / f, "/dev/null", "now/" + f))
(D / "group.diff").write_text("".join(group))

for name in ("README.md", "exact-crossed-bounds.py", "exact-crossed-bounds.out.txt", "exact-singleton-row-at-the-box-end.py",
             "exact-singleton-row-at-the-box-end.out.txt", "probe-old-rule.log"):
    shutil.copy(C / name, D / "crossing" / name)
shutil.copytree(C / "highs", D / "crossing" / "highs")
for name in ("CrossedBounds.lean", "SingletonRowAtTheBoxEnd.lean", "DuplicateColumnsMerge.lean", "ImpliedFreeColumns.lean"):
    shutil.copy(R / "verification/lean" / name, D / name)
shutil.copy(H / "redgreen-pre16" / "lean-agent-report.md", D / "lean-report.md")

spec = (R / "SPECIFICATION-v0.2.md").read_text().splitlines()
def section(start, stop):
    i = next(n for n, l in enumerate(spec) if l.startswith(start))
    j = next(n for n, l in enumerate(spec) if n > i and l.startswith(stop))
    return spec[i:j]
def promise_and_rule():
    i = next(n for n, l in enumerate(spec) if l.startswith("**Bounds that cross, and a row that asks"))
    j = next(n for n, l in enumerate(spec) if n > i and l.startswith("**P7"))
    return spec[i - 45:j]
out = ["# Extract of SPECIFICATION-v0.2.md for the closing review of PRE-16 (state of 2026-12-14, after step 6)", ""]
out += ["## §4.3, the check of a row with no column left", ""] + section("### 4.3 Absolute violations", "### 4.4 ")
out += ["", "## §7.2, the promise of an implied free column and the rule on bounds that cross", ""] + promise_and_rule()
out += ["", "## §7.2, rule P8", ""] + section("**P8 — Duplicate columns**", "**Rules already in v0.1**")
out += ["", "## §7.4 to §7.6", ""] + section("### 7.4 Order and limits", "### 7.7 ")
out += ["", "## The rows of PRE-15 and PRE-16", ""] + section("##### PRE-15 ", "##### PRE-17 ")
out += ["", "## Open questions 27, 28 and 35 to 37 (§13.17)", ""] + section("27. ", "29. ") + [""] + section("35. **Which pairs of duplicate columns are fixed", "## Appendix A")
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
(D / "author").mkdir()
for name in ("exact-merged-columns.py", "exact-merged-columns.out.txt", "author-brief.md", "author-report-part1.md", "author-continue-message.md", "author-report-part2.md"):
    if (H / "redgreen-pre16" / name).exists(): shutil.copy(H / "redgreen-pre16" / name, D / "author" / name)
(D / "step-reviews").mkdir()
for k in range(1, 6):
    src = H / "review-pre16" / f"PRE-16.{k}"
    dst = D / "step-reviews" / f"PRE-16.{k}"
    dst.mkdir()
    shutil.copy(src / "report.md", dst / "report.md")
    for sub in ("findings", "gaps", "mutants"):
        if (src / sub).exists(): shutil.copytree(src / sub, dst / sub)
for sub in ("findings", "gaps", "mutants", "logs", "confirmations"): (D / sub).mkdir()
shutil.copy(H / "review-pre16" / "session-whole-suite-red.txt", D / "logs" / "whole-before-the-rule-and-step6.red.txt")
shutil.copy(S / "crossed" / "whole-C.red.txt", D / "logs" / "whole-with-the-rule-before-step6.red.txt")
shutil.copy(S / "crossed" / "whole-checkout.red.txt", D / "logs" / "whole-with-the-group.red.txt")
shutil.rmtree(T)
print(f"group: kit {len(kit)} files, rule {len(touched)} changed + {len(new_files)} new; crossing.diff {sum(len(d.splitlines()) for d in crossing)} lines, "
      f"step6.diff {sum(len(d.splitlines()) for d in step6)} lines, group.diff {sum(len(d.splitlines()) for d in group)} lines, spec extract {len(out)} lines, notes {len(picked)} lines")
