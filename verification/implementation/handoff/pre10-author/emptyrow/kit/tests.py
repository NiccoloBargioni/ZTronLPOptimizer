root = '/private/tmp/claude-501/s/917492272677/scratchpad/pre10/pkg/'
def edit(path, pairs):
    text = open(root + path).read()
    for old, new in pairs:
        assert text.count(old) == 1, (path, old[:70], text.count(old))
        text = text.replace(old, new)
    open(root + path, 'w').write(text)

edit('Tests/ZTronLPCoreTests/PresolveTests.swift', [
('''    /// number), so the same tolerance of the empty-row check, 1e-7·(1 + |fl(a·v)|), and of
    /// P1's verdict.
''', '''    /// number), so the same tolerance of the empty-row check and of P1's verdict. Of the
    /// empty-row check (as revised 2026-12-12, §4.3) both numbers are the same: the relative
    /// one, 1e-7·(1 + |fl(a·v)|), and the one of rounding, which reads the same size and
    /// the same accounted rounding.
'''),
('''                    #expect(fixed.emptyRowTolerance(row: 0, side: side) == 1e-7 * (1 + moved), "a \\(a), v \\(v), \\(side)")
''', '''                    #expect(fixed.relativeEmptyRowTolerance(row: 0, side: side) == 1e-7 * (1 + moved), "a \\(a), v \\(v), \\(side)")
                    #expect(
                        widened.roundingEmptyRowTolerance(row: 0, side: side) == fixed.roundingEmptyRowTolerance(row: 0, side: side),
                        "a \\(a), v \\(v), \\(side)")
'''),
('''    /// s at its lower bound −1e10) and 0 off ru: rl = 100 + δ, ru = 3e10, exact (integers
    /// below 2⁵³). x leaves at 100: rl = δ. The empty row asks δ ≤ 0 and misses by δ. What
    /// moved into the lower side is 1e10 + 100, so its tolerance is 1e-7·(1 + 100 + 1e10) =
    /// 1000.0000101: δ = 500 passes and δ = 2000 does not. Into the upper side moved the 100
    /// of x alone. Upper side: the mirror image, ru = −δ. With s fixed at the supplying
    /// bound the fixed-column rule leaves the same judged bound and `rowShift` = 1e10 + 100:
    /// the same verdicts. 500 is 5e-8 of 1e10, inside the relative tolerance 1e-7; 2000 is
    /// 2e-7, outside.
''', '''    /// s at its lower bound −1e10) and 0 off ru: rl = 100 + δ, ru = 3e10, exact (δ is a
    /// multiple of 2⁻¹⁹, the unit in the last place of 1e10, and every number is under 2⁵³
    /// of those). x leaves at 100: rl = δ. The empty row asks δ ≤ 0 and misses by δ. What
    /// moved into the lower side is 1e10 + 100, between 2³³ and 2³⁴: its rounding floor is
    /// 4·2⁻¹⁹ = 2⁻¹⁷ = 7.6e-6, nothing was rounded, so the tolerance of the side is 2⁻¹⁷
    /// (the empty-row check as revised 2026-12-12, §4.3): δ = 2⁻¹⁸ passes and δ = 2⁻¹⁶ does
    /// not. Into the upper side moved the 100 of x alone: judged at that size the tolerance
    /// would be 1e-7 (4·ulp(100) = 5.7e-14 is below it) and δ = 2⁻¹⁸ = 3.8e-6 would be
    /// refused, so the test still tells the two sizes apart. Upper side: the mirror image,
    /// ru = −δ. With s fixed at the supplying bound the fixed-column rule leaves the same
    /// judged bound and `rowShift` = 1e10 + 100: the same verdicts.
    ///
    /// Before the revision the tolerance was 1e-7·(1 + 100 + 1e10) = 1000.0000101 and the
    /// two misses of this test were 500 and 2000. A miss of 500 beside 1e10 is refused now
    /// (finding G1 of the closing review of group PRE-10).
'''),
('''            for (miss, refused) in [(500.0, false), (2000.0, true)] {
''', '''            for (miss, refused) in [(0x1p-18, false), (0x1p-16, true)] {
'''),
])

