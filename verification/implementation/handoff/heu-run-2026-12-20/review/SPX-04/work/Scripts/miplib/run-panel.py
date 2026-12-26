#!/usr/bin/env python3
"""Run the MIPLIB 2017 panel (SPECIFICATION-v0.2 §11.2) with the repository's runner.

    python3 -I Scripts/miplib/run-panel.py quick --label <name>
    python3 -I Scripts/miplib/run-panel.py full --label <name>
    python3 -I Scripts/miplib/run-panel.py --only gt2 --strategy bbdual --limit 15 --label smoke
    python3 -I Scripts/miplib/run-panel.py quick --dry-run
    python3 -I Scripts/miplib/run-panel.py full --only-class stability --tolerance-scale 0.1 --label tol-0.1

Arguments: `quick` or `full` (default `full`: the panel file), `--only NAME...` (instances of
the panel), `--strategy SHORT...` (default: the panel's own list), `--limit SECONDS` (overrides
every limit), `--label NAME` (records go to .corpora/miplib2017/panel/<label>.jsonl; a label
matches [A-Za-z0-9._-]+), `--dry-run` (list the jobs, start nothing), `--parallel N` (runners
at a time, at most 2), `--collection PATH` (the zip of instances, default the corpus's),
`--summary-only` (print the summary of an existing label), `--only-class CLASS` (the instances
of the panel in that class), `--tolerance-scale S` (the runner builds its engines with
`Tolerances().scaled(by: S)`, through ZTRONLP_TOLERANCE_SCALE; S positive and finite; every
record of the run carries `toleranceScale`, and the runner's own records say in
`toleranceScaleApplied` whether the scale reached the engine, which the records this script
writes itself (a timeout, a failed start or extraction) do not; without the option the
variable is not passed on, whatever the environment has: DEF-14, the sensitivity run of
§13.14).

The environment variable `ZTRONLP_CUTS` (CUT-18.4, CUT-22.4) is passed on to the runner as the
shell has it: `on` runs the strategies `bb`, `bbdual` and `auto` with `cuts: .default`, `off` with
`cuts: .none`, and a comma list of `gomory`, `cover` and `mir` with those families and no other;
without it they run without cuts. Any other name stops the runner (exit 2, the name on stderr), and
every job of the run is then an error record. The runner's records of such a run carry `cuts`, the
value as given, and a search that ran a round of cuts adds `rootBoundBefore` and `rootBoundAfter`.

Each instance is extracted into its own new tempfile.mkdtemp() directory under one per-run
parent `panel-<pid>-...` in the system temp directory, apart from the scripts, and removed
afterwards. Nothing extracted is ever executed: paths are passed to the runner as arguments.
One runner process per (instance, strategy), with 2 threads and 4096 MB, killed at its time
limit + 60 s, and watched (watchdog.py): a resident size above 4096 MB + 2 GB kills it, and its
error records say `killed by the memory watchdog at …` with `"killed": "memory"` and the size
read (`killedRSSBytes`). `--parallel` is also capped so that the runners' watchdog limits
together stay within 75% of `sysctl -n hw.memsize`; the capped value is printed on stderr. An instance that cannot be extracted, or a runner that cannot start, is a record
with `error` per strategy and the run goes on. SIGINT, SIGTERM and SIGHUP (each
only where it was not ignored at start) are only noted by their handler; the main thread polls,
and on a stop kills the live runners, starts no further one, removes the temp directories, prints
what was written so far and exits 143. One run at a time: a lock file (`panel/.lock`, holding
the pid) is held for the whole run; under it the script also refuses while a `Runner` of this
build is alive (left by a run killed with SIGKILL, or started by hand), and removes the temp
parents of runs that no longer exist. Records go to `<label>.jsonl.partial`, renamed to
`<label>.jsonl` when the run ends by itself, so an interrupted rerun keeps the earlier file.
"""
import argparse, concurrent.futures, fcntl, gzip, importlib.util, json, os, re, shutil, signal, subprocess, sys, tempfile, threading, time, zipfile

sys.dont_write_bytecode = True  # loading watchdog.py leaves no __pycache__ in the tree
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CORPUS = os.path.join(ROOT, ".corpora", "miplib2017")
ZIP = os.path.join(CORPUS, "collection.zip")
PANEL_DIR = os.path.join(CORPUS, "panel")
RUNNER = os.path.join(HERE, ".build", "release", "Runner")

THREADS = 2
BUDGET_MB = 4096
KILL_GRACE = 60
MAX_PARALLEL = 2
MB = 1024 * 1024


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, file))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


watchdog = load("watchdog", "watchdog.py")

