# Closing review of group BEN-03 (BEN-03.4, the whole group)

Reviewer: Sonnet 5.5 · medium, as row BEN-03.4 names; read-only, on frozen copies of
`refs/steps/BEN-03.4` (`after/`), of `run-panel.py` before BEN-03.1 and of the first sweep's
`drive.py` (`before/`), with the step records of `handoff/redgreen-ben03/`. Started 2026-12-09
15:28 local. Usage: 135,814 tokens, 17 tool calls, 9.2 minutes (I had quoted 150–250k and 8–15
minutes). The sub-agent cannot write files: this report is its final message, saved here by the
orchestrating session, unchanged except for this header. Its mutant runner and results
(`mutate.py`, `mutants.out`) and its model of the thread pool (`pool_model.py`) are beside it; its
copies of the scripts were left out (they are those of `refs/steps/BEN-03.4`).

One claim of section G was answered after the review: gt2's records of the row's command for
BEN-03.2 are now saved as `handoff/redgreen-ben03/ben03.2-gt2-records.jsonl` (copied from
`.corpora/miplib2017/sweep2/results.jsonl`, the run's own output; 8 strategy records, the read
record and the `job` line). The `pgrep Runner` of BEN-03.3 printed nothing in the session's
terminal, but that output was not saved.

---

# BEN-03 closing review

All from the frozen copies, run with `python3 -I`. Suite: 18 tests pass in 14 s, after copying `panel-quick.txt` next to the scripts. I ran 18 mutants in `reviewer/` (`mutate.py`, `mutants.out`) and a pool model (`pool_model.py`).

## Findings

1. **Medium, `sweep.py:217-221`. Ctrl-C or one failing job does not stop the sweep, and it marks in-flight instances done.**
   - `with ThreadPoolExecutor` shuts down with wait=True and does not cancel queued jobs. Every remaining small job still starts after a KeyboardInterrupt or an exception from `f.result()`. My model (`pool_model.py`, Python 3.10.12) shows jobs 2–5 starting after the interrupt reached main.
   - The terminal's SIGINT also reaches the runners, which are not in their own session. Each in-flight runner ends with code -2. `run()` then writes error records and a `job` line, and the resume skips those instances for good.
   - Scenario: Ctrl-C at hour 3 loses up to 3 instances permanently, while the rest of the sweep carries on in the background.
   - The big jobs after the pool never run when the pool raised. `drive.py` behaved the same way, but the group presents the driver as one that cannot take the machine down.
   - Nothing tests it.

2. **Medium (design), `watchdog.py:94-97`. The watchdog fails open and silently.**
   - If `ps` cannot be run, times out, or prints no number, every reading is skipped. The sweep then runs unwatched, and the printed cap line implies protection.
   - Nothing probes `ps` at start or reports a streak of failed readings.
   - Mutant M18 (`rss is None or rss > limit`, which kills on any failed reading) survives all 18 tests. M04 (no timeout on `ps`) and M05 (accept several fields) also survive.

3. **Medium (design), `sweep.py:197-204`. The cap is per process, and the sweep ignores the panel and other sweeps.**
   - A second `sweep.py`, or `sweep.py` alongside `run-panel.py`, gives 3+2 or 3+3 runners at 6 GB each, which is 30–36 GB on a 24 GB machine. That is the original failure.
   - `run-panel.py` refuses while a `Runner` of this build is alive (`live_runner_pids`), but `sweep.py` has no lock and no such check. Two sweeps also share `results.jsonl` and double-run the same instances.

4. **Medium (design), `sweep.py:140-145`. No free-disk check, and no cleanup after a hard kill.**
   - "Big" means the .gz is estimated at 4× its size. MPS commonly compresses better than that. The 1.03 GB `neos-4535459-waipa` could extract to far more than the 4 GB estimate, on a disk with about 10 GB free. A full disk also starves swap.
   - A driver killed with SIGKILL or SIGTERM leaves its `sweep2/tmp/*` directories, up to several GB. The sweep has no stale-directory sweep at start. `run-panel.py` has one.

5. **Low–medium, `sweep.py` (no handlers). A killed driver leaves unwatched runners.**
   - The watchdog thread dies with the driver, but the runners live on. They end at their next stdout write (SIGPIPE) or at their time limit. Their memory is unwatched in that window.
   - Nothing kills them or warns about them.

6. **Low, `sweep.py:99-101, 122`. The stderr drain is unbounded.**
   - `proc.stderr.read()` accumulates everything in the driver's own memory before cutting to 2,000 characters. A runner with chatty stderr over 1,620 s could grow the driver. `drive.py` would have blocked on the full pipe instead.
   - `run-panel.py` has the same pattern with a 20,000-character cut after the read.

