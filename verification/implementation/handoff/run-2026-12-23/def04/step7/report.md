# Review of DEF-04.7 (reviewer: claude-opus-5-6)

Load average 295 to 1020 during the runs. Everything marked RAN was run in `G/pkg` (the real runner) or by the
tests in `G/findings` (a copy of the scripts, tiny models, a stand-in runner). Output: `G/review.log`:
15 finding tests, 15 red; 9 confirmations, 9 green. With `-I`, `python3 -m unittest <file>` finds no
file: run `python3 -I <file> -v` or `python3 -I -m unittest discover -s <folder> -p <name> -v`.

## Findings

### Critical
1. **A point the checker cannot read, or that is gone, is a ✓.** `verdict.py:80-91`. `check` gives `{"error": …}` for every
   exit 2, also when it is the *point's* file that is unreadable, and `point_reasons` then takes the runner's old measures.
   RAN, real `gt2` under `bbdual` (label d4q1), `--recheck`: first value 0 -> `nan`: `21166 ✓`, checker
   `{"error": "… line 3: 'nan' is not a number", "exit": 2}`; file removed: `21166 ✓`, `No such file or directory`.
   A point refused before (✗ point) becomes ✓ when its file is then lost: the recheck drops the earlier refusal.
   A record with `solutionError` (the runner could not write the point) has a point, no `checker` and the same ✓ (read).
   Reach: hand edits and lost or cut files, seen through `--recheck`. In a live run the runner writes the file whole,
   and a NaN point is caught by its own measures (-1), so no live false ✓ of this kind was seen.
   The text at `verdict.py:23-26` names only an unreadable model and a time-out.
   Tests: `test_a_point_edited_to_a_value_that_is_no_number_is_not_a_tick`,
   `test_a_point_file_cut_in_the_middle_of_a_line_is_not_a_tick`,
   `test_a_refused_point_whose_file_is_then_lost_does_not_become_a_tick`.
   Smallest repair: `check` says which file failed (or `checked` tests the point first); a failure on the point's side is
   a reason (`point not read`), and only a model that is not read, or a time-out, falls back.
2. **The record's objective is never compared with the point's.** `verdict.py:106,115-148`. The ✓ is given to
   `record["objective"]`; the checker compares its exact objective only with the `.sol` header, and with nothing when
   the header is missing. RAN, real `gt2`: the row's own edit (first value 0 -> 1) is a feasible point worth 24761 and
   is refused for `objective` alone. With the header set to 24761, or taken out: `21166 ✓`, while
   the record's `checker` says `"objective": 24761`.
   Reach: as 1; in a live run header and record have one source.
   Tests: `test_a_point_worth_another_objective_than_the_records_is_not_a_tick`,
   `test_a_point_without_its_objective_line_is_judged_against_the_records_objective`.
   Smallest repair: in `point_reasons`, add `objective` when `|checker.objective - record.objective| > 1e-6 max(1, |record.objective|)`.

### High
3. **An answer with a point on a model proved infeasible is `?`, not ✗.** `verdict.py:132` stands before 134-137:
   the `.solu` file gives no value on an `=inf=` line, so `ref is None` returns "unchecked" first and the rule for `inf`
   and `unbd` is never reached. RAN by the test. 45 instances of the `.solu` file are `=inf=`, one of them in
   `panel-full.txt` (`neos-3135526-osun`). Inherited: the same order is in kit 6 and in the sweep's `tables.py`; this step
   moves it into the one module every script uses, under a text that promises ✗ for a contradiction.
   Test: `test_a_point_claimed_on_a_model_the_reference_proves_infeasible_is_a_contradiction`.
   Smallest repair: test `kind in ("inf", "unbd")` before `ref is None`.

### Medium
4. **A ✓ the checker did not give looks like one it gave.** RAN: a model with an INDICATORS section: cell `4 ✓` in
   both cases. §13.4: the verdicts "come from the checker, not from `CompiledLP.maxViolation`". On open choice (3): the
   fallback is reasonable for a model the checker does not read, the silence is not. None of the 34 models of
   `panel-full.txt` is refused by the checker (RAN, `--dump`), so today this is about other models and time-outs.
   Test: `test_the_summary_says_which_tick_the_checker_did_not_give`. Repair: a mark in the cell (`✓ unchecked point`).
5. **The sweep never has a checker's answer.** `sweep.py:109` reads `opts.points`, which nothing sets, and the runner is not
   given `--solution-dir`: the line does nothing in every real run. RAN: 8 of 8 records with a point have no `checker`.
   Said openly as open choice (1), but §13.4 ("the panel's and the sweep's verdicts come from the checker") is not met.
   Test: `test_every_record_of_the_sweep_that_returned_a_point_has_the_checkers_answer`. Repair: a `--points` option (or
   always `sweep2/points`), passed on, with the stand-in of `test_watchdog.py` taught the option. Before that, the checker's
   memory on the largest models needs a limit: it is not watched.
