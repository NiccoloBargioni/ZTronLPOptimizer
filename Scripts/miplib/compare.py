#!/usr/bin/env python3
"""Compare two panel runs (SPECIFICATION-v0.2 §11.2).

    python3 -I Scripts/miplib/compare.py <labelA> <labelB>
    python3 -I Scripts/miplib/compare.py --same-answers <labelA> <labelB>

Reads .corpora/miplib2017/panel/<label>.jsonl (written by run-panel.py). Prints, per
(instance, strategy), both statuses, both times and their ratio B/A; then the regressions:
solved (or a bound, for an LP engine on an integer model) in A and neither in B, a ✗ verdict in
B (listed once, not also as "not solved"), a conflict with the reference that A does not have (a
relaxation's optimum worse than the reference's value: one of the two is not exact; where it is the
reference, the right answer has the conflict in every run, so one that both have is not listed), or
more than 1.5 times slower with both times above 1 s, compared only between two runs that both ended
with an answer (a run stopped by its limit or killed has no time to compare). Exit code 1 when that
list is not empty, 0 when it is empty, 2 on a missing file or a bad label. Verdicts and buckets are
those of run-panel.py (the sweep's tables.py rules).

`--same-answers` (DEF-14, the sensitivity run of §13.14) asks only whether the two runs gave the
same answers: one line per (instance, strategy) with both statuses and both objectives, then a
count. Two answers differ when their statuses differ (the part before any parenthesis; an
`error` record is the status `error`, a missing record `—`), when one has an objective and the
other has none, or when the objectives differ by more than 1e-6 relative to the larger
magnitude, with a floor of 1 (|a − b| > 1e-6·max(1, |a|, |b|)). So a stop reason
(`feasible(stoppedBy: …)`) or a failure's message is not compared, two `error` records are the
same whatever their errors, and a NaN objective differs even from NaN. A line says when a run's
tolerance scale did not reach its engine (`toleranceScaleApplied` false: `Automatic`, `CPSAT`).
Exit code 1 when any answer differs, 0 when none does, 2 on a missing file or a bad label.
"""
import importlib.util, os, sys

sys.dont_write_bytecode = True  # the tree stays free of __pycache__
HERE = os.path.dirname(os.path.abspath(__file__))
SLOWER = 1.5
FLOOR = 1.0  # seconds: a ratio of two times below this is noise
SAME_OBJECTIVE = 1e-6  # --same-answers: relative to max(1, |a|, |b|)


