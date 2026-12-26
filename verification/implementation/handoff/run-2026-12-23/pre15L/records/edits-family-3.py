A = 'Tests/ZTronLPSimplexTests/DefaultLeavesNearMultiplesTests.swift'
EDITS = [
(A,
'''    /// like). Of those, 58 are of columns that are multiples as written and 149 of columns that
    /// became multiples when rows left. Of the other 12, a column of the pair has left by the
    /// end on 10.
''',
'''    /// like). Of those, 58 are of columns that are multiples as written, with costs that are a
    /// rounded product as written, and 149 of columns that became multiples when rows left. Of
    /// the other 12, a column of the pair has left by the end on 10.
'''),
(A,
'''                if let written = fresh.dominationResiduals(kept: pair.kept, removed: pair.removed, ratio: pair.ratio) {
                    if written.rounded { asWritten += 1 }
                } else {
''',
'''                if let written = fresh.dominationResiduals(kept: pair.kept, removed: pair.removed, ratio: pair.ratio) {
                    if written.rounded, fresh.mergeCostsTest(kept: pair.kept, removed: pair.removed, ratio: pair.ratio) != nil { asWritten += 1 }
                } else {
'''),
]
