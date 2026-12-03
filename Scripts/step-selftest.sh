#!/bin/bash
# Self-test of Scripts/step.py. CI runs it next to the lint.
#
# Every case runs step.py against a temporary journal and, where a snapshot is taken, a
# temporary git repository; the package's own journal, repository and index are not touched,
# and no swift command runs (`done` is always given --no-build). The steps are real rows of the
# specification: LU-01 (no review), STB-01 (a review after each step), G0 and G3 (gates).
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
STEP="${HERE}/step.py"
SPEC="${HERE}/../SPECIFICATION-v0.2.md"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
JOURNAL="${WORK}/journal.jsonl"
REPO="${WORK}/repo"
STATUS=0
PASSED=0
OUTPUT=""
RC=0

fail() {
    echo "step-selftest: FAILED  $1" >&2
    if [ -n "${OUTPUT}" ]; then
        printf '%s\n' "${OUTPUT}" | sed 's/^/    > /' >&2
    fi
    STATUS=1
}

# step <arguments…>: runs step.py on the temporary journal and repository; output in OUTPUT
# (stdout and stderr), exit status in RC.
step() {
    OUTPUT="$(python3 -I "${STEP}" --journal "${JOURNAL}" --repo "${REPO}" "$@" 2>&1)"
    RC=$?
}

# expect <exit status> <text or ""> <what the case shows> <arguments…>
expect() {
    local WANT="$1" TEXT="$2" WHAT="$3"
    shift 3
    step "$@"
    if [ "${RC}" -ne "${WANT}" ]; then
        fail "exit ${RC}, not ${WANT}: ${WHAT}"
    elif [ -n "${TEXT}" ] && ! printf '%s\n' "${OUTPUT}" | grep -q -F -- "${TEXT}"; then
        fail "no \"${TEXT}\" in the output: ${WHAT}"
    else
        PASSED=$((PASSED + 1))
    fi
}

# holds <what the case shows> <command…>: the command must succeed.
holds() {
    local WHAT="$1"
    shift
    if "$@" > /dev/null 2>&1; then
        PASSED=$((PASSED + 1))
    else
        OUTPUT=""
        fail "${WHAT}"
    fi
}

# TOTAL: the number of steps the lint reads, so that the selftest does not know it.
TOTAL="$(python3 -I "${HERE}/spec-lint.py" "${SPEC}" | sed -n 's/.* \([0-9][0-9]*\) steps$/\1/p')"
[ -n "${TOTAL}" ] || { echo "step-selftest: the lint prints no number of steps" >&2; exit 1; }

# last_step_of <group> [spec]: the id of the group's last step, from step.py's own reading of the file.
last_step_of() {
    python3 -B -I - "${HERE}/step.py" "${2:-${SPEC}}" "$1" <<'PY'
import importlib.util, sys
loader = importlib.util.spec_from_file_location("step", sys.argv[1])
module = importlib.util.module_from_spec(loader)
loader.loader.exec_module(module)
print(module.load_spec(sys.argv[2])[1][sys.argv[3]].steps[-1].id)
PY
}

# journal_line <journal> <step> <event>: appends a bare line of that event.
journal_line() {
    printf '{"step": "%s", "event": "%s", "time": "2026-12-03T07:00:00Z", "seconds": 1}\n' "$2" "$3" >> "$1"
}

# commit_all: a repository of the given path with one commit.
new_repo() {
    git init -q "$1"
    git -C "$1" config user.name selftest
    git -C "$1" config user.email selftest@localhost
    printf 'base\n' > "$1/base.txt"
    git -C "$1" add -A
    git -C "$1" commit -q -m base
}

# shows <text> / lacks <text>: a line of OUTPUT is (not) the added file `+++ b/<text>`.
shows() { printf '%s\n' "${OUTPUT}" | grep -q -F -- "+++ b/$1"; }

lines_of() { wc -l < "$1" | tr -d ' '; }

git init -q "${REPO}"
git -C "${REPO}" config user.name selftest
git -C "${REPO}" config user.email selftest@localhost
printf 'one\n' > "${REPO}/a.txt"
printf 'ignored.txt\n' > "${REPO}/.gitignore"
git -C "${REPO}" add -A
git -C "${REPO}" commit -q -m base
HEAD0="$(git -C "${REPO}" rev-parse HEAD)"

