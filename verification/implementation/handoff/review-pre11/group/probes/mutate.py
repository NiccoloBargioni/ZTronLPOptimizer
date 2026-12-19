import sys
name, path = sys.argv[1], sys.argv[2]
s = open(path).read()
M = {
 'A': [("        if recordRead, !Self.presolveRayHolds(pre, on: original, tolerance: rayTolerance) {",
        "        if false, recordRead, !Self.presolveRayHolds(pre, on: original, tolerance: rayTolerance) {")],
 'B': [("""            await sink.warn(Self.refusedPresolveRay)
            return try await solveReduced(
                original: original, pre: .identity(original), warmStart: warmStart, context: context,""",
         """            await sink.warn(Self.refusedPresolveRay)
            return try await solveReduced(
                original: original, pre: .identity(original), warmStart: .none, context: context,""")],
 'C': [("                !Self.presolveRayHolds(pre, on: original, tolerance: tolerances.dualFeasibility) {",
        "                !Self.presolveRayHolds(pre, on: original, tolerance: Tolerances.default.dualFeasibility) {"),
       ("            for: outcome, presolve: pre, original: original, tolerance: tolerances.dualFeasibility) {",
        "            for: outcome, presolve: pre, original: original, tolerance: Tolerances.default.dualFeasibility) {")],
 'D': [("        if problem.hasIntegerColumns, !again {", "        if problem.hasIntegerColumns {")],
 'E': [("            !Simplex.presolveRayHolds(pre, on: original, tolerance: tolerances.dualFeasibility) {",
        "            !Simplex.presolveRayHolds(pre, on: original, tolerance: Tolerances.default.dualFeasibility) {")],
 'F': [("exactQuotient: cost == 0, zeroCost: zeroCost)", "exactQuotient: false, zeroCost: zeroCost)")],
 'Y': [("        if Self.presolveRecordIsRefused(", "        if false, Self.presolveRecordIsRefused(")],
 'Z': [("""            if pre.unboundedColumn != nil,
                !Self.presolveRayHolds(pre, on: original, tolerance: tolerances.dualFeasibility) {""",
        """            if false, pre.unboundedColumn != nil,
                !Self.presolveRayHolds(pre, on: original, tolerance: tolerances.dualFeasibility) {""")],
}
for old, new in M[name]:
    assert s.count(old) == 1, (name, s.count(old), old[:60])
    s = s.replace(old, new)
open(path, 'w').write(s)
