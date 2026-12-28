#!/bin/zsh
# a runner of the presolve alone, three times: the sources before, the kit, the kit with the candidate for the doubleton rule
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs; P=$S/authors/scratch/probe
B=$PKG/.build/out/Products/Debug; G=$PKG/.build/checkouts/swift-atomics/Sources/_AtomicsShims/include
SDK=$(xcrun --show-sdk-path)
while ! zsh $N/tools/build_lock.sh take reduce21; do sleep 5; done
echo "start $(date -u +%H:%M:%S) $(uptime)"
one() { # $1 = name, $2 = root of the sources, $3 = folder of files that replace
  local list=(); for f in $2/Sources/ZTronLPCore/**/*.swift; do if [ -n "$3" -a -e "$3/${f:t}" ]; then list+=$3/${f:t}; else list+=$f; fi; done
  swiftc -Onone -wmo -module-name Probe -package-name pkg -swift-version 6 -enable-experimental-feature SuppressedAssociatedTypes -sdk $SDK \
    -I $B -Xcc -I$G -module-cache-path $P/cache $list $P/main.swift $B/Atomics.o $B/_AtomicsShims.o -o $P/run-$1 > $P/$1.log 2>&1
  echo "$1: exit $? $(grep -c 'error:' $P/$1.log) errors [$(date -u +%H:%M:%S)]"; grep "error:" $P/$1.log | head -5 | cut -c1-250
}
one before $S/base "" &
one kit $PKG "" &
one fix $PKG $P/fix &
wait
for v in before kit fix; do
  $P/run-$v $L/models.txt > $P/first-$v.txt 2>/dev/null; $P/run-$v $L/models-fresh.txt > $P/fresh-$v.txt 2>/dev/null
done
wc -l $P/first-*.txt $P/fresh-*.txt | head -7
echo "done $(date -u +%H:%M:%S) $(uptime)"
zsh $N/tools/build_lock.sh release reduce21
