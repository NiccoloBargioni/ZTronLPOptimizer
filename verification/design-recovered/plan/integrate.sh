#!/bin/bash
# Merged dry-run of the plan in the coordinator's clone.
#   integrate.sh check            parse + dry-run all sections in global order (no writes)
#   integrate.sh pins             pristine tree + pin packages only  -> build, full debug suite
#   integrate.sh all              pristine tree + every package      -> build (warnings as errors), lint, full debug suite
#   integrate.sh upto XX-NN.K     pristine tree + packages up to one -> build only
# Logs go to $SP/clone/logs/.
set -uo pipefail
SP=/private/tmp/claude-501/-Users-admin--claude-spares-spare-MLHkY0/86d7a3ac-5b6c-42ff-878f-01dfa91cbec8/scratchpad
REPO="$SP/clone/repo"
LOGS="$SP/clone/logs"
CORPORA=/Users/admin/Documents/ZTronLPOptimizer/.corpora
ORDER="${PLAN_ORDER:-CM IO SXA SXB IPA IPB BBA BBB CPA CPB RTA RTB PI}"
mkdir -p "$LOGS"

FILES=()
for agent in $ORDER; do
    for file in "$SP/plan/$agent"/??-??.md; do
        [ -f "$file" ] && FILES+=("$file")
    done
done
echo "sections: ${#FILES[@]} file(s) from: $ORDER"

MODE="${1:-check}"
reset_clone() {
    git -C "$REPO" checkout -q -- . && git -C "$REPO" clean -fdq
}

case "$MODE" in
check)
    python3 -I "$SP/plan/plancheck.py" --issues "${FILES[@]}"
    exit $?
    ;;
pins)
    reset_clone
    python3 -I "$SP/plan/plancheck.py" --kinds pin --write-into "$REPO" "${FILES[@]}" | tail -4 || exit 1
    ;;
all)
    reset_clone
    python3 -I "$SP/plan/plancheck.py" --write-into "$REPO" "${FILES[@]}" | tail -4 || exit 1
    ;;
upto)
    reset_clone
    python3 -I "$SP/plan/plancheck.py" --upto "$2" --write-into "$REPO" "${FILES[@]}" | tail -4 || exit 1
    ;;
*)
    echo "unknown mode $MODE" >&2
    exit 2
    ;;
esac

cd "$REPO" || exit 1
echo "== build ($MODE)"
if [ "$MODE" = "all" ]; then
    swift build --build-tests -j 6 -Xswiftc -warnings-as-errors > "$LOGS/$MODE-build.log" 2>&1
else
    swift build --build-tests -j 6 > "$LOGS/$MODE-build.log" 2>&1
fi
RC=$?
grep -E "error:|warning:" "$LOGS/$MODE-build.log" | sort -u | head -40
tail -2 "$LOGS/$MODE-build.log"
echo "build rc=$RC"
[ $RC -ne 0 ] && exit $RC
[ "$MODE" = "upto" ] && exit 0

if [ "$MODE" = "all" ]; then
    echo "== lint"
    Scripts/lint.sh > "$LOGS/$MODE-lint.log" 2>&1
    echo "lint rc=$?"
    tail -3 "$LOGS/$MODE-lint.log"
fi

echo "== full debug suite ($MODE)"
START=$(date +%s)
if [ "$MODE" = "all" ]; then
    ZTRONLP_CORPORA="$CORPORA" swift test -j 6 -Xswiftc -warnings-as-errors > "$LOGS/$MODE-test.log" 2>&1
else
    ZTRONLP_CORPORA="$CORPORA" swift test -j 6 > "$LOGS/$MODE-test.log" 2>&1
fi
RC=$?
echo "test rc=$RC after $(( $(date +%s) - START )) s"
grep -E "^✘|recorded an issue|Known issue was not recorded|failed after|error:" "$LOGS/$MODE-test.log" | grep -v "recorded a known issue" | head -60
grep -E "Test run with|Executed [0-9]+ tests" "$LOGS/$MODE-test.log" | tail -4
echo "known issues recorded: $(grep -c 'recorded a known issue' "$LOGS/$MODE-test.log")"
exit $RC
