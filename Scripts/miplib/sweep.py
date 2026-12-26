#!/usr/bin/env python3
"""MIPLIB 2017 collection sweep with the repository's runner (SPECIFICATION-v0.2 §11.2, BEN-03).

    python3 -I Scripts/miplib/sweep.py [--parallel P] [--threads T] [--limit S] [--budget MB] [--only NAME ...]
    python3 -I Scripts/miplib/sweep.py --dry-run [same options]

The driver of the first sweep (.corpora/miplib2017/sweep/drive.py) for one tree: the runner is
Scripts/miplib/.build/release/Runner, built from the working tree with
`swift build -c release --package-path Scripts/miplib`. Every instance of
collection-v1.test, every strategy of STRATEGIES. Resumable: records go to
.corpora/miplib2017/sweep2/results.jsonl, and an instance with a `job` line there is skipped
(rerun the same command to continue). Instances run smallest first. One runner process per
instance reads the file once and runs the strategies in turn, each with the time limit; the
process is killed after `read budget + strategies × (limit + grace)`, and the strategies it did
not report are recorded as killed. Instances above BIG_BYTES uncompressed (estimated as four
times the .gz) run alone, after the others. `--dry-run` prints the jobs left in that order, each
with its process timeout, the large ones marked `alone`, and starts nothing (no runner, no
directory).

Every runner is watched (watchdog.py): when its resident size goes above the budget + 2 GB it
is killed, each strategy it had not reported gets an `error` record with `"killed": "memory"`
and the size read (`killedRSSBytes`), and so does the instance's `job` line. The first sweep
ended in a kernel panic with runners at 37 to 66 GB on a 24 GB machine, each told to keep to
4 GB. So `--parallel` is capped (watchdog.cap_parallel): the runners' limits together stay within
75% of `sysctl -n hw.memsize`; the capped value is printed, also by `--dry-run`, and a budget
of which not even one runner fits is refused (exit 2).
"""
import argparse, gzip, importlib.util, json, os, shutil, subprocess, sys, tempfile, threading, time, zipfile
from concurrent.futures import ThreadPoolExecutor

sys.dont_write_bytecode = True  # the tree stays free of __pycache__
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CORPUS = os.path.join(ROOT, ".corpora", "miplib2017")
ZIP = os.path.join(CORPUS, "collection.zip")
TEST = os.path.join(CORPUS, "collection-v1.test")
OUT = os.path.join(CORPUS, "sweep2")
RESULTS = os.path.join(OUT, "results.jsonl")
RUNNER = os.path.join(HERE, ".build", "release", "Runner")
STRATEGIES = [
    "Simplex(.primal)", "Simplex(.dual)", "InteriorPoint()", "BranchAndBound()",
    "BranchAndBound(engine: Simplex(.dual))", "CPSAT()", "CPSAT(lpPropagator: false)", "Automatic()",
]
READ_BUDGET = 900
GRACE = 30
BIG_BYTES = 400 * 1024 * 1024
MB = 1024 * 1024
lock = threading.Lock()


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, file))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


watchdog = load("watchdog", "watchdog.py")
verdict = load("verdict", "verdict.py")  # the verdict rules and the checker's answer (DEF-04.7)


def done_jobs():
    """The instances that have a `job` line in the results."""
    done = set()
    if os.path.exists(RESULTS):
        with open(RESULTS, encoding="utf-8") as f:
            for line in f:
                try:
                    r = json.loads(line)
                except ValueError:
                    continue
                if isinstance(r, dict) and r.get("phase") == "job":
                    done.add(r["instance"])
    return done


def append(record):
    with lock:
        with open(RESULTS, "a", encoding="utf-8") as f:
            f.write(json.dumps(record, sort_keys=True) + "\n")


def process_timeout(limit):
    return READ_BUDGET + len(STRATEGIES) * (limit + GRACE)


def run(name, mps, opts):
    """One runner on one instance, every strategy, under the time limit and the watchdog."""
    cmd = [RUNNER, mps, name, str(opts.threads), str(opts.limit), str(opts.budget)] + STRATEGIES
    timeout = process_timeout(opts.limit)
    limit_bytes = watchdog.limit_for(opts.budget)
    start = time.time()
    seen = set()
    kills = []  # the reading of the watchdog, when it killed the runner
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    stop_watch = watchdog.watch(proc, limit_bytes, kills.append)
    timer = threading.Timer(timeout, proc.kill)
    timer.start()
    # stderr is drained on its own thread so a chatty runner cannot block on a full pipe.
    err_chunks = []
    drain = threading.Thread(target=lambda: err_chunks.append(proc.stderr.read()), daemon=True)
    drain.start()
    try:
        for line in proc.stdout:
            try:
                r = json.loads(line)
            except ValueError:
                continue
            append(verdict.checked(r, mps, getattr(opts, "points", None)))  # with the checker's answer on its point
            if "strategy" in r:
                seen.add(r["strategy"])
        proc.wait()
    finally:
        timer.cancel()
        if proc.poll() is None:  # only after an exception above: the runner is not left behind
            proc.kill()
            proc.wait()
        stop_watch()  # after this, `kills` is final
    drain.join(5)
    proc.stdout.close()
    if not drain.is_alive():  # a grandchild could still hold stderr open: then it is left to the drain
        proc.stderr.close()
    err = "".join(err_chunks)[-2000:]
    memory = {}
    if kills:
        memory = {"killed": "memory", "killedRSSBytes": kills[0]}
    if proc.returncode != 0:
        if kills:
            why = (f"killed by the memory watchdog at {kills[0] / MB:.0f} MB "
                   f"(limit {limit_bytes / MB:.0f} MB: budget {opts.budget} MB + 2 GB)")
        else:
            why = (f"runner ended with code {proc.returncode}"
                   + (" (killed at the process timeout)" if time.time() - start >= timeout - 1 else ""))
        for s in STRATEGIES:
            if s not in seen:
                append({"instance": name, "strategy": s, "error": why, "stderr": err[-500:], **memory})
    append({"instance": name, "phase": "job", "returncode": proc.returncode,
            "wall": time.time() - start, **memory})


