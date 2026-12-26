# Brief: the ends that mode `.reduceMILP` hands to the engine (row 16 of the open high findings; specification §13.17 item 100 (g))

Rules: `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` (whole, every section "Added").
R = `/Users/admin/Documents/ZTronLPOptimizer` (the checkout: read only). H = `R/verification/implementation/handoff/run-2026-12-23`.
W = `/private/tmp/claude-501/s/509051758066/scratchpad`. Your lane, your folder S and your lock are in the message that starts you.

## What the owner has said that binds this repair

- "High findings must be fixed" and "And proven to prevent regression" (2026-12-24).
- A safety fix must not refuse a healthy case; weaken by the measured error (2026-12-03). A kit that calls a model
  "infeasible" which has a point that the checker of §13.4 accepts brings a high finding of its own and does not go in.
- HiGHS 1.16.1 is the reference for a numerical pick (2026-12-14).
- Both readings: (a) exact arithmetic on the doubles as stored, (b) over the points that the checker accepts. An answer
  must not be wrong in both. `W/plain/judge_moves.py` judges a moved answer by both and by HiGHS.

## The finding

`PlainEndsRepairFindingTests/aReducedSearchHasNoValueThatNoPointHas` (7 seeds; red on purpose in the checkout): behind
`presolve: .reduce` a search answers `.optimal` with a value that no point of the model has. It is the class that item
100 repaired for the default search (row 15: the ends that the root presolve notes are handed to the engine as they
are, `PresolveWorkspace.handOnPlainEnds()`), left open where the presolve removes rows and columns: there
`Sources/ZTronLPCore/Model/PresolveWorkspace.swift` has `if !removing { handOnPlainEnds() }`.

## Measured by the session on 2026-12-25, 20:26 to 20:34 UTC, before anything was built (read these first)

The lane was built once with a temporary switch (`W/row16/switch.py`: the hand-on also where
`tightensWhereItRemoves`), by `W/row16/measure.sh`; the lane's file is the checkout's again. Papers in `H/row16/`:
`finding-off.log`, `finding-on.log`, `fam-off.log`, `fam-on.log` (122,400 results each, lines `@@R`), `moved-*.txt`,
`models-moved.log` (the 42 models, lines `@@M`), `judged-son.txt`, `judged-soff.txt`.

- The finding's test: 7 red cases without the hand-on, 0 with it.
- The family of `withTheRuleTheSearchAnswersWhatItAnswersWithoutIt` (`MPR03_V= MPR03_PER=5100 MPR03_DUMP=2`), the
  search with `.reduce` (key `son`): 40 answers of 122,400 move. Against the optimum as typed 37 are nearer (among them
  47958: -15.517 to -9.3; 69954: -7.814 to -3.2667; 69414: -75392.59 to -74994.69; 39270, 62202, 7758), 2 are farther
  and are nearer to the optimum of the doubles as stored, which is HiGHS's value too (44059, 100123), 1 has no
  reference. The other solves (`xon`, `xdef`, `xno`, `aut`): none moves. Key `soff`: 2 move, `.feasible` to `.optimal`
  at the optimum (22036, 47534): find out why a search without `.reduce` moves at all.
- **Two statuses get worse, and these two are what keeps the one-line change out:**
  **94423** (family 7): `.optimal` -23309999993.5625 (a miss of 1.84e-9; the optimum as typed, and HiGHS's) becomes
  **`.infeasible`**. The doubles as stored have no point in exact arithmetic; the checker accepts the point of before.
  **5911** (family 7): `.optimal` -6.04166672 (miss 0) becomes `.feasible` -6.04166671 with a miss of 0.00162; as
  stored it has no point either; HiGHS answers -6.0416667175.
- One more to look at: 20887 (nearer as typed, farther as stored by 2.6e-9).

## What is asked

1. Diagnose 94423 and 5911 first (which end is handed on, how well it is known, which side of which row it crosses,
   and what the engine then says). Write each as a failing test before any change of a source.
2. Build the hand-on for mode `.reduceMILP` so that the finding's 7 cases are green, unedited, **and no answer of the
   family gets a worse status or a value that is wrong in both readings**: 94423 and 5911 keep what they have today,
   or get an answer that is right in both readings. The words of item 100 (g) were "for ends that are known well
   enough": an end may be handed on where what it was computed from bounds its error, and weakened by that error where
   it does not (the owner's rule above). Measure before you choose; a threshold stands once, with its measurement.
3. Keep as many of the 37 better answers as the rule allows and say, model by model, which you lose and why.
4. New mathematics gets its Lean file first (exact arithmetic, `S/lean/`, written without a compiler; the session
   compiles it). A statement that only repeats `verification/lean/PlainEnds.lean` or `ClosedOnTheRule.lean` is cited,
   not written again.

## What must not move

- Every solve of the family without `.reduce` (`soff`, `xon`, `xdef`, `xno`, `aut`): the same status and value as in
  `H/row16/fam-off.log`, but for the two of `soff` once you have explained them.
- The default search and `Automatic()`: nothing. The kit of §13.17 item 113 (in the checkout since 20:16 UTC on
  2026-12-25: `RootEnds.swift`, `RuleReading.swift`, the second search of an `.optimal` answer) is not yours to change;
  a search on a reduced problem keeps no reading there, and that stays so.
- The whole lists of every test target, name by name, against `H/rep-tre01f/prove` (taken 19:39 to 20:13 UTC on
  2026-12-25). Red on purpose there and not yours to repair: the names in the message that starts you.

## The proof the session will ask for (rules, last section)

The finding's test and your two diagnosis tests red on `S/base` and green on your kit, unedited; the fix taken out and
red again (describe each mutant by file, line and replacement; the session builds them); a seeded test that stays, over
models of the finding's kind behind `.reduce`, with the count before your repair in its comment; the family's 122,400
results compared line by line with `H/row16/fam-off.log` and every difference listed and judged by both readings
(`python3 -I W/plain/judge_moves.py <off> <on> son <models> `, as `W/row16/measure.sh` calls it).

Files you may change: `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`, the presolve files of `ZTronLPCore/Model`
that note or hand on an end, `Sources/ZTronLPCore/Constants.swift`, and test files (new ones of your own; existing
ones only as the rules allow). Not the files of `Sources/ZTronLPBranchAndBound` (the kit of item 113 is fresh there),
not `SimplexEngine+Driver.swift`.

At most five builds of the lane, each inside your lock. Your kit goes to `S/kits/REP-final` (the changed and new files
with their folders, `files.txt`), nothing into R, no commit. Your final message: at most 45 lines, in the form the
rules give, with what you did not check.
