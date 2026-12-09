#!/bin/bash
# Lint greps of the specification's concurrency rules (§12.1). CI runs this; it reports every
# rule that is broken and exits non-zero if there is one. Scripts/lint-selftest.sh holds a
# violation of each kind that this script must reject, and the look-alikes it must accept.
#
#   C2  no global mutable variables in library code (Sources/): a `var` at file scope,
#       whatever its attributes, modifiers or indentation, and a stored `static var`
#   C2  `nonisolated(unsafe)` is banned (Sources/ and Tests/)
#   C3  every `@unchecked Sendable` is listed and must carry an `// INVARIANT:` comment
#       directly above its declaration (Sources/ and Tests/)
#   C6  no blocking primitive (Sources/ and Tests/): DispatchSemaphore, DispatchGroup,
#       NSCondition, a lock, a blocking `sleep`, a blocking command-buffer wait, or a
#       synchronous dispatch onto a queue
#   D12 the specification file passes Scripts/spec-lint.py, and the step order written in
#       Scripts/step.py is the one that §12.2 gives (skipped only for a tree without
#       Scripts/spec-lint.py; with it, a missing specification fails)
#   D14 no floating literal with a negative exponent (`1e-9`) in the code of Sources/ outside
#       the files named Constants.swift and any file-scope `struct Tolerances` or `extension
#       Tolerances` (in any target), beyond what Scripts/tolerance-allowlist.txt allows per
#       file and literal
#
# `--write-tolerance-allowlist` runs no rule: it writes Scripts/tolerance-allowlist.txt, the
# table of the floating literals with a negative exponent (`1e-9`) in the code of Sources/,
# outside the files named Constants.swift and any file-scope `struct Tolerances` or `extension
# Tolerances` (§13.14, DEF-14), and exits 0. The allowlist only shrinks: when it exists and the
# code holds a literal it does not allow, the mode writes nothing and exits 1.
set -uo pipefail

# Usage: Scripts/lint.sh [--write-tolerance-allowlist] [package-root]; by default the package
# this script belongs to. The option counts only as the first argument: after the root it is
# ignored, and the full lint runs.
WRITE_ALLOWLIST=0
if [ "${1:-}" = "--write-tolerance-allowlist" ]; then
    WRITE_ALLOWLIST=1
    shift
fi
ROOT="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "${ROOT}" || exit 2
if [ ! -d Sources ] && [ ! -d Tests ]; then
    echo "lint: neither Sources/ nor Tests/ under ${ROOT}" >&2
    exit 2
fi
STATUS=0

fail() {
    echo "lint: $1" >&2
    STATUS=1
}

# code <pattern> [directory…]: the lines of the Swift sources under the directories (Sources/
# when none is given) that match the pattern, as file:line:text. Comment-only lines are not
# code. A directory that the tree does not have is skipped.
code() {
    local PATTERN="$1"
    shift
    [ $# -gt 0 ] || set -- Sources
    grep -rn --include='*.swift' -E "${PATTERN}" "$@" 2>/dev/null | grep -v -E '^[^:]+:[0-9]+:[[:space:]]*//' || true
}

# STRIP_CODE: the head of an awk program that reads a Swift file and leaves in `line` the code
# of the current line, with block comments, multi-line string literals, string literals and line
# comments removed; the program's own rules follow it.
STRIP_CODE='
    {
        line = $0
        # A multi-line string literal: its lines are text, not code.
        if (inText) {
            at = index(line, "\"\"\"")
            if (at == 0) next
            line = substr(line, at + 3)
            inText = 0
        }
        # Block comments.
        while (1) {
            if (inComment) {
                at = index(line, "*/")
                if (at == 0) { line = ""; break }
                line = substr(line, at + 2)
                inComment = 0
            }
            at = index(line, "/*")
            if (at == 0) break
            rest = substr(line, at + 2)
            stop = index(rest, "*/")
            if (stop == 0) { line = substr(line, 1, at - 1); inComment = 1; break }
            line = substr(line, 1, at - 1) " " substr(rest, stop + 2)
        }
        at = index(line, "\"\"\"")
        if (at > 0) { line = substr(line, 1, at - 1); inText = 1 }
        gsub(/"([^"\\]|\\.)*"/, "\"\"", line)
        sub(/\/\/.*$/, "", line)
    }
'