# --- a gate whose only missing need is G0; a group counts as done by its last step -----------
: > "${JOURNAL}"
journal_line "${JOURNAL}" "$(last_step_of LU-09)" start
journal_line "${JOURNAL}" "$(last_step_of LU-09)" done
journal_line "${JOURNAL}" "$(last_step_of LU-11)" start
journal_line "${JOURNAL}" "$(last_step_of LU-11)" done
journal_line "${JOURNAL}" LU-09.1 start   # an earlier step of a done group is open again: the group stays done
expect 1 "G1 needs G0" "G1 with LU-09 and LU-11 done: only G0 is missing" start G1.1
if printf '%s\n' "${OUTPUT}" | grep -q -e 'LU-09' -e 'LU-11'; then
    fail "the refusal names LU-09 or LU-11, which count as done by their last step"
else
    PASSED=$((PASSED + 1))
fi
journal_line "${JOURNAL}" G0.2 start
journal_line "${JOURNAL}" G0.2 done
expect 0 "| G1.1 |" "G1.1 starts once G0's last step is done, though G0.1 is not" start G1.1
: > "${JOURNAL}"

# --- refusals ---------------------------------------------------------------------------------
: > "${JOURNAL}"
expect 1 "LU-01.1" "start LU-01.2 with an empty journal names LU-01.1" start LU-01.2
expect 1 "unknown step" "an unknown id is refused" start NOPE-01.1
expect 1 "LU-01" "a group whose needed group is undone is refused" start LU-02.1
expect 1 "G0" "a gate whose needed gate is undone is refused" start G1.1
expect 1 "not started" "done of a step that was never started is refused" done LU-01.1 --no-build
holds "refused commands appended nothing" test "$(lines_of "${JOURNAL}")" = 0
expect 0 "| LU-01.1 |" "start LU-01.1 prints the row" start LU-01.1
holds "start appended one line" test "$(lines_of "${JOURNAL}")" = 1
expect 0 "*Files:*" "start prints the group header" start LU-01.1
holds "a step that is open may be started again: a second start line" test "$(lines_of "${JOURNAL}")" = 2

# --- done, snapshots, a clean tree ------------------------------------------------------------
expect 0 "LU-01.1 done" "done on a clean tree" done LU-01.1 --no-build
SNAP="$(grep '"event": "done"' "${JOURNAL}" | head -n 1 | python3 -I -c 'import json,sys;print(json.loads(sys.stdin.readline())["snapshot"])')"
holds "a clean tree is snapshotted as HEAD" test "${SNAP}" = "${HEAD0}"
expect 1 "already done" "start of a done step is refused" start LU-01.1
expect 0 "" "start --again redoes a done step" start LU-01.1 --again
expect 0 "LU-01.1 done" "done again" done LU-01.1 --no-build

# --- a changed file, a new file, an ignored file ---------------------------------------------
printf 'two\n' >> "${REPO}/a.txt"
printf 'new\n' > "${REPO}/b.txt"
printf 'secret\n' > "${REPO}/ignored.txt"
INDEX_BEFORE="$(git -C "${REPO}" ls-files -s | shasum)"
expect 0 "" "start LU-01.2" start LU-01.2
expect 0 "LU-01.2 done" "done on a tree with a changed and an untracked file" done LU-01.2 --no-build
SNAP2="$(grep '"step": "LU-01.2", "event": "done"' "${JOURNAL}" | python3 -I -c 'import json,sys;print(json.loads(sys.stdin.readline())["snapshot"])')"
holds "the snapshot is not HEAD" test "${SNAP2}" != "${HEAD0}"
holds "the snapshot is a commit on HEAD" test "$(git -C "${REPO}" rev-parse "${SNAP2}^")" = "${HEAD0}"
holds "the snapshot holds the new file" git -C "${REPO}" cat-file -e "${SNAP2}:b.txt"
holds "the snapshot holds the changed file" test "$(git -C "${REPO}" show "${SNAP2}:a.txt" | wc -l | tr -d ' ')" = 2
holds "the snapshot leaves the ignored file out" test -z "$(git -C "${REPO}" ls-tree --name-only "${SNAP2}" | grep ignored.txt)"
holds "the snapshot is kept under refs/steps/LU-01.2" test "$(git -C "${REPO}" rev-parse refs/steps/LU-01.2)" = "${SNAP2}"
holds "the repository's own index is untouched" test "$(git -C "${REPO}" ls-files -s | shasum)" = "${INDEX_BEFORE}"
holds "the working tree is untouched" test "$(git -C "${REPO}" status --porcelain | tr '\n' ' ')" = " M a.txt ?? b.txt "
step diff LU-01.2
DIFF_RC=${RC}
holds "diff exits 0" test "${DIFF_RC}" = 0
holds "diff prints exactly the change between the two snapshots" test "${OUTPUT}" = "$(git -C "${REPO}" diff "${HEAD0}" "${SNAP2}")"
holds "diff names the changed file" bash -c 'printf "%s\n" "$1" | grep -q "^+two"' _ "${OUTPUT}"
holds "diff names the new file" bash -c 'printf "%s\n" "$1" | grep -q "^+++ b/b.txt"' _ "${OUTPUT}"
holds "diff leaves the ignored file out" bash -c '! printf "%s\n" "$1" | grep -q ignored' _ "${OUTPUT}"
printf 'three\n' > "${REPO}/c.txt"
expect 0 "" "start LU-01.3" start LU-01.3
expect 0 "" "done LU-01.3" done LU-01.3 --no-build
step diff LU-01.3
holds "diff of the third step is the third step's change only" bash -c 'printf "%s\n" "$1" | grep -q "^+++ b/c.txt" && ! printf "%s\n" "$1" | grep -q "b.txt"' _ "${OUTPUT}"
step diff LU-01.3 --group
holds "diff --group starts at the group's first step" bash -c 'printf "%s\n" "$1" | grep -q "^+++ b/c.txt" && printf "%s\n" "$1" | grep -q "^+++ b/b.txt"' _ "${OUTPUT}"
expect 1 "no snapshot" "diff of a step that is not done" diff LU-01.4

