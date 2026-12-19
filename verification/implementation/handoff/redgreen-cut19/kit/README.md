# The kit of group CUT-19

Copies of the session's scratch tools and of each step's own cut of the group's files, kept so
that the run can be picked up if the scratch directory is gone. The scripts hold the scratch
path of the session that wrote them (`S=…`); set it to a new scratch directory before use.

- `steps/19.k/final/…`: the files of step k as they are after it; `steps/19.k/stub/…`: the
  step's new function with an empty body, for the red run. Cut from the final files by
  `make_steps.py` (which reads them from a scratch copy of the package, `pkg/`).
- `rehearse.sh [k …]`: stub and final of each step in the scratch copy.
- `apply_step.sh k`: in the checkout: checks that the files are those of step k − 1, then
  `step.py start`, red run, green run, `step.py done --no-build`; logs to this directory's parent.
- `make_amend.py k "<red>" <seconds> "<green>"`: the row's "Built" text for `amend_step.py`.
- `make_review.sh k [group]`, `make_brief.py k`: the frozen files and the brief of a reviewer;
  `reviewer_prompt.txt`: what the reviewer is started with.
- After a review the corrected sentences go into the final files of the scratch copy,
  `make_steps.py` is run again, and the step's files are copied to the checkout; the files here
  are refreshed when the group closes.
- `final/…`: the group's six files as they are in the checkout at the group's close, **after**
  the repair of the closing review's finding 1. `steps/…` are the six steps as they were
  applied, before that repair: running `make_steps.py` again from `final/` would cut the
  repaired arithmetic into steps 5 and 6, which is not what the journal's snapshots hold.
- `closing/`: the closing review's part. `MIRCuts-before-the-repair.swift.txt` (the file the
  repair started from, with the session's doc corrections for findings 2, 4 and 8);
  `gaps.swift`, `gap4.swift`, `findings.swift` (the tests as they were written, before they
  were joined to the test files); `mutants.json`, `mutants2.json` (the two mutant tables);
  `notes-body.md` and `make_closing_amend.py` (the notes section and the script that built
  `amendments/amend_cut19_6_review.json`); `lean-W-brief.md`. The repair's own brief, report
  and diff are in `../../review-cut19/` (`fix1-*`).
