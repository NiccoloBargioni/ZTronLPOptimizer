# Group PRE-14, steps 1 to 5: the author's report (Fable 5.2 at xhigh effort, 2026-12-13)

By the harness: 118 tool uses, 36.5 minutes (161,635 tokens in its context at the end).
By its own clock: preparation (reading, baseline, design) 14:32:48 to 14:48:09, in no
step; PRE-14.1 1 min 51 s; PRE-14.2 5 min 18 s (first build failed on an exhaustive switch
in a test helper); PRE-14.3 2 min 58 s; PRE-14.4 3 min 56 s; PRE-14.5 1 min 29 s. No step
passed 8 minutes. The brief is `author-brief.md`. What follows is the author's own word,
in its order; what the session checked is in NOTES.md and HANDOFF.md.

Final state in its copy: `PresolveTests` 226 tests green (218 before, 8 new). Lint "raw
tolerance literal" 0 before and after every step. Suites red on purpose, rerun at the
end, unchanged: `PRE12FindingTests` 2, `PRE13FindingTests` 3,
`ReviewPRE12GroupCoreFindingTests` 3, `PresolveReviewFindingTests` 39,
`ReviewPRE13GroupFindingTests` 1; `PRE14MeasureTests` green. No process left running.

## Three things to know first

1. The per-step reports could not be written by the author (its tool refused report
   files): the kits hold `files/` only; the session saved each step's report from this
   message (`PRE-14.<n>-report.md` beside this file).
2. Two rules were broken, once each. Step 1: one change to its own new test was made with
   a shell heredoc. Step 2: an existing test helper was edited:
   `attainingColumn(ofStep:in:lp:duals:)` in `PresolveTests.swift` switches exhaustively
   over `Presolve.Step`, and the new case stopped the test target compiling; it added
   `case .duplicateRow: break` with a comment. No test function and no existing assertion
   changed.
3. The brief's sentence "the planted duplicates never supply an end" is not what the
   merge finds: 15 of the 600 planted duplicates supply an end (plus 1 pair among a
   base's own rows), and 11 removed rows receive a dual in the step-3 test. Cause not
   examined; its guess: the quotient `fl(bound/λ)` landing one unit tighter than the kept
   row's end.

## Files changed

`Sources/ZTronLPCore/Constants.swift`,
`Sources/ZTronLPCore/Model/PresolveRules+DuplicateRows.swift`,
`Sources/ZTronLPCore/Model/PresolveWorkspace.swift`,
`Sources/ZTronLPCore/Model/Presolve.swift`,
`Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift` (not in the brief's
list: its `impliedFreePromisesHold()` switch is exhaustive),
`Tests/ZTronLPCoreTests/PresolveTests.swift`.

## Decisions the brief did not take

1. A pair of which either row has its own ends crossed (`rl > ru`) is left alone.
2. A pair in which an end the kept row would take is not finite (quotient overflow) is
   left alone.
3. The verdict is given only for pairs that pass the merge test, and only when E is
   finite. A rounded multiple with a residual on a column without a finite bound therefore
   never gets an infeasible verdict, however large the gap (254 of the 600 planted pairs
   are of that kind). This follows `gap_alone_not_enough`; the engine is left to find
   such an infeasibility.
4. `tighten` adds to the side's existing rounding number instead of replacing it (an
   upper bound, not the least one).
5. The rounding amount of a merged end: the fused remainder of the quotient over |λ|,
   plus the removed row's record over |λ|, plus what was moved, each rounded up.
6. The reason text avoids P1's "cannot hold" wording and names both rows.
7. A `.fixed` logical of a merged equation with a dual of 0 or without duals goes to the
   kept row's end where there is one.
8. The removed row's nonbasic logical is written `.fixed` where the original row is an
   equation (precedent of the forcing and singleton rows).
9. `reduceBasis` does not restore `.fixed` for a merged equation with one end from each
   row; it comes back `.atLower` or `.atUpper`.
10. A NaN dual stays on the kept row; an infinite dual moves like any other.

## Found and not repaired

a. The verdict tolerance `rowMagnitudeTolerance(kept)` does not read the removed row's own
   magnitude, `rowShift` or rounding records.
b. What the removed row's substituted columns moved into its end (`rowShift`, widenings)
   does not follow the end into the kept row, so later checks judge a merged end at the
   kept row's size. A healthy case could be refused; no example was run.
c. P1's reason text ("what was moved" as `lp.ru[i] − ru[i]`) is no longer true for a
   merged row whose end is the removed row's.
d. With the rule on, the detection runs once per pass; cost not measured.
e. One of 600 expanded bases (P7 alone) does not reduce to the basis it came from; not
   looked into.
f. No kept row on the 100 instances takes two rows, so the chain of 14.5 is exercised only
   by the hand-built three rows.
g. The doc of `Mode.boundsOnly` in `Presolve.swift` lists the rules that do nothing there
   and does not name duplicate rows. Smallest change: add "duplicate rows" to that
   parenthesis.
h. `mergedEndRounding` is exact only where the fused remainder is; a quotient below the
   normal range is not covered. E is plain double arithmetic (measured within 1 + 3.4e-16
   of exact, not proved).

## Not checked

- The whole `swift test` (by rule). Beyond `PresolveTests` and the six suites named above
  no other suite was run after the change.
- No engine was run on a problem reduced with `.duplicateRows`: duals and bases in the
  tests are known or hand-built; end to end with the simplex is unverified.
- `expandBasis(_:primal:)` and `expandBasis(_:duals:primal:)` with merges.
- Interaction with other rules on a merged row (a slack widening it, P2 relaxing a side,
  a singleton after the merge) beyond what the 100 instances exercise.
- Lean was not recompiled; no mutation run; no timing; overflow, underflow and NaN inputs.
- Which seed holds the 601st merge and why 15 planted duplicates supply an end.