7. **Low, `sweep.py:103-110`. A non-dict JSON line breaks the job.**
   - `json.loads` of a line like `5` gives an int. `"strategy" in r` then raises TypeError and `append(5)` has already written it. The job aborts with no `job` line, so it reruns and duplicates records. This is inherited from `drive.py`.

8. **Low, `sweep.py:193`. `--only` with no names runs the whole collection.**
   - `nargs="*"` yields `[]`, which is falsy. An empty `$LIST` starts all 1,064 jobs.
   - An unknown name does exit 2 (`plan`, lines 160-164), but untested (M12 survives).

9. **Low, `watchdog.py:66-80, 98-108` with `sweep.py:124`. A late `on_kill` can mislabel a run.**
   - The thread can pass its `ps` reading above the limit while the runner exits by itself, before it is reaped. `kill()` then succeeds on the zombie, or does nothing, but `on_kill` still runs. A normal rc 0 or a crash with rc 1 gets `"killed": "memory"` on its job line (rc 0), or a false "killed by the memory watchdog" error record (rc nonzero).
   - The window is microseconds. `Popen.kill` is guarded after a reap, so no other process can be killed.
   - The `not stopped.is_set()` guard is ineffective: `stop()` can come between the check and the kill. The documented promise ("after `stop()` returns `on_kill` is not called") still holds, because `stop()` joins. M03, which removes the guard, survives.

10. **Low, `watchdog.py:32-47`. Bad budgets are not handled.**
    - `cap_parallel(4, -2048)` raises ZeroDivisionError. `--budget 0` or `-1` gives a cap of 4 with fits=9, not a refusal. `--budget -4096` prints "at most -9 fit" and refuses.
    - `--parallel 0` or a negative value becomes 1 silently, and the line says "asked 1" (`sweep.py:197`, `run-panel.py:247`). That is a false sentence.

11. **Low, `run-panel.py` (`run_one` finally block). The "bounded join" comment is stale.**
    - The comment at the head of `run()` says the join is bounded by a worker waiting at most 5 s in `drain.join`. `stop_watch()` now joins a thread that may be inside `ps` for up to 10 s (`PS_TIMEOUT`). The shutdown path is longer than documented.
    - Likewise `stop()` can block the sweep worker for up to 10 s.

12. **Low (wording).**
    - `run-panel.py` docstring lines 29-33: one overlong line in the middle of a paragraph. It also says the "error records" carry the kill. A kill after the strategy and presolve records were written leaves no record at all in either driver. A kill after the strategy record but before the presolve gets an error record on the presolve only.
    - `test_watchdog.py:8`: "About 25 s in all" is false. The runs took 14 s.
    - `watchdog.py` docstring: "the runner starts none" (no children) cannot be checked from `Runner-main.swift` alone. It is unverified.

13. **Test gaps (mutants run in `reviewer/`; all of these survive, exit 0).**
    - M01: `>=` for `>`.
    - M03: no `stopped` check before the kill.
    - M04: no timeout on `ps`.
    - M05: `len(fields) < 1`.
    - M06: no `return` after `on_kill`.
    - M07: non-daemon thread.
    - M08: the pool uses `asked` instead of the capped `opts.parallel`. No test runs `sweep.main` without `--dry-run`, so the cap is never shown to size the pool.
    - M09: resume ignored (`todo = list(names)`). No test seeds a `job` line.
    - M10: process timer `* 1000`. The process timeout kill and its "(killed at the process timeout)" text are never exercised. The test for the dry-run timeout uses the same formula as the code (a tautology for `GRACE` and `READ_BUDGET`).
    - M11: `stop_watch()` removed from the sweep. The test still passes, but there is a real race, because `kills` can be read before `on_kill` runs.
    - M12: unknown `--only` continues.
    - M13: `or memory` removed from the panel presolve `why`. This is untested because only the silent-grow stand-in is used. No test has the runner report a strategy and then get killed in its presolve.
    - M14: `stop_watch()` removed from the panel, same race as M11.
    - M15: no kill after an exception while reading.
    - M16: the first reading only after 2 s. "At once" is untested.
    - M18: see finding 2.
    - Not run: INTERVAL 5.0 would very likely survive, because only 8.0 (M02) is caught. M02 was caught by the 10 s bound.
    - Caught as intended: M02 and M17 (`stop()` without `join`).
    - No test covers a failing `memsize`, `--parallel 0`, or negative budgets.

14. **Flakiness (not demonstrated).**
    - `test_stop_ends_the_thread...` asserts stop in under 1 s, 0.3 s after the thread starts. If the first `ps` is slow (load average 38 was recorded), `stop()` joins it and could exceed 1 s.
    - `test_the_thread_ends_by_itself` allows INTERVAL+1.0 s after exit. A slow `ps` fork under load can exceed that.
    - The 10 s and 12 s bounds have about 3× margin.
    - `test_a_reading_is_in_bytes` compares `ps` against `ru_maxrss` with a 1 MB slack. That is slightly fragile.