# Short names of the command line and the names the runner understands.
SHORT = {
    "primal": "Simplex(.primal)",
    "dual": "Simplex(.dual)",
    "ipm": "InteriorPoint()",
    "bb": "BranchAndBound()",
    "bbdual": "BranchAndBound(engine: Simplex(.dual))",
    "cpsat": "CPSAT()",
    "cpsat-nolp": "CPSAT(lpPropagator: false)",
    "auto": "Automatic()",
}
LONG_TO_SHORT = {v: k for k, v in SHORT.items()}
LP_ENGINES = {"Simplex(.primal)", "Simplex(.dual)", "InteriorPoint()"}

# Strategies and limits (seconds) of each panel.
PANELS = {
    "quick": {"file": "panel-quick.txt", "strategies": [("dual", 10.0), ("bbdual", 15.0)]},
    "full": {"file": "panel-full.txt", "strategies": [("dual", 30.0), ("bbdual", 30.0), ("auto", 30.0)]},
}
DEFAULT_LIMIT = 30.0


def read_panel(which):
    """[(instance, class)] of a panel file, in file order."""
    rows = []
    with open(os.path.join(HERE, PANELS[which]["file"]), encoding="utf-8") as f:
        for line in f:
            if line.strip():
                name, cls = line.rstrip("\n").split("\t")
                rows.append((name, cls))
    return rows


LABEL_RE = re.compile(r"[A-Za-z0-9._-]+")


def check_label(label):
    """A label names a file under panel/: exit 2 on anything that could leave that directory."""
    if not LABEL_RE.fullmatch(label) or label in (".", ".."):
        print(f"bad label {label!r}: use [A-Za-z0-9._-]+ (not . or ..)", file=sys.stderr)
        sys.exit(2)


class Aborted(Exception):
    """Raised inside a worker when the run is stopping (never from a signal handler)."""


# The signal handler does one thing: it stores the signal number here (a plain assignment: no
# lock, no print, no raise). Workers and the main thread read it through `stopping()`.
_stop = 0


def stopping():
    return _stop


def request_stop(code):
    """Called by the main thread only, to stop the workers after an unexpected failure."""
    global _stop
    _stop = code


def note_signal(signum, frame):
    global _stop
    _stop = signum


def detach_std():
    """After a failed write (a closed terminal or pipe): point fds 1 and 2 at /dev/null, so that
    the text still buffered in sys.stdout and sys.stderr, every later print and the flush at
    interpreter exit all succeed (otherwise Python exits with 120 after a failed final flush)."""
    for fd in (1, 2):
        try:
            os.dup2(os.open(os.devnull, os.O_WRONLY), fd)
        except OSError:
            pass
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.flush()
        except (OSError, ValueError):
            pass


def safe_print(*a, file=None):
    """Print that survives a closed terminal (after SIGHUP): on the first failed write the
    standard streams are detached (`detach_std`) and the text is dropped."""
    try:
        print(*a, file=file or sys.stdout, flush=True)
    except (OSError, ValueError):
        detach_std()


TMP_PARENT = None  # this run's temp parent, for scrubbing paths out of error texts


def scrub(text):
    """No absolute path of this machine in a record (scrub first, cut afterwards, so that a cut
    cannot leave half a path behind): the temp parent, the repository and the home
    directory become `<tmp>`, `<repo>` and `~`."""
    pairs = []
    for path, token in ((TMP_PARENT, "<tmp>"), (ROOT, "<repo>"), (os.path.expanduser("~"), "~")):
        if path and path != "/":
            pairs += [(path, token), (os.path.realpath(path), token)]  # /var/... and /private/var/...
    for path, token in sorted(set(pairs), key=lambda pt: -len(pt[0])):  # the longest path first
        text = text.replace(path, token)
    return text


def extract(name, parent, collection=ZIP):
    """Extract `<name>.mps.gz` of the collection into a new temporary directory under `parent`;
    returns (directory, path of the .mps). The caller removes the directory."""
    tmp = tempfile.mkdtemp(prefix="i-", dir=parent)
    try:
        mps = os.path.join(tmp, name + ".mps")
        with zipfile.ZipFile(collection) as z:
            member = next((i for i in z.infolist() if os.path.basename(i.filename) == name + ".mps.gz"), None)
            if member is None:
                raise FileNotFoundError(f"{name}.mps.gz is not a member of {collection}")
            with z.open(member) as src, gzip.open(src) as unzipped, open(mps, "wb") as out:
                while True:
                    if stopping():
                        raise Aborted("stopped during extraction")
                    chunk = unzipped.read(1 << 20)
                    if not chunk:
                        break
                    out.write(chunk)
    except BaseException:
        shutil.rmtree(tmp, ignore_errors=True)
        raise
    return tmp, mps


