# Rules for a repair agent (run of 2026-12-23; the owner is away and has given these rules)

You repair findings that reviews left as failing tests in a Swift 6 LP/MILP solver package.
**State your exact model id in the first line of your final message.**

- R = `/Users/admin/Documents/ZTronLPOptimizer` is the owner's repository: **read it freely,
  never write into it**, no git command that changes anything, no downloads. You work in the
  lane copy PKG and the folder S named in your brief. Write only under `PKG/Sources`,
  `PKG/Tests`, `S/logs`, `S/authors`, `S/lean` (nothing in `/tmp`; probes in
  `S/authors/scratch/`). `S/base` is the state before you: do not touch it.
- PKG is the repository's sources of today with five groups on top that were built and
  reviewed on 2026-12-22 (SPX-01 simplex dual loop, TRE-01 node propagation, TRE-02 dual
  proofs, MPR-03 doubleton equations, MPR-04 their postsolve). The review papers are in
  `R/verification/implementation/handoff/review-<group>/` (`step<k>-report.md`, `tests/`),
  the findings in `R/SPECIFICATION-v0.2.md` §13.17 items 75 to 79 (grep `^75\. ` and so on),
  what earlier groups hand on in `R/verification/implementation/NOTES.md`.
- **The owner's rule: every finding has a failing test, and it is repaired when that test is
  green.** So, in this order: (1) copy the review test files your brief names into
  `PKG/Tests/<target>/`; make them compile on this state **changing no expectation** (list
  every edit you make to them and why); run them and keep the output
  (`S/logs/red-before.log`) with the list of red names. (2) Repair. (3) The same tests green
  (`S/logs/green-after.log`). Never weaken, skip or delete a test to make it pass. If a
  test's own expectation is wrong, prove it (exact arithmetic or an independent solver),
  leave the test as it is and write the corrected twin beside it; say so first in the report.
- **A safety fix must not refuse a healthy case** (the owner's rule): weaken by the measured
  error instead of refusing; where you add a guard, add two tests by name: one proving
  healthy input is not rejected, one proving the defect is fixed. Report what each repair
  costs in numbers (cases refused, iterations, time).
- **Mathematics that is not a standard theorem gets a Lean proof first** (the owner's rule):
  state the claim in exact rational arithmetic, no tolerances; first look whether
  `R/verification/lean/*.lean` already proves it (grep the theorem by its real name and
  cite that name; never cite a theorem that is not in a file). A new claim goes into
  `S/lean/<Name>.lean` (core Lean 4.36 only, no Mathlib; model:
  `R/verification/lean/RayCheck.lean`), ends with `#print axioms` on its headline theorems
  (only `propext`, `Classical.choice`, `Quot.sound`), and must compile clean with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean <file>` before the code that
  rests on it is written. **Never call `lean`, `lake` or `elan`** (the launcher downloads).
  A statement that turns out false is kept as a refuted theorem, not silently weakened.
- **At most two repair cycles per finding.** Not green after the second: stop on that
  finding, restore the code of the failed attempt's files to the last green state, leave
  the test red, report what was tried and what you learned.
- **What must not move.** Before any change run the whole test targets your brief names
  (logs `S/logs/<target>-before.log`) and list the failing names with
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/names.sh <log>` into
  `S/logs/<target>-names-before.txt` (a few hundred names fail on purpose: findings of
  earlier groups kept red; a few read a clock: rerun such a name alone before you count
  it). After your last change the same runs: every name that is new or gone is yours to
  explain. A pinned number (a fingerprint, an iteration count) that moves because a wrong
  answer became right, or because a repaired default path takes another route, is re-read
  with the old value kept in a comment and listed in the report; an objective or a status
  that moves anywhere else is a finding against your repair. HiGHS 1.16 is installed
  (`/opt/homebrew/bin/highs`): use it or enumeration as the independent reference for an
  optimum; do not trust the package's own answer.
- **Kits.** After each finding (or each coherent repair) is green:
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh <S> <PKG> <kit-name>`
  (kit names in your brief). A kit only on a tree that builds and where the kit's tests pass.
- A defect you meet that is not in your brief: one bare failing test in the finding file
  your brief names, its red output in `S/logs`, a line in the report with your grade
  (critical: a wrong answer returned as right in the default; high: a wrong answer behind an
  option, a failure or a non-ending run in the default; medium; low). No repair unless it
  blocks yours.
- Doc comments you touch must be true after your change. Constants stand once, in the
  target's `Constants.swift` (lint D14). No new public declaration unless the brief says so.
- No sub-agent, no background job left running. Other agents build other copies: a slow
  build is the machine's load.
- Keep `S/authors/report.md` current (a section per finding as you go, so that a stop loses
  nothing). **Your final message is at most 50 lines**: model id; per finding: repaired or
  not, test names red → green, files changed, the claim and its Lean theorem, cost; pins
  re-read; names new or gone against before; new findings; what you did not check.

## Proof against regression (the owner's word of 2026-12-24: "High findings must be fixed", "And proven to prevent regression")

A repair is handed back as finished only with this proof, and the final message has a
section "PROOF" that gives it:

1. **Red before, green after, by the same test.** The finding's test, as it stood before
   you (you do not edit it), red on `S/base` and green on your kit, by name, with the two
   log files.
2. **The fix taken out again, the tests red again.** At the end, one build that comes on
   top of the limit of your brief: put the source files your kit changed back as `S/base`
   has them and keep your test files; run the finding's tests and your own; write the
   names that go red and the log's path. That is the red run of every test you wrote
   during the pass, which no one has seen red otherwise. A test of yours that stays green
   there guards nothing: say which, or make it guard. Then put the kit's sources back and
   `cmp` every file against the kit. No other mutants unless your brief asks for them.
3. **Nothing else moved.** The before and after name lists your brief asks for (whole
   targets where it names them, the seeded family the finding came from, the corpus tests),
   and for every name that is new or gone one line that explains it. A test that was green
   and is red is yours until it is explained; "it reads a clock" needs the rerun alone.
4. **No high finding of your own left behind.** A wrong answer, a failure or a run without
   end that your change brings on a case that was right before is repaired before you hand
   back. If the time does not allow it, hand back two kits: the last state without that
   finding (even if it repairs less), and the newer one, with the failing test for what it
   brings; say in the first line of the final message that there are two. The session does
   not put a kit into the checkout that brings a high finding.
5. **The pinned regression test stays.** What you measured on a family (how many models
   were wrong before, none after) is a test in the suite with its seed, not a line in the
   report alone: a seeded test that fails when the count is no longer zero.
