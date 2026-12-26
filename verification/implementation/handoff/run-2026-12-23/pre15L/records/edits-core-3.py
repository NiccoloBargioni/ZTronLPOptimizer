T = 'Tests/ZTronLPCoreTests/PresolveTests.swift'
EDITS = [
(T,
'''        // The whole problem of part 3: feasible, and not answered infeasible.
        let whole = near(upper: 1e6, lower: 1 + 5e-5)
        for (name, options) in [("P8", Self.onlyDuplicateColumns), ("v01+P8", Self.withDuplicateColumns)] {
''',
'''        // The whole problem of part 3: feasible, and not answered infeasible, by the default and
        // behind the reading with the range test.
        let whole = near(upper: 1e6, lower: 1 + 5e-5)
        var withInsideRange = Self.withDuplicateColumns
        withInsideRange.nearDuplicateColumns = .acceptedInsideRange
        for (name, options) in [
            ("P8", Self.onlyDuplicateColumns), ("v01+P8", Self.withDuplicateColumns), ("P8, inside the range", insideRange),
            ("v01+P8, inside the range", withInsideRange),
        ] {
'''),
]
