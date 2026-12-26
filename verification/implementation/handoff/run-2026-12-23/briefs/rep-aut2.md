# Brief: the case the facade repair lost (follow-up to `rep-aut`; §13.17 item 62 (a))

You repaired the two findings of item 62 (a) this night; your kit is in the owner's checkout
as you made it (applied 04:50 UTC, `WholeSides.lean` committed). This is a second, narrow
pass on one decision of yours that the session does not keep. **State your exact model id in
the first line of your final message.** The owner is away; the rules of your first brief
(`rep-aut.md`) stand, and what is below adds to them.

## Time (the owner's word: a pass must not run for hours)

**Hand back by the clock time in the message that started you, with whatever is finished**
(read the clock with `date -u`). At most 3 builds. The machine is slow (another project runs
simulators on it); a test that reads a clock is run alone before it is counted.

## The finding (high, in the default; red in the checkout)

`Tests/ZTronLPOptimizerTests/AutomaticBesideBranchAndBoundFindingTests.swift`, test
`whereBranchAndBoundAloneFindsThePointAutomaticFindsItToo`. Three models, max x + 2y over
integers in 0…5:

| row | branch and bound alone | HiGHS 1.16.1, presolve on and off | `Automatic()` now |
|---|---|---|---|
| `37.3x + 37.3y = 186.5 − 1e-6` | optimal 10 | 10 | infeasible |
| `37.3x + 37.3y ≤ 186.5 − 1e-6` | optimal 10 | 10 | optimal 8 |
| `1000x + 1000y = 5000 − 5e-7` | optimal 10 | 10 | infeasible |

(HiGHS: `R/verification/implementation/handoff/run-2026-12-23/rep-aut-band/`.) You told this
as a decision taken alone: where the search takes a point by the final check's wider rule,
`Automatic()` follows the rule for incumbents. The session's reading, which decides here:

- The owner's rule is that a defense must not refuse a healthy case, and that HiGHS is the
  reference where a pick is open ("we make the same pick"). The default says "infeasible"
  where the old default and HiGHS find the point: a healthy case lost. The finding of item
  62 (a1) was that `Automatic()` no longer answers "as branch and bound did"; in this band it
  still does not.
- Your reading is the exact one, and it stays CP-SAT's own (a caller of `CPSAT()` gets it).
  What changes is what the **facade** does where the two cannot be given one model.

## What to build

Where a model has a side **in doubt that the reading does not settle** (not a whole
activity; within `widestMiss`·max(scale, |product|) of one, so that the final check could
pass a point there; and not within `sideAllowance` of it, so that CP-SAT reads it inward),
the two members cannot be given one model that every tolerance of the package reads alike.
There `Automatic()` keeps **branch and bound alone on the model as given**, at every thread
count, and says so (a warning in `warnings` and a `.warning` event after `.started`, in the
way of the one-thread warning; your wording). Everything else stays as you built it: whole
sides and sides within the allowance go to both members as the whole-sided model.

This is the simple form and the one to build. Two things to measure and say, not to build
around:

1. **How often the portfolio is lost.** From |product| of about 5e5 on every fractional
   side is within `widestMiss` of a whole activity. Count, on the pure-integer instances of
   `R/.corpora` that CP-SAT accepts (read only) and on your `near`, `near2b`, `rand` sets,
   how many models now go to branch and bound alone for this reason. If the count on the
   corpus is not 0, say which instances and which rows.
2. **Whether the band can be narrower with a proof.** If you can show, in exact arithmetic
   first (a Lean file, compiled with the 4.36.0 binary only), a condition under which the
   search cannot take the outer whole activity, you may narrow the band by it. Without the
   proof, keep the simple form. Do not widen `sideAllowance`: what the search takes has no
   closed form (the node LP's tolerance is in the LP's own scale), and a reading wider than
   the rule admits points the rule refuses.

## What must not move

- The two finding tests of item 62 (a) and `LargeIntegerBoundsTests` stay green, 20 of 20.
- No model without such a side changes its answer or its events: show it on your sets
  (`near`, `near2b`, `rand`, `box`, `const`): only models with a side in the band move, and
  each moved answer is the one of branch and bound alone. Say the counts.
- Your own tests that pin the decision change with it and nothing else does:
  `OneModelTests.theMembersReadOneModelWhereTheirTolerancesPart` (the two 37.3 rows) and
  `theAnswerIsTheBestPointTheRuleAdmitsOnRandomSides` (where a side is in the band the
  reference is branch and bound alone). Say each changed line. The doc comments of
  `Automatic` and of `withWholeSides` say what is built.
- `AutomaticBesideBranchAndBoundFindingTests` is the session's file: do not edit it. It goes
  green by the code.
- Nothing in `ZTronLPBranchAndBound`, `ZTronLPSimplex`, `ZTronLPCore`. No public declaration
  added, renamed or removed (a new warning string is not one).
- The deterministic count finding (`aDeterministicRunCountsTheSameWithASlowListener`) and
  "the better of two incumbents within the gap" stay as they are: not this pass.

## Where you work

`PKG` and `S` are in the message that started you; `S/base` is the checkout as synced in
the minute before your start (your kit and the session's new test are in it). Lock name
`aut`. Kit: `S/kits/REP-final` with `files.txt` (`tools/snap.sh`), against `S/base`.
`S/authors/report.md`: cause, what is built, the counts above, each decision taken alone,
what is not checked. Final message: at most 30 lines.