def plan(args):
    """The list of (instance, class, [(short, long name, limit)]) the command line asks for."""
    which = args.panel
    rows = read_panel(which)
    if args.only:
        unknown = [n for n in args.only if n not in {r[0] for r in rows}]
        if unknown:
            sys.exit(f"not in the {which} panel: {', '.join(unknown)}")
        rows = [r for r in rows if r[0] in args.only]
    if args.only_class:
        classes = sorted({r[1] for r in read_panel(which)})
        if args.only_class not in classes:
            sys.exit(f"no class {args.only_class!r} in the {which} panel; it has: {', '.join(classes)}")
        rows = [r for r in rows if r[1] == args.only_class]
    base = PANELS[which]["strategies"]
    if args.strategy:
        for s in args.strategy:
            if s not in SHORT:
                sys.exit(f"unknown strategy {s!r}; known: {', '.join(SHORT)}")
        limits = dict(base)
        base = [(s, limits.get(s, DEFAULT_LIMIT)) for s in args.strategy]
    if args.limit is not None:
        base = [(s, args.limit) for s, _ in base]
    return [(n, c, [(s, SHORT[s], lim) for s, lim in base]) for n, c in rows]


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("panel", nargs="?", choices=sorted(PANELS), default="full")
    p.add_argument("--only", nargs="+", metavar="NAME")
    p.add_argument("--strategy", nargs="+", metavar="SHORT")
    p.add_argument("--limit", type=float)
    p.add_argument("--label", default="panel")
    p.add_argument("--dry-run", action="store_true")
    p.add_argument("--parallel", type=int, default=MAX_PARALLEL)
    p.add_argument("--collection", default=ZIP, metavar="PATH", help="the zip of <name>.mps.gz members")
    p.add_argument("--summary-only", action="store_true", help="print the summary of an existing label, run nothing")
    p.add_argument("--only-class", metavar="CLASS", help="only the instances of the panel in this class")
    p.add_argument("--tolerance-scale", type=float, metavar="S",
                   help="engines built with Tolerances().scaled(by: S) (DEF-14)")
    args = p.parse_args(argv)
    check_label(args.label)
    if args.tolerance_scale is not None and not (0 < args.tolerance_scale < float("inf")):
        print(f"bad --tolerance-scale {args.tolerance_scale!r}: a positive, finite number", file=sys.stderr)
        sys.exit(2)
    if args.summary_only:
        print(summary(os.path.join(PANEL_DIR, args.label + ".jsonl"), args.label))
        return 0
    asked = max(1, min(args.parallel, MAX_PARALLEL))
    try:
        memory = watchdog.memsize()
    except (OSError, subprocess.SubprocessError, ValueError) as e:
        print(f"refusing to start: cannot read the machine's memory (sysctl -n hw.memsize: {e})", file=sys.stderr)
        return 2
    args.parallel, fits = watchdog.cap_parallel(asked, BUDGET_MB, memory)
    safe_print(watchdog.cap_line(args.parallel, asked, fits, BUDGET_MB, memory), file=sys.stderr)
    if args.parallel < 1:
        safe_print(f"refusing to start: one runner at {BUDGET_MB} MB + 2 GB needs more than "
                   f"{watchdog.MEMORY_SHARE:.0%} of this machine's memory", file=sys.stderr)
        return 2
    jobs = plan(args)
    if args.dry_run:
        print(f"{args.panel} panel, label {args.label}: {len(jobs)} instances, "
              f"{sum(len(j[2]) for j in jobs)} runs, {THREADS} threads, {BUDGET_MB} MB, "
              f"{args.parallel} at a time"
              + ("" if args.tolerance_scale is None else f", tolerances x {args.tolerance_scale:g}"))
        for name, cls, strategies in jobs:
            for short, long_name, lim in strategies:
                print(f"  {name:<24} {cls:<13} {short:<8} limit {lim:g} s  kill at {lim + KILL_GRACE:g} s")
        return 0
    return run(args, jobs)


LOCK = threading.Lock()
LIVE = set()  # runner processes alive now, killed (with their process group) if this script ends


def kill_group(proc):
    """SIGKILL the runner's process group, only while the child is not yet reaped: after
    `wait()` its pid (and group id) may belong to someone else."""
    if proc.poll() is not None:
        return
    try:
        os.killpg(proc.pid, signal.SIGKILL)
    except (ProcessLookupError, PermissionError):
        pass


def kill_all_live():
    """Kill every live runner group. Only the main thread calls this (a handler never does)."""
    with LOCK:
        procs = list(LIVE)
    for proc in procs:
        kill_group(proc)


