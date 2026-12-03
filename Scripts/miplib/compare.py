#!/usr/bin/env python3
"""Compare two panel runs (SPECIFICATION-v0.2 §11.2).

    python3 -I Scripts/miplib/compare.py <labelA> <labelB>

Reads .corpora/miplib2017/panel/<label>.jsonl (written by run-panel.py). Prints, per
(instance, strategy), both statuses, both times and their ratio B/A; then the regressions:
solved (or a bound, for an LP engine on an integer model) in A and neither in B, a ✗ verdict in
B (listed once, not also as "not solved"), or more than 1.5 times slower with both times above
1 s, compared only between two runs that both ended with an answer (a run stopped by its limit or
killed has no time to compare). Exit code 1 when that list is not empty, 0 when it is empty, 2 on a missing
file or a bad label. Verdicts and buckets are those of run-panel.py (the sweep's tables.py rules).
"""
import importlib.util, os, sys

sys.dont_write_bytecode = True  # the tree stays free of __pycache__
HERE = os.path.dirname(os.path.abspath(__file__))
SLOWER = 1.5
FLOOR = 1.0  # seconds: a ratio of two times below this is noise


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


def main(argv):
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
