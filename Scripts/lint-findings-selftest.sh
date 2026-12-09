#!/bin/bash
# The open findings of the closing review of group DEF-14 against rule D14 of Scripts/lint.sh
# (verification/implementation/handoff/review-def14/report.md, sections A and B), one case each.
#
# Each case states what should hold and builds its own scratch tree, as Scripts/lint-selftest.sh
# does; the package's own Sources/ and Scripts/ are not touched. A case that fails is a finding
# that still stands. The script exits 1 while any finding stands and names each one; it is kept
# apart from lint-selftest.sh so that the lint's own self-test stays green. When a finding is
# repaired its case passes here, and can move to lint-selftest.sh.
set -uo pipefail

LINT="$(cd "$(dirname "$0")" && pwd)/lint.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
STANDING=()
HOLDING=0
CASE=0
TAB="$(printf '\t')"
LITERAL="raw tolerance literal"

# tree <path inside the tree> <content> [allowlist]: a new scratch tree holding that one file,
# and Scripts/tolerance-allowlist.txt with the given content when there is a third argument;
# its root is left in ROOT.
tree() {
    CASE=$((CASE + 1))
    ROOT="${WORK}/${CASE}"
    mkdir -p "${ROOT}/$(dirname "$1")"
    printf '%s\n' "$2" > "${ROOT}/$1"
    if [ $# -ge 3 ]; then
        mkdir -p "${ROOT}/Scripts"
        printf '%s\n' "$3" > "${ROOT}/Scripts/tolerance-allowlist.txt"
    fi
}

# lint [option]: lints ROOT; the output is left in OUTPUT and the exit status in RC.
lint() {
    OUTPUT="$(bash "${LINT}" "$@" "${ROOT}" 2>&1)"
    RC=$?
}

# verdict <finding> <what should hold> <holds: 0 or 1>
verdict() {
    if [ "$3" -eq 1 ]; then
        HOLDING=$((HOLDING + 1))
    else
        STANDING+=("$1")
        echo "lint-findings: STANDS  $1: $2" >&2
        printf '%s\n' "${OUTPUT}" | sed 's/^/    > /' >&2
    fi
}

# must_reject <finding> <what should hold> <path> <content> [allowlist]: the lint fails with
# a raw tolerance literal.
must_reject() {
    tree "${@:3}"
    lint
    local HOLDS=0
    [ "${RC}" -ne 0 ] && printf '%s\n' "${OUTPUT}" | grep -q -F -- "${LITERAL}" && HOLDS=1
    verdict "$1" "$2" "${HOLDS}"
}

# must_accept <finding> <what should hold> <path> <content> [allowlist]: the lint passes.
must_accept() {
    tree "${@:3}"
    lint
    local HOLDS=0
    [ "${RC}" -eq 0 ] && HOLDS=1
    verdict "$1" "$2" "${HOLDS}"
}

# --- A1: a Tolerances declaration closed on its own line ends there ---------------------------
# Each literal after it must be reported: in a function, at file scope, inside a later braced
# type written over several lines, and after that type.
tree Sources/X/V.swift $'extension Tolerances: CustomStringConvertible {}\nfunc f() -> Double { 1e-9 }\nlet g = 2e-9\nstruct S {\n    let h = 3e-9\n}\nlet k = 4e-9'
lint
HOLDS=0
if [ "${RC}" -ne 0 ]; then
    HOLDS=1
    for VALUE in 1e-9 2e-9 3e-9 4e-9; do
        printf '%s\n' "${OUTPUT}" | grep -q -F -- "${LITERAL} ${VALUE} in Sources/X/V.swift" || HOLDS=0
    done
fi
verdict A1 "every literal after a one-line \`extension Tolerances: P {}\` is reported (1e-9, 2e-9, 3e-9, 4e-9)" "${HOLDS}"

# --- B1: the allowlist only shrinks ----------------------------------------------------------------
# A tree whose allowlist is committed; a new literal is added to the code; then the write mode
# runs, and the lint after it. What should hold: the new literal does not end accepted. Either
# the write mode refuses to add a pair the committed allowlist does not hold (it exits non-zero),
# or the lint fails on such a pair: either repair passes.
tree Sources/X/V.swift 'let a = 1e-9' "Sources/X/V.swift${TAB}1e-9${TAB}1"
git -C "${ROOT}" init -q
git -C "${ROOT}" add -A
git -C "${ROOT}" -c user.name=lint-findings -c user.email=lint-findings@localhost -c commit.gpgsign=false commit -q -m committed
printf '%s\n' 'let g = 2e-9' > "${ROOT}/Sources/X/W.swift"
lint --write-tolerance-allowlist
WRITE_RC=${RC}
WRITE_OUTPUT="${OUTPUT}"
lint
OUTPUT="$(printf '%s\n' "write mode (exit ${WRITE_RC}):" "${WRITE_OUTPUT}" "lint (exit ${RC}):" "${OUTPUT}")"
HOLDS=0
{ [ "${WRITE_RC}" -ne 0 ] || [ "${RC}" -ne 0 ]; } && HOLDS=1
verdict B1 "a literal new to the committed allowlist is not accepted after --write-tolerance-allowlist" "${HOLDS}"

# --- A2 to A5: literals the scan misses --------------------------------------------------------------
must_reject A2 "a literal right after the closed-range operator ... is reported" \
    Sources/X/V.swift 'let r = 0.0...1e-9'
must_reject A3 "a literal in a string interpolation is reported" \
    Sources/X/V.swift 'let s = "\(1e-9)"'
must_reject A4 "a /* inside a string opens no comment: the literal on the next line is reported" \
    Sources/X/V.swift $'let s = "/*"\nlet a = 1e-9'
must_reject A5-miss "a raw string ending in a backslash ends there: the literal after it is reported" \
    Sources/X/V.swift 'let p = #"\"#; let a = 1e-9; let q = "x"'

# --- A5 to A7: text that is not a literal in code --------------------------------------------------
must_accept A5-false-hit "a literal inside a raw string is text, not code" \
    Sources/X/V.swift 'let s = #"a "1e-9" b"#'
must_accept A6 "a literal inside a nested block comment is not code" \
    Sources/X/V.swift 'let a = 0 /* x /* y */ 1e-9 */'
must_accept A7 "an identifier with a non-ASCII letter (π1e) minus 9 is no literal" \
    Sources/X/V.swift 'let π1e = 1.0; let a = π1e-9'

# --- B2, B3: the allowlist's own lines --------------------------------------------------------------
# B2: a pair written twice does not raise its allowance (the lint fails, whether it rejects the
# duplicate line or keeps the first count): four literals, allowed once, then 99 times.
tree Sources/X/V.swift $'let a = 1e-9\nlet b = 1e-9\nlet c = 1e-9\nlet d = 1e-9' \
    "Sources/X/V.swift${TAB}1e-9${TAB}1"$'\n'"Sources/X/V.swift${TAB}1e-9${TAB}99"
lint
HOLDS=0
[ "${RC}" -ne 0 ] && HOLDS=1
verdict B2 "a pair listed twice on the allowlist does not let more literals through than its first line" "${HOLDS}"

# B3: a file whose path holds a tab keeps its literal in the allowlist's key: after the write
# mode allows 1e-9 there, the same file with 1e-3 instead is not allowed (the write mode may
# instead refuse such a path, exiting non-zero).
DIRECTORY="Sources/X${TAB}Y"
tree "${DIRECTORY}/V.swift" 'let a = 1e-9'
lint --write-tolerance-allowlist
WRITE_RC=${RC}
printf '%s\n' 'let a = 1e-3' > "${ROOT}/${DIRECTORY}/V.swift"
lint
OUTPUT="$(printf '%s\n' "write mode exit ${WRITE_RC}; lint exit ${RC}:" "${OUTPUT}")"
HOLDS=0
{ [ "${WRITE_RC}" -ne 0 ] || [ "${RC}" -ne 0 ]; } && HOLDS=1
verdict B3 "in a file whose path holds a tab, a literal the allowlist does not name is not allowed" "${HOLDS}"

echo "lint-findings: ${#STANDING[@]} findings stand, ${HOLDING} cases hold"
if [ "${#STANDING[@]}" -ne 0 ]; then
    echo "lint-findings: FAILED, standing: ${STANDING[*]}" >&2
    exit 1
fi
echo "lint-findings: no finding stands"
