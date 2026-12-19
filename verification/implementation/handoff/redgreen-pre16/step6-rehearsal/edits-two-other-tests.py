import pathlib, sys
root = pathlib.Path(sys.argv[1]); mode = sys.argv[2]
def edit(rel, pairs):
    p = root / rel; s = p.read_text(); bad = 0
    for old, new, count in pairs:
        n = s.count(old)
        if n != count:
            print(f"{rel}: expected {count}, found {n}: {old[:90]!r}"); bad += 1; continue
        s = s.replace(old, new)
    if bad: sys.exit(1)
    if mode == "write": p.write_text(s)
    print(f"{rel}: {len(pairs)} edits {'written' if mode == 'write' else 'checked'}")
edit("Tests/ZTronLPCoreTests/PresolveBasisTests.swift", [
 ("        let third = Presolve.run(equality)\n",
  "        // (The rules before P8, PRE-16.6: with P8 the answer is the same and the basis another\n"
  "        // one, `duplicateColumnsAreInTheDefaultRules` of `PresolveTests`.)\n"
  "        let third = Presolve.run(equality, options: .init(rules: Presolve.Options.Rules.all.subtracting(.duplicateColumns)))\n", 1)])
edit("Tests/ZTronLPSimplexTests/PresolveRayCheckMeasurementTests.swift", [
 ("    /// optimal (`FreeColumnSingletonsEngineTests`); these three were solved twice.\n",
  "    /// optimal (`FreeColumnSingletonsEngineTests`); these three were solved twice. Since rule\n"
  "    /// P8 is among the default rules (PRE-16.6) seed 29 is a fourth: there a merge makes a\n"
  "    /// column without bounds, rule P6 takes it, and the cost left behind is a rounding of the\n"
  "    /// data (`ReviewPRE163FindingTests`, red; §13.17 items 28 and 37).\n", 1),
 ("        #expect(again == [2, 37, 66], \"\\(again)\")\n", "        #expect(again == [2, 29, 37, 66], \"\\(again)\")\n", 1)])
