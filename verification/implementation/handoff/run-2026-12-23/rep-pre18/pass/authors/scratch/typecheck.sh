#!/bin/zsh
# typecheck.sh <target folder of tests> <file>: one test file against PKG's built modules
PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg; A=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18/authors/scratch
P=/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform; X=/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain
B=$PKG/.build/out/Products/Debug
others=(${(f)"$(ls $PKG/Tests/$1/*.swift | grep -v "/$2\$")"})
$X/usr/bin/swift-frontend -frontend -typecheck -primary-file $PKG/Tests/$1/$2 $others -module-name $1 \
  -target arm64-apple-macos14.0 -sdk $P/Developer/SDKs/MacOSX.sdk -I $B -I $P/Developer/usr/lib -F $B -F $P/Developer/Library/Frameworks \
  -module-cache-path $A/typecache -enable-testing -swift-version 6 -Onone -D SWIFT_PACKAGE -D DEBUG -D Xcode -package-name pkg \
  -load-resolved-plugin "$X/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib##TestingMacros" \
  -Xcc -fmodule-map-file=$PKG/.build/checkouts/swift-atomics/Sources/_AtomicsShims/include/module.modulemap \
  -Xcc -fmodule-map-file=$PKG/.build/out/Intermediates.noindex/GeneratedModuleMaps/CLAPACKShim.modulemap 2>&1
