#!/bin/bash
# Self-test of Scripts/spec-lint.py. CI runs it next to the lint.
#
# The specification is copied into a temporary directory and broken in one way per case: a gap
# in the step numbers, a row of two cells, an unknown name in a Needs field, a cycle of needs,
# a reference to a section that does not exist. The lint must exit 1 and print the line that
# names the defect; the unmodified copy must pass. The specification itself is not touched.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
LINT="${HERE}/spec-lint.py"
SPEC="${1:-${HERE}/../SPECIFICATION-v0.2.md}"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
STATUS=0
REJECTED=0
PREFIX=""
CASE=0

# mutate <edit>: writes the broken copy to ${WORK}/<case>.md. Every edit replaces text that must
# be in the file exactly once, so that a change to the specification cannot make a case vacuous.
mutate() {
    CASE=$((CASE + 1))
    python3 -I - "${SPEC}" "${WORK}/${CASE}.md" "$@" <<'PY'
import sys
source, target, old, new = sys.argv[1:5]
text = open(source, encoding="utf-8").read()
if text.count(old) != 1:
    sys.exit("selftest: the text to break occurs %d times, not once: %r" % (text.count(old), old))
open(target, "w", encoding="utf-8").write(text.replace(old, new))
PY
}

# row_of <step id>: the whole line of that step's row in the specification.
row_of() {
    grep -F -- "| $1 |" "${SPEC}" | head -n 1
}

# expect <what the case shows> <text the lint must print>: lints the broken copy.
expect() {
    local OUTPUT RC
    OUTPUT="$(python3 -I "${LINT}" "${WORK}/${CASE}.md" 2>&1)"
    RC=$?
    if [ "${RC}" -ne 1 ]; then
        echo "spec-lint-selftest: FAILED  exit ${RC}, not 1 ($1)" >&2
        STATUS=1
    elif ! printf '%s\n' "${OUTPUT}" | grep -q -F -- "$2"; then
        echo "spec-lint-selftest: FAILED  rejected, but not with \"$2\" ($1)" >&2
        printf '%s\n' "${OUTPUT}" | sed 's/^/    > /' >&2
        STATUS=1
    else
        REJECTED=$((REJECTED + 1))
        echo "${PREFIX}rejected: $1"
    fi
}

if ! python3 -I "${LINT}" "${SPEC}" > "${WORK}/base.out" 2>&1; then
    echo "spec-lint-selftest: FAILED  the unmodified specification does not pass the lint" >&2
    sed 's/^/    > /' "${WORK}/base.out" >&2
    exit 1
fi

# 1. a gap in the step numbers: the row of X-01.3 is renumbered X-01.4
ROW="$(row_of X-01.3)"
mutate "${ROW}" "${ROW/| X-01.3 |/| X-01.4 |}"
expect "a gap in step numbers (X-01.3 missing)" "expected step X-01.3, found X-01.4"

# 2. a row of two cells
ROW="$(row_of X-01.2)"
mutate "${ROW}" "| X-01.2 | only two cells |"
expect "a row of two cells (X-01.2)" "row X-01.2 has 2 cells, not 5"

# 3. an unknown name in Needs: BEN-02's header names BEN-01 and a group that does not exist
HEAD_LINE="$(grep -n -F '##### BEN-02 ' "${SPEC}" | head -n 1 | cut -d: -f1)"
FILES_LINE="$(sed -n "$((HEAD_LINE + 1))p" "${SPEC}")"
mutate "${FILES_LINE}" "${FILES_LINE}, NOPE-99"
expect "an unknown name in Needs (BEN-02 names NOPE-99)" "NOPE-99, which is not a group or gate of the overview"

# 4. a cycle: X-01 needs X-02 and X-02 needs X-01
H1="$(grep -n -F '##### X-01 ' "${SPEC}" | head -n 1 | cut -d: -f1)"
H2="$(grep -n -F '##### X-02 ' "${SPEC}" | head -n 1 | cut -d: -f1)"
L1="$(sed -n "$((H1 + 1))p" "${SPEC}")"
L2="$(sed -n "$((H2 + 1))p" "${SPEC}")"
mutate "${L1}" "${L1/\*Needs:\* nothing/*Needs:* X-02}"
python3 -I - "${WORK}/${CASE}.md" "${L2}" "${L2/\*Needs:\* nothing/*Needs:* X-01}" <<'PY'
import sys
path, old, new = sys.argv[1:4]
text = open(path, encoding="utf-8").read()
assert text.count(old) == 1
open(path, "w", encoding="utf-8").write(text.replace(old, new))
PY
expect "a cycle of needs (X-01 and X-02)" "cycle in needs: X-01 -> X-02 -> X-01"

# 5. a reference to a section that does not exist
mutate "## 1. Purpose and scope" "## 1. Purpose and scope (see §99.9)"
expect "a reference to a missing section (§99.9)" "reference §99.9 names no heading"

# The cases below came out of the review of DEF-12; they print `also rejected:` / `accepted:`, so that
# the five lines `rejected:` above stay the five of the row DEF-12.4.
ALSO=0
PREFIX="also "

# 6. a raw `|` inside a code span of a row (GitHub splits the cell there)
ROW="$(row_of X-01.2)"
mutate "${ROW}" "${ROW/ | / | \`a|b\` }"
expect "a raw pipe inside a code span (X-01.2)" "a raw \`|\` inside a code span"
ALSO=$((ALSO + 1))

# 7. a split step with a gap in its letters (X-01.2a, X-01.2c)
ROW="$(row_of X-01.2)"
mutate "${ROW}" "${ROW/| X-01.2 |/| X-01.2a |}"$'\n'"${ROW/| X-01.2 |/| X-01.2c |}"
expect "a gap in the letters of a split step (X-01.2c without X-01.2b)" "expected step X-01.2b, found X-01.2c"
ALSO=$((ALSO + 1))

# 8. a split step is accepted, and counts once (X-01.2a, X-01.2b)
ROW="$(row_of X-01.2)"
mutate "${ROW}" "${ROW/| X-01.2 |/| X-01.2a |}"$'\n'"${ROW/| X-01.2 |/| X-01.2b |}"
if python3 -I "${LINT}" "${WORK}/${CASE}.md" > "${WORK}/split.out" 2>&1 && grep -q -F -- "952 steps" "${WORK}/split.out"; then
    echo "accepted: a split step (X-01.2a, X-01.2b), counted once"
else
    echo "spec-lint-selftest: FAILED  a split step is not accepted" >&2
    sed 's/^/    > /' "${WORK}/split.out" >&2
    STATUS=1
fi

if [ "${STATUS}" -ne 0 ] || [ "${REJECTED}" -ne $((5 + ALSO)) ]; then
    echo "spec-lint-selftest: FAILED (${REJECTED} of $((5 + ALSO)) cases rejected as expected)" >&2
    exit 1
fi
echo "spec-lint-selftest: all 5 cases and ${ALSO} more behaved as expected, the unmodified file passes"
exit 0