6. **A stopped run waits for the checker.** `run-panel.py:451`, `verdict.py:55`: the checker's process is not in `LIVE`, so
   `kill_all_live` does not reach it and `pool.shutdown(wait=True)` waits up to `CHECK_TIMEOUT` = 900 s. RAN: a checker of 12 s, SIGTERM
   1 s into it: the script ended 11.1 s later. False now: "kills the live runners …" with "the join at the end is
   bounded (a worker waits at most 5 s …)" (`run-panel.py:718`). In the quick panel the wait is seconds.
   Test: `test_a_stopped_run_does_not_wait_for_the_checker`. Repair: register the process in `LIVE` (own session).
7. **`--recheck` takes no lock and can write old records over a new run's.** `run-panel.py:514-547`. RAN: a run of the same
   label that ended (exit 0) during a recheck lost its records: `['old', 'old'] != ['new']`; the points on disk are the
   new ones. Test: `test_a_recheck_does_not_put_old_records_over_those_of_a_run_that_ended_meanwhile`. Repair: `take_lock()`.
8. **Absolute paths of the machine are in the records.** `append` scrubs only the top-level `error` and `stderr`
   (`run-panel.py:393-397`), `recheck` scrubs nothing; `checker.error` holds the full path. `scrub` promises "No absolute path of
   this machine in a record". RAN. Test: `test_no_absolute_path_of_this_machine_is_in_a_record`.

### Low
9. `--recheck` ends with a traceback, and stores nothing, when one instance cannot be extracted; the others keep their old
   verdicts. RAN. `test_a_recheck_goes_on_after_an_instance_that_cannot_be_extracted`.
10. `--recheck --dry-run` rewrites the records ("start nothing"); `--only` is ignored too (read). RAN.
    `test_a_dry_run_of_the_recheck_changes_no_record`.
11. A recheck stopped by SIGTERM leaves `.recheck-…/` with the extracted model in `panel/`, and nothing removes it later
    (`remove_stale_parents` looks in the temp folder). RAN. `test_a_stopped_recheck_leaves_no_model_behind`.
12. `point_reasons` does not look at `accepted`: `{"accepted": false, "reasons": []}` is a ✓. Today's checker never prints
    it. RAN. `test_an_answer_that_does_not_accept_the_point_is_not_a_tick_without_a_reason_either`.

## The row, clause by clause
| Clause | Judgement |
|---|---|
| `verdict.py`: `verdict(record, reference, checker)` | met |
| the rules of BEN-01.6 | met: 400,000 random records without a checker's answer give the same text and category as kit 6 (RAN, `scratch/differential.py`); finding 3 is inherited |
| feasibility taken from the checker's JSON | met where there is an answer; not met where there is none (1, 4) |
| `run-panel.py` runs the checker on every `.sol`, stores its JSON | met |
| `compare.py` reads it | met differently: the file is unchanged, it calls `rp.verdict`, which passes the stored `checker` (RAN: an edited point is "✗ in B", exit 1) |
| every record that returned a point has `checker` | met: 8 of 8 (RAN, quick in two runs of 3 instances, limit 10 s, not the row's 15 s); not for a record with `solutionError` (read) |
| `gt2` and `22433` under `bbdual` are ✓ | met, RAN: `21166 ✓`, `21477 ✓` |
| a value of `gt2`'s `.sol` moved by 1 gives ✗ | met through `--recheck` (new option), RAN; every one of the 376 moves by +1 or -1 of its 188 values is refused by the checker while the header stays; see 1 and 2 for edits that are not |
| `sweep.py` takes its verdicts through `verdict.py` (note) | not met in effect (5) |
| `test_watchdog.py`, `runner-findings-selftest.sh` as before | met, RAN: 18 OK; exit 1, STANDS. `selftest-check.sh`: 12 of 12 |

## Sound
- 72 runs of the real runner on nine MIPLIB 3 models (5 s, eight strategies): 66 points (6 runs unsupported), no healthy point refused; the largest
  row excess 1e-11, every relaxation "✓ bound", every `optimal` ✓, the stopped ones ⏱ (`scratch/small.txt`). `--tolerance-scale` 0.1 and 10 on `gt2`, `22433`: all ✓.
- A crash, a hang, `[1]`, `{}` or half a JSON line from the checker is an `error`, never an answer. An empty point, a point without a
  column, of another model, with one name more, with a wrong header or fractional is ✗.
- A recheck changes only the records whose answer changed, keeps a cut-off line, and replaces the file by a rename.
- Cost of the checker's reader on the two largest models of the full panel by `.gz` size and the fourth (`app1-2`, `academictimetablesmall`, `allcolor10`): 0.6 to 1.3 s of
  processor time, 36 to 63 MB (5 to 11 s by the clock under this load).

## Mutants (17, `scratch/mutants.py`)
My confirmations kill 17 of 17. The author's test (`authors/scratch/t7.sh`, its checks on `gt2` and `22433` with the real runner)
kills 8; these 9 survive it: integrality counted for an LP engine; integrality never counted; the fallback tolerance 1e-1; a
`feasible` answer's point not judged; the sense ignored; the objective tolerance 1e-3; any JSON object taken as an answer; the
checker's time-out not caught; the sweep's line taken back. The kit holds no test of this step: t7.sh is a scratch file.

## Not checked
The quick panel in one run at the row's own limits; the checker on models larger than 24 MB of text; the 900 s time-out itself;
SIGINT and SIGHUP; a live point with infinite values; the store (step 8); the reader's own lines (steps 1 to 5).
