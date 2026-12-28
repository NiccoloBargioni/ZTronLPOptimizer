#!/bin/zsh
# the type check of every folder of authors/mutants: the core target as in the kit with the files of the folder over it; for
# fix-out also the two core test files of the kit against the module of that target. Nothing is written into PKG.
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21; PKG=$N/lane/pkg; L=$S/logs; X=$S/authors/scratch/typecheck
B=$PKG/.build/out/Products/Debug; G=$PKG/.build/checkouts/swift-atomics/Sources/_AtomicsShims/include
SDK=$(xcrun --show-sdk-path); PF=$(xcrun --show-sdk-platform-path); TC=$(dirname $(dirname $(xcrun --find swiftc)))
mkdir -p $X/cache
common=(-swift-version 6 -package-name pkg -enable-experimental-feature SuppressedAssociatedTypes -sdk $SDK -I $B -Xcc -I$G -module-cache-path $X/cache -Onone -enable-testing -DDEBUG)
while ! zsh $N/tools/build_lock.sh take reduce21; do sleep 5; done
echo "typecheck start $(date -u +%H:%M:%S) $(uptime)"
files=($PKG/Sources/ZTronLPCore/**/*.swift)
one() { # $1 = folder
  local list=(); for f in $files; do g=$S/authors/mutants/$1/${f#$PKG/}; if [ -e $g ]; then list+=$g; else list+=$f; fi; done
  swiftc -typecheck -parse-as-library -module-name ZTronLPCore $common $list > $X/$1.log 2>&1
  echo "$1: exit $? $(grep -c 'error:' $X/$1.log) errors, $(grep -c 'warning:' $X/$1.log) warnings [$(date -u +%H:%M:%S)]"
}
for m in ${=NAMES:-$(ls -d $S/authors/mutants/*/ | xargs -n1 basename)}; do one $m; done
if [ -n "$WITHTESTS" ]; then
  m=fix-out; mkdir -p $X/mod
  list=(); for f in $files; do g=$S/authors/mutants/$m/${f#$PKG/}; if [ -e $g ]; then list+=$g; else list+=$f; fi; done
  swiftc -emit-module -parse-as-library -module-name ZTronLPCore $common -emit-module-path $X/mod/ZTronLPCore.swiftmodule $list > $X/$m-module.log 2>&1; echo "module of $m: exit $?"
  tests=($PKG/Tests/ZTronLPCoreTests/**/*.swift)
  for t in OpenEndsPartsTests ReducedEndsPartsTests; do
    rest=(); for f in $tests; do [ ${f:t} = $t.swift ] || rest+=$f; done
    swiftc -frontend -typecheck -module-name ZTronLPCoreTests -package-name pkg -swift-version 6 -enable-experimental-feature SuppressedAssociatedTypes -sdk $SDK -target arm64-apple-macosx27.0 \
      -I $X/mod -I $B -Xcc -I$G -Xcc -fmodule-map-file=$PKG/.build/out/Intermediates.noindex/GeneratedModuleMaps/CLAPACKShim.modulemap -module-cache-path $X/cache -F $PF/Developer/Library/Frameworks -I $PF/Developer/usr/lib -plugin-path $TC/lib/swift/host/plugins/testing -plugin-path $TC/lib/swift/host/plugins \
      -primary-file $PKG/Tests/ZTronLPCoreTests/$t.swift $rest > $X/$m-$t.log 2>&1
    echo "$t against $m: exit $? $(grep -c 'error:' $X/$m-$t.log) errors [$(date -u +%H:%M:%S)]"
  done
fi
echo "typecheck done $(date -u +%H:%M:%S) $(uptime)"
zsh $N/tools/build_lock.sh release reduce21
