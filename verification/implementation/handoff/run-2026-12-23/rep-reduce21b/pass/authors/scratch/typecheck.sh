#!/bin/zsh
# the type check of the folders of authors/mutants that were seen red by a switch and are not built here (fix-out is built by the proof run):
# the module of the changed file as in the kit, with the file of the folder in its place. Nothing is written into PKG. (After the first pass's script.)
N=/private/tmp/claude-501/s/523035753280/scratchpad/run
S=$N/rep-reduce21b; PKG=$N/lane/pkg; X=$S/authors/scratch/typecheck
B=$PKG/.build/out/Products/Debug; G=$PKG/.build/checkouts/swift-atomics/Sources/_AtomicsShims/include
SDK=$(xcrun --show-sdk-path); M=$PKG/.build/out/Intermediates.noindex/GeneratedModuleMaps/CLAPACKShim.modulemap
mkdir -p $X/cache
common=(-swift-version 6 -package-name pkg -enable-experimental-feature SuppressedAssociatedTypes -sdk $SDK -I $B -Xcc -I$G -Xcc -fmodule-map-file=$M -module-cache-path $X/cache -Onone -enable-testing -DDEBUG)
while ! zsh $N/tools/build_lock.sh take reduce21b; do sleep 5; done
echo "typecheck start $(date -u +%H:%M:%S) $(uptime)"
one() { # $1 = folder, $2 = module
  local list=(); for f in $PKG/Sources/$2/**/*.swift; do g=$S/authors/mutants/$1/${f#$PKG/}; if [ -e $g ]; then list+=$g; else list+=$f; fi; done
  swiftc -typecheck -parse-as-library -module-name $2 $common $list > $X/$1.log 2>&1
  echo "$1 ($2): exit $? $(grep -c 'error:' $X/$1.log) errors, $(grep -c 'warning:' $X/$1.log) warnings [$(date -u +%H:%M:%S)]"
}
for m in note-never note-always; do one $m ZTronLPCore; done
for m in after-a-limit after-optimal lost-point worse-point contradiction as-reduced; do one $m ZTronLPBranchAndBound; done
zsh $N/tools/build_lock.sh release reduce21b
echo "typecheck done $(date -u +%H:%M:%S) $(uptime)"
