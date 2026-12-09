#!/bin/bash
# The mutants behind the green tests written for the closing review of group DEF-14 (test gaps
# of its sections B, C and E). Each mutant is measured twice: against the tests as they were
# before (does it survive?) and with the new ones (is it killed?). Everything runs in copies
# under a scratch directory, never in the checkout's Sources/ or Scripts/.
#
#   bash verification/implementation/handoff/redgreen-def14/review-mutants.sh <scratch directory>
#
# Writes review-mutants.tsv beside this script: mutant, what it changes, old tests, new tests
# ("survives" when the suite passes with the mutant, "killed" when it fails).
#   - Lint mutants (M0 to M12): Scripts/lint.sh mutated; the old tests are
#     review-mutants-old-lint-selftest.sh (Scripts/lint-selftest.sh before the review's cases),
#     the new ones Scripts/lint-selftest.sh.
#   - Swift mutants (S0 to S6): Tolerances.scaled(by:) in Sources/ZTronLPCore/Solve/Strategy.swift
#     mutated, in a scratch package holding ZTronLPCore alone with SolveTypesTests.swift and its
#     fixtures; the old tests are SolveTypesTests.swift without the review's tests (cut out by
#     their first and last markers), the new ones the checkout's file.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "${HERE}/../../../.." && pwd)"
SCRATCH="${1:?usage: review-mutants.sh <scratch directory>}"
mkdir -p "${SCRATCH}"
SCRATCH="$(cd "${SCRATCH}" && pwd)"
TABLE="${HERE}/review-mutants.tsv"
printf 'mutant\twhat it changes\told tests\tnew tests\n' > "${TABLE}"

# mutate <file> <old text> <new text>: replaces the one occurrence; fails if it is not exactly one.
mutate() {
    python3 -I -c '
import sys
path, old, new = sys.argv[1:4]
text = open(path).read()
if text.count(old) != 1:
    sys.exit("mutate: %d occurrences in %s of: %s" % (text.count(old), path, old))
open(path, "w").write(text.replace(old, new))
' "$1" "$2" "$3"
}

verdict() { if [ "$1" -eq 0 ]; then echo survives; else echo killed; fi; }

