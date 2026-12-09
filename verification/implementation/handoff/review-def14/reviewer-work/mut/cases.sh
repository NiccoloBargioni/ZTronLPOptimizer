#!/bin/bash
# cases.sh <lint>: the five D14 cases of lint-selftest.sh plus extra probes
LINT=$1; WORK=$(mktemp -d /private/tmp/claude-501/s/088141290024/scratchpad/review-def14/work/mut/run.XXXX); N=0
run() { N=$((N+1)); R=$WORK/$N; mkdir -p $R/$(dirname $2); printf '%s\n' "$3" > $R/$2; [ -n "${4:-}" ] && { mkdir -p $R/Scripts; printf '%s\n' "$4" > $R/Scripts/tolerance-allowlist.txt; }; OUT=$(bash $LINT $R 2>&1); RC=$?
  if [ "$1" = reject ]; then echo "$OUT" | grep -q 'raw tolerance literal' && r=ok || r=FAIL; else [ $RC -eq 0 ] && r=ok || r=FAIL; fi; printf '%s ' "$r"; }
echo -n "selftest: "
run reject Sources/X/V.swift 'func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 1e-9 }'
run accept Sources/X/Constants.swift $'enum XConstants {\n    /// Protects: near-equal values.\n    static let tolerance = 1e-9\n}'
run accept Sources/X/V.swift $'// Two values within 1e-9 are equal.\n/* and 1e-9\n   1e-9 */\nfunc same(_ a: Int, _ b: Int) -> Bool { a == b }'
run accept Sources/X/V.swift $'public struct Tolerances {\n    public var harris: Double = 1e-9\n}\nextension Tolerances {\n    static let tight = 1e-12\n}'
run accept Sources/X/V.swift 'let message = "below 1e-9" // not 1e-9'
echo -n "| probes: "
run reject Sources/X/V.swift $'struct Tolerances {\n  var a = 1e-9\n}\nlet b = 2e-9\nfunc f() {\n}'
run reject Sources/X/V.swift $'enum E {\n  struct Tolerances { let a = 1e-9 }\n}'
run reject Sources/X/V.swift 'let a = 1e-9 // why'
run reject Sources/X/V.swift $'func f() -> Double { 1e-9 + 1e-9 }' $'Sources/X/V.swift\t1e-9\t1'
run reject Sources/X/SimplexConstants.swift 'let a = 1e-9'
run reject Sources/X/V.swift $'struct S {\n  static let a = 1e-9\n}'
echo
rm -rf $WORK