def run_one(cmd, timeout, presolve=False, scale=None):
    """Start one runner in a session of its own; kill the group at `timeout` seconds, and the
    runner when the watchdog reads it above BUDGET_MB + 2 GB. With `scale`, the runner gets
    ZTRONLP_TOLERANCE_SCALE=<scale>; without it, not at all. Returns (records printed, return
    code, seconds, whether the timeout killed it, stderr tail, the watchdog's reading in bytes
    when it killed the runner, else None).
    Raises Aborted if the run was stopped, OSError if the runner cannot start."""
    if stopping():
        raise Aborted("stopped before starting a runner")
    start = time.time()
    # The runner runs its presolve (a record `phase: "presolve"`) only with ZTRONLP_PANEL_PRESOLVE=1:
    # the script asks for it once per instance, from its first strategy.
    env = {k: v for k, v in os.environ.items() if k not in ("ZTRONLP_PANEL_PRESOLVE", "ZTRONLP_TOLERANCE_SCALE")}
    if presolve:
        env["ZTRONLP_PANEL_PRESOLVE"] = "1"
    if scale is not None:
        env["ZTRONLP_TOLERANCE_SCALE"] = repr(float(scale))
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                            start_new_session=True, env=env)
    with LOCK:
        LIVE.add(proc)
    if stopping():  # a signal arrived between the check and the registration
        kill_group(proc)
    kills = []  # the watchdog's reading, when it killed the runner
    stop_watch = watchdog.watch(proc, watchdog.limit_for(BUDGET_MB), kills.append)
    timed_out = []

    def expire():
        timed_out.append(True)
        kill_group(proc)

    timer = threading.Timer(timeout, expire)
    timer.start()
    records, err_chunks = [], []
    # stderr is drained on its own thread so a chatty runner cannot block on a full pipe.
    drain = threading.Thread(target=lambda: err_chunks.append(proc.stderr.read()), daemon=True)
    drain.start()
    try:
        for line in proc.stdout:
            try:
                records.append(json.loads(line))
            except ValueError:
                pass
        proc.wait()
    finally:
        timer.cancel()
        kill_group(proc)
        proc.wait()
        stop_watch()  # after this, `kills` is final
        drain.join(5)  # a worker can wait up to 5 s here if a grandchild holds stderr open
        with LOCK:
            LIVE.discard(proc)
    if stopping():
        raise Aborted("stopped while a runner was live")
    err = "".join(err_chunks)[-20000:]  # cut to 500 characters by `append`, after the scrub
    return records, proc.returncode, time.time() - start, bool(timed_out), err, (kills[0] if kills else None)


def append(path, record):
    """One `write` per record, under the lock; error and stderr texts are scrubbed of local paths."""
    for key, cut in (("error", lambda t: t[:300]), ("stderr", lambda t: t[-500:])):
        if isinstance(record.get(key), str):
            record = {**record, key: cut(scrub(record[key]))}
    line = json.dumps(record, sort_keys=True) + "\n"
    with LOCK:
        with open(path, "a", encoding="utf-8") as f:
            f.write(line)