edit('Tests/ZTronLPCoreTests/PresolveTests+ReviewGaps.swift', [
('''    ///     1e10 + 1 + 100 + 500 ≤ x + s1 + s2 ≤ 3e10,   s1 in [0, 1e10], s2 in [0, 1]
    ///
    /// The number of the lower side is the sum, 1e10 + 1, as two substituted columns of
    /// those sizes leave `rowShift`; the widened bound is 600 exactly. With x leaving at 100
    /// the empty row is missed by 500 and judged at 1e-7·(1 + 100 + 1e10 + 1): not refused,
    /// as with one slack (`aSideMovedByAWideningIsJudgedAtWhatMovedIntoIt`). A second
    /// widening that overwrote the first would leave the number 1 and refuse it.
''', '''    ///     1e10 + 1 + 100 + 2⁻¹⁸ ≤ x + s1 + s2 ≤ 3e10,   s1 in [0, 1e10], s2 in [0, 1]
    ///
    /// The number of the lower side is the sum, 1e10 + 1, as two substituted columns of
    /// those sizes leave `rowShift`; the widened bound is 100 + 2⁻¹⁸ exactly (2⁻¹⁸ is two
    /// units in the last place of 1e10). With x leaving at 100 the empty row is missed by
    /// 2⁻¹⁸ = 3.8e-6 and judged at the size 1e10 + 101: the rounding floor of the side is
    /// 4·2⁻¹⁹ = 2⁻¹⁷ = 7.6e-6, nothing was rounded, the tolerance is 2⁻¹⁷: not refused, as
    /// with one slack (`aSideMovedByAWideningIsJudgedAtWhatMovedIntoIt`). A second widening
    /// that overwrote the first would leave the number 1, the side would be judged at 101,
    /// where the tolerance is 1e-7, and the row would be refused.
    ///
    /// Brought up to date with the empty-row check as revised 2026-12-12 (§4.3): the miss
    /// was 500, judged at 1e-7·(1 + 100 + 1e10 + 1), which that check now refuses.
'''),
('''            rows: [[1, 1, 1]], rl: [1e10 + 1 + 100 + 500], ru: [3e10], c: [1, 0, 0], xl: [-1000, 0, 0],
''', '''            rows: [[1, 1, 1]], rl: [1e10 + 1 + 100 + 0x1p-18], ru: [3e10], c: [1, 0, 0], xl: [-1000, 0, 0],
'''),
('''        #expect(workspace.rl == [600] && workspace.ru == [3e10], "\\(workspace.rl) \\(workspace.ru)")
''', '''        #expect(workspace.rl == [100 + 0x1p-18] && workspace.ru == [3e10], "\\(workspace.rl) \\(workspace.ru)")
'''),
('''        #expect(workspace.rl == [500])
        #expect(workspace.emptyRowViolation(0) == nil, "\\(String(describing: workspace.emptyRowViolation(0)))")
''', '''        #expect(workspace.rl == [0x1p-18])
        #expect(workspace.emptyRowViolation(0) == nil, "\\(String(describing: workspace.emptyRowViolation(0)))")
'''),
])

edit('Tests/ZTronLPCoreTests/PresolveTests+EmptyRowCheck.swift', [
('''                guard let workspace = Self.emptied(row, rl: missed ? rl + 1e-9 * row.magnitude : rl, ru: ru) else {
''', '''                // The missed row has no upper bound, so that its own bounds do not cross.
                guard let workspace = Self.emptied(row, rl: missed ? rl + 1e-9 * row.magnitude : rl, ru: missed ? inf : ru) else {
'''),
('''    /// 1. Never laxer. On 2,000 generated rows, with the bounds that hold and with the lower
    /// bound moved up by 1e-9 of the terms, the tolerance of each side is at most the
''', '''    /// 1. Never laxer. On 2,000 generated rows, with the bounds that hold and with the lower
    /// bound moved up by 1e-9 of the terms and no upper bound, the tolerance of each side is at most the
'''),
])
print('ok')
