# Review of DEF-04.6 (reviewer: claude-opus-5-6)

Runner source read in the kit; the binary exercised, not built. Findings: 0 critical, 0 high, 4 medium, 6 low.
Tests: `findings/test_review_def04_step6_findings.py` (10 tests, all red), `..._confirmations.py` (15, all green),
output in `review.log` (3.4 s and 8.1 s). Command: `python3 -I <file>`. The brief's
`python3 -I -m unittest <file>` cannot import any file (-I takes the folder off the path: ModuleNotFoundError, RAN).

## The row against the code
| Clause | Judgement |
|---|---|
| `--solution-dir` writes each returned point as `<instance>.<strategy>.sol` | met (RAN, all 8 strategies; `<strategy>` is the short name, open choice 2: fine, the row's own `gt2.bbdual.sol` needs it) |
| 17 significant digits | met (RAN: equal to the record's objective to the bit on an optimum 1.7/3) |
| `--reference <file>` fills `context.referenceSolution` | met by reading; seen from outside only as `referenceObjective`: no audit reads the field yet |
| `ZTRONLP_AUDIT` fills `context.audit` | met by reading; seen from outside only as the record's `audit` |
| records gain `defenses` | met for answers; not for records with `error` (finding M4) |
| `gt2 --strategy bbdual` leaves the file, checker exit 0 with 21166 | met (RAN with `--limit 10`, the brief's cap, not 15): `"accepted": true, "objective": 21166`, exit 0 |
| §13.4: `.corpora/miplib2017/<run>/` | met differently: `panel/<label>.points/` (open choice 1: sound, it cannot collide with `solutions` or `panel`) |
Not in the row: `run-panel.py` has no `--reference` at this step (step 8 adds `--reference store`).

## Medium (all RAN)
M1 `test_medium_a_reference_that_is_not_feasible_is_refused_or_its_violation_recorded`. main.swift 335-347.
`SolveContext.referenceSolution` is documented as "a feasible point of the problem as given"; only the names are checked.
(5, 4) with 2x + y <= 7: exit 0, `referenceObjective` 33 on a model whose maximum is 22, no word. No audit uses it today; once
they do, a valid cut or presolve step would be reported as wrong. Step 8's store passes only points the checker accepted when stored.
Repair: put `lp.maxViolation(at:)` and the integrality in the read record, or exit 2 beyond the checker's own tolerance
(1e-6 * max(1, |bound|)), not a tighter one, so that no healthy reference is refused.

M2 `test_medium_a_reference_whose_objective_overflows_ends_with_exit_2_and_a_line`. main.swift 346.
Values 1e308 pass `isFinite`, the objective is infinite, JSONSerialization raises: "Invalid number value (infinite) in JSON
write", exit 134. Exotic. Repair: `guard objective.isFinite`, else the exit-2 line.

M3 `test_medium_the_new_records_of_a_label_never_stand_beside_the_points_of_the_earlier_run`. run-panel.py 813-824.
The records are renamed first, then the old folder is removed with `ignore_errors=True`, then the new one renamed. If the old folder
cannot be emptied (tested: write-protected), the new `a.jsonl` (objective 22) names a file of the earlier run (21); one line on
stderr, exit 0. By reading, a SIGKILL between the two renames leaves the same state. Step 7's `--recheck` would then judge the
new record by the old point. Repair: move the old folder aside, rename the new points, then the records, then delete the old folder.
Tried in a scratch copy: this test goes green.

M4 `test_medium_every_strategy_record_carries_defenses_and_the_audit_that_was_asked`. main.swift 18-20 and 201, and
run-panel.py 38 and 46 say every strategy record carries them. The two `error` records (a throw,
e.g. CP-SAT on a continuous model; an unknown strategy) carry neither (main.swift 359 and the `catch` at the end of the loop). Repair: add both fields there, or correct the three sentences.

## Low (all RAN)
L1 `test_low_no_absolute_path_of_this_machine_is_in_a_record_whose_point_could_not_be_written`: `append` (run-panel.py 382-386) scrubs `error` and
   `stderr` only; the new `solutionError` holds the full path. Repair: scrub it too (tried in the scratch copy: green).
L2 `test_low_an_option_given_twice_is_refused_and_not_run_as_strategies` (main.swift 186-195): the second `--reference` and its file become two
   "unknown strategy" records, exit 0. Repair: exit 2 if the name is still in `arguments`.
L3 `test_low_an_option_without_its_value_does_not_take_the_next_option_for_it`: `--solution-dir --reference r.sol` writes into
   a folder named `--reference`, and the reference is lost. Repair: refuse a value that starts with `--`.
L4 `test_low_a_point_the_checker_accepts_is_read_as_a_reference` (main.swift 273): `1D0` is accepted by the checker (and by the package's MPS
   reader), refused by `readPoint`. The runner never writes it.
L5 `test_low_the_point_of_a_model_with_a_latin1_name_is_accepted`: a file that is not UTF-8 is read by the package as Latin-1, the
   name is written in UTF-8, the checker keeps the raw byte: a false rejection ("unknown name", "missing column"). The repair is in
   the checker's reader (step 1): the same fallback. Graded low because no such file was found (scan below).
L6 `test_low_the_point_of_a_model_with_a_column_named_by_a_number_sign_is_accepted`: the line `# 3` is a comment to both readers.
   Repair: have the runner report `solutionError` for such a name.
Scan: the 948 smallest of the collection's 1065 files (11.35 GB unpacked) have no non-ASCII byte and no column or row named `#`.

## Sound
- 60 random small models (max and min, constants, ranges, negative and free bounds, mixed integers) x 8 strategies: 171 `optimal`
  points, none rejected by the checker (integrality of LP engines on integer models set aside).
- 16 real instances x 4 strategies at 2 s: every point under `optimal` or `feasible` accepted, integrality of the LP engines set
  aside; each file, passed back as `--reference`, gives the record's objective to the last digit printed.
- An `infeasible` answer of an LP engine can carry a point, and it is written (61 of 61 violate the model): a reader of the folder
  must look at the status, as the verdict rules do.
- A point goes to its file before its record is printed; `wall` is taken before the write. Writing 400,000 columns costs about
  0.8 s of CPU; the change in peak RSS was inside the noise of two runs.
- An interrupted run keeps the earlier points with their records; a rerun leaves no old point; bad audit names and references
  that do not name each column once exit 2 with a line; in the panel that is an error record with the text.
- `kindName` against the thirteen kinds of the specification: read, equal; no event could be produced from the runner.

## Mutants (`scratch/mut.py`, `scratch/mutants.log`)
The kit has no standing test of this step: the author's `t6.sh` lies in the scratch folder. `test_watchdog.py` was run on P1, P4 and
P5 and stays green on all three. By my confirmations all 13 are killed: P1 option not passed, P2 stale partial kept, P3 folder not
renamed, P4 earlier points removed at the start, P5 earlier points not removed; and, simulated by a wrapper around the binary (the
runner was not rebuilt), R1 6 digits, R2 15 digits, R3 no `defenses`, R4 `--reference` dropped, R5 audit not read, R6 header
objective negated, R7 values of columns swapped, R8 failed write not said. By reading, R2 would pass `t6.sh` (gt2's values are whole).
A mutant that records `audit` or `referenceObjective` but does not set the context survives everything: no test can see it from
outside until an audit exists.

## Not checked
The runner's build; the row's command at `--limit 15`; the effect of the audits and of the reference inside the library (not
built yet); a record with a non-empty `defenses`; a `nan` in a returned point (none could be produced); a kill during the write; a
full disk; the 117 largest files of the collection for odd names.