def run_instance(name, cls, strategies, args, out_path, parent):
    """Extract one instance, run its strategies one after the other, remove the directory.
    A failure to extract or to start a runner is an `error` record per strategy (not run)."""
    def common(short, limit):
        fields = {"label": args.label, "class": cls, "limit": limit, "short": short}
        if args.tolerance_scale is not None:
            fields["toleranceScale"] = args.tolerance_scale
        return fields

    if stopping():
        raise Aborted("stopped before extraction")
    try:
        tmp, mps = extract(name, parent, args.collection)
    except Aborted:
        raise
    except Exception as e:
        for short, long_name, limit in strategies:
            append(out_path, {"instance": name, "strategy": long_name,
                              "error": f"extract failed: {type(e).__name__}: {e}", **common(short, limit)})
        safe_print(f"{time.strftime('%H:%M:%S')} {name} extract failed: {type(e).__name__}", file=sys.stderr)
        return
    wrote = set()  # the phases of which this instance already has a record: the first one is kept
    try:
        for index, (short, long_name, limit) in enumerate(strategies):
            cmd = [RUNNER, mps, name, str(THREADS), f"{limit:g}", str(BUDGET_MB), long_name]
            try:
                records, code, wall, timed_out, err, killed_rss = run_one(
                    cmd, limit + KILL_GRACE, presolve=index == 0, scale=args.tolerance_scale)
            except OSError as e:
                append(out_path, {"instance": name, "strategy": long_name,
                                  "error": f"could not start the runner: {e}", **common(short, limit)})
                continue
            got = False
            for r in records:
                phase = r.get("phase")
                if phase in ("read", "presolve"):
                    if phase not in wrote:
                        append(out_path, {**r, **common(short, limit)})
                        wrote.add(phase)
                    continue
                if "strategy" in r:
                    got = True
                    append(out_path, {**r, **common(short, limit)})
            read_failed = any(r.get("phase") == "read" and "error" in r for r in records)
            memory = {}
            if killed_rss is not None:
                ended = (f"killed by the memory watchdog at {killed_rss / MB:.0f} MB "
                         f"(limit {watchdog.limit_for(BUDGET_MB) / MB:.0f} MB: {BUDGET_MB} MB + 2 GB)")
                memory = {"killed": "memory", "killedRSSBytes": killed_rss}
            elif timed_out:
                ended = "killed at the process timeout"
            else:
                ended = f"runner ended with code {code}"
            if index == 0 and "presolve" not in wrote and not read_failed:
                # a trap or a kill inside the presolve must not pass unnoticed
                why = ended if not got or timed_out or code != 0 or memory else "the runner wrote no presolve record"
                append(out_path, {"instance": name, "phase": "presolve",
                                  "error": why + (" before the presolve record" if why != "the runner wrote no presolve record" else ""),
                                  **memory, **common(short, limit)})
            if not got and not read_failed:
                append(out_path, {"instance": name, "strategy": long_name, "error": ended, "wall": wall,
                                  "stderr": err, **memory, **common(short, limit)})
            elif not got:  # the file could not be read: every strategy of the instance fails alike
                append(out_path, {"instance": name, "strategy": long_name, "error": "read failed",
                                  **common(short, limit)})
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    safe_print(f"{time.strftime('%H:%M:%S')} {name} done", file=sys.stderr)


def load_records(path):
    """One loader for run-panel.py and compare.py: (meta, runs, order).
    meta[instance] = its read record, runs[instance][strategy] = its record, order = [(instance,
    class)] in file order. A line that is not JSON (a truncated last line) is skipped and
    counted on stderr. A missing file is a one-line message and exit 2."""
    if not os.path.exists(path):
        print(f"no such run: {path}", file=sys.stderr)
        sys.exit(2)
    meta, runs, order, seen, bad = {}, {}, [], set(), 0
    with open(path, encoding="utf-8") as f:
        for line in f:
            if not line.strip():
                continue
            try:
                r = json.loads(line)
                name = r["instance"]
                if not isinstance(r, dict) or not isinstance(name, str) or not isinstance(r.get("strategy", ""), str):
                    raise ValueError("not a record")
            except (ValueError, KeyError, TypeError):
                bad += 1
                continue
            if name not in seen:
                seen.add(name)
                order.append((name, r.get("class", "")))
            if r.get("phase") == "read":
                meta.setdefault(name, {}).update(r)
            elif r.get("phase") == "presolve":  # the first one is kept; it is not a strategy record
                meta.setdefault(name, {}).setdefault("presolve", r)
            elif "strategy" in r:
                runs.setdefault(name, {})[r["strategy"]] = r
    if bad:
        print(f"{path}: skipped {bad} line(s) that are not records", file=sys.stderr)
    return meta, runs, order


def num(v):
    return f"{v:.6g}"


def bucket(r, vcat, lp_engine, integers):
    """The class-count bucket of one run: solved, bound, point, nothing or wrong. A ✗ verdict
    is `wrong` and nothing else; `optimal` from an LP engine on a model with integer columns is a
    relaxation, `bound`, not `solved`."""
    if vcat == "wrong":
        return "wrong"
    if r is None or "error" in r:
        return "nothing"
    status = r["status"]
    if status.startswith(("optimal", "infeasible", "unbounded")) and not status.startswith("infeasibleOrUnbounded"):
        return "bound" if status.startswith("optimal") and lp_engine and integers > 0 else "solved"
    if "violationRows" in r and "objective" in r:
        return "point"
    return "nothing"


SOLU = os.path.join(CORPUS, "miplib2017-v37.solu")


def solu():
    """{instance: (kind, value or None)} from miplib2017-v37.solu (`=opt= name value`, `=inf= name`, ...)."""
    ref = {}
    if os.path.exists(SOLU):
        with open(SOLU, encoding="utf-8") as f:
            for line in f:
                fields = line.split()
                if len(fields) >= 2:
                    ref[fields[1]] = (fields[0].strip("="), float(fields[2]) if len(fields) > 2 else None)
    return ref


