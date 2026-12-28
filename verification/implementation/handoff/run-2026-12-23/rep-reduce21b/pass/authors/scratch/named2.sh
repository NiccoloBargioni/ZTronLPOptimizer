#!/bin/zsh
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21b; PKG=$N/lane/pkg; L=$S/logs
strip() { sed 's/\x1b\[[0-9;]*m//g'; }
cd $PKG
while ! zsh $N/tools/build_lock.sh take reduce21b; do sleep 5; done
MPR03_SEEDS=169521,190821,161013,172725,181077,186285,191589,202005,217509,240129,173817,129787,130026,136785,163065,201271,206670,226422,7509,9270,23577,29262,30860,59118,65934,74901,108357,29350,75057,184603,190932,223303,110911 swift test --skip-build --filter 'whatHappensOnTheModelsNamed' 2>&1 | strip > $L/named-2.log
zsh $N/tools/build_lock.sh release reduce21b
grep -c "@@M" $L/named-2.log