# --- the long step ----------------------------------------------------------------------------
LONG="$(python3 -I -c 'import time;print(time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 540)))')"
printf '{"step": "LU-01.1", "event": "start", "time": "%s"}\n' "${LONG}" > "${JOURNAL}"
expect 0 "§3.4" "a step open for 9 minutes prints the split rule" done LU-01.1 --no-build
SECONDS_RECORDED="$(python3 -I -c 'import json,sys;print(json.loads(open(sys.argv[1]).read().splitlines()[-1])["seconds"])' "${JOURNAL}")"
holds "the seconds recorded are between 530 and 560 (${SECONDS_RECORDED})" test "${SECONDS_RECORDED}" -ge 530 -a "${SECONDS_RECORDED}" -le 560
expect 0 "LU-01.1  5" "status lists the long step" status

# --- status on an empty journal ---------------------------------------------------------------
: > "${JOURNAL}"
expect 0 "next: DEF-12.1" "status on an empty journal names the first step of the first group of §12.2" status
expect 0 "steps done: 0 of ${TOTAL}" "status counts the steps, the total being the lint's" status

# --- reviews ----------------------------------------------------------------------------------
: > "${JOURNAL}"
expect 0 "" "start STB-01.1" start STB-01.1
expect 1 "not done" "review of a step that is not done is refused" review STB-01.1 --by "Opus 5.5" --effort high --findings 0 --fixed 0
expect 0 "" "done STB-01.1" done STB-01.1 --no-build
expect 0 "reviews owed:" "status lists the review owed" status
holds "the owed review names STB-01.1" bash -c 'printf "%s\n" "$1" | sed -n "/reviews owed/,\$p" | grep -q STB-01.1' _ "${OUTPUT}"
expect 1 "review of STB-01.1" "start of the next step names the missing review" start STB-01.2
expect 1 "between 0 and" "more fixed than found is refused" review STB-01.1 --by "Opus 5.5" --effort high --findings 1 --fixed 2
expect 0 "1 open" "review with an open finding" review STB-01.1 --by "Opus 5.5" --effort high --findings 2 --fixed 1
expect 0 "STB-01.1  1 open of 2" "status lists the open finding" status
expect 0 "" "start STB-01.2 after the review" start STB-01.2
expect 0 "0 open" "review with all findings fixed" review STB-01.1 --by "Opus 5.5" --effort high --findings 2 --fixed 2
step status
if printf '%s\n' "${OUTPUT}" | grep -q "still open: none" && printf '%s\n' "${OUTPUT}" | sed -n '/reviews owed/,$p' | grep -q 'owed: none'; then
    PASSED=$((PASSED + 1))
else
    fail "status lists an open finding or a review owed after review --findings 2 --fixed 2"
fi

