#!/bin/zsh
# run-bundle.zsh <folder with a copy of the built simplex test bundle> <filter>...: the tests of that copy, so that a long count runs on the
# build that it is about while the lane goes on. Inside a hold of the lock.
D=/Applications/Xcode.app/Contents/Developer
B=$1; shift
export DYLD_FRAMEWORK_PATH=$D/Platforms/MacOSX.platform/Developer/Library/Frameworks
export DYLD_LIBRARY_PATH=$D/Platforms/MacOSX.platform/Developer/usr/lib
args=(); for f in "$@"; do args+=(--filter $f); done
X=$B/ZTronLPSimplexTests.xctest/Contents/MacOS/ZTronLPSimplexTests
exec $D/Toolchains/XcodeDefault.xctoolchain/usr/libexec/swift/pm/swiftpm-testing-helper --test-bundle-path $X $args $X --testing-library swift-testing