def verdict(r, kind, ref, sense, integers, lp_engine):
    """(cell text, category) of one run against the reference, by the rules of the sweep's
    tables.py (.corpora/miplib2017/sweep/tables.py):
      ✓  `optimal` within 1e-4 relative or 1e-6 absolute of a proven optimum; `infeasible` or
         `unbounded` where the file says so; for an LP engine on an integer model, a relaxation
         value that does not cut off the optimum (marked "bound").
      ✗  a contradiction: a wrong optimum, an incumbent better than the proven optimum, a wrong
         infeasible or unbounded claim, a relaxation that cuts off the optimum, or a returned
         point that violates the model (bounds or rows above 1e-5, integrality above 1e-5)
         under a claim.
      ⏱  stopped by the limit with a point no better than the optimum.
      —  no answer (no point, `noSolution`, unsupported model, error, killed).
      ≈ / ↑  `optimal` against a best-known value: equal, or better (a claim to check); ?  no
         reference.
    Categories: ok, wrong, stopped, noanswer, claim, unchecked, missing."""
    if r is None:
        return "", "missing"
    secs = f" {r['wall']:.1f}s" if "wall" in r else ""
    if "error" in r:
        err = r["error"]
        short = "killed" if err.startswith(("runner ended with code", "killed")) else (
            "unsupported" if "unsupported" in err else "error")
        return f"— {short}{secs}", "noanswer"
    status, obj = r["status"], r.get("objective")

    def tol(v):
        return 1e-4 * max(1.0, abs(v)) + 1e-6

    def better(a, b):
        return a < b - tol(b) if sense == "min" else a > b + tol(b)

    has_point = "violationRows" in r
    bad_point = has_point and status.startswith(("optimal", "feasible")) and (
        not (0 <= r["violationBounds"] <= 1e-5) or not (0 <= r["violationRows"] <= 1e-5)
        or (not lp_engine and not (0 <= r.get("integrality", 0) <= 1e-5)))
    val = num(obj) if obj is not None else ""
    if bad_point:
        return f"{val} ✗ point{secs}", "wrong"
    relaxation = lp_engine and integers > 0
    if status.startswith("infeasible") and not status.startswith("infeasibleOrUnbounded"):
        ok = kind == "inf"
        return f"infeasible {'✓' if ok else '✗'}{secs}", "ok" if ok else ("wrong" if kind != "unkn" else "unchecked")
    if status.startswith(("unbounded", "infeasibleOrUnbounded")):
        ok = kind == "unbd" or (status.startswith("infeasibleOrUnbounded") and kind in ("inf", "unbd"))
        if relaxation and kind == "unbd":
            ok = True
        return f"{status.split('(')[0]} {'✓' if ok else '✗'}{secs}", "ok" if ok else (
            "wrong" if kind != "unkn" else "unchecked")
    if obj is None:
        bound = f" bound {num(r['bound'])}" if "bound" in r else ""
        return f"— {status.split('(')[0]}{bound}{secs}", "noanswer"
    if kind == "unkn" or ref is None:
        return f"{val} ?{secs}", "unchecked"
    if relaxation and kind == "inf":
        return f"{val} (relaxation){secs}", "unchecked"
    if kind in ("inf", "unbd") and not relaxation:
        return f"{val} ✗{secs}", "wrong"
    if relaxation:
        if not status.startswith("optimal"):
            return f"{val} ⏱{secs}", "stopped"
        cuts_off = obj > ref + tol(ref) if sense == "min" else obj < ref - tol(ref)
        if cuts_off and kind == "opt":
            return f"{val} ✗ bound{secs}", "wrong"
        return f"{val} ✓ bound{secs}", "ok"
    if status.startswith("optimal"):
        if kind == "opt":
            ok = abs(obj - ref) <= tol(ref)
            return f"{val} {'✓' if ok else '✗'}{secs}", "ok" if ok else "wrong"
        if better(obj, ref):
            return f"{val} ↑{secs}", "claim"
        if abs(obj - ref) <= tol(ref):
            return f"{val} ≈{secs}", "ok"
        return f"{val} ✗{secs}", "wrong"
    if kind == "opt" and better(obj, ref):
        return f"{val} ✗{secs}", "wrong"
    return f"{val} ⏱{secs}", "stopped"


def rate_of(r, key):
    """The rate `key` of record `r` as text; an interior-point iteration rate is marked `ipm`
    (its iterations are not simplex iterations)."""
    if not r:
        return ""
    text = rate(r.get(key))
    return f"{text} ipm" if text and key == "iterationsPerSecond" and r.get("rateKind") == "ipm" else text


def rate(v):
    """A rate of the record (iterations or nodes per second) as text; blank when the record has none."""
    return "" if not isinstance(v, (int, float)) else (f"{v:.0f}" if v >= 10 else f"{v:.1f}")


