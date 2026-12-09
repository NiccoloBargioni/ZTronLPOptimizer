#!/bin/bash
# Self-test of Scripts/lint.sh. CI runs it next to the lint.
#
# Each case is a scratch tree holding one Swift file: a violation that the lint must reject,
# for the stated reason, or a look-alike that it must accept. The trees are made in a
# temporary directory and linted with `lint.sh <root>`; the package's own Sources/ and Tests/
# are not touched. A new spelling of a violation belongs here first, then in lint.sh.
set -uo pipefail

LINT="$(cd "$(dirname "$0")" && pwd)/lint.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
STATUS=0
REJECTED=0
ACCEPTED=0
CASE=0

# lint_file <path inside the tree> <content> [allowlist]: lints a tree holding that one file and,
# when a third argument is given, Scripts/tolerance-allowlist.txt with that content (a tree
# without it allows no tolerance literal); the output is left in OUTPUT and the exit status in RC.
lint_file() {
    CASE=$((CASE + 1))
    local ROOT="${WORK}/${CASE}"
    mkdir -p "${ROOT}/$(dirname "$1")"
    printf '%s\n' "$2" > "${ROOT}/$1"
    if [ $# -ge 3 ]; then
        mkdir -p "${ROOT}/Scripts"
        printf '%s\n' "$3" > "${ROOT}/Scripts/tolerance-allowlist.txt"
    fi
    OUTPUT="$(bash "${LINT}" "${ROOT}" 2>&1)"
    RC=$?
}

# printed <text>: whether the output holds every line of the text (one line or several).
printed() {
    local NEED
    while IFS= read -r NEED; do
        printf '%s\n' "${OUTPUT}" | grep -q -F -- "${NEED}" || return 1
    done <<< "$1"
}

# reject <message the lint must print: one line or several> <path> <content> [allowlist]
reject() {
    lint_file "${@:2}"
    if [ "${RC}" -eq 0 ]; then
        echo "lint-selftest: FAILED  not rejected ($1): $2" >&2
        printf '%s\n' "$3" | sed 's/^/    | /' >&2
        STATUS=1
    elif ! printed "$1"; then
        echo "lint-selftest: FAILED  rejected, but not with \"$1\": $2" >&2
        printf '%s\n' "$3" | sed 's/^/    | /' >&2
        printf '%s\n' "${OUTPUT}" | sed 's/^/    > /' >&2
        STATUS=1
    else
        REJECTED=$((REJECTED + 1))
    fi
}

# accept <what the case shows> <path> <content> [allowlist]
accept() {
    lint_file "${@:2}"
    if [ "${RC}" -ne 0 ]; then
        echo "lint-selftest: FAILED  rejected ($1): $2" >&2
        printf '%s\n' "$3" | sed 's/^/    | /' >&2
        printf '%s\n' "${OUTPUT}" | sed 's/^/    > /' >&2
        STATUS=1
    else
        ACCEPTED=$((ACCEPTED + 1))
    fi
}

# accept_noting <what the lint must print: one line or several> <what the case shows> <path>
# <content> [allowlist]: accepted, with those lines in the output.
accept_noting() {
    lint_file "${@:3}"
    if [ "${RC}" -ne 0 ] || ! printed "$1"; then
        echo "lint-selftest: FAILED  not accepted with \"$1\" ($2): $3" >&2
        printf '%s\n' "$4" | sed 's/^/    | /' >&2
        printf '%s\n' "${OUTPUT}" | sed 's/^/    > /' >&2
        STATUS=1
    else
        ACCEPTED=$((ACCEPTED + 1))
    fi
}

# finish <violations> <look-alikes>: the summary; the numbers are how many cases there are of
# each kind, so that a case cannot silently drop out.
finish() {
    echo "lint-selftest: ${REJECTED} violations rejected, ${ACCEPTED} look-alikes accepted"
    if [ "${STATUS}" -ne 0 ] || [ "${REJECTED}" -ne "$1" ] || [ "${ACCEPTED}" -ne "$2" ]; then
        echo "lint-selftest: FAILED ($1 rejections and $2 acceptances are expected)" >&2
        exit 1
    fi
    echo "lint-selftest: all cases pass"
}

UNSAFE="nonisolated(unsafe) is banned (rule C2)"
GLOBAL="global mutable variables are not allowed (rule C2)"
STATIC="stored static variables are global mutable state (rule C2)"
INVARIANT="@unchecked Sendable without an // INVARIANT: comment directly above it (rule C3)"
BLOCKING="(rule C6)"
LITERAL="raw tolerance literal"

# --- Look-alikes that are not violations ----------------------------------------------------------
accept "a computed static property" Sources/X/V.swift $'enum E {\n    static var limit: Int { 8 }\n    static var now: Bool {\n        limit == 8\n    }\n}'
accept "a protocol requirement and a member" Sources/X/V.swift $'protocol P { static var name: String { get } }\nstruct T { var member = 0 }'
accept "a member inside #if" Sources/X/V.swift $'struct T {\n    #if DEBUG\n    var debugOnly = 0\n    #endif\n}'
accept "braces in strings and comments" Sources/X/V.swift $'struct T {\n    let closing = "}"  // }\n    /* } */\n    var member = 0\n}'
accept "braces in a multi-line string" Sources/X/V.swift $'struct T {\n    let text = """\n        }}\n        var notCode = 0\n        """\n    var member = 0\n}'
accept "a local variable and a global constant" Sources/X/V.swift $'let constant = 1\nfunc f() -> Int {\n    var local = constant\n    local += 1\n    return local\n}'
accept "Task.sleep suspends" Sources/X/V.swift 'func f() async { try? await Task.sleep(nanoseconds: 1_000) }'
accept "synchronize is not sync" Sources/X/V.swift 'func f(_ defaults: UserDefaults) { defaults.synchronize() }'
accept "an invariant directly above" Sources/X/V.swift $'/// A box.\n// INVARIANT: immutable after init.\n@available(macOS 12, *)\nfinal class Box: @unchecked Sendable { let v = 0 }'
accept "an invariant above a conformance written over two lines" Sources/X/V.swift $'// INVARIANT: immutable after init.\nfinal class Box:\n    @unchecked Sendable { let v = 0 }'
accept "the rules written in a comment" Sources/X/V.swift $'// This type is not @unchecked Sendable and has no static var x = 0.\nstruct T {}'
accept "rule C2 is about library code" Tests/XTests/V.swift $'enum Counter {\n    @MainActor static var hits = 0\n}'

# --- Violations -----------------------------------------------------------------------------------
reject "${UNSAFE}" Sources/X/V.swift 'nonisolated(unsafe) var cache = 0'
reject "${UNSAFE}" Tests/XTests/V.swift 'nonisolated(unsafe) var cache = 0'
reject "${GLOBAL}" Sources/X/V.swift 'var plainGlobal = 0'
reject "${GLOBAL}" Sources/X/V.swift 'public var exportedGlobal = 0'
reject "${GLOBAL}" Sources/X/V.swift $'@MainActor\nvar attributeOnTheLineAbove = 0'
reject "${STATIC}" Sources/X/V.swift 'struct S1 { static var a = 0 }'
reject "${STATIC}" Sources/X/V.swift $'enum S5 {\n    static var e: () -> Int = { 0 }\n}'
reject "${INVARIANT}" Sources/X/V.swift 'final class U1: @unchecked Sendable { var v = 0 }'
reject "${BLOCKING}" Sources/X/V.swift 'func f() { let s = DispatchSemaphore(value: 0); s.wait() }'
reject "${BLOCKING}" Sources/X/V.swift 'func f() { let g = DispatchGroup(); g.wait() }'
reject "${BLOCKING}" Sources/X/V.swift 'func f(_ b: any MTLCommandBuffer) { b.waitUntilCompleted() }'
reject "${BLOCKING}" Sources/X/V.swift 'func f() { Thread.sleep(forTimeInterval: 1) }'
reject "${BLOCKING}" Sources/X/V.swift 'func f() { usleep(10) }'

# Cases are added above this line; the two numbers are how many there are of each kind.
reject "${GLOBAL}" Sources/X/V.swift 'public private(set) var setterGlobal = 0'
reject "${GLOBAL}" Sources/X/V.swift '@MainActor var isolatedGlobal = 0'
reject "${GLOBAL}" Sources/X/V.swift $'#if DEBUG\n    var indentedGlobal = 0\n#endif'
reject "${GLOBAL}" Sources/X/V.swift $'struct Before { var member = 0 }\n#if DEBUG\n    @MainActor public var isolatedIndentedGlobal = 0\n#endif'
reject "${STATIC}" Sources/X/V.swift 'struct S2 { static var b : Int = 0 }'
reject "${STATIC}" Sources/X/V.swift $'struct S3 {\n    static var c: Int\n        = 0\n}'
reject "${STATIC}" Sources/X/V.swift $'@MainActor enum S4 {\n    static var d: Int?\n}'
reject "${INVARIANT}" Sources/X/V.swift $'// INVARIANT: guards something else entirely\nstruct Other {}\nfinal class U2: @unchecked Sendable { var v = 0 }'
reject "${INVARIANT}" Sources/X/V.swift $'// INVARIANT: too far away.\n\nfinal class U3: @unchecked Sendable { var v = 0 }'
reject "${INVARIANT}" Sources/X/V.swift $'final class U4:\n    @unchecked\n    Sendable { var v = 0 }'
reject "${INVARIANT}" Tests/XTests/V.swift 'final class U5: @unchecked Sendable {}'
reject "${BLOCKING}" Tests/XTests/V.swift 'func f() { let s = DispatchSemaphore(value: 0); s.wait() }'
reject "${BLOCKING}" Tests/XTests/V.swift 'func f() { Thread.sleep(forTimeInterval: 1) }'
reject "${BLOCKING}" Sources/X/V.swift 'func f(_ b: any MTLCommandBuffer) { b.waitUntilScheduled() }'
reject "${BLOCKING}" Sources/X/V.swift $'func f() {\nsleep(1)\n}'
reject "${BLOCKING}" Sources/X/V.swift 'func f() { var t = timespec(); nanosleep(&t, nil) }'
reject "${BLOCKING}" Sources/X/V.swift 'func f() { _ = Darwin.sleep(1) }'
reject "${BLOCKING}" Sources/X/V.swift 'func f() { let c = NSCondition(); c.lock(); c.wait(); c.unlock() }'
reject "${BLOCKING}" Sources/X/V.swift 'func f() { DispatchQueue.global().sync { } }'
reject "${BLOCKING}" Sources/X/V.swift 'func f() { let l = NSLock(); l.lock(); l.unlock() }'

# Tolerance literals (D14). A scratch tree has no allowlist, so it allows no literal.
reject "${LITERAL}" Sources/X/V.swift 'func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 1e-9 }'
accept "a literal in a file named Constants.swift" Sources/X/Constants.swift $'enum XConstants {\n    /// Protects: near-equal values.\n    static let tolerance = 1e-9\n}'
accept "a literal in a comment line" Sources/X/V.swift $'// Two values within 1e-9 are equal.\n/* and 1e-9\n   1e-9 */\nfunc same(_ a: Int, _ b: Int) -> Bool { a == b }'
accept "a literal in the Tolerances type" Sources/X/V.swift $'public struct Tolerances {\n    public var harris: Double = 1e-9\n}\nextension Tolerances {\n    static let tight = 1e-12\n}'
accept "a literal in a string and in a trailing comment" Sources/X/V.swift 'let message = "below 1e-9" // not 1e-9'
# The review of group DEF-14 (its section C): each case below kills a lint that its five cases
# above let pass. The `Tolerances` exclusion ends at the brace that closes the type, and holds
# only at file scope; a line comment hides only what follows it; only files named exactly
# Constants.swift are left out; a `static let` is code like any other.
reject "${LITERAL} 2e-9 in Sources/X/V.swift" Sources/X/V.swift $'struct Tolerances {\n    var a = 1e-9\n}\nlet b = 2e-9\nfunc f() {\n}'
reject "${LITERAL} 1e-9 in Sources/X/V.swift" Sources/X/V.swift $'enum E {\n    struct Tolerances { let a = 1e-9 }\n}'
reject "${LITERAL} 1e-9 in Sources/X/V.swift" Sources/X/V.swift 'let a = 1e-9 // why'
reject "${LITERAL} 1e-9 in Sources/X/SimplexConstants.swift" Sources/X/SimplexConstants.swift 'let a = 1e-9'
reject "${LITERAL} 1e-9 in Sources/X/V.swift" Sources/X/V.swift $'struct S {\n    static let a = 1e-9\n}'
# The allowlist, compared per (file, literal). A pair over its allowance fails, with its count,
# the allowance and every line it is on; a tree without the allowlist allows 0.
reject "${LITERAL} 1e-9 in Sources/X/V.swift: 2 in the code, 1 on Scripts/tolerance-allowlist.txt"$'\n'"  Sources/X/V.swift:1"$'\n'"  Sources/X/V.swift:2" \
    Sources/X/V.swift $'let a = 1e-9\nlet b = 1e-9' $'Sources/X/V.swift\t1e-9\t1'
reject "${LITERAL} 1e-9 in Sources/X/V.swift: 1 in the code, 0 on Scripts/tolerance-allowlist.txt" Sources/X/V.swift 'let a = 1e-9'
# A pair at its allowance passes; under it, or gone from the code, it passes with a note.
accept "a pair at its allowance" Sources/X/V.swift $'let a = 1e-9\nlet b = 1e-9' $'Sources/X/V.swift\t1e-9\t2'
NOTE="lint: note: fewer tolerance literals than Scripts/tolerance-allowlist.txt allows"
accept_noting "${NOTE}"$'\n'"  Sources/X/V.swift 1e-9: 1 in the code, 2 allowed" "a pair under its allowance" \
    Sources/X/V.swift 'let a = 1e-9' $'Sources/X/V.swift\t1e-9\t2'
accept_noting "${NOTE}"$'\n'"  Sources/X/Gone.swift 1e-9: 0 in the code, 1 allowed" "a pair gone from the code" \
    Sources/X/V.swift 'let a = 0' $'Sources/X/Gone.swift\t1e-9\t1'
# `--write-tolerance-allowlist` counts only as the first argument: after the root it is ignored
# and the full lint runs (lint.sh's usage line), so a literal fails and no allowlist is written.
OPTION_TREE="${WORK}/option-tree"
mkdir -p "${OPTION_TREE}/Sources/X"
printf '%s\n' 'let a = 1e-9' > "${OPTION_TREE}/Sources/X/V.swift"
OPTION_OUTPUT="$(bash "${LINT}" "${OPTION_TREE}" --write-tolerance-allowlist 2>&1)"
if [ $? -eq 0 ] || ! printf '%s\n' "${OPTION_OUTPUT}" | grep -q -F -- "${LITERAL} 1e-9 in Sources/X/V.swift" ||
    [ -e "${OPTION_TREE}/Scripts/tolerance-allowlist.txt" ]; then
    echo "lint-selftest: FAILED  --write-tolerance-allowlist after the root is not ignored with the full lint run" >&2
    printf '%s\n' "${OPTION_OUTPUT}" | sed 's/^/    > /' >&2
    STATUS=1
else
    REJECTED=$((REJECTED + 1))
fi

# The specification (D12): a tree that has Scripts/spec-lint.py must have the specification file.
# Scripts/step.py is copied too, since lint.sh runs it with --check-order.
SPEC_TREE="${WORK}/spec-tree"
mkdir -p "${SPEC_TREE}/Sources/X" "${SPEC_TREE}/Scripts"
printf '%s\n' 'struct Fine {}' > "${SPEC_TREE}/Sources/X/V.swift"
cp "$(dirname "${LINT}")/spec-lint.py" "$(dirname "${LINT}")/step.py" "${SPEC_TREE}/Scripts/"
SPEC_OUTPUT="$(bash "${LINT}" "${SPEC_TREE}" 2>&1)"
if [ $? -eq 0 ] || ! printf '%s\n' "${SPEC_OUTPUT}" | grep -q -F -- 'SPECIFICATION-v0.2.md is missing'; then
    echo "lint-selftest: FAILED  a missing specification is not rejected (Scripts/spec-lint.py present)" >&2
    STATUS=1
else
    REJECTED=$((REJECTED + 1))
fi
cp "$(dirname "${LINT}")/../SPECIFICATION-v0.2.md" "${SPEC_TREE}/"
SPEC_OUTPUT="$(bash "${LINT}" "${SPEC_TREE}" 2>&1)"
if [ $? -ne 0 ]; then
    echo "lint-selftest: FAILED  rejected (the specification is present and passes)" >&2
    printf '%s\n' "${SPEC_OUTPUT}" | sed 's/^/    > /' >&2
    STATUS=1
else
    ACCEPTED=$((ACCEPTED + 1))
fi
finish 43 20
