# Rules for an author agent (run of 2026-12-23; the owner is away and has given these rules)

You build the steps of one group of `SPECIFICATION-v0.2.md` in a Swift 6 LP/MILP solver
package. **State your exact model id in the first line of your final message.**

- R = `/Users/admin/Documents/ZTronLPOptimizer` is the owner's repository: **read it freely
  (the specification: the design sections and the rows your brief names;
  `verification/implementation/NOTES.md`: what finished groups hand on), never write into
  it**; no git command that changes anything; no downloads; do not call `lean`, `lake` or
  `elan`. You work in the lane copy PKG and the folder S named in your brief. Write only
  under `PKG/Sources`, `PKG/Tests` (and other `PKG/` paths your brief names), `S/logs`,
  `S/authors` (probes in `S/authors/scratch/`; nothing in `/tmp`). `S/base` is the copy the
  kit script compares with: do not touch it.
- **One kit per step:** right after a step is green run
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh <S> <PKG> <GROUP>.<k>`.
  Finish a step before you start the next; a kit only on a green tree. Each step is
  reviewed alone afterwards from its kit: make each kit a state that stands by itself.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock; builds and runs count
  unless slow by the machine's load: say the seconds; whole-target runs never count). Not
  green at 8 minutes: stop that step, no kit, write what is missing into the report and go
  on to the next step only if it does not rest on the stopped one; otherwise end. Note the
  clock per step.
- **Test first, seen red, then green:** each step's tests against a stub that compiles
  (`S/logs/<GROUP>.<k>-red.log`), then the code (`-green.log`). A test green before the code
  is a confirmation: say so by name. No `#require` where a test must be seen red in full.
- **The rows are followed as written.** A row that cannot be built as written, or whose
  claim is false as worded, is not bent silently: build the nearest reading that is true,
  and list it first in the report as an open choice (what the row says, what you built,
  why). **A mathematical claim that is not a standard theorem and that no file in
  `R/verification/lean/` proves: stop that step and report the claim; do not build on an
  unproved assumption.** Never cite a Lean theorem that is not in a file (grep its name).
- **With a new option off, nothing changes by one bit.** Before the first step run the
  whole test targets your brief names (logs `S/logs/<target>-before.log`; failing names with
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/names.sh <log>` into
  `S/logs/<target>-names-before.txt`: a few hundred names fail on purpose, findings of
  earlier groups kept red; a few read a clock: rerun such a name alone before you count
  it). After the last step the same runs: a name that is new or gone is yours to explain
  before the last kit.
- A constant stands once, in the target's `Constants.swift` (lint D14). Public declarations
  only where a row names them.
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in the finding file your brief names (after the last kit, in no
  kit), its red output in `S/logs`, named in the report with your grade, no repair.
- **A safety check must not refuse a healthy case** (the owner's rule): weaken by the
  measured error instead; report such costs with numbers.
- No sub-agent, no review, no mutation run; no background job left running. Other agents
  build other copies: a slow build is the machine's load.
- After each kit append that step's section to `S/authors/report.md`. **Your final message
  is at most 50 lines:** model id; open choices first; per step one or two lines (clock,
  tests red/green, what was built); findings; the names against before; what you did not
  check.