def load_run_panel():
    spec = importlib.util.spec_from_file_location("run_panel", os.path.join(HERE, "run-panel.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def seconds(r):
    if r is None:
        return None
    return r.get("wall", r.get("seconds"))


def short_status(r):
    if r is None:
        return "—"
    if "error" in r:
        return "error"
    return r["status"].split("(")[0]


def objective(r):
    if r is None or "error" in r:
        return None
    return r.get("objective")


def same_answers(rp, labels):
    """--same-answers: one line per (instance, strategy) of the two runs; 1 if any answer differs."""
    runs = []
    for label in labels:
        rp.check_label(label)
        runs.append(rp.load_records(os.path.join(rp.PANEL_DIR, label + ".jsonl"))[1])
    runs_a, runs_b = runs
    order = list(rp.SHORT.values())
    lines, differ, total = [], 0, 0
    for name in sorted(set(runs_a) | set(runs_b), key=str.lower):
        strategies = sorted(set(runs_a.get(name, {})) | set(runs_b.get(name, {})),
                            key=lambda s: order.index(s) if s in order else 99)
        for st in strategies:
            ra, rb = runs_a.get(name, {}).get(st), runs_b.get(name, {}).get(st)
            sa, sb = short_status(ra), short_status(rb)
            oa, ob = objective(ra), objective(rb)
            if oa is None or ob is None:
                same_objective = oa is None and ob is None
            else:
                same_objective = abs(oa - ob) <= SAME_OBJECTIVE * max(1.0, abs(oa), abs(ob))
            same = sa == sb and same_objective
            total += 1
            differ += 0 if same else 1
            unscaled = [side for side, r in (("A", ra), ("B", rb)) if r is not None and r.get("toleranceScaleApplied") is False]
            note = f" (scale not applied in {' and '.join(unscaled)})" if unscaled else ""
            fmt = lambda v: "—" if v is None else f"{v:.10g}"
            lines.append(f"{name} {rp.LONG_TO_SHORT.get(st, st)}: {sa} / {sb}, objective {fmt(oa)} / {fmt(ob)}: "
                         f"{'same' if same else 'DIFFERENT'}{note}")
    lines.append(f"{differ} of {total} answers differ between {labels[0]} and {labels[1]}")
    print("\n".join(lines))
    return 1 if differ else 0


def main(argv):
    if len(argv) == 4 and argv[1] == "--same-answers":
        return same_answers(load_run_panel(), argv[2:])
    if len(argv) != 3:
        print(__doc__.strip().split("\n\n")[0], file=sys.stderr)
        return 2
    rp = load_run_panel()
    labels = argv[1:]
    data = []
    for label in labels:
        rp.check_label(label)
        data.append(rp.load_records(os.path.join(rp.PANEL_DIR, label + ".jsonl")))
    (meta_a, runs_a, _), (meta_b, runs_b, _) = data
    ref = rp.solu()
    names = sorted(set(runs_a) | set(runs_b), key=str.lower)
    a_label, b_label = labels
    lines = [f"## Compare `{a_label}` (A) with `{b_label}` (B)", "",
             "| Instance | Strategy | Status A | Status B | Seconds A | Seconds B | B/A | it/s A | it/s B | nodes/s A | nodes/s B |",
             "|---|---|---|---|---|---|---|---|---|---|---|"]
    regressions = []
    for name in names:
        kind, value = ref.get(name, ("unkn", None))
        m = meta_a.get(name) or meta_b.get(name) or {}
        strategies = sorted(set(runs_a.get(name, {})) | set(runs_b.get(name, {})),
                            key=lambda s: list(rp.SHORT.values()).index(s) if s in rp.SHORT.values() else 99)
        for st in strategies:
            ra, rb = runs_a.get(name, {}).get(st), runs_b.get(name, {}).get(st)
            ta, tb = seconds(ra), seconds(rb)
            ended = ra is not None and rb is not None and "status" in ra and "status" in rb
            ratio = tb / ta if ta and tb is not None and ta > 0 else None
            short = rp.LONG_TO_SHORT.get(st, st)
            lines.append(f"| `{name}` | {short} | {short_status(ra)} | {short_status(rb)} | "
                         f"{'' if ta is None else f'{ta:.2f}'} | {'' if tb is None else f'{tb:.2f}'} | "
                         f"{'' if ratio is None else f'{ratio:.2f}'} | "
                         f"{rp.rate_of(ra, 'iterationsPerSecond')} | {rp.rate_of(rb, 'iterationsPerSecond')} | "
                         f"{rp.rate_of(ra, 'nodesPerSecond')} | {rp.rate_of(rb, 'nodesPerSecond')} |")
            sense, integers = m.get("sense", "min"), m.get("integers", 1)
            lp = st in rp.LP_ENGINES
            text_b, vcat_b = rp.verdict(rb, kind, value, sense, integers, lp)
            _, vcat_a = rp.verdict(ra, kind, value, sense, integers, lp)
            bucket_a, bucket_b = rp.bucket(ra, vcat_a, lp, integers), rp.bucket(rb, vcat_b, lp, integers)
            if bucket_b == "wrong":
                regressions.append(f"{name} {short}: ✗ in B ({text_b})")
            elif bucket_b == "conflict":
                if bucket_a != "conflict":
                    regressions.append(f"{name} {short}: only in B: {text_b}")
            elif bucket_a in ("solved", "bound") and bucket_b not in ("solved", "bound"):
                regressions.append(f"{name} {short}: {bucket_a} in A, not in B ({short_status(rb)})")
            both_answered = bucket_a in ("solved", "bound") and bucket_b in ("solved", "bound")
            if ended and both_answered and ratio is not None and ratio > SLOWER and ta > FLOOR and tb > FLOOR:
                regressions.append(f"{name} {short}: {ratio:.2f}× slower ({ta:.2f} s to {tb:.2f} s)")
    lines += ["", f"### Regressions ({len(regressions)})", ""]
    lines += [f"- {r}" for r in regressions] if regressions else ["(none)"]
    print("\n".join(lines))
    return 1 if regressions else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