def sources(r):
    """`incumbentsBySource` as `lp 2, diving 1`; blank when the record has none or it is empty."""
    by = r.get("incumbentsBySource") if r else None
    return ", ".join(f"{k} {v}" for k, v in sorted(by.items())) if isinstance(by, dict) else ""


def rss_mb(r):
    v = r.get("peakRSSBytes") if r else None
    return "" if not isinstance(v, (int, float)) else f"{v / 1048576:.0f}"


BUCKETS = ["solved", "bound", "point", "nothing", "wrong"]


def summary(path, label):
    """The markdown summary of one run file: a row per instance, then the class counts."""
    meta, runs, order = load_records(path)
    shorts = []
    for runs_of in runs.values():
        for strategy in runs_of:
            sh = LONG_TO_SHORT.get(strategy, strategy)
            if sh not in shorts:
                shorts.append(sh)
    shorts.sort(key=lambda s: list(SHORT).index(s) if s in SHORT else 99)
    longs = [SHORT.get(s, s) for s in shorts]
    ref = solu()
    out = [f"## Panel run `{label}`", "",
           "| Instance | Class | Rows×cols | Reference | " + " | ".join(shorts) + " |",
           "|---" * (4 + len(shorts)) + "|"]
    counts = {}
    for name, cls in order:
        m = meta.get(name, {})
        size = f"{m['rows']}×{m['columns']}" if "rows" in m else ""
        kind, value = ref.get(name, ("unkn", None))
        integers = m.get("integers", 1)
        cells = []
        for lg in longs:
            r = runs.get(name, {}).get(lg)
            text, vcat = verdict(r, kind, value, m.get("sense", "min"), integers, lg in LP_ENGINES)
            cells.append(text)
            counts.setdefault(cls, {}).setdefault(lg, dict.fromkeys(BUCKETS, 0))[
                bucket(r, vcat, lg in LP_ENGINES, integers)] += 1
        out.append(f"| `{name}` | {cls} | {size} | {kind} {num(value) if value is not None else ''} | " + " | ".join(cells) + " |")
    out += ["", "| Instance | Strategy | iterations/s | nodes/s | incumbents by source | peak RSS MB |",
            "|---|---|---|---|---|---|"]
    for name, cls in order:
        for lg, sh in zip(longs, shorts):
            r = runs.get(name, {}).get(lg)
            if r is not None and "error" not in r:
                out.append(f"| `{name}` | {sh} | {rate_of(r, 'iterationsPerSecond')} | "
                           f"{rate_of(r, 'nodesPerSecond')} | {sources(r)} | {rss_mb(r)} |")
    out += ["", "| Class | " + " | ".join(shorts) + " |", "|---" * (1 + len(shorts)) + "|"]
    for cls, by in counts.items():
        out.append(f"| {cls} | " + " | ".join(
            f"solved {by[lg]['solved']}, bound {by[lg]['bound']}, point {by[lg]['point']}, "
            f"nothing {by[lg]['nothing']}, ✗ {by[lg]['wrong']}" for lg in longs) + " |")
    return "\n".join(out)


def live_runner_pids():
    """Pids of runners of this package's build alive now (none of them is ours at start)."""
    out = subprocess.run(["pgrep", "-f", "^" + re.escape(RUNNER) + " "], capture_output=True, text=True).stdout
    return [int(x) for x in out.split() if x.isdigit()]


def remove_stale_parents():
    """Remove the temp parents this script creates (`panel-<pid>-<8 characters of mkdtemp>`) of
    runs whose script no longer exists. With the run lock held, a directory whose pid is alive
    belongs to something else: it is left."""
    base = tempfile.gettempdir()
    for entry in os.listdir(base):
        m = re.fullmatch(r"panel-(\d{1,9})-[a-z0-9_]{8}", entry)
        path = os.path.join(base, entry)
        if not m or not os.path.isdir(path) or os.stat(path).st_uid != os.getuid():
            continue
        try:
            os.kill(int(m.group(1)), 0)
            continue  # alive (or not ours to signal): leave it
        except ProcessLookupError:
            pass
        except (PermissionError, OverflowError, ValueError):
            continue
        shutil.rmtree(path, ignore_errors=True)
        safe_print(f"removed the temp directory {path} of a run that no longer exists", file=sys.stderr)