# --- rows, gates, the order -------------------------------------------------------------------
expect 0 "| G0.2 |" "row of a literal gate step" row G0.2
expect 0 "| G3.2 |" "row of a templated gate step" row G3.2
step row G3.2
holds "the gate's number is substituted into the template" bash -c '! printf "%s\n" "$1" | grep -q "G\*n\*"' _ "${OUTPUT}"
expect 0 "*Steps:* G3.1 to G3.3" "the gate's header is printed" row G3.1
expect 1 "unknown step" "row of an unknown step" row G3.4
expect 0 "order:" "the order written in step.py is §12.2's" --check-order
python3 -I - "${SPEC}" "${WORK}/swapped.md" <<'PY'
import sys
text = open(sys.argv[1], encoding="utf-8").read()
old = "DEF-12; BEN-01 to BEN-03;"
assert text.count(old) == 1
open(sys.argv[2], "w", encoding="utf-8").write(text.replace(old, "BEN-01 to BEN-03; DEF-12;"))
PY
expect 1 "ORDER differs" "a changed §12.2 makes --check-order fail" --spec "${WORK}/swapped.md" --check-order

# --- diff bases: the group's first start, a mid-step commit, two groups, a reviewed step -----
REPO="${WORK}/repo2"
JOURNAL="${WORK}/journal2.jsonl"
new_repo "${REPO}"
: > "${JOURNAL}"
printf 'earlier work\n' > "${REPO}/pre.txt"            # uncommitted work of earlier groups
expect 0 "" "start LU-01.1 (records a snapshot)" start LU-01.1
holds "start recorded a snapshot" grep -q '"event": "start".*"snapshot"' "${JOURNAL}"
printf 'one\n' > "${REPO}/x1.txt"
git -C "${REPO}" add x1.txt
git -C "${REPO}" commit -q -m "committed in the middle of the step"
expect 0 "" "done LU-01.1" done LU-01.1 --no-build
step diff LU-01.1
if shows x1.txt && ! shows pre.txt; then PASSED=$((PASSED + 1)); else fail "diff of a first step shows its work (also when committed mid-step) and not earlier work"; fi
expect 0 "" "start LU-01.2" start LU-01.2
printf 'two\n' > "${REPO}/x2.txt"
expect 0 "" "done LU-01.2" done LU-01.2 --no-build
printf 'gap\n' > "${REPO}/gap.txt"                       # made between two steps
expect 0 "" "start X-06.1" start X-06.1
printf 'y1\n' > "${REPO}/y1.txt"
expect 0 "" "done X-06.1" done X-06.1 --no-build
expect 0 "" "start X-06.2" start X-06.2
printf 'y2\n' > "${REPO}/y2.txt"
expect 0 "" "done X-06.2" done X-06.2 --no-build
step diff X-06.2 --group
if shows y1.txt && shows y2.txt && ! shows x1.txt && ! shows x2.txt && ! shows pre.txt && ! shows gap.txt; then
    PASSED=$((PASSED + 1)); else fail "diff --group of the second group starts at its first start, not at the earlier group"; fi
step diff X-06.1
if shows y1.txt && ! shows y2.txt && ! shows x2.txt; then PASSED=$((PASSED + 1)); else fail "diff of the second group's first step is its own work"; fi
step diff X-06.2
if shows y2.txt && ! shows y1.txt; then PASSED=$((PASSED + 1)); else fail "diff of a later step is its own work"; fi
# a start line from before `start` took snapshots: the base is the done line before it
python3 -I - "${JOURNAL}" "${WORK}/journal-old.jsonl" <<'PY'
import json, sys
out = []
for line in open(sys.argv[1]):
    event = json.loads(line)
    if event["step"] == "X-06.1" and event["event"] == "start":
        event.pop("snapshot"); event.pop("head")
    out.append(json.dumps(event) + "\n")
open(sys.argv[2], "w").write("".join(out))
PY
JOURNAL="${WORK}/journal-old.jsonl" step diff X-06.1 --group
if shows y1.txt && shows gap.txt && ! shows x2.txt; then PASSED=$((PASSED + 1)); else fail "a start line without a snapshot falls back to the done line before it"; fi
JOURNAL="${WORK}/journal2.jsonl"
# a reviewed prior step: the diff of the next step starts at its snapshot
expect 0 "" "start STB-01.1" start STB-01.1
printf 'z1\n' > "${REPO}/z1.txt"
expect 0 "" "done STB-01.1" done STB-01.1 --no-build
expect 0 "" "review STB-01.1" review STB-01.1 --by "Opus 5.5" --effort high --findings 0 --fixed 0
expect 0 "" "start STB-01.2" start STB-01.2
printf 'z2\n' > "${REPO}/z2.txt"
expect 0 "" "done STB-01.2" done STB-01.2 --no-build
step diff STB-01.2
if shows z2.txt && ! shows z1.txt; then PASSED=$((PASSED + 1)); else fail "diff after a reviewed step is the next step's work only"; fi

