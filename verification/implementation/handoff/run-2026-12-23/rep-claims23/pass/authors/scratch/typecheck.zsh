#!/bin/zsh
# typecheck.zsh <name> [folder of a mutant]: a type check, not a build, of the simplex target with the kit's sources and the folder's files over
# them, against the modules that build 5 left. Inside a hold of the lock.
N=/private/tmp/claude-501/s/523035753280/scratchpad/run; S=$N/rep-claims23; PKG=$N/lane/pkg
T=/Applications/Xcode.app/Contents/Developer; D=$PKG/.build/out/Products/Debug; G=$PKG/.build/out/Intermediates.noindex/GeneratedModuleMaps
A=$PKG/.build/checkouts/swift-atomics/Sources/_AtomicsShims/include
files=(); for f in $(find $PKG/Sources/ZTronLPSimplex -name '*.swift'); do o=$2/Sources/ZTronLPSimplex/${f:t}; if [ -n "$2" ] && [ -e "$o" ]; then files+=($o); else files+=($f); fi; done
$T/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc -typecheck -module-name ZTronLPSimplex -swift-version 6 -package-name pkg -sdk $T/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk -target arm64-apple-macos14.0 -module-cache-path $S/authors/scratch/modcache -I $D -F $D/PackageFrameworks -Xcc -I$A -Xcc -fmodule-map-file=$G/CLAPACKShim.modulemap $files > $S/logs/typecheck-$1.log 2>&1
echo "$1: exit $? errors $(grep -c 'error:' $S/logs/typecheck-$1.log) warnings $(grep -c 'warning:' $S/logs/typecheck-$1.log), files of the folder $(print -l $files | grep -c /mutants/)"
