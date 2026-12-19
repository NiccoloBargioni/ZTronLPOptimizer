#!/usr/bin/env python3
"""Writes the "built" amendment of a step of group CUT-20, for amend_step.py.
usage: python3 -I make_amend.py <k> "<red: N issues in M tests>" <seconds> "<green: N of N ...>" """
import json, pathlib, sys

k, red, seconds, green = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
OUT = pathlib.Path("/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/amendments")
LEAN = "`verification/lean/MIRRounding.lean`"

anchor = {
    1: "the relaxed row holds wherever the row does. | Fable 5.2 · xhigh",
    2: "to 1e-12; b′ = 3.99 gives `nil`. | Fable 5.2 · xhigh",
    3: "a term at a bound contributes none; equal coefficients appear once. | Fable 5.2 · xhigh",
    4: "a row with no violated cut returns `nil`. | Fable 5.2 · xhigh",
    5: "flipping one named column raises the efficacy and is kept. | Fable 5.2 · xhigh",
    6: "at y* = 5/6 gives `y₁ + y₂ + y₃ ≥ 3`. | Fable 5.2 · xhigh",
}

built = {
    1: (
        " Built 2026-12-18 by the session (Fable 5.2) with steps 2 to 6, in a scratch copy, tests first, each"
        " step's own cut of the files rehearsed there (stub, then final) and then applied step by step. A proof"
        f" first, by the owner's rule: {LEAN} (41 claims in sections R, M, D, K, U, T, written by an Opus 5.5 ·"
        " high sub-agent, compiled clean with the 4.36.0 binary, the statements read by the session, committed"
        " as a509d620); and an exact model in fractions before that (`handoff/redgreen-cut20/model/`). This"
        " step stands on `R1_drop` and `R2_relax` (the row without its terms of nonnegative coefficient holds"
        " wherever the row does, the t being at least 0) and `R4_not_conversely`. As built: `struct RelaxedRow`"
        " (the integer terms as they are, `slackTerms` of `(column, weight, kind)` with weight −c′, `rhs`);"
        " nothing is computed. A term stays when \"not c′ ≥ 0\": a coefficient of 0 with either sign is"
        " dropped, and one that is a NaN stays as a weight that is a NaN, for which step 2 gives no row. The"
        " row's 1,000 points are multiples of 1/8, so that every sum of the test is exact; 667 are points of"
        " the row and 227 of the relaxed row alone. 1 test more: what stays and what is dropped."
        f" Red against a function that returns a row without a term: {red}; green: {green}"
        f" (`handoff/redgreen-cut20/cut20.1-*`). The step took {seconds} s."
    ),
    2: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. Stands on `M3_cut` (the cut, for integers"
        " x̄ ≥ 0 and s ≥ 0), `M4_example` (the row's example), `M5_needs_integers`, `M6a_needs_nonneg_x`,"
        " `M6b_needs_nonneg_s`, `D1_divide` and `D5_stored_cut_implied`. As built: `struct MIRRow` holds the"
        " relaxed row's terms one for one, with `G_j` as the coefficient of an integer term and `ω_k` as the"
        " weight of a slack term (the row holds `−ω·t`), and ⌊β⌋; a coefficient of 0 stays a term. **Not the"
        " formula to nearest: every number is rounded to the side on which the row stored is implied by the"
        " relaxed row**, the house rule since CUT-05.12: b′/δ upward and its fraction upward; a′/δ downward and"
        " its fraction downward; `(f_j − f)/(1 − f)` downward; a weight upward; ⌊β⌋ exactly. The exact model"
        " found why before the code was written: the fraction of a quotient below 0 can be no double (−1e-20"
        " has the fraction 1 − 1e-20, which rounds to 1), and to nearest the coefficient then comes to"
        " `⌊ā⌋ + 1`, above the formula's; on `−1e-20·x̄₁ + x̄₂ ≤ 2.5` that leaves `x̄₂ ≤ 2`, which is not valid."
        " In the model, 138,028 rows of 153,405 tried had every number on its safe side, with at most 5e-16"
        " relative given away against the formula at the rounded f. **Two things that are not the row's"
        " letter:** (1) the window 0.05 ≤ f ≤ 0.95 is read on the computed f, which is not below the exact"
        " fraction: b′ = 3.95 is refused (the double 3.95 has a fraction above the double 0.95); (2) `nil` also"
        " for a δ that is not above 0 or not finite and where a number is not finite or a weight below 0. New"
        " helper `MIRCuts.quotientDownward`, the mirror of `Tableau.quotientUpward`. **Two constants in a file"
        " the group's line did not name:** `mirMinFraction` and `mirMaxFraction` in"
        " `Sources/ZTronLPBranchAndBound/Constants.swift`. 5 tests more: a divisor other than 1 with"
        " coefficients and a right-hand side below 0 (exact); the window and what is refused; seven rows whose"
        " formula to nearest is on the wrong side, with the expected numbers from exact fractions"
        " (`model/witness.py`); a fraction that is no double; the quotient rounded downward on 2,000 pairs."
        f" Red against a function that returns `nil` and a quotient to nearest: {red}; green: {green}"
        f" (`cut20.2-*`). The step took {seconds} s."
    ),
    3: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. No claim of validity: every δ > 0 gives a"
        " valid row or none (step 2); the list decides which rows are tried. As built: `struct MIRPoint`"
        " (`integer`: x̄* per integer term, `slack`: t* per slack term) is what `at:` takes, here and in steps"
        " 4 and 5; `divisors(_ r: RelaxedRow, at: MIRPoint)`. **\"Strictly between\" is read by exact"
        " comparisons of doubles, with no tolerance**, as the row has it: a value of 1e-12 counts, 0 does"
        " not; a term without an upper bound needs x̄* > 0 alone; a NaN is not between anything; a"
        " coefficient of 0 or one that is not finite gives no divisor. Among equal x̄* the term that comes"
        " first in the row is first. \"Equal to 1e-9 relative\" is relative to the larger of the two, and the"
        " divisor met first is the number returned; the relation is not transitive, and the list can depend"
        " on the order in which three near coefficients are met (a test has the case). **Two constants in"
        " `Constants.swift`:** `mirMaxDivisors` = 6 and `mirDivisorTolerance` = 1e-9. 2 tests more: which"
        " terms give a divisor; what counts as one divisor."
        f" Red against a function that returns no divisor: {red}; green: {green} (`cut20.3-*`)."
        f" The step took {seconds} s."
    ),
    4: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. No claim of validity beyond step 2's: the"
        " efficacies choose among valid rows and are computed to nearest. As built: `MIRRow.violation(at:)`"
        " (`Σ G·x̄* − Σ ω·t* − rhs`) and `MIRRow.efficacy(at:)` (the violation over `√(ΣG² + Σω²)`; `nil` where"
        " the norm is 0 or a number is not finite); `bestMIRRow(_ r: RelaxedRow, at: MIRPoint)`."
        " **Readings:** (1) \"the best one\" of the list is the divisor whose row has the highest efficacy,"
        " whatever its sign, among equal ones the larger δ; (2) its parts are that divisor over 2, over 4 and"
        " over 8, and a part replaces the holder only where its efficacy is strictly higher, which is \"ties"
        " to the larger δ\" there; (3) an efficacy of 0 or below is no answer; (4) **where no divisor of the"
        " list gives a row, nothing is divided and the answer is `nil`**, though a part of a divisor could"
        " give a violated row (`4x̄ ≤ 4.125` at 1.03125: δ = 4 is outside the window and δ = 2 gives"
        " `2x̄ ≤ 2`); the other reading is listed in §13.17, item 50, with a test that pins this one."
        " **One constant in `Constants.swift`:** `mirHalvings` = 2, 4, 8. 4 tests more: the measures; the"
        " more efficacious of two divisors from either place of the list; the two ties (two divisors that"
        " round `−x̄₁ + 1.5x̄₂ + 1.75x̄₃ ≤ 0.75` to the same row, and a divisor whose half gives twice its"
        " row); no divisor with a row."
        f" Red against a function that returns `nil` and measures that return nothing: {red}; green: {green}"
        f" (`cut20.4-*`). The step took {seconds} s."
    ),
    5: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. Stands on `K1_complement` (the row in the"
        " other variable), `K2_range` (x̄′ = R − x̄ is an integer at least 0 where x̄ ≤ R), `K4_twice`,"
        " `K5_multiple` and `K5_cut_coefficient` (a term at a multiple of the divisor gives the same cut both"
        " ways). As built: `complemented(_ r:term:at:)` turns one term (coefficient negated, `complemented`"
        " turned over, `a′·R` off the right-hand side, held to second order and stored not below the exact"
        " one; the point's value R − x̄*), and `complementationPass(_ r:at:)` returns the row, the point and"
        " the best rounding after the pass. A row without a violated rounding counts as efficacy 0, so a"
        " change can give a row its first rounding. **One refusal that the row does not name:** a term is"
        " turned only where its `upper` is below 2⁵³; there it is the range U − L exactly, and from 2⁵³ on it"
        " can be a double below the range, which would put x̄′ below 0 at a point of the problem"
        " (`K3_range_below_loses`). A term without an upper bound cannot be turned. **One constant in"
        " `Constants.swift`:** `mirComplementationGain` = 1e-9. The row's test also holds, on each random row,"
        " that what comes back is the best rounding of the row returned at the point returned, that a turned"
        " term was strictly between its bounds and has its coefficient negated and its value mirrored, and"
        " that the efficacy rose by more than 1e-9 where a term was turned: of the 200 rows 127 have a"
        " violated rounding after the pass, 57 gained from it and 72 terms were turned (50 rows: 31, 13, 18)."
        " 3 tests more: one term turned and turned back, and what cannot be turned; the side of a turned row"
        " rounded upward (`0.1x̄ ≤ 0.3` with R = 3: −2⁻⁵⁵, where to nearest gives −2⁻⁵⁴); what the pass"
        " leaves alone."
        f" Red against a pass that turns nothing: {red}; green: {green} (`cut20.5-*`), and in a release build"
        f" with the 200 rows (`cut20-release.log`). The step took {seconds} s."
    ),
    6: (
        " Built 2026-12-18 by the session (Fable 5.2), as step 1. Stands on `U1_integer`, `U2_slack`,"
        " `U3_same_violation` (the cut and its row are violated by the same amount at every point),"
        " `U4_stored` and `U5a_direct` to `U5d_violation` (the row's fixed-charge example, also directly)."
        " As built: `mirCut(base:x:lp:vubs:integer:)`, the last parameter as in CUT-19.5;"
        " `point(of:x:lp:)` reads x̄* and t* from a point of the problem; `cut(of:lp:)` is the way back:"
        " each integer term on its column with `G·L` or `G·U` to the side (L = ⌊xl⌋, U = ⌈xu⌉ read from the"
        " problem again), each slack term on its column with `ω·xl` or `ω·xu` to the side, a variable upper"
        " bound with `−ω·bound` on its binary; the side is held to second order and stored not below the"
        " exact one, and a binary reached by several terms has their sum stored not above it. The cut comes"
        " back uncleaned, with efficacy 0: `Cut.clean` is the caller's (CUT-22). `nil` where a step gives"
        " nothing, for a cut without a term, and where a column reached by several terms can be below 0."
        " `CutFamily.mir`; `Cuts.mir`, `false` by default and in `.none`, a new initializer parameter after"
        " `knapsackCover`; `Cut.clean` part 3 is an exhaustive switch that relaxes `.gomory` and `.mir`."
        " **Files the group's line did not name:** `Cuts/CutPool.swift` (the rank of `.mir` in `precedes`,"
        " after the cover cuts: the switch there is exhaustive) and"
        " `Tests/ZTronLPBranchAndBoundTests/BranchAndBoundTests.swift` (`CutOptionsTests` asked that every"
        " family be on by default). **On the row's 100 random rows:** at the points of CUT-19.6's cases,"
        " which are inside their rows, no rounding of the whole process is violated; the test takes each side"
        " also at that point with its continuous columns on their bounds and the side moved to the activity"
        " there, as at a vertex: 4,932 roundings compared in both spaces, 1,258 of them violated, 185 cuts of"
        " the whole process on the 400 rows. **Validity by enumeration**, which the row does not ask before"
        " CUT-21.6: on the small mixed models of CUT-19.1 every cut of `mirCut` at the optimum of the"
        " relaxation is violated there and by no point of the model (30 cuts on 34 models in a release"
        " build, 23 of them with equality at a point; the largest violation 8.9e-16). **What is not built:**"
        " an allowance for points that a solver admits with a tolerance (`T1_vub_tolerance`,"
        " `T2_tolerance`, `T3_plain_cut_fails`): the cut is for exact points, and the 1e-9 of `Cut.clean` is"
        " all there is; §13.17, item 50. 8 tests more: a slack back onto its column and its binary (`2x −"
        " 4y + z ≤ 2`, by hand and by the oracle); the way back term by term; the coefficient of a binary"
        " rounded downward; what gives no cut; the enumeration; the family and its switch; the relaxation"
        " of a `.mir` cut."
        f" Red against a function that returns `nil` and a `clean` that leaves a `.mir` cut as it is: {red};"
        f" green: {green} (`cut20.6-*`), and in a release build (`cut20-release.log`)."
        f" The step took {seconds} s."
    ),
}