# --- every snapshot stays referenced; a snapshot failure is an error -------------------------
OLD="$(grep '"step": "LU-01.1", "event": "done"' "${JOURNAL}" | python3 -I -c 'import json,sys;print(json.loads(sys.stdin.readline())["snapshot"])')"
expect 0 "" "redo LU-01.1" start LU-01.1 --again
printf 'redo\n' > "${REPO}/redo.txt"
expect 0 "" "done LU-01.1 again" done LU-01.1 --no-build
holds "the snapshot of the first done is still referenced after a redo" bash -c 'git -C "$1" for-each-ref --format="%(objectname)" refs/steps | grep -q "$2"' _ "${REPO}" "${OLD}"
holds "refs/steps/<id> is the latest done" test "$(git -C "${REPO}" rev-parse refs/steps/LU-01.1)" != "${OLD}"
if [ "$(id -u)" -ne 0 ]; then
    expect 0 "" "start LU-01.3" start LU-01.3
    printf 'x\n' > "${REPO}/unreadable.txt"
    chmod 000 "${REPO}/unreadable.txt"
    BEFORE="$(lines_of "${JOURNAL}")"
    expect 1 "" "done fails when the snapshot cannot be taken" done LU-01.3 --no-build
    holds "a failed snapshot appended no done line" test "$(lines_of "${JOURNAL}")" = "${BEFORE}"
    expect 1 "" "start fails when the snapshot cannot be taken" start LU-01.3
    holds "a failed snapshot appended no start line" test "$(lines_of "${JOURNAL}")" = "${BEFORE}"
    chmod 600 "${REPO}/unreadable.txt"
    expect 0 "" "done succeeds once the file is readable" done LU-01.3 --no-build
fi
mkdir "${WORK}/plain"
JOURNAL="${WORK}/journal-plain.jsonl"
REPO="${WORK}/plain"
expect 0 "not a git repository" "outside a git repository start only warns" start LU-01.1
holds "and records no snapshot" bash -c '! grep -q snapshot "$1"' _ "${JOURNAL}"

# --- a split step (§3.4: LU-04.3a, LU-04.3b) -----------------------------------------------------
python3 -I - "${SPEC}" "${WORK}/split.md" <<'PY'
import sys
text = open(sys.argv[1], encoding="utf-8").read()
row = next(l for l in text.split("\n") if l.startswith("| X-01.2 |"))
two = row.replace("| X-01.2 |", "| X-01.2a |", 1) + "\n" + row.replace("| X-01.2 |", "| X-01.2b |", 1)
open(sys.argv[2], "w", encoding="utf-8").write(text.replace(row, two))
PY
REPO="${WORK}/repo3"
JOURNAL="${WORK}/journal3.jsonl"
new_repo "${REPO}"
: > "${JOURNAL}"
expect 0 "" "split spec: start X-01.1" --spec "${WORK}/split.md" start X-01.1
expect 0 "" "split spec: done X-01.1" --spec "${WORK}/split.md" done X-01.1 --no-build
expect 1 "X-01.2a" "split spec: X-01.2b needs X-01.2a" --spec "${WORK}/split.md" start X-01.2b
expect 0 "| X-01.2a |" "split spec: X-01.2a follows X-01.1" --spec "${WORK}/split.md" start X-01.2a
expect 0 "" "split spec: done X-01.2a" --spec "${WORK}/split.md" done X-01.2a --no-build
expect 1 "X-01.2b" "split spec: X-01.3 needs the last letter of X-01.2" --spec "${WORK}/split.md" start X-01.3
expect 0 "| X-01.2b |" "split spec: X-01.2b follows X-01.2a" --spec "${WORK}/split.md" start X-01.2b
expect 0 "" "split spec: done X-01.2b" --spec "${WORK}/split.md" done X-01.2b --no-build
expect 0 "| X-01.3 |" "split spec: X-01.3 follows X-01.2b" --spec "${WORK}/split.md" start X-01.3
expect 0 "steps done: 3 of $((TOTAL + 1))" "split spec: a split adds a row" --spec "${WORK}/split.md" status

if [ "${STATUS}" -ne 0 ]; then
    echo "step-selftest: FAILED (${PASSED} checks passed)" >&2
    exit 1
fi
echo "step-selftest: ${PASSED} checks passed"
exit 0
