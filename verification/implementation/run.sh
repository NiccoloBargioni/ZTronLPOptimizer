#!/bin/bash
# Build and test helpers for executing the fix plan.
#   run.sh build              swift build --build-tests -Xswiftc -warnings-as-errors (log: logs/build.log)
#   run.sh lint               Scripts/lint.sh (log: logs/lint.log)
#   run.sh test FILTER [tag]  swift test --skip-build --filter FILTER (log: logs/test-<tag>.log)
#   run.sh check FILTER [tag] build + lint + test
# Corpora: ZTRONLP_CORPORA points at the repository's .corpora unless already set.
set -uo pipefail
REPO=/Users/admin/Documents/ZTronLPOptimizer
HERE="$REPO/verification/implementation"
LOGS="$HERE/logs"
mkdir -p "$LOGS"
cd "$REPO" || exit 1
export ZTRONLP_CORPORA="${ZTRONLP_CORPORA:-$REPO/.corpora}"

do_build() {
    local start=$(date +%s)
    swift build --build-tests -Xswiftc -warnings-as-errors > "$LOGS/build.log" 2>&1
    local rc=$?
    echo "build rc=$rc after $(( $(date +%s) - start )) s"
    grep -E "error:|warning:" "$LOGS/build.log" | sort -u | head -40
    return $rc
}

do_lint() {
    Scripts/lint.sh > "$LOGS/lint.log" 2>&1
    local rc=$?
    echo "lint rc=$rc: $(tail -1 "$LOGS/lint.log")"
    [ $rc -ne 0 ] && grep -E "^lint:" "$LOGS/lint.log" | head -20
    return $rc
}

do_test() {
    local filter="$1"
    local tag="${2:-last}"
    local log="$LOGS/test-$tag.log"
    local start=$(date +%s)
    swift test --skip-build --filter "$filter" > "$log" 2>&1
    local rc=$?
    echo "test rc=$rc after $(( $(date +%s) - start )) s  [filter: $filter]"
    grep -E "^✘|Known issue was not recorded|recorded an issue|failed after|error:|fatal|Fatal|crash" "$log" \
        | grep -v "recorded a known issue" | head -40
    grep -E "Test run with|Executed [0-9]+ tests" "$log" | tail -3
    # Tests (not suites) that ended with known issues, and how many.
    grep -E "^. Test .* (passed|failed) after .* known issue" "$log" \
        | sed -E 's/^. Test ([^ ]+).* (passed|failed) after [0-9.]+ seconds with (.*)\.$/  KI \1 \2: \3/' | sort | uniq -c | head -60
    return $rc
}

case "${1:-}" in
build) do_build ;;
lint) do_lint ;;
test) do_test "$2" "${3:-last}" ;;
check)
    do_build || exit 1
    do_lint || exit 1
    do_test "$2" "${3:-last}"
    ;;
*) sed -n 2,7p "$0"; exit 2 ;;
esac
