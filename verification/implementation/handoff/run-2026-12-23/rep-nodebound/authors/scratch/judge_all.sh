#!/bin/zsh
# judge_all.sh: every dumped search (dump/*.mps, .tsv) through judge_dump.py, five low-priority processes,
# into judged-again/ (about 14 minutes; judged/ holds the run of 2026-12-24). Then: judged_sum.py judged-again
cd /private/tmp/claude-501/s/149215044765/scratchpad/rep-nodebound/authors/scratch
mkdir -p judged-again; rm -f judged-again/part-*.txt
ls dump/*.mps | grep -v alone_ | xargs -P 5 -n 1 zsh -c 'nice -n 10 python3 -I judge_dump.py "$@" > judged-again/part-$$.txt 2>&1' _
