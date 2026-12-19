"""crossed-edits-2.py <package root> check|write : after crossed-edits.py. A singleton row that asks
its column for a value outside the column's box is judged in the rule itself, in the row's own units,
at the end of the box (the owner's decision of 2026-12-14: the same pick as HiGHS)."""
import pathlib, sys
root = pathlib.Path(sys.argv[1]); mode = sys.argv[2]
def edit(rel, pairs):
    p = root / rel; s = p.read_text(); bad = 0
    for old, new in pairs:
        n = s.count(old)
        if n != 1:
            print(f"{rel}: expected 1, found {n}: {old[:80]!r}"); bad += 1; continue
        s = s.replace(old, new)
    if bad: sys.exit(1)
    if mode == "write": p.write_text(s)
    print(f"{rel}: {len(pairs)} edits {'written' if mode == 'write' else 'checked'}")

W = "Sources/ZTronLPCore/Model/PresolveWorkspace.swift"
edit(W, [
 # 1. the rule's documentation and signature
 ("    /// so that the postsolve can hand the column's reduced cost back to the row; otherwise\n"
  "    /// the row stays and only the bounds change.\n"
  "    mutating func singletonRows() {\n"
  "        guard rules.contains(.singletonRows) else { return }\n",
  "    /// so that the postsolve can hand the column's reduced cost back to the row; otherwise\n"
  "    /// the row stays and only the bounds change.\n"
  "    ///\n"
  "    /// **A row that asks for a value outside the column's box** (since 2026-12-14; the\n"
  "    /// owner's decision of that day on §13.17 items 27 (b) and 37: the pick of HiGHS, which\n"
  "    /// fixes the column and judges the row as the empty row it then is). The column can\n"
  "    /// only be at the end of its box nearest to the row, and no point of the box misses the\n"
  "    /// row by less (`verification/lean/SingletonRowAtTheBoxEnd.lean`). So the row is judged\n"
  "    /// there, in its own units, by the check of a row with no column left\n"
  "    /// (`singletonRowHolds(row:coefficient:at:)`, `emptyRowViolation`: the feasibility\n"
  "    /// tolerance as an absolute number, or the rounding floor of what the row's terms are\n"
  "    /// where that is larger, plus the accounted rounding). Where it holds, the column is\n"
  "    /// fixed at that end: the working bounds do not cross and nothing leaves the box the\n"
  "    /// other rules judged. Where it does not, the run is infeasible, with the wording of a\n"
  "    /// column whose bounds cross. Until then the crossed bounds were left to\n"
  "    /// `normalizeBounds`, which read them as one value, the midpoint, when they crossed by\n"
  "    /// at most `feasibility·(1 + |lower|)`: `z = 1e8` and `z = 1e8 + 1` made a fixed column,\n"
  "    /// and `1e6·z = 1e6`, `1e6·z = 1e6 + 0.05` one that missed both rows by 0.025.\n"
  "    ///\n"
  "    /// A row whose own bounds cross (`rl > ru`): beyond the package's definition\n"
  "    /// (`CompiledLP.boundsCross`, the engines' test) the run is infeasible, with P5's\n"
  "    /// wording; within it the row is the equation the engines read, at the midpoint of the\n"
  "    /// two bounds it gives.\n"
  "    ///\n"
  "    /// An integer column under `.integerRounding` keeps the path it had: its bounds are set\n"
  "    /// as the row gives them and `normalizeBounds` rounds and judges them.\n"
  "    ///\n"
  "    /// Returns a reason on failure.\n"
  "    @discardableResult\n"
  "    mutating func singletonRows() -> String? {\n"
  "        guard rules.contains(.singletonRows) else { return nil }\n"),
 # 2. the judgement
 ("            guard column >= 0, coefficient != 0 else { continue }\n"
  "            let (impliedLower, impliedUpper) = singletonBounds(row: i, coefficient: coefficient)\n"
  "            let tightenedLower = impliedLower > xl[column]\n",
  "            guard column >= 0, coefficient != 0 else { continue }\n"
  "            var (impliedLower, impliedUpper) = singletonBounds(row: i, coefficient: coefficient)\n"
  "            if !isInteger[column] || !rules.contains(.integerRounding) {\n"
  "                // The row's own bounds.\n"
  "                if impliedLower > impliedUpper {\n"
  "                    if CompiledLP.boundsCross(lower: rl[i], upper: ru[i], tolerance: feasibility) {\n"
  "                        return \"row \\(lp.names.row(i)) has lower bound \\(rl[i]) above upper bound \\(ru[i])\"\n"
  "                    }\n"
  "                    let middle = 0.5 * (impliedLower + impliedUpper)\n"
  "                    impliedLower = middle\n"
  "                    impliedUpper = middle\n"
  "                }\n"
  "                // The row against the box of its column: judged at the end of the box nearest\n"
  "                // to it. (An end that is not finite is left to `normalizeBounds`, as before.)\n"
  "                let above = impliedLower > xu[column]\n"
  "                if above || impliedUpper < xl[column] {\n"
  "                    let end = above ? xu[column] : xl[column]\n"
  "                    if end.isFinite {\n"
  "                        guard singletonRowHolds(row: i, coefficient: coefficient, at: end) else {\n"
  "                            let (lower, upper) = above ? (impliedLower, xu[column]) : (xl[column], impliedUpper)\n"
  "                            return \"column \\(lp.names.column(column)) has lower bound \\(lower) above upper bound \\(upper)\"\n"
  "                        }\n"
  "                        impliedLower = end\n"
  "                        impliedUpper = end\n"
  "                    }\n"
  "                }\n"
  "            }\n"
  "            let tightenedLower = impliedLower > xl[column]\n"),
 # 3. the end of the rule returns nil, and the probe
 ("            } else if tightenedLower || tightenedUpper {\n"
  "                record(nil, rule: .singletonRows, boundsTightened: (tightenedLower ? 1 : 0) + (tightenedUpper ? 1 : 0))\n"
  "                changed = true\n"
  "            }\n"
  "        }\n"
  "    }\n",
  "            } else if tightenedLower || tightenedUpper {\n"
  "                record(nil, rule: .singletonRows, boundsTightened: (tightenedLower ? 1 : 0) + (tightenedUpper ? 1 : 0))\n"
  "                changed = true\n"
  "            }\n"
  "        }\n"
  "        return nil\n"
  "    }\n"
  "\n"
  "    /// Whether row `row`, whose one active column has the entry `coefficient`, holds with\n"
  "    /// that column at `value`: the row as the empty row it is once the value is substituted\n"
  "    /// (`substitute(row:coefficient:value:)`, `emptyRowViolation(_:)`), so with the\n"
  "    /// tolerance, the rounding floor and the accounted rounding of that check, the product\n"
  "    /// and the difference of this substitution included. `singletonRows()` asks it for a row\n"
  "    /// that wants its column outside the column's box, at the end of the box.\n"
  "    ///\n"
  "    /// Nothing of the workspace is changed on return: the six numbers of the row that\n"
  "    /// `substitute` writes are put back. O(1), no allocation where the row holds.\n"
  "    ///\n"
  "    /// - Precondition: the row is active.\n"
  "    mutating func singletonRowHolds(row: Int, coefficient: Double, at value: Double) -> Bool {\n"
  "        let saved = (rl[row], ru[row], rlRounding[row], ruRounding[row], rowShift[row], rowCount[row])\n"
  "        substitute(row: row, coefficient: coefficient, value: value)\n"
  "        let holds = emptyRowViolation(row) == nil\n"
  "        (rl[row], ru[row], rlRounding[row], ruRounding[row], rowShift[row], rowCount[row]) = saved\n"
  "        return holds\n"
  "    }\n"),
 # 4. the driver
 ("            singletonRows()\n"
  "            if let reason = dominatedColumns() { return .infeasible(reason) }\n",
  "            if let reason = singletonRows() { return .infeasible(reason) }\n"
  "            if let reason = dominatedColumns() { return .infeasible(reason) }\n"),
 # 5. normalizeBounds' comment, written by crossed-edits.py, said the singleton row gets here
 ("                // (`CompiledLP.boundsCross`; the rule of HiGHS, since 2026-12-14: until then\n"
  "                // the tolerance was relative to the bound, and two rows `z = 1e8`,\n"
  "                // `z = 1e8 + 1` made a fixed column). The one place where a working bound\n"
  "                // loosens: the midpoint is half the gap, at most half the tolerance, outside\n"
  "                // the box the rules judged before (what that means for a row P2 removed is\n"
  "                // in `PresolveRules+RedundantRows.swift`). The midpoint is v0.1's value,\n"
  "                // pinned bit for bit.\n",
  "                // (`CompiledLP.boundsCross`; the rule of HiGHS, since 2026-12-14: until then\n"
  "                // the tolerance was relative to the bound). These are bounds the model gives\n"
  "                // crossed, or that a rule other than the singleton rows left so: a singleton\n"
  "                // row that asks for a value outside the box is judged in its own rule and\n"
  "                // leaves no crossing (`singletonRows()`). The one place where a working\n"
  "                // bound loosens: the midpoint is half the gap, at most half the tolerance,\n"
  "                // outside the box the rules judged before (what that means for a row P2\n"
  "                // removed is in `PresolveRules+RedundantRows.swift`). The midpoint is v0.1's\n"
  "                // value.\n"),
])
edit("Sources/ZTronLPCore/Model/PresolveRules+RedundantRows.swift", [
 ("// with one exception: `normalizeBounds` collapses bounds that a singleton row made cross by\n"
  "// no more than the feasibility tolerance (a gap g ≤ feasibility, an absolute number since\n"
  "// 2026-12-14, `CompiledLP.boundsCross`) to their midpoint. The midpoint lies g/2 outside\n"
  "// the box this rule judged. So after a collapse of column j a removed row i can be missed\n"
  "// by at most |a_ij|·g/2 ≤ |a_ij|·feasibility/2, at a point that already misses x_j's own\n"
  "// bound, as the model gives it, by g/2 (the midpoint is v0.1's value, pinned by\n"
  "// `theReducedValuesOfTheNetlibSetArePinned`). That is within `removalTolerance` only where\n"
  "// |a_ij| is small. (Until 2026-12-14 the gap could be g ≤ feasibility·(1 + |bound|):\n"
  "// `x − z ≥ 0` with x in [1e6, 2e6], z in [0, 1e6] was removed (L = 0), a singleton row\n"
  "// `x ≤ 1e6 − 0.05` then collapsed x to 999999.975, and z = 1e6 missed the removed row by\n"
  "// 0.025. Now that singleton row makes the problem infeasible.)\n",
  "// with one exception: `normalizeBounds` collapses bounds that cross by no more than the\n"
  "// feasibility tolerance (a gap g ≤ feasibility, an absolute number since 2026-12-14,\n"
  "// `CompiledLP.boundsCross`) to their midpoint. The midpoint lies g/2 outside the box this\n"
  "// rule judged. So after a collapse of column j a removed row i can be missed by at most\n"
  "// |a_ij|·g/2 ≤ |a_ij|·feasibility/2, at a point that already misses x_j's own bound, as\n"
  "// the model gives it, by g/2. That is within `removalTolerance` only where |a_ij| is\n"
  "// small. Since 2026-12-14 a singleton row no longer makes bounds cross: one that asks for a\n"
  "// value outside the box fixes the column at the end of the box, inside it, or ends the run\n"
  "// (`singletonRows()`). (Until then a singleton row could cross the bounds by\n"
  "// g ≤ feasibility·(1 + |bound|): `x − z ≥ 0` with x in [1e6, 2e6], z in [0, 1e6] was\n"
  "// removed (L = 0), a singleton row `x ≤ 1e6 − 0.05` then collapsed x to 999999.975, and\n"
  "// z = 1e6 missed the removed row by 0.025. Now that singleton row makes the problem\n"
  "// infeasible.)\n"),
])
edit("Sources/ZTronLPCore/Model/PresolveRules+SlackColumns.swift", [
 ("//     is judged once it is a singleton row (through the bounds of its column, at the\n"
  "//     tolerance of `normalizeBounds`, absolute since 2026-12-14) or empty (`emptyRowViolation`, each side\n",
  "//     is judged once it is a singleton row (against the box of its column, by the check\n"
  "//     of an empty row, since 2026-12-14: `singletonRows()`) or empty (`emptyRowViolation`, each side\n"),
])
