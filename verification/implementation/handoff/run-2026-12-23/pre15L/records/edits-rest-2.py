Q = 'Tests/ZTronLPSimplexTests/NearMultipleMeasureNoteTests.swift'
EDITS = [
(Q,
'''    /// near multiples taken inside their range (`nearDuplicateColumns == .acceptedInsideRange`, "the
    /// default" of this text, which it was when this was measured), with the near multiples left to
    /// the engine (`nearDuplicateColumns == .left`), and
    /// without presolve. Counted by the review's reading''',
'''    /// near multiples taken inside their range (`nearDuplicateColumns == .acceptedInsideRange`, the
    /// default when this was measured), with the near multiples left to the engine
    /// (`nearDuplicateColumns == .left`), and without presolve. Counted by the review's reading'''),
(Q,
'''    /// column's terms): of the 30 by the default 7 are beyond it, the largest 371 times, and of
''',
'''    /// column's terms): of the 30 of the first way 7 are beyond it, the largest 371 times, and of
'''),
]
