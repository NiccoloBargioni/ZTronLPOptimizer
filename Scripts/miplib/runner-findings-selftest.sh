#!/bin/bash
# An open finding of the closing review of group DEF-14 against the panel runner
# (verification/implementation/handoff/review-def14/report.md, section F, "Minor"): with
# ZTRONLP_TOLERANCE_SCALE set, the record of a strategy name the runner does not know is written
# without `withScale`, so it carries neither `toleranceScale` nor `toleranceScaleApplied`.
# Row DEF-14.6: "Every strategy record of a scaled run carries `toleranceScale` and
# `toleranceScaleApplied`."
#
# It runs the release runner that run-panel.py runs (Scripts/miplib/.build/release/Runner) on a
# one-row problem written to a scratch directory, and exits 1 while the finding stands. A runner
# older than its source is refused (exit 2): build it first with
#   swift build -c release --package-path Scripts/miplib
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
RUNNER="${HERE}/.build/release/Runner"
SOURCE="${HERE}/Sources/Runner/main.swift"
if [ ! -x "${RUNNER}" ] || [ "${SOURCE}" -nt "${RUNNER}" ]; then
    echo "runner-findings: ${RUNNER} is missing or older than ${SOURCE}; build it with: swift build -c release --package-path Scripts/miplib" >&2
    exit 2
fi
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
cat > "${WORK}/tiny.mps" <<'MPS'
NAME          TINY
ROWS
 N  COST
 L  R1
COLUMNS
    X1        COST      1.0            R1        1.0
RHS
    RHS       R1        1.0
BOUNDS
 UP BND       X1        1.0
ENDATA
MPS

OUTPUT="$(ZTRONLP_TOLERANCE_SCALE=10 "${RUNNER}" "${WORK}/tiny.mps" tiny 1 5 512 'NoSuchStrategy()' 2>&1)"
RC=$?
printf '%s\n' "\$ ZTRONLP_TOLERANCE_SCALE=10 Runner tiny.mps tiny 1 5 512 'NoSuchStrategy()'  (exit ${RC})" "${OUTPUT}"
printf '%s\n' "${OUTPUT}" | python3 -I -c '
import json, sys
records = []
for line in sys.stdin:
    try:
        records.append(json.loads(line))
    except ValueError:
        pass
unknown = [r for r in records if r.get("strategy") == "NoSuchStrategy()"]
if not unknown:
    sys.exit("runner-findings: no record of the unknown strategy")
record = unknown[0]
if record.get("toleranceScale") == 10 and "toleranceScaleApplied" in record:
    print("runner-findings: the unknown strategy record carries the scale; no finding stands")
    sys.exit(0)
print("runner-findings: STANDS  unknown-strategy: in a scaled run, the record of an unknown strategy carries toleranceScale and toleranceScaleApplied", file=sys.stderr)
print("    > " + json.dumps(record, sort_keys=True), file=sys.stderr)
sys.exit(1)
'
