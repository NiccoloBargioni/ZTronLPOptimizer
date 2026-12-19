#!/usr/bin/env python3
"""Writes the "built" amendment of a step of group CUT-21, for amend_step.py.
usage: python3 -I make_amend.py <k> "<red: N issues in M tests of T>" <seconds> "<green: N of N pass>" <lean commit>"""
import json, pathlib, sys

k, red, seconds, green, commit = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5]
OUT = pathlib.Path("/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/amendments")
LEAN = "`verification/lean/MIRAggregation.lean`"

anchor = {
    1: "fractions 0.4, 0.5, 0.9 order as 0.5, 0.4, 0.9. | Fable 5.2 · xhigh",
    2: "without it, the 1.5 one; every column at a bound gives `nil`. | Fable 5.2 · xhigh",
    3: "an equality always qualifies, by one of its two sides. | Fable 5.2 · xhigh",
    4: "equals `slack(base) + multiplier × slack(row)` to 1e-9 at random points. | Fable 5.2 · xhigh",
    5: "is found on at least 10 (debug 2); the test prints the count. | Fable 5.2 · xhigh",
    6: "`worstCutViolation` of every cut is at most 1e-7; two runs return equal cuts. | Fable 5.2 · high",
}

built = {
    1: (
        " Built 2026-12-18 by the session (Fable 5.2) with steps 2 to 6, after group CUT-20 had ended: in a"
        " scratch copy, tests first, each step's own cut of the files rehearsed there (stub, then final) and"
        " then applied step by step. A proof first, by the owner's rule: an exact model in fractions"
        f" (`handoff/redgreen-cut21/model/aggregate.py`), then {LEAN} (33 claims in sections A, S, E, written"
        " by an Opus 5.5 · high sub-agent, compiled clean with the 4.36.0 binary, the statements read by the"
        f" session, committed as {commit}). Nothing of validity rests on this step: every base it returns is a"
        " side of a row (`B1_bases_hold`). As built: `MIRCuts.slack(of:at:)`, `isTight(_:at:)`,"
        " `fractionality(_:)` and `startRows(lp:x:integer:)`. **Readings beyond the row's letter** (§13.17,"
        " item 51): fractional is more than 1e-6 from an integer (the default integrality tolerance; the row"
        " gives no number); a base counts by its most fractional integer column; \"ties\" are read on the"
        " distance counted in whole multiples of 1e-9, as the Gomory round does, so that 1.4 and 0.4 tie though"
        " their doubles differ; of one row the upper side comes before the lower; tight has one side (a side"
        " that the point violates is tight); the flags can be handed in (`integer:`). **Two constants in a file"
        " the group's line did not name:** `mirRowTightness` and `mirMinFractionality` in"
        " `Sources/ZTronLPBranchAndBound/Constants.swift`. 5 tests more: both sides of an equality and the"
        " side of a ranged row; the two limits of 1e-6 from both sides; equally fractional rows; the flags and"
        f" a point that is not finite. Red against functions that return nothing: {red}; green: {green}"
        f" (`handoff/redgreen-cut21/cut21.1-*`). The step took {seconds} s."
    ),
    2: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. Nothing of validity rests on this step. As"
        " built: `MIRCuts.columnToCancel(_:x:lp:integer:)`: among the base's columns that are not flagged"
        " integer, have a coefficient that is not 0 and are more than 1e-6 (absolute) from both bounds, the"
        " largest `min(x* − xl, xu − x*)`; the comparison is strict in ascending column order, which keeps the"
        " lower column of a tie and of two free columns. **A reading to decide** (§13.17, item 51): the bounds"
        " are the simple ones, so a column on its variable upper bound is cancelled all the same, though the"
        " substitution of `mirCut` measures it from that bound. **One constant in a file the group's line did"
        " not name:** `mirBoundDistance`. 5 tests more: the nearer bound and the ties; the limit of 1e-6 at"
        " both bounds; columns with one bound; what is skipped; the column on its variable bound."
        f" Red against a function that returns `nil`: {red}; green: {green} (`cut21.2-*`). The step took"
        f" {seconds} s."
    ),
    3: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. Stands on `A3_positive_iff` (the multiplier"
        " is above 0 exactly where the two coefficients have opposite signs), `A4_one_side` (an equality"
        " qualifies by one side and not by both) and `S5a_residue_sign` to `S5d_residue_sign`. As built:"
        " `MIRCuts.side(ofRow:upper:lp:)`, `coefficient(of:in:)` and `partner(for:in:used:x:lp:)`; among equal"
        " counts of entries the lower row. **Not the quotient to nearest: the multiplier is rounded to a"
        " side.** With the multiplier as a double the column keeps a residue `a_base + multiplier·a_row`, which"
        " step 4 drops for a price that a bound of the column pays: the lower bound for a residue that is at"
        " least 0, the upper for one that is at most 0. So the quotient is rounded to the side on which the"
        " residue has the sign of a bound the column has, the lower one where it has both, and to nearest on a"
        " free column. The exact model found the reason before the code was written: of 30,000 random"
        " aggregations, the multiplier to nearest left 13,795 without a base that is implied, the rounded one"
        " 9,760, every one of them with a free column. A row whose multiplier is not finite or not above 0"
        " does not qualify. 3 tests more: the sides of an equality, of an inequality and of a ranged row for"
        " both signs of the base; the rounding of the multiplier, with the residues' signs checked by one fused"
        f" multiply-add; a quotient that overflows. Red against functions that return `nil`: {red}; green:"
        f" {green} (`cut21.3-*`). The step took {seconds} s."
    ),
    4: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. Stands on `A1_combine`, `A2_cancels`,"
        " `A5_slack`, `A7_aggregate_holds` (the aggregate in exact arithmetic) and `S1_round_down` to"
        " `S8c_no_lower_bound`, of which `S6_stored_base_implied` and `S7_whole_step` are the claim. **Two"
        " things that are not the row's letter:** (1) the function returns `MIRBase?`; (2) **it is not the sum"
        " to nearest: every number is stored on the side on which the base stored is implied by the base, the"
        " row's side and the bounds of the columns, in doubles**, the house rule since CUT-05.12. Each"
        " coefficient `a_j + multiplier·r_j` is held to second order; one that is a double is stored as it is;"
        " one that is not is stored downward on a column with a lower bound and upward on a column with an"
        " upper bound alone, and the right-hand side pays the distance between the two doubles times the part"
        " of the bound on the wrong side of 0, which is nothing on a column that is at least 0. The residue of"
        " the cancelled column is dropped the same way (nothing where it is exactly 0, as with data of 0 and"
        " ±1). `nil` where a number that was rounded sits on a column without the bound that pays for it (a"
        " free column: `S8a_free_residue` to `S8c_no_lower_bound` show that no price exists), and for a"
        " multiplier that is not above 0, a base or a row without the column, a row without the side that"
        " cancels. \"Removed exactly\" is so read: the column is not in the result, and what its residue could"
        " be worth is on the right-hand side. 7 tests more: the lot-sizing step and the sides of an equality"
        " (exact); the merge; the prices of a lower bound, of an upper bound and of both, with every number"
        " worked in units of 2⁻⁵⁶; a free column; a residue of unknown sign; what gives no aggregate."
        f" Red against a function that returns the base as it is: {red}; green: {green} (`cut21.4-*`). The"
        f" step took {seconds} s."
    ),
    5: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. Stands on step 4's claim by induction over"
        " the rows added, on `mirCut` (CUT-20), and for the example on `E1_aggregate` to `E6_two_periods`. As"
        " built: `MIRCuts.aggregatedMIRCuts(start:x:lp:vubs:integer:)`, `start` being one element of"
        " `startRows`; the cuts are returned as `mirCut` gives them (not cleaned, efficacy 0), in the order"
        " found. **Readings to decide** (§13.17, item 51): where the farthest column has no row the"
        " aggregation ends, and the next farthest is not tried; two bases of one aggregation can give the same"
        " cut, which is then returned twice. **Two constants in a file the group's line did not name:**"
        " `mirMaxAggregation` and `mirMinViolation`. The row's test counts a cut as one that needs an"
        " aggregation when it comes from an aggregated base, holds at every point of the model by the mixed"
        " enumeration, and is violated at some point of each of the six models that keep one row alone:"
        " MEASURED. 5 tests more: the cut of one aggregation and of two through the stock, by"
        " hand; a chain of rows that pins the limit of 4 from both sides and the rows used; the threshold of"
        f" 1e-6; the next farthest column. Red against a function that returns the start row's own cut: {red};"
        f" green: {green} (`cut21.5-*`). The step took {seconds} s."
    ),
    6: (
        " Built 2026-12-18 by the session (Fable 5.2 · high), as step 1. A test alone, with its generator:"
        " 2 to 5 integer columns (the first binary, at most 128 assignments), 2 to 4 continuous ones of every"
        " kind of bound, on two models of three a variable upper bound on the binary, 2 to 4 rows built around"
        " a mixed point. MEASURED. The oracle reads a violation to 1e-7: it sees a wrong side, sign or"
        " multiplier and not a rounding the wrong way, for which the exact model and the proofs stand."
        f" Red against step 4's aggregate without the row's right-hand side: {red}; green: {green}"
        f" (`cut21.6-*`). The step took {seconds} s."
    ),
}

FILES_OLD = ("*Files:* `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`."
             " · *Design:* §6.10 · *Needs:* CUT-20")
FILES_NEW = ("*Files:* `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`;"
             " as built also `Sources/ZTronLPBranchAndBound/Constants.swift` (five registry entries) and"
             " `verification/lean/MIRAggregation.lean`. · *Design:* §6.10 · *Needs:* CUT-20")

measured = sys.argv[6] if len(sys.argv) > 6 else None
text = built[k]
if "MEASURED" in text:
    assert measured, "this step's text needs the measured sentence as the sixth argument"
    text = text.replace("MEASURED.", measured)
data = {"step": f"CUT-21.{k}", "cells": [{"old": anchor[k], "add": text}]}
if k == 1: data["replace"] = [{"old": FILES_OLD, "new": FILES_NEW}]
path = OUT / f"amend_cut21_{k}_built.json"
path.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n")
print(path)