# --- Lint mutants --------------------------------------------------------------------------------
lint_mutant() {
    local NAME="$1" WHAT="$2"
    shift 2
    local TREE="${SCRATCH}/lint/${NAME}"
    rm -rf "${TREE}"
    mkdir -p "${TREE}/Scripts"
    cp "${REPO}/Scripts/lint.sh" "${REPO}/Scripts/lint-selftest.sh" "${REPO}/Scripts/spec-lint.py" \
        "${REPO}/Scripts/step.py" "${TREE}/Scripts/"
    cp "${HERE}/review-mutants-old-lint-selftest.sh" "${TREE}/Scripts/lint-selftest.old.sh"
    cp "${REPO}/SPECIFICATION-v0.2.md" "${TREE}/"
    while [ $# -gt 0 ]; do
        mutate "${TREE}/Scripts/lint.sh" "$1" "$2" || exit 2
        shift 2
    done
    bash "${TREE}/Scripts/lint-selftest.old.sh" > "${TREE}/old.txt" 2>&1
    local OLD=$?
    bash "${TREE}/Scripts/lint-selftest.sh" > "${TREE}/new.txt" 2>&1
    local NEW=$?
    printf '%s\t%s\t%s\t%s\n' "${NAME}" "${WHAT}" "$(verdict ${OLD})" "$(verdict ${NEW})" | tee -a "${TABLE}"
}

TOL_LINE='if (depth == 0 && line ~ /^[[:space:]]*((@[A-Za-z_][A-Za-z0-9_.]*(\([^)]*\))?|public|package|internal|fileprivate|private)[[:space:]]+)*(struct|extension)[[:space:]]+Tolerances'
lint_mutant M0 "none (the lint as it is)"
lint_mutant M1 "the Tolerances exclusion never ends" \
    $'                    else if (opened) inTolerances = 0\n' ''
lint_mutant M2 "a Tolerances type is left out at any depth" \
    "${TOL_LINE}" "${TOL_LINE/depth == 0 && /}"
lint_mutant M3 "every line holding // is skipped" \
    '                if (!inTolerances) {' '                if (!inTolerances && $0 !~ /\/\//) {'
lint_mutant M4 "allowlist counts ignored (a listed pair is allowed any count)" \
    'NF == 3 && $3 + 0 > allowed[$1 "\t" $2] + 0 {' 'NF == 3 && !(($1 "\t" $2) in allowed) {'
lint_mutant M5 "every file named *Constants.swift is left out" \
    "! -name 'Constants.swift'" "! -name '*Constants.swift'"
lint_mutant M6 "every line holding static let is skipped" \
    '                if (!inTolerances) {' '                if (!inTolerances && line !~ /static let/) {'
lint_mutant M7 "the allowlist is never read (every tree allows nothing)" \
    '[ -f "${ALLOWLIST}" ] && ALLOWED="$(cat "${ALLOWLIST}")"' ':'
lint_mutant M8 "a pair at its allowance fails (>= for >)" \
    'NF == 3 && $3 + 0 > allowed[$1 "\t" $2] + 0 {' 'NF == 3 && $3 + 0 >= allowed[$1 "\t" $2] + 0 {'
lint_mutant M9 "a pair over its allowance fails without its lines" \
    $'        printf \'%s\\n\' "${LINES}" | awk' $'        true || printf \'%s\\n\' "${LINES}" | awk'
lint_mutant M10 "the note for a pair under its allowance or gone is not printed" \
    'if [ -n "${UNDER}" ]; then' 'if false; then'
lint_mutant M11 "the failure gives 0 as the allowance whatever the allowlist holds" \
    'print $1 "\t" $2 "\t" $3 "\t" allowed[$1 "\t" $2] + 0 }' 'print $1 "\t" $2 "\t" $3 "\t" 0 }'
lint_mutant M12 "--write-tolerance-allowlist is honoured after the root too" \
    $'ROOT="${1:-$(cd' $'if [ "${2:-}" = "--write-tolerance-allowlist" ]; then WRITE_ALLOWLIST=1; set -- "$1"; fi\nROOT="${1:-$(cd'

# --- Swift mutants of Tolerances.scaled(by:) -----------------------------------------------------
PACKAGE="${SCRATCH}/corepkg"
rm -rf "${PACKAGE}"
mkdir -p "${PACKAGE}/Sources" "${PACKAGE}/Tests/ZTronLPCoreTests/Support" "${PACKAGE}/deps"
cp -R "${REPO}/Sources/ZTronLPCore" "${PACKAGE}/Sources/"
cp -R "${REPO}/.build/checkouts/swift-atomics" "${PACKAGE}/deps/"
rm -rf "${PACKAGE}/deps/swift-atomics/.git"
cp "${REPO}/Tests/ZTronLPCoreTests/Support/TestModels.swift" "${PACKAGE}/Tests/ZTronLPCoreTests/Support/"
cat > "${PACKAGE}/Package.swift" <<'PKG'
// swift-tools-version: 6.0
// Scratch package of review-mutants.sh: ZTronLPCore alone, with SolveTypesTests and its fixtures.
import PackageDescription
let swiftSettings: [SwiftSetting] = [.swiftLanguageMode(.v6)]
let package = Package(
    name: "CoreMutants",
    platforms: [.macOS(.v12)],
    dependencies: [.package(path: "deps/swift-atomics")],
    targets: [
        .target(
            name: "ZTronLPCore", dependencies: [.product(name: "Atomics", package: "swift-atomics")],
            swiftSettings: swiftSettings),
        .testTarget(name: "ZTronLPCoreTests", dependencies: ["ZTronLPCore"], swiftSettings: swiftSettings),
    ]
)
PKG
NEW_TESTS="${REPO}/Tests/ZTronLPCoreTests/SolveTypesTests.swift"
OLD_TESTS="${SCRATCH}/SolveTypesTests.old.swift"
python3 -I -c '
import sys
text = open(sys.argv[1]).read()
first = text.index("    /// Each of the three keeps its own value")
after = text.index("    @Test func aRecordStoresEveryRequirement")
open(sys.argv[2], "w").write(text[:first] + text[after:])
' "${NEW_TESTS}" "${OLD_TESTS}" || exit 2
STRATEGY="${PACKAGE}/Sources/ZTronLPCore/Solve/Strategy.swift"
cp "${STRATEGY}" "${SCRATCH}/Strategy.swift.orig"

# run_tests <test file>: builds the scratch package with that SolveTypesTests.swift and runs it.
run_tests() {
    cp "$1" "${PACKAGE}/Tests/ZTronLPCoreTests/SolveTypesTests.swift"
    (cd "${PACKAGE}" && swift build --build-tests > "${PACKAGE}/build.txt" 2>&1) || { echo "build failed" >&2; tail -20 "${PACKAGE}/build.txt" >&2; return 2; }
    (cd "${PACKAGE}" && swift test --skip-build --filter SolveTypesTests > "${PACKAGE}/test.txt" 2>&1)
}

swift_mutant() {
    local NAME="$1" WHAT="$2"
    shift 2
    cp "${SCRATCH}/Strategy.swift.orig" "${STRATEGY}"
    while [ $# -gt 0 ]; do
        mutate "${STRATEGY}" "$1" "$2" || exit 2
        shift 2
    done
    run_tests "${OLD_TESTS}"
    local OLD=$?
    cp "${PACKAGE}/test.txt" "${SCRATCH}/${NAME}-old.txt"
    run_tests "${NEW_TESTS}"
    local NEW=$?
    cp "${PACKAGE}/test.txt" "${SCRATCH}/${NAME}-new.txt"
    { [ "${OLD}" -eq 2 ] || [ "${NEW}" -eq 2 ]; } && exit 2
    printf '%s\t%s\t%s\t%s\n' "${NAME}" "${WHAT}" "$(verdict ${OLD})" "$(verdict ${NEW})" | tee -a "${TABLE}"
}

PRE='precondition(factor > 0 && factor.isFinite,'
swift_mutant S0 "none (scaled(by:) as it is)"
swift_mutant S1 "scaled(by:) swaps primalFeasibility and dualFeasibility" \
    $'        result.primalFeasibility *= factor\n        result.dualFeasibility *= factor' \
    $'        result.primalFeasibility = dualFeasibility * factor\n        result.dualFeasibility = primalFeasibility * factor'
swift_mutant S2 "no precondition" \
    "${PRE}" 'assert(true || factor > 0 && factor.isFinite,'
swift_mutant S3 "the precondition lets 0 through" \
    "${PRE}" 'precondition(factor >= 0 && factor.isFinite,'
swift_mutant S4 "the precondition lets negative factors through" \
    "${PRE}" 'precondition(factor != 0 && factor.isFinite,'
swift_mutant S5 "the precondition lets NaN through" \
    "${PRE}" 'precondition(!(factor <= 0) && !factor.isInfinite,'
swift_mutant S6 "the precondition lets infinity through" \
    "${PRE}" 'precondition(factor > 0 && !factor.isNaN,'