def job(name, member, opts):
    with zipfile.ZipFile(ZIP) as z, tempfile.TemporaryDirectory(dir=opts.tmp) as tmp:
        mps = os.path.join(tmp, name + ".mps")
        with z.open(member) as src, gzip.open(src) as unzipped, open(mps, "wb") as out:
            shutil.copyfileobj(unzipped, out, 1 << 20)
        run(name, mps, opts)
    with lock:
        print(f"{time.strftime('%H:%M:%S')} {name} done", flush=True)


def plan(opts):
    """(small, big, members): the jobs left, smallest first, split as drive.py splits them."""
    with open(TEST, encoding="utf-8") as f:
        names = [l.split()[0].replace(".mps.gz", "") for l in f if l.strip()]
    with zipfile.ZipFile(ZIP) as z:
        members = {os.path.basename(i.filename).replace(".mps.gz", ""): i
                   for i in z.infolist() if i.filename.endswith(".mps.gz")}
    missing = [n for n in names if n not in members]
    if missing:
        print("not in the zip:", missing)
    if opts.only:
        unknown = [n for n in opts.only if n not in names or n not in members]
        if unknown:
            print(f"not instances of the collection: {', '.join(unknown)}", file=sys.stderr)
            sys.exit(2)
    names = [n for n in names if n in members and (not opts.only or n in opts.only)]
    names.sort(key=lambda n: members[n].file_size)
    done = done_jobs()
    todo = [n for n in names if n not in done]
    # Uncompressed size is unknown until read; a gz ratio of ~4 is typical for MPS.
    small = [n for n in todo if members[n].file_size * 4 < BIG_BYTES]
    big = [n for n in todo if members[n].file_size * 4 >= BIG_BYTES]
    print(f"{len(names)} instances, {len(todo)} with work left ({len(big)} large, run alone)", flush=True)
    return small, big, members


def dry_run(small, big, members, opts):
    """The jobs in the order a run takes them, each with its process timeout; starts nothing."""
    timeout = process_timeout(opts.limit)
    print(f"{opts.parallel} at a time, {opts.threads} threads, limit {opts.limit:g} s, budget {opts.budget} MB; "
          f"process timeout {timeout:g} s each (read {READ_BUDGET} s + {len(STRATEGIES)} x "
          f"(limit + {GRACE} s)); alone: above {BIG_BYTES // MB} MB uncompressed, estimated as 4 x the .gz")
    for i, n in enumerate(small + big, 1):
        print(f"{i:5d}  {n:<40} {members[n].file_size / MB:9.1f} MB gz  timeout {timeout:g} s"
              + ("  alone" if n in big else ""))


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--parallel", type=int, default=4)
    p.add_argument("--threads", type=int, default=2)
    p.add_argument("--limit", type=float, default=60)
    p.add_argument("--budget", type=int, default=4096)
    p.add_argument("--only", nargs="*")
    p.add_argument("--tmp", default=os.path.join(OUT, "tmp"))
    p.add_argument("--dry-run", action="store_true", help="print the jobs in order and start nothing")
    opts = p.parse_args(argv)
    asked = max(1, opts.parallel)
    try:
        memory = watchdog.memsize()
    except (OSError, subprocess.SubprocessError, ValueError) as e:
        print(f"refusing to start: cannot read the machine's memory (sysctl -n hw.memsize: {e})", file=sys.stderr)
        return 2
    opts.parallel, fits = watchdog.cap_parallel(asked, opts.budget, memory)
    print(watchdog.cap_line(opts.parallel, asked, fits, opts.budget, memory), flush=True)
    if opts.parallel < 1:
        print(f"refusing to start: one runner at budget {opts.budget} MB + 2 GB needs more than "
              f"{watchdog.MEMORY_SHARE:.0%} of this machine's memory", file=sys.stderr)
        return 2
    if opts.dry_run:
        dry_run(*plan(opts), opts)
        return 0
    if not os.path.exists(RUNNER):
        sys.exit("no runner: swift build -c release --package-path Scripts/miplib")
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(opts.tmp, exist_ok=True)
    small, big, members = plan(opts)
    with ThreadPoolExecutor(opts.parallel) as pool:
        for f in [pool.submit(job, n, members[n].filename, opts) for n in small]:
            f.result()
    for n in big:
        job(n, members[n].filename, opts)
    return 0


if __name__ == "__main__":
    sys.exit(main())
