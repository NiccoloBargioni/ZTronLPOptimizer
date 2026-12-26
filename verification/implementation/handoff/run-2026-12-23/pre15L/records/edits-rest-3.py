Q = 'Tests/ZTronLPSimplexTests/NearMultipleMeasureNoteTests.swift'
EDITS = [
(Q,
'''    /// (`nearDuplicateColumns == .left`), and without presolve. Counted by the review's reading (`costsOnNoBound`: a reduced cost beyond
    /// 1e-7 and the rounding of its own sum on a bound that its column is not on): 30 on 23 models,
''',
'''    /// (`nearDuplicateColumns == .left`), and without presolve. Counted by the review's reading
    /// (`costsOnNoBound`: a reduced cost beyond
    /// 1e-7 and the rounding of its own sum on a bound that its column is not on): 30 on 23 models,
'''),
]