# --- D14: the table of tolerance literals ---------------------------------------------------------
ALLOWLIST="Scripts/tolerance-allowlist.txt"
# tolerance_literals: every floating literal with a negative exponent (`1e-9`, `2.5E-12`) in the
# code of the Swift files under Sources/, one per line as file<TAB>literal<TAB>line. Files named
# Constants.swift are left out, and so are the declarations `struct Tolerances` and `extension
# Tolerances` at file scope, from their first line to the brace that closes them.
tolerance_literals() {
    find Sources -name '*.swift' ! -name 'Constants.swift' 2>/dev/null | LC_ALL=C sort | while IFS= read -r FILE; do
        awk -v FILE="${FILE}" "${STRIP_CODE}"'
            {
                if (depth == 0 && line ~ /^[[:space:]]*((@[A-Za-z_][A-Za-z0-9_.]*(\([^)]*\))?|public|package|internal|fileprivate|private)[[:space:]]+)*(struct|extension)[[:space:]]+Tolerances([^A-Za-z0-9_]|$)/) {
                    inTolerances = 1
                    opened = 0
                }
                if (!inTolerances) {
                    rest = " " line
                    while (match(rest, /[^A-Za-z0-9_.][0-9][0-9_]*(\.[0-9][0-9_]*)?[eE]-[0-9][0-9_]*/)) {
                        print FILE "\t" substr(rest, RSTART + 1, RLENGTH - 1) "\t" FNR
                        rest = substr(rest, RSTART + RLENGTH)
                    }
                }
                opens = gsub(/\{/, "{", line)
                depth += opens - gsub(/\}/, "}", line)
                if (depth < 0) depth = 0
                # The declaration ends at the brace that brings the depth back to 0, on its own
                # first line too (`extension Tolerances: P {}`); before its first `{` it goes on.
                if (inTolerances) {
                    if (opens > 0) opened = 1
                    if (opened && depth == 0) inTolerances = 0
                }
            }
        ' "${FILE}"
    done
}
# tolerance_table: the literals counted per file, as the allowlist holds them: sorted lines
# file<TAB>literal<TAB>count.
tolerance_table() {
    tolerance_literals | awk -F '\t' '{ count[$1 "\t" $2]++ } END { for (key in count) print key "\t" count[key] }' | LC_ALL=C sort
}
# The write mode only shrinks an allowlist that exists: a pair (file, literal) that it does not
# hold, or holds with a smaller count, is refused, and nothing is written. Only a tree without
# the allowlist gets its first table whole.
if [ "${WRITE_ALLOWLIST}" -eq 1 ]; then
    TABLE="$(tolerance_table)"
    if [ -f "${ALLOWLIST}" ]; then
        GROWN="$(awk -F '\t' '
            FNR == NR { if (NF == 3) allowed[$1 "\t" $2] = $3; next }
            NF == 3 && $3 + 0 > allowed[$1 "\t" $2] + 0 { print "  " $1 " " $2 ": " $3 " in the code, " allowed[$1 "\t" $2] + 0 " allowed" }
        ' "${ALLOWLIST}" <(printf '%s\n' "${TABLE}"))"
        if [ -n "${GROWN}" ]; then
            echo "lint: ${ALLOWLIST} not written: it only shrinks (rule D14), and the code holds more of these literals than it allows; name them in the target's Constants.swift or use Tolerances:" >&2
            printf '%s\n' "${GROWN}" >&2
            exit 1
        fi
    fi
    mkdir -p "$(dirname "${ALLOWLIST}")" || exit 2
    { [ -z "${TABLE}" ] || printf '%s\n' "${TABLE}"; } > "${ALLOWLIST}" || exit 2
    echo "lint: wrote ${ALLOWLIST}: $(wc -l < "${ALLOWLIST}" | tr -d ' ') pairs (file, literal), $(tolerance_literals | wc -l | tr -d ' ') literals"
    exit 0
fi

# --- C2: nonisolated(unsafe) ------------------------------------------------------------------
HITS="$(grep -rn --include='*.swift' -F 'nonisolated(unsafe)' Sources Tests 2>/dev/null || true)"
if [ -n "${HITS}" ]; then
    fail "nonisolated(unsafe) is banned (rule C2):"
    echo "${HITS}" >&2
fi

