#!/usr/bin/env python3
"""records.py [--check]: the records of group MPR-01 in the specification (rows, §13.17
item 58, Appendix A). Each edit refuses unless its anchor is there exactly once."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
ins = []  # (anchor, text inserted BEFORE the anchor)
ins.append((" | `reduceMILPIsAMode`: on a planted LP without integer columns",
 " **Built and applied 2026-12-22.** `removing` is true in both removing modes; no file of the package switches over `Mode`, so nothing else changed. Since step 3 (M1 in the pass of `.reduceMILP` and not of `.full`) the row's test names the rules the two modes share (`.all` less `.boundTightening`): under each mode's default 41 of the 50 planted LPs end with other dimensions (§13.17 item 58 (b)). Tests: 5 (red with 289 issues, then green)."))
ins.append((" | `integerColumnsAreNotSubstituted`: a pure-integer model",
 " **Built and applied 2026-12-22.** `PresolveWorkspace.allows(_:column:)`; P8 asks it for both columns of a pair (`p8_mixed_counterexample`). Proofs: `verification/lean/MILPReduction.lean` (P6 and P8 on continuous columns beside integer ones keep the mixed-integer optimum; false for an integer column: `p6_integer_counterexample`, `p8_both_integer_counterexample`), `SlackColumns.lean` for P5. Tests: 2 (red with 32 issues, then green)."))
ins.append((" | `theMILPPassReachesAFixedPoint`: 50 planted MILPs",
 " **Built and applied 2026-12-22.** M1 runs in the pass of `.reduceMILP` (on a linear program too) and stays out of `.full`; in a removing mode it takes the `.column` reading whatever `Options.boundTighteningTolerance` says (the `.row` reading counts a merged column twice after P8: optimum 2.0 for 1.5 on a model, seen red); M3, doubletons and M4 have their places as comments (PRE-23, MPR-03, PRE-24 are not built). M1 in front of P6 is proved in exact arithmetic only (`p6_expands_implied_box`); §13.17 item 58 (a) to (c). Tests: 6 (red with 17 issues, then green); 50 of 50 planted MILPs at a fixed point within 20 passes, 1744 rows and columns removed."))
ins.append((" | `integerColumnsLeaveAtIntegers`: on 200 small `randomMILP` instances",
 " **Built and applied 2026-12-22, not as worded** (§13.17 item 58 (d)): the judgement is `integerSnap`'s, not `Tolerances.integrality` (`leavingValue(column:_:)`); a fixed integer column at a value that is not whole ends the run `.infeasible` (`fixed_fractional_no_mfeasible`); P3 leaves the row alone, P4 and rule 4 leave the column in the problem (`.infeasible` is false there: `fix_at_fractional_l_loses_optimum`). Under `Rules.milp` the integer rounding already makes every bound whole (the row's test is a confirmation there); without `.integerRounding` 64 of 1174 removed columns left at a value that is not whole before the step, none after. A linear program is unchanged bit for bit. Tests: 6 (red with 39 issues, then green); settles PRE-09's finding 5."))
ins.append((" | `theReducedOptimumExpandsToAnOptimum`: on the 200 instances",
 " **Built and applied 2026-12-22** (Sonnet 5.5 · high): 200 of 200 compared under `Rules.milp` and under `Rules.milp` less `.integerRounding`, 0 failed (release; 40 in debug); the instances are pure integer, the review adds 300 mixed models (`ReviewMPR01ConfirmationTests`)."))
ins.append((" | `reduceMILPHasNoDualPostsolve`, `anInfeasibleMILPIsCaughtByPresolve`",
 " **Built and applied 2026-12-22.** `Presolve.hasDualPostsolve` (public, stored). `expandDual` and `expandBasis` do not read it: where M1 fired they return the reduced duals and basis unchanged, which are not optimal for the model (two tests red on purpose in `ReduceMILPFindingTests`); the review adds that mode `.boundsOnly` answers true although M1 tightens there with no step either (§13.17 item 58 (f)). **Group review (Opus 5.5 · high): 3 findings, none repaired.**"))
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:50]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
C = "| `ZTronLPCore` | `CompiledLP.appendingRows(_:names:)`"
if t.count(C) != 1: sys.exit("REFUSED: core row anchor")
item = open("verification/implementation/handoff/redgreen-mpr-01/item58.md").read().rstrip("\n") + "\n"
if "\n58. **" in t: sys.exit("REFUSED: item 58 exists")
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text + a)
t = t.replace(A, "\n" + item + A)
t = t.replace(C, "| `ZTronLPCore` | `Presolve.Mode.reduceMILP`, `Presolve.Options.Rules.milp`, `Presolve.hasDualPostsolve` (MPR-01); `CompiledLP.appendingRows(_:names:)`")
open(p, "w").write(t)
print("applied")
