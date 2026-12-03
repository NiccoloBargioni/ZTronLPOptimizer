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
set -uo pipefail

# Usage: Scripts/lint.sh [package-root]; by default the package this script belongs to.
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
        awk -v FILE="${FILE}" '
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
