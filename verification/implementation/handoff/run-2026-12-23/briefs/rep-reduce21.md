# Brief: `.infeasible` behind `presolve: .reduce` on models that have a point (row 21 of the open high findings; behind an option, not the default)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief, its last section "Proof against regression" included. Where it
describes PKG, read instead: PKG is the repository's state at the minute you were started
(`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. Hand back the pieces that are finished and proven; an unfinished piece is
  taken out of the kit and described. At most 5 builds, and one more for the proof run of the
  rules.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`, 1.16.1) only after `cd` into
  `S/authors/scratch`. No sub-agents. No downloads; never call `lean`, `lake` or `elan`
  (compile a Lean file you write into `S/lean` yourself, with the full path of the 4.36.0
  binary that the rules name; the session compiles it again; no Mathlib).

## What the owner has said that binds this repair

- "High findings must be fixed" and "And proven to prevent regression" (2026-12-24).
- A safety fix must not refuse a healthy case: a repair that moves ends outward must not
  cost a model that is answered right today its optimum or its proof. Count them.
- Non-standard mathematics is proved in Lean, in exact arithmetic, before it is built (the
  owner's permanent rule). What an end is known to is proved already: look first in
  `R/verification/lean/KnownEnds.lean`, `PlainEnds.lean`, `SideRounding.lean` and
  `BoundRulesAsBounds.lean`, and cite a theorem by its real name. A new claim goes into
  `S/lean/<Name>.lean` and is compiled by you with the binary that the rules name, before
  the code that rests on it is written; keep the compiler's output beside it. There is no
  way to send the session a message during a pass.
- HiGHS 1.16.1 is the reference where a choice of the domain is open.

## Read first

`R/SPECIFICATION-v0.2.md` §7.8 (rule M1 and the modes `.boundsOnly` and `.reduceMILP`),
§13.17 items 89, 100 (g), 113 and all of 114 (its (e) 3 is this finding; the item names the
folder of its pass's papers: read that pass's report on the replica of rule M1);
`R/verification/lean/KnownEnds.lean`, `PlainEnds.lean`;
`Sources/ZTronLPCore/Model/PresolveRules+MILP.swift` (rule M1: `tighten`, `nearEnd`,
`outwardEnd(_:isLower:row:column:coefficient:doubt:)`, `notePlainEnd`; the comments from
line 90 to 200 say what each mode does with an end), `PresolveWorkspace.swift` (`PlainEnd`,
`handedOnEnd(column:atUpper:)`), `PresolveRules+EndDoubt.swift`;
`Tests/ZTronLPOptimizerTests/ReducedEndsTests.swift` (the findings' texts and the family
`ReducedEnds.behindLargeSides`) and `PlainEndsRepairTests.swift` beside it.

## The findings (do not edit their tests)

Suite `ReducedEndsFindingTests` in `Tests/ZTronLPOptimizerTests/ReducedEndsTests.swift`,
all three red in the list of the optimizer target of 2026-12-28:

1. **`thePrimalNodesFindThePointBehindLargeSidesToo` (high).** Seed 94423 of the review's
   family (`ReviewMPR03Group.model`), `presolve: .reduce`, primal nodes: "infeasible". With
   dual nodes the same search has the optimum of the typed numbers.
2. **`theReducedSearchFindsThePointOfSeed78427` (high).** The family's own seed 78427:
   "infeasible" behind `presolve: .reduce`; the default search has 233099979.125.
3. **`behindLargeSidesNoAnswerIsLost`.** 400 siblings of the two diagnosed models
   (`ReducedEnds.behindLargeSides`), dual nodes: 2 of the 200 siblings of 94423 are
   "infeasible" (high), and 83 of the 200 of 5911 end "feasible" at the optimum of the typed
   numbers within 1.3e-6, without a proof to the gap that is asked (low by itself; the test
   asks "optimal" of all 400).

**The likely cause, not established in the package.** The pass of item 114 made a replica
of rule M1 outside the package that gives the ends of 94423 bit for bit: in mode
`.reduceMILP` the rule moves an end outward by what the run's own operations rounded, and
not by what the numbers of its row leave open (5e-5 behind sides of 2.3e10). The box that is
left leaves out the one point that the typed numbers have on 72 of the 200 siblings of
94423, by up to 2.5e-6. What might repair it: rule M1 working there with such an end moved
out by what it is known to (`PlainEnd.known`).

**Establish the cause first, in the package and by numbers:** for each of the three tests,
which end of which column leaves the point out, by how much, which rule wrote it, and what
it was computed from. If the cause is another than the one above, say so first in your
report and repair that. Why primal nodes lose seed 94423 where dual nodes keep it is part of
the cause: a node engine that answers "infeasible" on a box that has a point within the
tolerances is a second finding if the box does have one; say which it is.

**What should hold.** Behind `presolve: .reduce` a model that has a point within the
checker's limit is not called infeasible, and an answer is the optimum of the numbers as
stored within the allowance that the tests state. The 83 answers "feasible" without a proof
are repaired if they have the same cause; if they have another, describe it with numbers and
leave them, and say so.

## What must not move

- **The default search.** Rule M1 is shared by the modes. On the families of
  `ReviewMPR03GroupTests` (take at least 2,000 seeds) and on the models of
  `ReducedEndsTests`, the default search answers before and after are compared one by one:
  a status or an objective that moves is a finding against the repair, unless you show in
  exact arithmetic on the numbers as stored that the old answer was wrong.
- **Behind `presolve: .reduce`.** The same comparison: an answer that is "optimal" today
  and is not after, or whose objective moves by more than the allowance of its test, is a
  finding against the repair. Count the answers that become right.
- **No end leaves out a point.** Every end that the repaired rule writes or hands on is
  outside or at the end that the numbers of the model give (the theorems of
  `KnownEnds.lean`); say which theorem covers the change.
- **What the repair costs.** An end that is further out reduces less. Report, on the same
  families and on the corpus models that PKG links (`.corpora`), the sizes of the reduced
  problems, the nodes and the time before and after; more than 5 % slower on a family is
  said first in the report.
- Before and after, each in its own hold, the filter
  `'ReducedEnds|PlainEnds|ReviewMPR03|ReviewMPR04|PresolveMILP|HandedOnEnds|KnownEnds'`.
  A pinned fingerprint of a reduced problem (`PresolveMILPTests.swift`) that moves because
  an end is further out is read again with the old value in a comment and listed in your
  report; a status or an objective that moves is a finding against the repair.
- Change only files in `Sources/ZTronLPCore/Model/`; say first in your report if another
  file was needed. No public declaration added, renamed or removed.

## Final message (at most 45 lines)

Your exact model id first; then the kit (`S/kits/REP-final`, made with `snap.sh`); then
every test that was green before and is red now, with the logs that show it, or "none";
per finding: the cause with numbers, the repair with file and line ranges, red to green by
test name; the counts of "What must not move" before and after; PROOF as the rules ask; the
Lean files and what the compiler said; what you did not check; decisions taken alone.
