#!/bin/bash
# The self-test of check_solution.py (SPECIFICATION-v0.2 §13.4, rows DEF-04.1 to DEF-04.5), on
# the files of selftest/, all written by hand:
#
#   Scripts/miplib/selftest-check.sh        prints `50 of 50` and exits 0
#
# A case is one run of the checker, and what it prints is compared with a file whose numbers were
# worked out by hand, so a checker that reads, evaluates or judges something else turns it red:
#   36  the points: 18 of them, each on its model in the free layout (m<k>.mps) and on the same
#       model in the fixed layout (m<k>-fixed.mps: the fields at columns 2, 5, 15, 25, 40 and 50,
#       some set names blank). The checker prints the one line of <point>.json (the reasons, the
#       objective, the largest excess of each kind and where) and exits 0 for an accepted point,
#       1 for a rejected one. For each of the six reasons to reject there is an accepted point
#       and one that is rejected for that reason alone; where the rule has a limit, the accepted
#       point lies just inside it and the rejected one just outside (the numbers are below), on
#       both sides for a bound, a row and the objective.
#    6  what the reader makes of m1, m2 and m3 in both layouts: the lines of --dump that
#       m<k>.expected has (all of them for m1, the constant and the rows for m2, the columns for m3).
#    8  files that are not read: exit 2, nothing but one line, and it names the place.
# The files of the last ten cases are those of selftest/more. They came after the group review of
# DEF-04, for broken checkers that the 40 before them let through (test_rep_def04c_selftest.py
# has these checkers).
# A case that fails prints what was asked and what came; the exit code is 1 when one failed.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
T="${HERE}/selftest"
PYTHON="$(python3 -I -c 'import sys; print(sys.executable)')"  # once: `python3` may be a script that looks for it (pyenv)
passed=0
total=0

run() {  # run <argument>...: the output of the checker (both streams) in OUT, its exit code in CODE
    OUT="$("${PYTHON}" -I "${HERE}/check_solution.py" "$@" 2>&1)"
    CODE=$?
}

case_is() {  # case_is <name> <0 when it passed>
    total=$((total + 1))
    if [ "$2" -eq 0 ]; then passed=$((passed + 1)); else echo "FAILED $1: exit ${CODE}: ${OUT}"; fi
}

point() {  # point <exit code> <model>-<name>: selftest/<model>-<name>.sol on <model> in both layouts
    local layout
    for layout in "" "-fixed"; do
        run "${T}/${2%%-*}${layout}.mps" "${T}/$2.sol"
        [ "${CODE}" -eq "$1" ] && [ "${OUT}" = "$(cat "${T}/$2.json")" ]
        case_is "$2.sol on ${2%%-*}${layout}.mps, wanted exit $1 and $2.json" $?
    done
}

dump() {  # dump <model>: the lines of --dump whose first word is one of <model>.expected, in both layouts
    local layout got
    for layout in "" "-fixed"; do
        run --dump "${T}/$1${layout}.mps"
        got="$(printf '%s\n' "${OUT}" | awk 'NR == FNR { kind[$1] = 1; next } $1 in kind' "${T}/$1.expected" -)"
        [ "${CODE}" -eq 0 ] && [ "${got}" = "$(cat "${T}/$1.expected")" ]
        case_is "--dump $1${layout}.mps, wanted $1.expected" $?
    done
}

refused() {  # refused <text> <argument>...: exit 2 and one line that holds the text
    local text="$1"
    shift
    run "$@"
    [ "${CODE}" -eq 2 ] && [ "$(printf '%s\n' "${OUT}" | wc -l)" -eq 1 ] && [[ "${OUT}" == *"${text}"* ]]
    case_is "$*, wanted exit 2 and one line with: ${text}" $?
}

# bound, above: `up` has the upper bound -4. -3.999997 is 3e-6 over it and accepted (the limit is
# 1e-6 * 4); -3.999995 is 5e-6 over it.
point 0 m3-good
point 1 m3-bound
# bound, below: `lo` has the lower bound 1.5. 1.4999986 is 1.4e-6 under it and accepted (the limit
# is 1e-6 * 1.5); 1.4999984 is 1.6e-6 under it.
point 0 m3-low-good
point 1 m3-low-bound
# row, above: l2 is 4 y <= 20. y = 5.000004 is 1.6e-5 over and accepted (the limit is 1e-6 * 20);
# y = 5.000006 is 2.4e-5 over.
point 0 m2-good
point 1 m2-row
# row, below: e2 is 0.4 y >= 1.75. y = 4.374996 is 1.6e-6 under and accepted (the limit is
# 1e-6 * 1.75); y = 4.374995 is 2e-6 under.
point 0 m2-low-good
point 1 m2-low-row
# integrality: x2 = 0.9999991 is 9e-7 from 1 and accepted (the limit is 1e-6); 0.999998 is 2e-6
# from it. The row c3 = 0 is missed by 0.3 of that, inside its limit.
point 0 m1-near
point 1 m1-integrality
# objective: that of m2-good is 3.499994. The header 3.499996 is 2e-6 above it and accepted (the
# limit is 1e-6 * 3.499996); 3.49999 is 4e-6 below, and 3.499998 is 4e-6 above, the side that
# flatters a maximization.
point 1 m2-objective
point 1 m2-objective-high
# unknown name: one more line, `z9 1`.
point 0 m1-good
point 1 m1-unknown-name
# missing column: the line of `fr` is taken out; the header is the objective without it.
point 1 m3-missing-column

dump m1
dump m2
dump m3

# a bound type that is not read; a line of data that starts in its first character; a point cut
# inside a line; a point that is not there
refused "m3-sc.mps line 12: " --dump "${T}/m3-sc.mps"
refused "m1-section.mps line 13: " --dump "${T}/m1-section.mps"
refused "m1-cut.sol line 6: " "${T}/m1.mps" "${T}/m1-cut.sol"
refused "m1-nowhere.sol: " "${T}/m1.mps" "${T}/m1-nowhere.sol"

T="${HERE}/selftest/more"
# m4 has a second N row, which is not the objective, and a coefficient 1D3. `a` has the upper bound
# 1000. 1000.0005 is 5e-4 over it and accepted: the limit is 1e-6 * 1000, whatever the lower bound,
# 1. `big` is 1000 a + b >= 1000000. 999999 is 1 under it and accepted, exactly at the limit, which is
# that of the side and not 1e-6 * 999999.
point 0 m4-good
# objective, with a reported value of 0: 9e-7 is accepted (the limit is 1e-6, never 0) and 2e-6 is
# not. The value of `a` in the accepted point has 500 characters, the most that are read.
point 0 m4-zero-good
point 1 m4-zero-objective

# a value given twice; a second reported objective; a number of 501 characters; a second set of bounds
refused "m4-twice.sol line 5: b is given twice" "${T}/m4.mps" "${T}/m4-twice.sol"
refused 'm4-two-objectives.sol line 2: a second `# objective` line' "${T}/m4.mps" "${T}/m4-two-objectives.sol"
refused "m4-long.sol line 3: the number " "${T}/m4.mps" "${T}/m4-long.sol"
refused "m4-two-sets.mps line 15: a second set in BOUNDS" --dump "${T}/m4-two-sets.mps"

echo "${passed} of ${total}"
[ "${passed}" -eq "${total}" ]
