# Review of DEF-04.8 (the solution store): claude-opus-5-6

Read: the difference of kits 7 and 8 (one file, `Scripts/miplib/run-panel.py`, 69 new or changed lines), `verdict.py`,
`check_solution.py`, the runner's `--reference` code, the author's section, both logs. All line numbers: `run-panel.py` after step 8.
All findings RAN: `python3 -I G/findings/test_review_def04_step8_findings.py` -> 7 tests, 7 red (8 failures: F4 has two cases), 5 s.
Confirmations: `python3 -I G/findings/test_review_def04_step8_confirmations.py` -> 14 tests, OK, 13 s. Both outputs: `G/review.log`.
The brief's form `python3 -I -m unittest <file>` cannot load any file (`-I` takes the current folder off the path): run the file itself.
The tests build a package folder of their own (scripts copied, a small collection, an empty store). F1, F2 and F4 use the built Runner;
F3, F5, F6 and F7 use a stub runner that returns a given point.

## Findings

### Critical by the brief's wording ("a stored reference that is wrong and then judges later runs")
What it does today: the log, the read record and the strategies' records carry a wrong `referenceObjective`. Nothing judges by it yet:
no source of the package reads `SolveContext.referenceSolution` (grep: only its declaration, `Strategy.swift:194`). The readers come with
DEF-05 (presolve audits) and DEF-16.8 (`compare.py`); DEF-16.7 ignores a reference that `admits` refuses, the other two rows do not say so.

- **F1** `test_aSpoiledStoredPointIsNotPassedOnAsTheReference`, lines 482-488. The stored file is checked when a new point is offered
  (line 166), never when it is used. A stored point that breaks a row (objective 0, optimum 4) is passed on:
  `gt2 bbdual reference objective 0 (solutions/gt2.sol)`; the runner reads names and numbers only.
- **F2** `test_aRunOnAnotherCollectionDoesNotSetTheReferenceOfThisOne`, lines 144-149 with `--collection` (line 319). The same without any
  edit by hand: the store is one folder for every collection, so a run with `--collection other.zip` stores the optimum 0 of another model
  named gt2, and `--reference store` on the standard collection then has 0 where the optimum is 4.
  Smallest repair for F1, F2 and F4: run `verdicts.check(mps, stored)` before the runner starts, pass the file on only when `accepted`
  is true, else one line on stderr and no reference. A run with another `--collection` should also not write to the store.

### High
- **F4** `test_aStoredFileThatCannotBeReadDoesNotCostTheInstanceItsRuns` (two cases), lines 482-490. A stored file the runner cannot take
  stops it (exit 2): every strategy of the instance is `runner ended with code 2` and nothing is solved. Cases: a cut file, and a point stored
  from another collection with other column names (`u is no column of the model`, no edit by hand). Repair: as F1.

### Medium
- **F3** `test_anAcceptedPointReplacesAStoredFileCutInTheMiddleOfALine`, lines 167-170. A file cut inside a line is exit 2 of the checker,
  which is treated like a time-out: left alone at every later offer, so the instance has no usable stored point until the file is deleted by
  hand. The store's own writing cannot cut a file (copy, then rename); an outside cause is needed. Repair: replace when `stored["exit"] == 2`
  (the model was read a moment before, for the new point); leave alone only when `exit` is None.
- **F5** `test_aStoreThatCannotBeWrittenDoesNotStopTheRun`, lines 175-177 and 515. An OSError of the store (no right to write, full disk)
  leaves the worker: the whole run stops, and the record of the solve just done is lost because it is appended after the offer. The module's
  own rule is that a failure of one instance is a record and the run goes on. Repair: `except OSError` around the three lines, one line on stderr, return the record.
- **F6** `test_aPointInsideTheTolerancesDoesNotEvictAnExactPoint`, lines 171-174. Built as the row says; the rule is the problem. With
  x <= 1000000 z and cost 100 z, z = 1e-6 is accepted at 0.0001 and evicts the exact optimum 100. DEF-16.8 would then call a right
  `optimal 100` a proof contradiction, and DEF-16.7's stricter `admits` may ignore the reference. I did not get such a point from the package: three
  strategies on three sizes of this model returned z = 1. The mild form is real: 22433 (optimum 21477) is stored as 21476.999999999985 (author) and
  21476.999999999996 (mine). Repair, the owner's choice: replace only when better by more than the objective tolerance, 1e-6 * max(1, |old|), which stops the
  noise but not the big-M case; or prefer the smaller violation, or refuse a point better than a proven optimum of the .solu file.
