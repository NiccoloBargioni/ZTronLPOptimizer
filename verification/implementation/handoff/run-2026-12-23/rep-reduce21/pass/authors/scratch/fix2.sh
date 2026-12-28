#!/bin/zsh
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs; P=$S/authors/scratch/probe
B=$PKG/.build/out/Products/Debug; G=$PKG/.build/checkouts/swift-atomics/Sources/_AtomicsShims/include; SDK=$(xcrun --show-sdk-path)
zsh $N/tools/build_lock.sh take reduce21 || exit 1
list=(); for f in $PKG/Sources/ZTronLPCore/**/*.swift; do if [ -e "$P/fix2/${f:t}" ]; then list+=$P/fix2/${f:t}; else list+=$f; fi; done
for w in plain rows; do m=$P/main.swift; [ $w = rows ] && m=$P/rows/main.swift
  swiftc -Onone -wmo -module-name Probe -package-name pkg -swift-version 6 -enable-experimental-feature SuppressedAssociatedTypes -sdk $SDK \
    -I $B -Xcc -I$G -module-cache-path $P/cache $list $m $B/Atomics.o $B/_AtomicsShims.o -o $P/run-fix2-$w > $P/fix2-$w.log 2>&1 &
done; wait; grep "error:" $P/fix2-*.log | head -5 | cut -c1-250
$P/run-fix2-plain $L/models.txt > $P/first-fix2.txt & $P/run-fix2-plain $L/models-fresh.txt > $P/fresh-fix2.txt & wait
python3 -I $S/authors/scratch/redcmp.py $P/first-before.txt $P/first-fix2.txt; python3 -I $S/authors/scratch/redcmp.py $P/fresh-before.txt $P/fresh-fix2.txt
python3 -I - <<'EOP'
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/'; P=S+'authors/scratch/probe/'
o=open(P+'rows/changed2.txt','w')
for f,d in (('models.txt','first-fix2.txt.differ'),('models-fresh.txt','fresh-fix2.txt.differ')):
    w=set(open(P+d).read().split(','))
    for l in open(S+'logs/'+f,errors='replace'):
        if l.startswith('@@M ') and l.split('seed=',1)[1].split(' ',1)[0] in w: o.write(l)
EOP
$P/rows/run-before $P/rows/changed2.txt show | grep "^@@M" > $P/rows/two-before.txt & $P/run-fix2-rows $P/rows/changed2.txt show | grep "^@@M" > $P/rows/two-kit.txt & wait
zsh $N/tools/build_lock.sh release reduce21
cp $P/rows/two-kit.txt $P/rows/two-fix.txt
sed 's/all-%s.txt/two-%s.txt/' $S/authors/scratch/reduced-exact.py > $S/authors/scratch/reduced-exact-2.py
python3 -I $S/authors/scratch/reduced-exact-2.py > $L/reduced-exact-2.txt 2>&1; tail -9 $L/reduced-exact-2.txt; grep " kit before ('optimal\| kit before ('unb" $L/reduced-exact-2.txt | cut -c1-160
for s in 94423 78427 7509 23577 5911 5347 231139 216511 68983; do grep "@@M seed=$s " $P/rows/two-kit.txt | cut -c1-330; done
date -u
