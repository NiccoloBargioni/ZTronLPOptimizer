#!/bin/bash
# Self-test of where Scripts/fetch-miplib.sh puts the corpus. CI runs it.
#
#   default              <package root>/.corpora/miplib3
#   $ZTRONLP_CORPORA     $ZTRONLP_CORPORA/miplib3, which is where ZTronLPTestSupport's
#                        `Corpora.miplib3(_:)` looks when the variable is set
#   an argument          the argument, whatever the variable says
#
# It never reaches the network. Each case runs a copy of the script in a scratch package
# root (the script finds its root from its own location) whose destination already holds a
# placeholder for every instance, so nothing is left to download; and a `curl` that only
# fails is first on the PATH, so a script that looks in the wrong place fails here instead
# of downloading.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
STATUS=0

mkdir -p "${WORK}/bin"
printf '#!/bin/bash\necho "curl was called: $*" >&2\nexit 97\n' > "${WORK}/bin/curl"
chmod +x "${WORK}/bin/curl"

# The instance names, read from the script's own table (name, then a SHA-256).
NAMES="$(grep -E '^[a-z0-9]+[[:space:]]+[0-9a-f]{64}$' "${HERE}/fetch-miplib.sh" | cut -d' ' -f1)"
if [ "$(echo "${NAMES}" | wc -l | tr -d ' ')" -ne 10 ]; then
    echo "fetch-selftest: expected the ten instances of fetch-miplib.sh, read: ${NAMES}" >&2
    exit 1
fi

# A scratch package root holding a copy of the script; prints the root.
new_root() {
    local ROOT="${WORK}/$1"
    mkdir -p "${ROOT}/Scripts"
    cp "${HERE}/fetch-miplib.sh" "${ROOT}/Scripts/"
    echo "${ROOT}"
}

# Puts a placeholder for every instance into the directory.
populate() {
    mkdir -p "$1"
    for NAME in ${NAMES}; do echo "placeholder" > "$1/${NAME}.mps"; done
}

# check <case> <expected destination> <command…>: the command must succeed and end by naming
# the destination.
check() {
    local CASE="$1" EXPECTED="MIPLIB 3 instances are in $2"
    shift 2
    local OUTPUT RC LAST
    OUTPUT="$(PATH="${WORK}/bin:${PATH}" "$@" 2>&1)"
    RC=$?
    LAST="$(printf '%s\n' "${OUTPUT}" | tail -n 1)"
    if [ "${RC}" -eq 0 ] && [ "${LAST}" = "${EXPECTED}" ]; then
        echo "fetch-selftest: ok      ${CASE}"
    else
        echo "fetch-selftest: FAILED  ${CASE}: exit ${RC}, last line: ${LAST}" >&2
        echo "                        expected:              ${EXPECTED}" >&2
        STATUS=1
    fi
}

ROOT="$(new_root default)"
populate "${ROOT}/.corpora/miplib3"
check "no variable, no argument" "${ROOT}/.corpora/miplib3" \
    env -u ZTRONLP_CORPORA bash "${ROOT}/Scripts/fetch-miplib.sh"

ROOT="$(new_root empty-variable)"
populate "${ROOT}/.corpora/miplib3"
check "an empty variable counts as unset" "${ROOT}/.corpora/miplib3" \
    env ZTRONLP_CORPORA= bash "${ROOT}/Scripts/fetch-miplib.sh"

ROOT="$(new_root variable)"
populate "${WORK}/corpora/miplib3"
check "ZTRONLP_CORPORA" "${WORK}/corpora/miplib3" \
    env ZTRONLP_CORPORA="${WORK}/corpora" bash "${ROOT}/Scripts/fetch-miplib.sh"

ROOT="$(new_root argument)"
populate "${WORK}/explicit"
check "an argument wins over the variable" "${WORK}/explicit" \
    env ZTRONLP_CORPORA="${WORK}/corpora" bash "${ROOT}/Scripts/fetch-miplib.sh" "${WORK}/explicit"

if [ "${STATUS}" -eq 0 ]; then
    echo "fetch-selftest: all cases pass"
fi
exit "${STATUS}"