- **F7** `test_everyStrategyRecordOfAReferenceRunCarriesTheReferencesObjective`, lines 61-62 against 535-540. The text says "in every
  strategy's record"; the records of a crash, a kill at the limit or the memory watchdog have none. Repair: add `had` to those two records, or correct the sentence.

### Notes (no test)
- The step leaves no test in the repository. The author's `t8.sh` is in the lane's scratch folder, and its checks miss 10 of my 16 mutants, among
  them "a refused point is stored". The confirmation file can be that test.
- The author's report says an LP engine's point on an integer model is "never accepted ... and never stored". Not so where the relaxation's point is integral (read); storing it is right.
- The read record holds the reference of the first strategy only. A later strategy of the same run can have a better one, stored a moment before; its own record is right (read).
- Seen in step 7: `verdicts.check` can block a worker for 900 s, so run()'s comment "the join at the end is bounded" no longer holds; step 8 adds a second such call (read).

## The row

| Clause | |
|---|---|
| the store is `.corpora/miplib2017/solutions/<instance>.sol` | met |
| a stored point is replaced by a rename | met (`.new` beside it, `os.replace`; the old file itself is untouched) |
| when the checker accepts the new one and its objective is better, or none is stored | met; differently: also when the checker refuses the stored file as it is now; "better" is the checker's objective of both files, in the model's sense |
| `--reference store` passes it on | met, but unchecked (F1, F2, F4) |
| after `d4q` the store holds `gt2.sol` and `22433.sol` | met, RAN with `--only gt2 22433 --limit 10` (the brief's limits), not the whole quick panel |
| a second run with a worse point leaves the files byte-identical | met, RAN: cpsat 91623 accepted; same sha256 and inodes |
| `--reference store --only gt2` logs the objective | met, RAN: `gt2 bbdual reference objective 21166 (solutions/gt2.sol)` |

Log: `G/scratch/row.log`.

## What is sound (confirmations, RAN)
First point stored byte for byte, the run's own copy kept; worse and equal points leave bytes, inode and mtime; maximization; a point refused for each
of the six reasons, a `nan`, an empty file, no file: never stored; a stored file refused by the checker gives way; a false header does not keep a better point
out; a checker time-out on the stored file leaves it; a leftover `.new` does no harm; several strategies of one run keep the best; two instances at a time; a second run is
refused while the lock is held (so two runs cannot race); no reference unless asked; no stored point: the run goes on; the built runner reads back what was stored.
Open choices of the author: (2), (3), (4), (6) reasonable; (1) see F3; (5) see F7.
Cost: the second checker run per accepted point is 13 s (app1-2) and 11 s (academictimetablesmall) at a load of about 500, for the two largest
panel files; 3.2 s of processor time for both together. Acceptable. No two of the collection's 1,065 members differ only by case.

## Mutants (16 of run-panel.py's new lines; `G/scratch/mutants.py`, logs `mutants.log`, `mutants-again.log`)
"Row's checks" are the six checks of `t8.sh`, run with 10 s limits on the two guards.

| Mutant | my suite | row's checks |
|---|---|---|
| `accepted` not asked | red | survives |
| sense ignored | red | survives |
| sense inverted | red | red |
| an equal point replaces | red | survives |
| always replaces | red | red |
| never replaces | red | red |
| a refused stored point is kept | red | survives |
| an unjudged stored file is replaced | red | survives |
| copied in place, no rename | red | survives (2 of 3 runs; red once, cause not looked into) |
| the point moved out of the run's folder | red (survived until I added the assertion) | survives |
| `stored` left out | red | survives |
| reference never passed | red | red |
| reference passed unasked | red | survives |
| no test that a stored point is there | red | survives |
| `referenceObjective` left out of the strategy's record | red | red |
| not logged | red | red |

None survives my suite as it is now.

## Not checked
The whole quick panel and the full panel; the repairs (none built); a real full disk (a folder without write permission stands for it);
a SIGKILL between copy and rename (only the leftover it would leave); a stop signal during an offer; `sweep.py` (it does not feed the store).
