#!/bin/zsh
# the reduced problems of the two losses, before and with the kit, as @@M lines
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs; P=$S/authors/scratch/probe
B=$PKG/.build/out/Products/Debug; G=$PKG/.build/checkouts/swift-atomics/Sources/_AtomicsShims/include
SDK=$(xcrun --show-sdk-path)
grep "@@M seed=231139 \|@@M seed=216511 \|@@M seed=184603 \|@@M seed=223303 " $L/models-fresh.txt > $P/rows/some.txt
zsh $N/tools/build_lock.sh take reduce21 || exit 1
one() { local list=(); for f in $2/Sources/ZTronLPCore/**/*.swift; do if [ -n "$3" -a -e "$3/${f:t}" ]; then list+=$3/${f:t}; else list+=$f; fi; done
  swiftc -Onone -wmo -module-name Probe -package-name pkg -swift-version 6 -enable-experimental-feature SuppressedAssociatedTypes -sdk $SDK \
    -I $B -Xcc -I$G -module-cache-path $P/cache $list $P/rows/main.swift $B/Atomics.o $B/_AtomicsShims.o -o $P/rows/run-$1 > $P/rows/$1.log 2>&1
  echo "$1: exit $?"; grep "error:" $P/rows/$1.log | head -4 | cut -c1-250; [ -e $P/rows/run-$1 ] && $P/rows/run-$1 $P/rows/some.txt show | grep "^@@M" > $P/rows/reduced-$1.txt; }
one before $S/base "" & 
one kit $PKG "" &
one fix $PKG $P/fix &
wait
zsh $N/tools/build_lock.sh release reduce21
date -u