## Verdicts
- **A:** Mostly sound.
  - Reads at once, then every 2 s plus the `ps` time.
  - Race-free against `proc.poll()` and `proc.wait()` from other threads (the `Popen` waitpid lock; no deadlock).
  - Pid reuse cannot hit another process: an unreaped child cannot lose its pid, and `Popen.kill` is a no-op after a reap.
  - `stop()` from inside `on_kill` is safe.
  - Findings 9 and 11 and the guard that does nothing (M03). `ps` failing is silent (finding 2).
- **B:** The design fits incremental growth but not bulk allocation.
  - Limit 6,144 MB. Cap 3, so 18 GB of limits against 24 GB of memory, which leaves about 3 GB for the OS and the driver.
  - Readings are 2–2.5 s apart. To exhaust RAM plus swap (about 3 GB free plus at most 10 GB of swap on the 10 GB disk) between two readings, a runner must add about 13 GB in 2.5 s, which is 5 GB/s or more.
  - A single bulk `Array(repeating:)` zero-fill by 2 threads could do that. Incremental growth (LU fill, tree nodes) cannot. Page faults under swap run well below 5 GB/s.
  - The first sweep's 37–66 GB would have been caught at the first or second reading.
  - Design limits:
    - Resident size only, so compressed or swapped pages of the runner are invisible and its reading can drop under pressure.
    - Driver memory, disk extraction, and children are not covered.
    - The 10 s hang window of `ps` leaves it blind exactly under memory pressure.
    - SIGKILL of a very large process takes time to free its memory.
- **C:** Mostly faithful to `drive.py`, with the "tree" dimension and the HEAD runner dropped on purpose.
  - The stderr drain is new and fixes a pipe deadlock.
  - Records on a memory kill and on a timeout are as claimed: strategies not reported get `killed: memory` or the timeout text, and the `job` line carries `killed`.
  - Findings 1, 6, 7 and 8. `--dry-run` starts nothing and makes no directory (tested). An unknown `--only` gives exit 2.
- **D:** The arithmetic is correct. 0.75 × 25,769,803,776 = 19,327,352,832 and the limit is 6,442,450,944, so exactly 3. Refusal at 16,385 MB on 24 GB is tested.
  - The cap is applied before every start path in both drivers: `sweep.py` main and `run-panel.py` main. `run-panel.py`'s own limit of 2 stays below it.
  - Edge budgets: finding 10. The "asked" text is false for `--parallel 0` or a negative value.
  - Cross-driver: finding 3.
- **E:** The watchdog starts after the `LIVE` registration and the stop check. `stop_watch()` sits after `kill_group` and `proc.wait()`, so `kills` is final. The 6-tuple is consistent in the single call site. Kill records are correct on both the strategy and presolve paths. `verdict` shows "— killed" with category `noanswer` (tested). `bucket` and `compare.py` count it as "nothing" or "error" and cannot tell a memory kill from a crash. The stale comment on the bounded join (finding 11).
- **F:** See findings 13 and 14.
- **G:** Not shown by any record:
  - BEN-03.2: the `gt2` records and the `job` line in `sweep2/results.jsonl`. The record `ben03.2-gt2-run.txt` shows only the "done" line and the timing, and the test uses a stand-in.
  - BEN-03.3: "`pgrep Runner` prints nothing afterwards". No pgrep record exists. The test covers it only through a marker file.
  - Shown: BEN-03.1 (both stand-in tests), the "alone" tail of the dry run, the cap of 3 on 24 GB, 41 s for the quick panel, and the suite passing.
- **H:** Findings 3, 4 and 5, 6, 7. The driver killed with SIGKILL leaves runners and temp directories. Two sweeps at once exceed the cap. Disk 10 GB free against a 1 GB .gz is not checked. Orphan runners end at SIGPIPE or their limit.

## Confirmed
- The suite is green. All 18 tests passed in 14.0 s on a machine at load average 4–13, matching the records.
- The cap printed is 3 for `--parallel 8 --budget 4096` on 24 GB (cap_line output and the recorded dry run).
- `cap_parallel` boundaries (16,384 gives (1,1) and 16,385 gives (0,0)) are checked in the suite and by my own call.
- `Popen.kill` and `poll` from another thread are safe in 3.10 (source reasoning).
- The dry-run order is smallest first, with the last 14 marked "alone" (recorded).
- `stop()` waiting for `on_kill` to finish is shown by the code and by M17 being caught.
- `compare.py` loads `run-panel.py` without error.
