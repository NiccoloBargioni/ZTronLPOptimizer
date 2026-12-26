#!/usr/bin/env python3
"""Tests of watchdog.py (SPECIFICATION-v0.2 BEN-03). Run as

    python3 -I Scripts/miplib/test_watchdog.py

Exit code 0 when every test passes, 1 otherwise. The stand-ins are short Python programs run
with this interpreter (`-I -c`, or a script in a temp directory standing in for the runner);
each test kills what it started. About 25 s in all.
"""
import argparse
import contextlib
import gzip
import importlib.util
import io
import json
import os
import shutil
import resource
import subprocess
import sys
import tempfile
import threading
import time
import unittest
import zipfile

sys.dont_write_bytecode = True  # the tree stays free of __pycache__
HERE = os.path.dirname(os.path.abspath(__file__))
MB = 1024 * 1024
GB = 1024 * MB


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, file))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


watchdog = load("watchdog", "watchdog.py")

# Grows by 50 MB steps (random bytes, which the system cannot compress away) to 300 MB, one step
# every 0.5 s, then holds it for 30 s and ends by itself.
GROWING = """
import random, time
blocks = []
for _ in range(6):
    blocks.append(random.randbytes(50 * 1024 * 1024))
    time.sleep(0.5)
time.sleep(30)
"""
# Holds 20 MB for 3 s (two readings of the watchdog) and ends by itself.
SMALL = """
import random, time
block = random.randbytes(20 * 1024 * 1024)
time.sleep(3)
"""
SLEEPING = "import time; time.sleep(30)"


def start(code):
    return subprocess.Popen([sys.executable, "-I", "-c", code])


def watchdog_threads(pid):
    return [t for t in threading.enumerate() if t.name == f"watchdog-{pid}" and t.is_alive()]


class WatchdogTests(unittest.TestCase):
    def setUp(self):
        self.procs = []

    def tearDown(self):
        for proc in self.procs:
            if proc.poll() is None:
                proc.kill()
            proc.wait()

    def spawn(self, code):
        proc = start(code)
        self.procs.append(proc)
        return proc

    def test_a_process_growing_past_the_limit_is_killed_within_10_s(self):
        kills = []
        began = time.monotonic()
        proc = self.spawn(GROWING)
        stop = watchdog.watch(proc, 150 * MB, kills.append)
        try:
            code = proc.wait(timeout=12)
        except subprocess.TimeoutExpired:
            code = None
        elapsed = time.monotonic() - began
        stop()
        self.assertEqual(code, -9, "the stand-in was not killed (SIGKILL)")
        self.assertLess(elapsed, 10.0)
        self.assertEqual(len(kills), 1, "on_kill is called once")
        self.assertGreater(kills[0], 150 * MB, "on_kill gets the reading above the limit, in bytes")
        self.assertLess(kills[0], 400 * MB)

    def test_a_process_below_the_limit_runs_to_its_end(self):
        kills = []
        proc = self.spawn(SMALL)
        stop = watchdog.watch(proc, 150 * MB, kills.append)
        code = proc.wait(timeout=20)
        stop()
        self.assertEqual(code, 0)
        self.assertEqual(kills, [])

    def test_a_reading_is_in_bytes(self):
        # ps prints kilobytes; ru_maxrss is in bytes on macOS. The current size is at most the
        # peak and, in this small steady process, more than a quarter of it; a reading left in
        # kilobytes would be about 1/1024 of the peak.
        peak = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
        rss = watchdog.rss_bytes(os.getpid())
        self.assertIsNotNone(rss)
        self.assertGreater(rss, peak / 4)
        self.assertLessEqual(rss, peak + MB)

    def test_a_process_that_is_gone_reads_none(self):
        proc = subprocess.Popen([sys.executable, "-I", "-c", "pass"])
        proc.wait()
        self.assertIsNone(watchdog.rss_bytes(proc.pid))

    def test_stop_ends_the_thread_and_leaves_the_process_alone(self):
        kills = []
        proc = self.spawn(SLEEPING)
        stop = watchdog.watch(proc, 1 << 40, kills.append)
        time.sleep(0.3)
        self.assertEqual(len(watchdog_threads(proc.pid)), 1)
        began = time.monotonic()
        stop()
        self.assertLess(time.monotonic() - began, 1.0, "stop does not wait out the 2 s interval")
        self.assertEqual(watchdog_threads(proc.pid), [])
        self.assertIsNone(proc.poll(), "stopping the watchdog does not kill the process")
        stop()  # a second call is harmless
        self.assertEqual(kills, [])

    def test_the_thread_ends_by_itself_with_the_process(self):
        proc = self.spawn("pass")
        watchdog.watch(proc, 1 << 40, lambda rss: None)
        proc.wait()
        deadline = time.monotonic() + watchdog.INTERVAL + 1.0
        while watchdog_threads(proc.pid) and time.monotonic() < deadline:
            time.sleep(0.05)
        self.assertEqual(watchdog_threads(proc.pid), [])

    def test_stop_called_from_on_kill_is_harmless(self):
        holder = {}

        def on_kill(rss):
            holder["stop"]()
            holder["rss"] = rss

        proc = self.spawn(GROWING)
        holder["stop"] = watchdog.watch(proc, 100 * MB, on_kill)
        self.assertEqual(proc.wait(timeout=12), -9)
        holder["stop"]()
        self.assertGreater(holder.get("rss", 0), 100 * MB)


