"""crossed-edits.py <package root> check|write : the rule on crossed bounds made absolute
(the owner's decision of 2026-12-14: the same pick as HiGHS). Sources only; exact, once."""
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

edit("Sources/ZTronLPCore/Model/CrossedBounds.swift", [
 ("    /// True when the lower bound exceeds the upper one by more than\n"
  "    /// `tolerance · (1 + |lower|)`. That is the rule `Presolve` applies to a continuous column:\n"
  "    /// a smaller crossing is rounding noise and describes a fixed value. Also true when the\n",
  "    /// True when the lower bound exceeds the upper one by more than `tolerance`, taken as an\n"
  "    /// absolute number whatever the size of the bounds. That is the rule of HiGHS, and the\n"
  "    /// package's since 2026-12-14; until then the tolerance was relative,\n"
  "    /// `tolerance · (1 + |lower|)`, under which `x = 1e8` and `x = 1e8 + 1` were one value.\n"
  "    /// It is the rule `Presolve` applies to a continuous column: a smaller crossing describes\n"
  "    /// a fixed value, the midpoint, which misses each bound by at most half the tolerance\n"
  "    /// (`verification/lean/CrossedBounds.lean`). From 2²⁹ on, two doubles that differ at all\n"
  "    /// differ by more than 1e-7, the default tolerance: there every crossing is crossed, a\n"
  "    /// crossing of one unit in the last place included (so does HiGHS). Also true when the\n"),
 ("        return lower - upper > tolerance * (1 + Swift.abs(lower))\n",
  "        return lower - upper > tolerance\n"),
])
edit("Sources/ZTronLPCore/Model/PresolveWorkspace.swift", [
 ("            let gap = xl[j] - xu[j]\n"
  "            if (!isInteger[j] || !rules.contains(.integerRounding)) && gap <= feasibility * (1 + Swift.abs(xl[j])) {\n"
  "                // Bounds that cross by rounding noise describe a fixed column. The one place\n"
  "                // where a working bound loosens: the midpoint is half the gap outside the box\n"
  "                // the rules judged before (what that means for a row P2 removed is in\n"
  "                // `PresolveRules+RedundantRows.swift`). v0.1's value, pinned bit for bit.\n",
  "            let oneValue = !CompiledLP.boundsCross(lower: xl[j], upper: xu[j], tolerance: feasibility)\n"
  "            if (!isInteger[j] || !rules.contains(.integerRounding)) && oneValue {\n"
  "                // Bounds that cross by no more than the feasibility tolerance, as an absolute\n"
  "                // number, describe a fixed column: the package's one definition of crossed\n"
  "                // (`CompiledLP.boundsCross`; the rule of HiGHS, since 2026-12-14: until then\n"
  "                // the tolerance was relative to the bound, and two rows `z = 1e8`,\n"
  "                // `z = 1e8 + 1` made a fixed column). The one place where a working bound\n"
  "                // loosens: the midpoint is half the gap, at most half the tolerance, outside\n"
  "                // the box the rules judged before (what that means for a row P2 removed is\n"
  "                // in `PresolveRules+RedundantRows.swift`). The midpoint is v0.1's value,\n"
  "                // pinned bit for bit.\n"),
])
edit("Sources/ZTronLPCore/Model/PresolveRules+RedundantRows.swift", [
 ("// with one exception: `normalizeBounds` collapses bounds that a singleton row made cross by\n"
  "// rounding noise (a gap g ≤ feasibility·(1 + |bound|)) to their midpoint. The midpoint lies\n"
  "// g/2 outside the box this rule judged: `x − z ≥ 0` with x in [1e6, 2e6], z in [0, 1e6] is\n"
  "// removed (L = 0); a singleton row `x ≤ 1e6 − 0.05` then collapses x to 999999.975, and\n"
  "// z = 1e6 misses the removed row by 0.025. So after a collapse of column j a removed row i\n"
  "// can be missed by at most |a_ij|·g/2, at a point that already misses x_j's own bound, as\n"
  "// the model gives it, by g/2. That is v0.1's tolerance for crossed bounds (the midpoint is\n"
  "// pinned by `theReducedValuesOfTheNetlibSetArePinned`), relative to the bound's magnitude, and\n"
  "// it is not within `removalTolerance`.\n",
  "// with one exception: `normalizeBounds` collapses bounds that a singleton row made cross by\n"
  "// no more than the feasibility tolerance (a gap g ≤ feasibility, an absolute number since\n"
  "// 2026-12-14, `CompiledLP.boundsCross`) to their midpoint. The midpoint lies g/2 outside\n"
  "// the box this rule judged. So after a collapse of column j a removed row i can be missed\n"
  "// by at most |a_ij|·g/2 ≤ |a_ij|·feasibility/2, at a point that already misses x_j's own\n"
  "// bound, as the model gives it, by g/2 (the midpoint is v0.1's value, pinned by\n"
  "// `theReducedValuesOfTheNetlibSetArePinned`). That is within `removalTolerance` only where\n"
  "// |a_ij| is small. (Until 2026-12-14 the gap could be g ≤ feasibility·(1 + |bound|):\n"
  "// `x − z ≥ 0` with x in [1e6, 2e6], z in [0, 1e6] was removed (L = 0), a singleton row\n"
  "// `x ≤ 1e6 − 0.05` then collapsed x to 999999.975, and z = 1e6 missed the removed row by\n"
  "// 0.025. Now that singleton row makes the problem infeasible.)\n"),
])
edit("Sources/ZTronLPCore/Model/PresolveRules+SlackColumns.swift", [
 ("//     is judged once it is a singleton row (through the bounds of its column, at the\n"
  "//     relative tolerance of `normalizeBounds`) or empty (`emptyRowViolation`, each side\n",
  "//     is judged once it is a singleton row (through the bounds of its column, at the\n"
  "//     tolerance of `normalizeBounds`, absolute since 2026-12-14) or empty (`emptyRowViolation`, each side\n"),
])
edit("Sources/ZTronLPCore/Model/Presolve.swift", [
 ("        ///   the upper bound is infeasible), with the substitution of bounds that cross by\n"
  "        ///   rounding noise into a fixed column (for an integer column only when\n",
  "        ///   the upper bound is infeasible), with the substitution of bounds that cross by\n"
  "        ///   no more than the feasibility tolerance, an absolute number\n"
  "        ///   (`CompiledLP.boundsCross`), into a fixed column (for an integer column only when\n"),
])
