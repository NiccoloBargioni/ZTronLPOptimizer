"""Makes ZZJointPayMutants.swift: the kit's GomoryJointPay.swift as a file of the test target, for the proof run in which the
sources are those of S/base: the same text, with `add` (private in S/base) copied beside it, the two constants written out,
and one change for each value of the environment variable ZZ_MUTANT. Without the variable it is the kit's code."""
import re, sys
kit, base, out = sys.argv[1:]
t = open(kit).read()
def rep(old, new, count=1):
    global t
    assert t.count(old) == count, (t.count(old), old)
    t = t.replace(old, new)
b = open(base).read()
i = b.index("        private static func add(\n")
j = b.index("\n        }\n", i) + len("\n        }\n")
add = re.sub(r'(?m)^    ', '', b[i:j]).replace("private static func add(", "static func add(")
rep("import ZTronLPCore\n", "import Darwin\nimport ZTronLPCore\n@testable import ZTronLPBranchAndBound\n\n/// The change that this run makes to the joint pay; none when it is empty.\nlet zzMutant: String = getenv(\"ZZ_MUTANT\").map { String(cString: $0) } ?? \"\"\n")
rep("extension GomoryCuts.Substitution {\n", "extension GomoryCuts.Substitution {\n" + add + "\n")
rep("static let jointPayColumns = BranchAndBoundConstants.jointPayColumns", "static let jointPayColumns = 16")
rep("static let jointPayPivot = BranchAndBoundConstants.jointPayPivot", "static let jointPayPivot = 0x1p-40")
# margin: the multipliers taken for exact
rep("""        let margin = rows.indices.map { a -> Double in
            guard a < p else { return 0 }
""", """        let margin = rows.indices.map { a -> Double in
            guard a < p, zzMutant != "margin" else { return 0 }
""")
# side: the lower side taken where the sign is not known
rep("if lower == upper || (lower.isFinite && base >= margin) {", "if lower == upper || (lower.isFinite && (base >= margin || zzMutant == \"side\")) {")
# zero: a coefficient below the floor keeps the target it gets
rep("let isBroughtToZero = columns.map { Tableau", "let isBroughtToZero = columns.map { zzMutant != \"zero\" && Tableau")
# sign: step 6 not asked
rep("guard rows.indices.allSatisfy({ signs[$0] == 0 ||", "guard rows.indices.allSatisfy({ zzMutant == \"sign\" || signs[$0] == 0 ||")
# limit: any number of columns
rep("columns.count <= Self.jointPayColumns,", "columns.count <= (zzMutant == \"limit\" ? 1000 : Self.jointPayColumns),")
rep("columns.count + new.count <= Self.jointPayColumns,", "columns.count + new.count <= (zzMutant == \"limit\" ? 1000 : Self.jointPayColumns),")
# anyside: every row taken for one with two sides
rep("return lower && upper ? 0 : lower ? 1 : -1", "return (lower && upper) || zzMutant == \"anyside\" ? 0 : lower ? 1 : -1")
# scale: what is left measured by the largest number of all lines
rep("guard unmet.contains(where: { table[$0][r] > jointPayPivot * scale[$0] })", "guard unmet.contains(where: { table[$0][r] > jointPayPivot * (zzMutant == \"scale\" ? (scale.max() ?? 0) : scale[$0]) })")
# closure: the free columns that share a row are not taken along
rep("                for k in new {\n", "                for k in new where zzMutant != \"closure\" {\n")
# residual: the inverse taken for exact
rep("return Tableau.sumUpward(Tableau.sumUpward(abs(high), abs(low)), error)", "return zzMutant == \"residual\" ? 0 : Tableau.sumUpward(Tableau.sumUpward(abs(high), abs(low)), error)")
# untested: the first zeta taken without the test
rep("if errors.indices.allSatisfy({ side($0, zeta) < zeta[$0] && zeta[$0].isFinite }) { return zeta }", "if zzMutant == \"untested\" || errors.indices.allSatisfy({ side($0, zeta) < zeta[$0] && zeta[$0].isFinite }) { return zeta }")
# transposed: the inverse by the other index
rep("return (rowOf, (0..<p).map { a in rowOf.map { table[$0][a] } })", "return (rowOf, (0..<p).map { a in zzMutant == \"transposed\" ? table[rowOf[a]] : rowOf.map { table[$0][a] } })")
# least: the margin of a row with one side not asked of the multipliers
rep("var lambda = zip(signs, least).map { $0 * $1 }", "var lambda = zip(signs, least).map { zzMutant == \"least\" ? 0 : $0 * $1 }")
open(out, 'w').write(t)
