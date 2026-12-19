#!/usr/bin/env python3
"""Writes the "built" amendment of a step of group CUT-19, for amend_step.py.
usage: python3 -I make_amend.py <k> "<red: N issues in M tests>" <seconds> "<green: N of N ...>"""
import json, pathlib, sys

k, red, seconds, green = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
OUT = pathlib.Path("/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/amendments")
LEAN = "`verification/lean/MIRSubstitution.lean`"

anchor = {
    1: "to 1e-7, or both find nothing. | Fable 5.2 · xhigh",
    2: "and `−x − t ≥ −2.4` gives 0.1 to 1e-9. | Fable 5.2 · xhigh",
    3: "a free row gives none; an equality gives two. | Fable 5.2 · xhigh",
    4: "`x − 5y ≤ 1` and a row on two continuous columns give none. | Fable 5.2 · xhigh",
    5: "a free continuous column gives `nil`. | Fable 5.2 · xhigh",
    6: "`substitutionPreservesTheSlack` on 100 random rows to 1e-9. | Fable 5.2 · xhigh",
}

built = {
    1: (
        " Built 2026-12-18 by the session (Fable 5.2) with steps 2 to 6, in a scratch copy, tests first, each"
        " step's own cut of the files rehearsed there (stub, then final) and then applied step by step. A proof"
        f" first, by the owner's rule: {LEAN} (32 theorems, written by an Opus 5.5 · high sub-agent, compiled"
        " clean with the 4.36.0 binary, the statements read by the session); this step stands on `O3_optimum`:"
        " the best of the assignments' optima is the model's, when every assignment that has a point has an"
        " optimum. As built, where the row is silent: the function is generic over the closure's"
        " `SolutionAnalysis` and returns `(objective, point)?`; an integer column runs over the integers of its"
        " bounds widened by 1e-9, as in `feasiblePoints`; the closure gets the model without integer columns"
        " (`relaxed()`) and with each integer column fixed; the objective is `lp.objective(at:)` of the point"
        " returned, not the solver's figure; an infeasible assignment is passed over, and **any other answer"
        " that is not optimal ends the listing with `nil`**, so `nil` is one of: an integer column unbounded, a"
        " box above `limit`, an LP without an answer, a model without a feasible assignment. The first"
        " assignment listed wins a tie (the last integer column turns fastest). **On the row's 1e-7:**"
        " `BranchAndBound()` stops at a relative gap of 1e-4, so the agreement is not promised by the search;"
        " it is measured on the test's own models (fixed seeds; every sixth has no feasible point), 10 in a"
        " debug build and 30 in a release build. 5 tests more: a hand-built model, the tie, what is refused,"
        " the rethrow, pure-integer models against `optimum`."
        f" Red against a function that returns `nil`: {red}; green: {green}"
        f" (`handoff/redgreen-cut19/cut19.1-*`). The step took {seconds} s."
    ),
    2: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. Stands on `O1_valid_iff` (the cut holds on"
        " the model exactly when the largest of `atLeast − minimum` is not positive, every feasible"
        " assignment's LP having an optimum) and `O2_needs_attains` (without an optimum that fails). As built,"
        " where the row is silent: generic over the closure's `SolutionAnalysis`, returns `Double?`; a column"
        " listed twice counts with the sum of its coefficients, as a `Cut` stores one; a maximization model is"
        " given `−a` (`withObjective` takes coefficients in the model's own sense); the minimum is `a·x` at the"
        " point returned, summed here, not the solver's figure; **an assignment on which the activity has no"
        " minimum gives `+∞` at once**; `nil` where a coefficient or `atLeast` is not finite, where the box"
        " cannot be listed, where an LP has no answer, or where no assignment is feasible. The number carries"
        " the solver's tolerances. 4 tests more: a repeated column, the LP each assignment is given, the cases"
        " without a number, pure-integer models against the listed points."
        f" Red against a function that returns `nil`: {red}; green: {green} (`cut19.2-*`)."
        f" The step took {seconds} s."
    ),
    3: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1; the new file `Cuts/MIRCuts.swift`, `enum"
        f" MIRCuts`. Stands on `B1_bases_hold` and `B2_bases_give_row` of {LEAN} (both bases hold where the row"
        " does, and together they are the row); every number is a stored one or its negation, exact. As built,"
        " where the row is silent: the base with `ru` comes first; the terms are the row's stored entries that"
        " are not exactly 0, in ascending column order (`MIRBase.isWellFormed`); a row without such an entry"
        " gives its bases without a term; **a row with an entry that is infinite or a NaN gives no base**; a"
        " side that is a NaN is no side. `MIRBase` is `Sendable, Equatable`. 2 tests more: what gives no base,"
        " and the bases against the row on integer data, where the sums are exact."
        f" Red against a function that returns no base: {red}; green: {green} (`cut19.3-*`)."
        f" The step took {seconds} s."
    ),
    4: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. Stands on `V1_positive` and `V2_negative`"
        " (each side read gives `x ≤ u·y`, u the quotient of the absolute values) and `V6_nonzero_side` (a side"
        " that is not 0 gives no such bound). **The bound is rounded upward** (`Tableau.quotientUpward`), where"
        " the row has a plain quotient: the quotient to nearest can be below the exact one, and then `x ≤ u·y`"
        " fails at a point of the row with y = 1 (`V4_round_down_fails`; `0.7 / 0.1` to nearest is below 7),"
        " while a larger bound is still one because y is at least 0 (`V3_round_up`, `V7_needs_nonneg_y`). As"
        " built, where the row is silent: binary is an integer column whose bounds are exactly 0 and 1, as for"
        " the cover cuts; continuous is every column that is not an integer column; the entries counted are"
        " those that are not exactly 0; an equality at 0 is read on the side whose signs fit; a quotient that"
        " overflows gives none; the model must be the unscaled one (a precondition). 3 tests more: what is no"
        " variable upper bound, either side with the rounding, the lowest row."
        f" Red against a function that finds none: {red}; green: {green} (`cut19.4-*`)."
        f" The step took {seconds} s."
    ),
    5: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. Stands on `C1_lower`, `C2_upper`, `C3_vub`,"
        " `C4_vub_rounded` and `S1_continuous` (each replacement is the term in other variables, with t at"
        " least 0 where the bound holds, and the row keeps its slack). As built, where the row is silent:"
        " `substituteContinuous(_ base: MIRBase, x: [Double], lp: CompiledLP, vubs:, integer: [Bool]? = nil) ->"
        " ContinuousSubstitution?` (the flags are a parameter, so that a caller with many rows computes them"
        " once); the result is a type of its own, `ContinuousSubstitution` (integer columns and coefficients,"
        " continuous terms of kind `.lowerBound`, `.upperBound` or `.variableUpperBound(binary:bound:)`,"
        " `rhs`), which step 6 takes; tight is: the absolute value of `u·y* − x*` is at most 1e-6; a tie"
        " between the simple bounds goes to the lower one, and a column with one finite bound is measured from"
        " it wherever the point is; the binary of a bound that is used is an integer term whether the base"
        " holds it or not, its gains are summed to nearest in the base's order, and a coefficient that comes"
        " to exactly 0 is not stored; `nil` also where `rhs` or a gained coefficient is not finite. **One"
        " constant, in a file the group's line did not name:** `BranchAndBoundConstants.mirVubTightness = 1e-6`"
        " in `Sources/ZTronLPBranchAndBound/Constants.swift` (the literal lint wants the number there), read as"
        " `MIRCuts.vubTightness`. 3 tests more: a bound that is not tight, the nearer simple bound, the"
        " binary's gains."
        f" Red against a function that returns `nil`: {red}; green: {green} (`cut19.5-*`)."
        f" The step took {seconds} s."
    ),
    6: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. Stands on `I1_shift`, `I2_complement`,"
        " `I3_integer`, `I4_shift_nonneg`, `I4_complement_nonneg`, `I7_range`, `S2_integer` and `S3_slack_kept`"
        " (the last takes as given that the terms of one integer column are summed into one, which step 5"
        " does). As built: `substituteIntegers(_ row: ContinuousSubstitution, x:, lp:) -> SubstitutedRow?`; a"
        " tie goes to the shift; `upper` of a term is `U − L`, or `+∞`. **Two readings that are not the row's"
        " letter, both told to the owner:** (1) the bounds are rounded outward to integers, `L = ⌊xl⌋` and"
        " `U = ⌈xu⌉`: on integer bounds that is the row; on a bound that is not an integer it is what keeps x̄"
        " an integer, and at least 0 at the integer points a tolerance admits (`I5_fractional_bound`,"
        " `I6_inward_rounding_loses`); (2) \"`nil` on an infinite bound\" is read with §6.10's sentence (\"no"
        " finite bound on the side needed\"): a column with one finite bound is measured from that one wherever"
        " the point is, with `upper` `+∞`, and only a column without a finite bound gives `nil`. 2 tests more:"
        " a column with one bound, a bound that is not an integer. `substitutionPreservesTheSlack` also holds,"
        " at a second point within the bounds, every x̄ in [0, upper] and every t at least 0."
        f" Red against a function that returns `nil`: {red}; green: {green} (`cut19.6-*`), and in a release"
        " build, with the 30 models of step 1's test (`cut19-release.log`)."
        f" The step took {seconds} s."
    ),
}