# A stand-in for the runner (argv: mps, instance, threads, limit, budget, strategies...): it
# reports the first strategy (not in mode "grow-silent"), then either grows as GROWING does
# (modes "grow", "grow-silent") or reports the others and ends (mode "end").
STANDIN_RUNNER = """
import json, random, sys, time
instance, strategies = sys.argv[2], sys.argv[6:]
def report(s):
    print(json.dumps({"instance": instance, "strategy": s, "status": "optimal", "objective": 1.0}), flush=True)
if MODE != "grow-silent":
    report(strategies[0])
if MODE.startswith("grow"):
    blocks = []
    for _ in range(6):
        blocks.append(random.randbytes(50 * 1024 * 1024))
        time.sleep(0.5)
    time.sleep(30)
else:
    for s in strategies[1:]:
        report(s)
"""


class DriverTests(unittest.TestCase):
    """The drivers record what the watchdog did (BEN-03.2, BEN-03.4)."""

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="test-watchdog-")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def standin(self, mode):
        path = os.path.join(self.tmp, f"Runner-{mode}")
        with open(path, "w", encoding="utf-8") as f:
            f.write(f"#!{sys.executable} -I\nMODE = {mode!r}\n" + STANDIN_RUNNER)
        os.chmod(path, 0o755)
        return path

    def fake_collection(self):
        """A zip of three members a, b, c (.gz of 1,000, 3,000 and 2,000 bytes) and its list file,
        in the order b, c, a. With BIG_BYTES at 10,000 only b is large."""
        collection = os.path.join(self.tmp, "collection.zip")
        with zipfile.ZipFile(collection, "w", zipfile.ZIP_STORED) as z:
            for name, size in (("a", 1000), ("b", 3000), ("c", 2000)):
                z.writestr(f"collection/{name}.mps.gz", gzip.compress(os.urandom(size), compresslevel=0)[:size])
        listing = os.path.join(self.tmp, "list.test")
        with open(listing, "w", encoding="utf-8") as f:
            f.write("b.mps.gz\nc.mps.gz\na.mps.gz\n")
        return collection, listing

    def sweep_with(self, mode):
        """sweep.py with the stand-in runner, its results in the temp directory and the watchdog's
        headroom at 0, so that `--budget 150` puts the limit at 150 MB."""
        sweep = load(f"sweep_{mode}", "sweep.py")
        sweep.RUNNER = self.standin(mode)
        sweep.RESULTS = os.path.join(self.tmp, "results.jsonl")
        sweep.watchdog.HEADROOM_BYTES = 0
        return sweep

    def records(self):
        with open(os.path.join(self.tmp, "results.jsonl"), encoding="utf-8") as f:
            return [json.loads(line) for line in f]

    def test_sweep_records_a_memory_kill_for_what_was_not_reported(self):
        sweep = self.sweep_with("grow")
        began = time.monotonic()
        sweep.run("x", os.path.join(self.tmp, "x.mps"), argparse.Namespace(threads=2, limit=5.0, budget=150))
        self.assertLess(time.monotonic() - began, 12.0)
        recs = self.records()
        by = {r["strategy"]: r for r in recs if "strategy" in r}
        self.assertEqual(set(by), set(sweep.STRATEGIES))
        first = by[sweep.STRATEGIES[0]]
        self.assertEqual(first["status"], "optimal")
        self.assertNotIn("killed", first, "a strategy the runner reported is not marked killed")
        for s in sweep.STRATEGIES[1:]:
            r = by[s]
            self.assertEqual(r.get("killed"), "memory", s)
            self.assertGreater(r["killedRSSBytes"], 150 * MB)
            self.assertTrue(r["error"].startswith("killed by the memory watchdog at "), r["error"])
        jobs = [r for r in recs if r.get("phase") == "job"]
        self.assertEqual(len(jobs), 1)
        self.assertEqual(jobs[0]["returncode"], -9)
        self.assertEqual(jobs[0].get("killed"), "memory")
        self.assertGreater(jobs[0]["killedRSSBytes"], 150 * MB)

    def test_sweep_records_no_kill_for_a_runner_that_ends(self):
        sweep = self.sweep_with("end")
        sweep.run("x", os.path.join(self.tmp, "x.mps"), argparse.Namespace(threads=2, limit=5.0, budget=150))
        recs = self.records()
        self.assertEqual(sorted(r["strategy"] for r in recs if "strategy" in r), sorted(sweep.STRATEGIES))
        self.assertFalse(any("killed" in r or "error" in r for r in recs), recs)
        jobs = [r for r in recs if r.get("phase") == "job"]
        self.assertEqual([j["returncode"] for j in jobs], [0])

    def test_sweep_dry_run_lists_the_jobs_smallest_first_and_the_large_ones_last_and_alone(self):
        # A collection of three members; with BIG_BYTES at 10,000 only b (3,000 bytes of .gz,
        # estimated at 12,000 uncompressed) is large. A runner that would leave a mark if started.
        sweep = load("sweep_dry", "sweep.py")
        collection, listing = self.fake_collection()
        mark = os.path.join(self.tmp, "runner-started")
        runner = os.path.join(self.tmp, "Runner")
        with open(runner, "w", encoding="utf-8") as f:
            f.write(f"#!/bin/sh\ntouch {mark}\n")
        os.chmod(runner, 0o755)
        sweep.ZIP, sweep.TEST, sweep.RUNNER, sweep.BIG_BYTES = collection, listing, runner, 10000
        sweep.OUT = os.path.join(self.tmp, "sweep2")
        sweep.RESULTS = os.path.join(sweep.OUT, "results.jsonl")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = sweep.main(["--dry-run", "--limit", "5"])
        self.assertEqual(code, 0)
        jobs = [line.split() for line in out.getvalue().splitlines() if line.startswith(" ")]
        self.assertEqual([j[1] for j in jobs], ["a", "c", "b"])
        self.assertEqual([j[-1] == "alone" for j in jobs], [False, False, True])
        timeout = sweep.READ_BUDGET + len(sweep.STRATEGIES) * (5 + sweep.GRACE)
        self.assertTrue(all(f"timeout {timeout:g} s" in line for line in out.getvalue().splitlines()
                            if line.startswith(" ")), out.getvalue())
        time.sleep(0.2)
        self.assertFalse(os.path.exists(mark), "the dry run started the runner")
        self.assertFalse(os.path.exists(sweep.OUT), "the dry run made a directory")

    def dry_sweep(self, *argv):
        """sweep.py --dry-run on the fake collection of a 24 GB machine: (exit code, stdout, stderr)."""
        sweep = load("sweep_cap", "sweep.py")
        sweep.ZIP, sweep.TEST = self.fake_collection()
        sweep.OUT = os.path.join(self.tmp, "sweep2")
        sweep.RESULTS = os.path.join(sweep.OUT, "results.jsonl")
        sweep.watchdog.memsize = lambda: 24 * GB
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = sweep.main(["--dry-run", *argv])
        return code, out.getvalue(), err.getvalue()

    def test_sweep_caps_parallel_8_to_3_on_a_24_GB_machine(self):
        code, out, _ = self.dry_sweep("--parallel", "8", "--budget", "4096")
        self.assertEqual(code, 0)
        self.assertIn("3 runner(s) at a time (asked 8; at most 3 fit", out)
        self.assertIn("\n3 at a time,", out)

    def test_sweep_refuses_a_budget_of_which_not_one_runner_fits(self):
        code, out, err = self.dry_sweep("--budget", "20000")
        self.assertEqual(code, 2)
        self.assertIn("refusing to start", err)
        self.assertNotIn("timeout", out, "no job is listed")

    def test_the_cap(self):
        self.assertEqual(watchdog.cap_parallel(8, 4096, 24 * GB), (3, 3))
        self.assertEqual(watchdog.cap_parallel(2, 4096, 24 * GB), (2, 3), "the panel's 2 stay 2")
        self.assertEqual(watchdog.cap_parallel(4, 16384, 24 * GB), (1, 1), "16 GB + 2 GB is 75% of 24 GB")
        self.assertEqual(watchdog.cap_parallel(1, 16385, 24 * GB), (0, 0))
        self.assertEqual(watchdog.cap_parallel(8, 4096, 8 * GB), (1, 1))

    def test_memsize_reads_the_machine(self):
        memory = watchdog.memsize()
        self.assertGreaterEqual(memory, GB)
        self.assertEqual(memory % MB, 0)

    def panel_with(self, mode):
        """run-panel.py with the stand-in runner, its budget at 150 MB and the watchdog's headroom
        at 0 (a limit of 150 MB), on a collection with one instance x."""
        panel = load(f"run_panel_{mode}", "run-panel.py")
        panel.RUNNER = self.standin(mode)
        panel.BUDGET_MB = 150
        panel.watchdog.HEADROOM_BYTES = 0
        collection = os.path.join(self.tmp, "panel.zip")
        with zipfile.ZipFile(collection, "w") as z:
            z.writestr("collection/x.mps.gz", gzip.compress(b"NAME X\nENDATA\n"))
        args = argparse.Namespace(label="wd-test", tolerance_scale=None, collection=collection)
        return panel, args

    def test_panel_records_a_memory_kill(self):
        panel, args = self.panel_with("grow-silent")
        out_path = os.path.join(self.tmp, "wd-test.jsonl")
        began = time.monotonic()
        panel.run_instance("x", "guard", [("dual", "Simplex(.dual)", 10.0)], args, out_path, self.tmp)
        self.assertLess(time.monotonic() - began, 12.0, "killed by the watchdog, not at limit + 60 s")
        with open(out_path, encoding="utf-8") as f:
            recs = [json.loads(line) for line in f]
        strategy = [r for r in recs if r.get("strategy") == "Simplex(.dual)"]
        presolve = [r for r in recs if r.get("phase") == "presolve"]
        self.assertEqual(len(strategy), 1)
        self.assertEqual(len(presolve), 1)
        for r in strategy + presolve:
            self.assertEqual(r.get("killed"), "memory", r)
            self.assertGreater(r["killedRSSBytes"], 150 * MB)
            self.assertTrue(r["error"].startswith("killed by the memory watchdog at "), r["error"])
        text, category = panel.verdict(strategy[0], "opt", 1.0, "min", 1, True)
        self.assertEqual(category, "noanswer")
        self.assertTrue(text.startswith("— killed"), text)

    def test_panel_records_no_kill_for_a_runner_that_ends(self):
        panel, args = self.panel_with("end")
        out_path = os.path.join(self.tmp, "wd-test.jsonl")
        panel.run_instance("x", "guard", [("dual", "Simplex(.dual)", 10.0)], args, out_path, self.tmp)
        with open(out_path, encoding="utf-8") as f:
            recs = [json.loads(line) for line in f]
        self.assertEqual([r.get("status") for r in recs if "strategy" in r], ["optimal"])
        self.assertFalse(any("killed" in r for r in recs), recs)

    def test_panel_caps_its_parallel_by_memory(self):
        # On an 8 GB machine one runner at 4096 MB + 2 GB fits in 75%: the panel's 2 become 1.
        panel = load("run_panel_cap", "run-panel.py")
        panel.watchdog.memsize = lambda: 8 * GB
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = panel.main(["quick", "--dry-run"])
        self.assertEqual(code, 0)
        self.assertIn("1 runner(s) at a time (asked 2; at most 1 fit", err.getvalue())
        self.assertIn(", 1 at a time", out.getvalue())

    def test_the_limit_is_the_budget_and_2_GB(self):
        self.assertEqual(watchdog.limit_for(4096), 6 * 1024 * MB)


if __name__ == "__main__":
    result = unittest.main(exit=False, verbosity=2).result
    sys.exit(0 if result.wasSuccessful() else 1)
