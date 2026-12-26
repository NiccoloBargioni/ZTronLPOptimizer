#!/bin/zsh
# probe.sh <binary> <source…>: a runner of mine against PKG's debug objects; the modules in $ALT take the place of PKG's. Inside the lock only.
P=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg; A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18/authors/scratch
B=$P/.build/out/Products/Debug; G=$P/.build/out/Intermediates.noindex/GeneratedModuleMaps
maps=(); for f in $G/*.modulemap(N); do maps+=(-Xcc -fmodule-map-file=$f); done
out=$1; shift
inc=(-I $B); [ -n "$ALT" ] && inc=(-I $ALT -I $B)
objs=(); for m in ZTronLPSimplex ZTronLPInteriorPoint ZTronLPBranchAndBound ZTronLPNumerics ZTronLPCore ZTronLPTestSupport CLAPACKShim Atomics _AtomicsShims HeapModule InternalCollectionsUtilities; do
  [ -n "$ALT" ] && [ -e $ALT/$m.o ] && objs+=($ALT/$m.o) || objs+=($B/$m.o); done
xcrun swiftc -swift-version 6 -package-name pkg -Onone -parse-as-library $inc -I $P/.build/checkouts/swift-atomics/Sources/_AtomicsShims/include $maps -module-cache-path $A/cache -target arm64-apple-macosx15.0 \
  -o $A/$out "$@" $objs -framework Accelerate -framework Foundation || exit 1
date -u "+$out compiled %H:%M:%S"
