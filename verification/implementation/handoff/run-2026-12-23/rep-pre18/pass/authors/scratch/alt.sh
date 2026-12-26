#!/bin/zsh
# alt.sh <module dir> <src root> [module…]: modules compiled apart from the sources under <src root> (debug). Inside the lock only.
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg; A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18/authors/scratch
B=$P/.build/out/Products/Debug; G=$P/.build/out/Intermediates.noindex/GeneratedModuleMaps; M=$1; SRC=$2; shift 2
maps=(); for f in $G/*.modulemap(N); do maps+=(-Xcc -fmodule-map-file=$f); done
mkdir -p $M; common=(-swift-version 6 -package-name pkg -Onone -parse-as-library -enable-testing -wmo -I $M -I $B -I $P/.build/checkouts/swift-atomics/Sources/_AtomicsShims/include $maps -module-cache-path $A/cache -target arm64-apple-macosx15.0)
for m in "$@"; do
  xcrun swiftc -module-name $m -emit-module -emit-module-path $M/$m.swiftmodule -emit-object -o $M/$m.o $common $SRC/Sources/$m/**/*.swift || exit 1
done
date -u "+modules compiled %H:%M:%S"