def take_lock():
    """The run lock: flock on panel/.lock, held until the process ends (a child does not inherit
    it). Returns the open file, or None after printing who holds it."""
    os.makedirs(PANEL_DIR, exist_ok=True)
    f = open(os.path.join(PANEL_DIR, ".lock"), "a+")
    try:
        fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        f.seek(0)
        holder = f.read().strip()
        holder = holder if holder.isdigit() and len(holder) <= 9 else "unknown"
        safe_print(f"run {holder} is already running (lock {f.name}); one run at a time", file=sys.stderr)
        f.close()
        return None
    f.seek(0)
    f.truncate()
    f.write(str(os.getpid()))
    f.flush()
    return f


def run(args, jobs):
    global TMP_PARENT
    # The handlers come first: a signal during the steps below is noted and checked between them
    # (a signal ignored at start, `nohup` or a background job, stays ignored). There is no
    # escalation on a second signal: the join at the end is bounded (a worker waits at most 5 s in
    # `drain.join` after its runner is killed, and an extraction ends at its next MiB).
    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        if signal.getsignal(sig) is not signal.SIG_IGN:
            signal.signal(sig, note_signal)
    if not os.path.exists(RUNNER):
        sys.exit("no runner: swift build -c release --package-path Scripts/miplib")
    lock = take_lock()  # kept open to the end of the process
    if lock is None:
        return 2
    if stopping():
        return 143
    try:
        pids = live_runner_pids()
    except OSError as e:
        safe_print(f"refusing to start: cannot look for left-over runners (pgrep: {e.strerror or e})", file=sys.stderr)
        return 2
    if pids:
        ids = " ".join(map(str, pids))
        safe_print(f"refusing to start: Runner process(es) {ids} of {RUNNER} are alive and no run of this "
                   f"script holds the lock: a runner left by a run that was killed, or one started by hand. "
                   f"Check with `ps -o pid,etime,command -p {','.join(map(str, pids))}`, then `kill {ids}`.",
                   file=sys.stderr)
        return 2
    if stopping():
        return 143
    remove_stale_parents()
    if stopping():
        return 143
    final_path = os.path.join(PANEL_DIR, args.label + ".jsonl")
    out_path = final_path + ".partial"
    parent = tempfile.mkdtemp(prefix=f"panel-{os.getpid()}-")
    TMP_PARENT = parent
    with open(out_path, "w", encoding="utf-8"):  # a stale partial file of the label is replaced
        pass
    pool = concurrent.futures.ThreadPoolExecutor(args.parallel)
    failure = None
    aborted = False  # a worker gave up because the run was stopping
    pending = set()
    try:
        pending = {pool.submit(run_instance, n, c, s, args, out_path, parent) for n, c, s in jobs}
        while pending and not stopping() and failure is None:
            done, pending = concurrent.futures.wait(pending, timeout=0.2)
            for f in done:
                if f.cancelled():
                    aborted = True
                elif f.exception() is not None:
                    if isinstance(f.exception(), Aborted):
                        aborted = True
                    else:
                        failure = failure or f.exception()
    except BaseException as e:  # a bug in the main thread
        failure = e
    # Decided once, here: a run is complete when every instance ended by itself, whatever
    # signal arrives from now on.
    complete = not pending and failure is None and not aborted
    if not complete:
        if not stopping():
            request_stop(-1)  # tell the workers
        for f in pending:
            f.cancel()
    # Each action below is independent of the others failing.
    for action in (lambda: pool.shutdown(wait=False, cancel_futures=True), kill_all_live,
                   lambda: pool.shutdown(wait=True), kill_all_live,
                   lambda: shutil.rmtree(parent, ignore_errors=True)):
        try:
            action()
        except BaseException:
            pass
    shown = out_path
    if complete:
        try:
            os.replace(out_path, final_path)
            shown = final_path
        except OSError as e:
            safe_print(f"could not rename {out_path}: {e}", file=sys.stderr)
    try:
        if os.path.exists(shown):
            safe_print(summary(shown, args.label))
    except BaseException as e:
        safe_print(f"summary failed: {type(e).__name__}", file=sys.stderr)
    if not complete:
        safe_print(f"run stopped ({signal.Signals(stopping()).name if stopping() > 0 else repr(failure)}); "
                   f"the records written so far are in {shown}", file=sys.stderr)
        if stopping() > 0:
            return 143
        if isinstance(failure, Exception):
            raise failure
        return 1
    if stopping() > 0:
        safe_print(f"a signal arrived after the run had finished: {final_path} is complete", file=sys.stderr)
    return 0


def finish(code):
    """Flush both streams while we can still say so; a failed flush detaches them (`detach_std`),
    so that the flush at interpreter exit cannot fail and change the exit code."""
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.flush()
        except (OSError, ValueError):
            detach_std()
    sys.exit(code)


if __name__ == "__main__":
    finish(main())