note = {
    1: "IntegerEnumeration.mixedOptimum(of:limit:lp:) built; proof first: verification/lean/MIRSubstitution.lean (O3_optimum). nil also where an LP is neither optimal nor infeasible. The row's 1e-7 against BranchAndBound() is measured on the test's models, not promised by the default gap (1e-4).",
    2: "IntegerEnumeration.worstCutViolation built (O1_valid_iff, O2_needs_attains): +infinity where an assignment's activity has no minimum; nil where there is no number.",
    3: "MIRBase and MIRCuts.mirBases(row:lp:) built in the new Cuts/MIRCuts.swift (B1, B2): a row with an entry that is not finite gives no base.",
    4: "MIRCuts.variableUpperBounds(of:) built (V1, V2, V6): the bound is rounded upward with Tableau.quotientUpward (V3, V4), not the plain quotient.",
    5: "MIRCuts.substituteContinuous and ContinuousSubstitution built (C1 to C4, S1). One constant outside the group's Files line: BranchAndBoundConstants.mirVubTightness = 1e-6 in Constants.swift.",
    6: "MIRCuts.substituteIntegers and SubstitutedRow built (I1 to I7, S2, S3). Two readings told to the owner: integer bounds rounded outward (floor of xl, ceiling of xu); only a column with no finite bound gives nil, a column with one bound is measured from it.",
}

data = {"step": f"CUT-19.{k}", "cells": [{"old": anchor[k], "add": built[k]}], "note": note[k]}
if k == 5:
    data["replace"] = [{
        "old": "`Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift` (new). · *Design:* §6.10 · *Needs:* CUT-03, X-02",
        "new": "`Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift` (new); as built also `Sources/ZTronLPBranchAndBound/Constants.swift` (one constant, step 5). · *Design:* §6.10 · *Needs:* CUT-03, X-02",
    }]
assert "|" not in built[k], "a column separator in the cell text"
path = OUT / f"amend_cut19_{k}_built.json"
path.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n")
print(path)