note = {
    1: "RelaxedRow and MIRCuts.relaxed built; proof first: verification/lean/MIRRounding.lean (R1, R2). A term stays when not c' >= 0, so a NaN stays as a NaN weight.",
    2: "MIRRow and MIRCuts.mirRow built (M3, D5): every number rounded to the side that keeps the stored row implied, not the formula to nearest; the window is read on the computed fraction. Constants mirMinFraction, mirMaxFraction in Constants.swift.",
    3: "MIRPoint and MIRCuts.divisors built: strictly between by exact comparisons, no tolerance. Constants mirMaxDivisors, mirDivisorTolerance in Constants.swift.",
    4: "MIRRow.violation/efficacy and MIRCuts.bestMIRRow built. Reading: where no divisor of the list gives a row nothing is halved (pinned by a test; listed in 13.17 item 50). Constant mirHalvings in Constants.swift.",
    5: "MIRCuts.complemented and complementationPass built (K1 to K5): a term is turned only where its upper is below 2^53. Constant mirComplementationGain in Constants.swift.",
    6: "MIRCuts.point, cut(of:lp:) and mirCut built (U1 to U5); CutFamily.mir, Cuts.mir (false), Cut.clean relaxes .mir as .gomory. Outside the group's Files line: CutPool.swift (rank), BranchAndBoundTests.swift (CutOptionsTests). No allowance for points admitted with a tolerance (T1 to T3): open, 13.17 item 50.",
}

data = {"step": f"CUT-20.{k}", "cells": [{"old": anchor[k], "add": built[k]}], "note": note[k]}
assert "|" not in built[k], "a column separator in the cell text"
path = OUT / f"amend_cut20_{k}_built.json"
path.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n")
print(path)
