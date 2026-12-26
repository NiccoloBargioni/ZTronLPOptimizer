# Brief: repairs in the scripts of group DEF-04 (the checker, the verdicts, the store)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief, with these differences: your work is Python and shell, there is no
Swift build and no Lean here (no claim beyond exact arithmetic on the files' numbers is
made); "the review test files" are the Python files named below; the whole-target runs of
the rules are replaced by the scripts' own selftests (below).

- PKG = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-def04/pkg`: `PKG/Scripts`
  is the repository's scripts after step 10 of the group; `PKG/.corpora` is a corpus
  folder of your own (`miplib2017/collection.zip`, the `.solu` file, `miplib3` are
  read-only links; `panel/` and `solutions/` are yours);
  `PKG/Scripts/miplib/.build/release/Runner` is the built runner: **do not build it and do
  not change `Sources/Runner/main.swift`** (a finding that can only be repaired there is
  left red: say so). S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-def04`
  (`base` is the state before you). Kits with
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap_scripts.sh <S> <PKG> <name>`.
  `python3 -I` for every Python run; the standard library only; **in `check_solution.py`
  no float anywhere and no import from the package** (its independence is the point of
  the group). Panel runs: at most 3 small instances at a time, limits of at most 10
  seconds.
- Read: `R/SPECIFICATION-v0.2.md`, the rows under "##### DEF-04" (line 5613) and design
  §13.4; the author's report
  `/private/tmp/claude-501/s/149215044765/scratchpad/def04/authors/report.md`; **the eight
  step reviews in `S/reviews/step<k>/report.md` (k = 1 to 8) with their test files** (each
  report gives the smallest repair its reviewer saw).
- **Step (1) of the rules:** copy every `S/reviews/step<k>/test_review_def04_step<k>_*.py`
  into `PKG/Scripts/miplib/selftest/`. Each finds the scripts through `DEF04_SCRIPTS`
  with a default that points into the reviewer's own folder: change that ONE default to
  the folder above the file (`os.path.join(HERE, "..")`), nothing else; list the edit.
  They run as `python3 -I <file>`. Keep the output before you (`S/logs/red-before.log`:
  the findings files red in every test, the confirmation files green) and after.
- The selftests that must behave as before, at the start and after every kit:
  `python3 -I Scripts/miplib/test_watchdog.py` (18 OK),
  `Scripts/miplib/runner-findings-selftest.sh` (exit 1, "STANDS": older findings kept
  red), `Scripts/miplib/selftest-check.sh` (all of its cases, more after you).

## The findings, in this order (one kit each, then `REP-final` holding all)

**Critical and high: all of these are repaired.**
1. `REP-verdict` (step 7, critical 1 and 2, high 3; `verdict.py`, `run-panel.py`): a
   point the checker cannot read, or whose file is gone, or a checker that crashed, timed
   out or gave no reason, is NEVER a ✓ (it is the verdict the scripts give for "not
   checked", marked so in the record and the summary; never the runner's own measures
   under the checker's sign); the record's objective is compared with the checker's own
   (the value of the point), whatever the point file's header line says or lacks; a
   point claimed on a model the reference proves infeasible is a contradiction (✗), not
   `?`. **No healthy answer may lose its ✓**: the 66 real points of step 7's reviewer and
   the moved rules on random records are the confirmations to keep green; where a rule
   changes, list every verdict that moves on the reviewers' data.
2. `REP-store` (step 8, critical F1 and F2, high F4; `run-panel.py` and what it calls):
   a stored point is checked by the checker before it is used as a reference, and a run
   goes on without a reference unless it is accepted (one line that says so; the
   instance keeps its runs); a stored file that cannot be read never costs the instance
   its runs; a run with another `--collection` neither reads nor writes this
   collection's store (the smallest sound rule: the store is used only with the default
   collection, or is keyed by the collection: choose, and say which). Then of the medium
   ones: F3 (an accepted point replaces a stored file the checker cannot read) and F5
   (an error of the store does not stop the run or lose the record). F6 stays as the row
   says (the owner's choice): leave its test red.
3. `REP-reader` (step 2 critical; `check_solution.py`): a section line with extra fields
   is refused with exit 2 and its line (NAME and the one-line OBJSENSE excepted), so that
   `RHS g 5` or `RANGES g 2` in column 1 is never silently dropped. **Do not touch the
   package's reader**; it has the same defect and gets its own test elsewhere.
4. `REP-selftest` (step 5 high 1, step 3 high F1, step 1 medium 2, step 2 medium on
   floats, step 3 medium F3, step 5 medium 1 to 3; `selftest-check.sh` and files under
   `selftest/`): the selftest turns red for a checker that judges no lower bound or no
   lower side of a row, that has lost the default [0, 1] of a marker-integer column, that
   reads `MAX` as `min`, that reads a number through a float (a value that is not
   dyadic), where PL or the upper half of FR does nothing, where a reported objective
   above the point's is accepted on a maximization, where an unreadable file exits 0; it
   compares the dumps with `m2.expected` and `m3.expected` and runs `m3-sc.mps` for exit
   2. Hand-written files, as the rows ask; the count it prints grows: say the new count.

**Medium, repaired because they are cheap and safe (the session's decision):**
5. `REP-numbers` (`check_solution.py`): a number of more than 4,300 digits, `1e5000`,
   `1e999999999`: exit 2 with one line, in under a second, never a traceback with exit 1
   (the code of "rejected") and never a run that does not end. A bound on the exponent's
   size is a refusal of a file no solver could have written: state the bound, and show
   that every number of the collection files the reviewers read passes it.
6. `REP-objective-line` (steps 4 and 5): a `# objective` line that cannot be read is
   exit 2 with its line, not a comment; a column named `#` is out of scope (leave red).
7. `REP-bounds-set` (step 3 F2): a second bound set name is refused with exit 2, as RHS
   does (the package reads it over the first: say so in the report; the checker refuses
   what it cannot stand for).

**Left red (do not repair; list them in the report with one line each):** every low
finding; step 1's OBJSECT and fixed-layout names with a blank; INDICATORS and LAZYCONS
(refused with exit 2 today: a group of its own would read them); step 6's M1 to M4 and
step 7's medium 4 to 8 (the runner or the sweep), unless a repair above turns one green
by itself: then say so.

A repair that turns a CONFIRMATION test of a reviewer red: that test pinned the old
behaviour; do not edit it; write the corrected twin beside it and say so first in the
report, with why the old expectation was the defect.