# --- C2: global mutable variables --------------------------------------------------------------
# A `var` declared at file scope is a global. File scope is brace depth 0, counted over the
# code of each file with block comments, multi-line string literals, string literals and line
# comments removed, so that a global is found behind any attribute (`@MainActor var`), any
# modifier (`public private(set) var`) and any indentation (inside `#if`), and a member of a
# type never is. (The Swift 6 language mode rejects a global that is not isolated to a global
# actor; it accepts one that is, and that one is global mutable state all the same.)
file_scope_vars() {
    find Sources -name '*.swift' 2>/dev/null | sort | while IFS= read -r FILE; do
        awk -v FILE="${FILE}" "${STRIP_CODE}"'
            {
                if (depth == 0 && line ~ /^[[:space:]]*((@[A-Za-z_][A-Za-z0-9_.]*(\([^)]*\))?|public|package|internal|fileprivate|private|nonisolated|weak|unowned)(\([a-z]+\))?[[:space:]]+)*var[[:space:]]+[A-Za-z_`]/) {
                    print FILE ":" FNR ":" $0
                }
                depth += gsub(/\{/, "{", line) - gsub(/\}/, "}", line)
                if (depth < 0) depth = 0
            }
        ' "${FILE}"
    done
}
# The column-0 pattern stays as a second net: it does not depend on the brace count.
COLUMN0_VAR='^((@[A-Za-z_][A-Za-z0-9_.]*(\([^)]*\))?|public|package|internal|fileprivate|private|nonisolated|weak|unowned)(\([a-z]+\))?[[:space:]]+)*var[[:space:]]+[A-Za-z_`]'
HITS="$( { file_scope_vars; code "${COLUMN0_VAR}"; } | sort -u)"
if [ -n "${HITS}" ]; then
    fail "global mutable variables are not allowed (rule C2):"
    echo "${HITS}" >&2
fi
# A stored `static var` is a global too. A computed one has its `{` on the line of its name and
# no `=` before it; a stored one has an initializer (`=` before any `{`) or no `{` on that line
# at all (`static var x: Int?`, or an initializer on the next line).
STATIC_VAR='static[[:space:]]+var[[:space:]]+[A-Za-z_`][A-Za-z0-9_`]*[[:space:]]*((:[^={]*)?=[^=]|[^{]*$)'
HITS="$(code "${STATIC_VAR}")"
if [ -n "${HITS}" ]; then
    fail "stored static variables are global mutable state (rule C2):"
    echo "${HITS}" >&2
fi

# --- C3: @unchecked Sendable -------------------------------------------------------------------
# `@unchecked` has one use, so the attribute alone is searched for: the conformance may be
# written over several lines. The invariant must be stated in the comment block that ends on
# the line before the declaration (the line with `class`, `struct`, `enum`, `actor` or
# `extension`, at most four lines above the attribute); a comment that belongs to a
# neighbouring declaration does not count.
# invariant_above <file> <line of the attribute>
invariant_above() {
    awk -v TARGET="$2" '
        { text[NR] = $0 }
        END {
            first = TARGET
            for (k = TARGET; k >= 1 && k > TARGET - 5; k--) {
                if (text[k] ~ /(^|[^A-Za-z0-9_])(class|struct|enum|actor|extension)[[:space:]]/) { first = k; break }
            }
            found = 0
            for (k = first - 1; k >= 1 && text[k] ~ /^[[:space:]]*(\/\/|@)/; k--) {
                if (text[k] ~ /\/\/ INVARIANT:/) found = 1
            }
            exit(found ? 0 : 1)
        }
    ' "$1"
}
echo "@unchecked Sendable occurrences (rule C3):"
COUNT=0
while IFS= read -r HIT; do
    [ -z "${HIT}" ] && continue
    FILE="${HIT%%:*}"
    REST="${HIT#*:}"
    LINE="${REST%%:*}"
    COUNT=$((COUNT + 1))
    echo "  ${FILE}:${LINE}"
    if ! invariant_above "${FILE}" "${LINE}"; then
        fail "${FILE}:${LINE}: @unchecked Sendable without an // INVARIANT: comment directly above it (rule C3)"
    fi
done <<EOF
$(code '@unchecked' Sources Tests)
EOF
echo "  ${COUNT} in total"

# --- C6: blocking primitives -------------------------------------------------------------------
# `sleep` is the blocking call when it is called bare or on Thread, Darwin, Glibc or
# Foundation; `Task.sleep` suspends and is what the package uses.
for PATTERN in \
    'DispatchSemaphore' 'DispatchGroup' 'NSCondition' \
    'NS(Recursive)?Lock|os_unfair_lock|OSAllocatedUnfairLock|pthread_(mutex|rwlock|cond)_' \
    'waitUntil(Completed|Scheduled)' \
    '(^|[^A-Za-z0-9_.])(u|nano)?sleep[[:space:]]*\(' \
    '(Thread|Darwin|Glibc|Foundation)\.(u|nano)?sleep' \
    '\.sync[[:space:]]*(\{|\(|$)' \
    ; do
    HITS="$(grep -rn --include='*.swift' --include='*.metal' -E "${PATTERN}" Sources Tests 2>/dev/null || true)"
    if [ -n "${HITS}" ]; then
        fail "blocking primitive matching /${PATTERN}/ (rule C6):"
        echo "${HITS}" >&2
    fi
done

# --- D14: raw tolerance literals ---------------------------------------------------------------
# The table is recomputed and compared with the allowlist, which only shrinks (the write mode
# refuses to grow it; a line added by hand is seen only in the file's diff): a pair (file,
# literal) that it does not hold, or holds with a smaller count, fails; a pair whose count went
# down, or that is gone, is a note to write the allowlist again. A tree without the allowlist
# allows no literal.
ALLOWED=""
[ -f "${ALLOWLIST}" ] && ALLOWED="$(cat "${ALLOWLIST}")"
TABLE="$(tolerance_table)"
OVER="$(awk -F '\t' '
    FNR == NR { if (NF == 3) allowed[$1 "\t" $2] = $3; next }
    NF == 3 && $3 + 0 > allowed[$1 "\t" $2] + 0 { print $1 "\t" $2 "\t" $3 "\t" allowed[$1 "\t" $2] + 0 }
' <(printf '%s\n' "${ALLOWED}") <(printf '%s\n' "${TABLE}"))"
if [ -n "${OVER}" ]; then
    LINES="$(tolerance_literals)"
    while IFS="$(printf '\t')" read -r FILE LITERAL FOUND ALLOWS; do
        fail "raw tolerance literal ${LITERAL} in ${FILE}: ${FOUND} in the code, ${ALLOWS} on ${ALLOWLIST} (rule D14); name it in the target's Constants.swift or use Tolerances:"
        printf '%s\n' "${LINES}" | awk -F '\t' -v FILE="${FILE}" -v LITERAL="${LITERAL}" '$1 == FILE && $2 == LITERAL { print "  " $1 ":" $3 }' >&2
    done <<EOF
${OVER}
EOF
fi
UNDER="$(awk -F '\t' '
    FNR == NR { if (NF == 3) found[$1 "\t" $2] = $3; next }
    NF == 3 && $3 + 0 > found[$1 "\t" $2] + 0 { print "  " $1 " " $2 ": " found[$1 "\t" $2] + 0 " in the code, " $3 " allowed" }
' <(printf '%s\n' "${TABLE}") <(printf '%s\n' "${ALLOWED}"))"
if [ -n "${UNDER}" ]; then
    echo "lint: note: fewer tolerance literals than ${ALLOWLIST} allows; write it again with Scripts/lint.sh --write-tolerance-allowlist:"
    printf '%s\n' "${UNDER}"
fi

# --- D12: the specification file ----------------------------------------------------------------
# A tree without Scripts/spec-lint.py (the scratch trees of lint-selftest.sh) has no specification
# to check. A tree with it must have SPECIFICATION-v0.2.md: a deleted or renamed file fails.
if [ -f "${ROOT}/Scripts/spec-lint.py" ]; then
    if [ ! -f "${ROOT}/SPECIFICATION-v0.2.md" ]; then
        fail "SPECIFICATION-v0.2.md is missing, Scripts/spec-lint.py has nothing to check (DEF-12)"
    else
        SPEC_OUT="$(python3 -I "${ROOT}/Scripts/spec-lint.py" "${ROOT}/SPECIFICATION-v0.2.md" 2>&1)" ||
            { fail "SPECIFICATION-v0.2.md does not pass Scripts/spec-lint.py (DEF-12):"; echo "${SPEC_OUT}" >&2; }
        ORDER_OUT="$(python3 -I "${ROOT}/Scripts/step.py" --spec "${ROOT}/SPECIFICATION-v0.2.md" --check-order 2>&1)" ||
            { fail "the step order of Scripts/step.py is not §12.2's (DEF-12):"; echo "${ORDER_OUT}" >&2; }
    fi
fi

if [ "${STATUS}" -eq 0 ]; then
    echo "lint: all rules hold"
fi
exit "${STATUS}"
