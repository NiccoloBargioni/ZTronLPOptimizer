#!/usr/bin/env python3
"""A memory watchdog for runner processes (SPECIFICATION-v0.2 §11.2, BEN-03).

    stop = watch(proc, limit_bytes, on_kill)
    ...                  # read the process's output, wait for it
    stop()               # after this returns, `on_kill` is not called any more

`watch` starts a daemon thread that reads the resident size of `proc` (a `subprocess.Popen`)
with `ps -o rss= -p <pid>`, at once and then every 2 s. `ps` prints kilobytes; the thread
works in bytes. When a reading is above `limit_bytes` the thread calls `proc.kill()`, then
`on_kill(rss)` with that reading in bytes, and ends. It also ends by itself once the process
has ended (`proc.poll()` is not None) or `ps` no longer lists it. A reading that fails (`ps`
cannot start, times out or prints no number) is skipped and the thread reads again 2 s later:
the process keeps whatever other limit its driver gives it (a time limit).

`stop()` ends the thread and waits for it, so that whatever `on_kill` records is complete when
`stop()` returns. `on_kill` runs on the watchdog's thread: it must not wait for the thread that
calls `stop()` (append to a list, set a flag). Calling `stop()` from inside `on_kill`, or twice,
is harmless.

The size watched is the resident size of that one process, not of its children: the runner
starts none. The drivers (sweep.py, run-panel.py) watch each runner at `limit_for(budget)`,
its memory budget + 2 GB, and run at most `cap_parallel(parallel, budget)` runners at a time:
so many that their limits together are at most 75% of the machine's memory
(`sysctl -n hw.memsize`).
"""
import subprocess
import threading

INTERVAL = 2.0  # seconds between two readings
PS_TIMEOUT = 10.0  # seconds a single `ps` may take before the reading counts as failed
MB = 1024 * 1024
HEADROOM_BYTES = 2 * 1024 * MB  # a runner is killed above its memory budget + 2 GB (§11.2)


MEMORY_SHARE = 0.75  # the runners' limits together stay within this share of the memory


def limit_for(budget_mb):
    """The watchdog's limit in bytes for a runner told to keep to `budget_mb` megabytes."""
    return budget_mb * MB + HEADROOM_BYTES


def memsize():
    """The machine's physical memory in bytes, by `sysctl -n hw.memsize`. Raises OSError,
    subprocess.SubprocessError or ValueError when it cannot be read."""
    out = subprocess.run(["sysctl", "-n", "hw.memsize"], capture_output=True, text=True, check=True,
                         timeout=PS_TIMEOUT).stdout
    return int(out.strip())


def cap_parallel(parallel, budget_mb, memory=None):
    """(runners at a time, most that fit): `parallel` lowered so that this many runners, each
    watched at `limit_for(budget_mb)`, need at most 75% of `memory` (default: `memsize()`)
    together. A first value of 0 means not even one runner fits: the driver refuses to start."""
    memory = memsize() if memory is None else memory
    fits = int(MEMORY_SHARE * memory) // limit_for(budget_mb)
    return max(0, min(parallel, fits)), fits


def cap_line(parallel, asked, fits, budget_mb, memory):
    """The line a driver prints about its cap."""
    return (f"{parallel} runner(s) at a time (asked {asked}; at most {fits} fit: each watched at "
            f"budget {budget_mb} MB + 2 GB, together at most {MEMORY_SHARE:.0%} of "
            f"{memory / (1024 * MB):.0f} GB)")


def rss_bytes(pid):
    """The resident size of process `pid` in bytes, by `ps -o rss= -p <pid>` (kilobytes), or None
    when `ps` cannot be run, times out, or prints no number (no such process)."""
    try:
        out = subprocess.run(["ps", "-o", "rss=", "-p", str(pid)], capture_output=True, text=True,
                             timeout=PS_TIMEOUT).stdout
    except (OSError, subprocess.SubprocessError):
        return None
    fields = out.split()
    if len(fields) != 1 or not fields[0].isdigit():
        return None
    return int(fields[0]) * 1024


def watch(proc, limit_bytes, on_kill):
    """Watch `proc` on a thread of its own; above `limit_bytes` of resident size kill it and call
    `on_kill(rss)`. Returns `stop`, a function that ends the thread and waits for it."""
    stopped = threading.Event()

    def loop():
        while not stopped.is_set():
            if proc.poll() is not None:
                return
            rss = rss_bytes(proc.pid)
            if rss is None and proc.poll() is not None:
                return
            if rss is not None and rss > limit_bytes and not stopped.is_set():
                proc.kill()
                on_kill(rss)
                return
            stopped.wait(INTERVAL)

    thread = threading.Thread(target=loop, name=f"watchdog-{proc.pid}", daemon=True)
    thread.start()

    def stop():
        stopped.set()
        if threading.current_thread() is not thread:
            thread.join()

    return stop
