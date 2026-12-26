P = "Sources/ZTronLPCore/Model/Presolve.swift"
D = "Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift"
T3 = "Tests/ZTronLPCoreTests/PresolveMILPTests+Doubleton.swift"
EDITS = [
    ("replace", P,
"""        /// The working bounds the removed column left with.
        let removedLower: Double
        let removedUpper: Double
""",
"""        /// The working bounds the removed column left with.
        let removedLower: Double
        let removedUpper: Double
        /// The working bounds the kept column had before the step (MPR-04.3: where the
        /// kept column comes back on a bound of its own, its status is read against these).
        let keptLower: Double
        let keptUpper: Double
        /// The working bounds the kept column has after the step, after
        /// `normalizeBounds`: where the two are equal its box in the problem after the
        /// step is one value, and no status names the end it rests on (MPR-04.3).
        let keptLowerAfter: Double
        let keptUpperAfter: Double
"""),
    ("replace", D,
"""            removedLower: xl[j], removedUpper: xu[j], lowerFromRemoved: bounds.lowerFromRemoved,
            upperFromRemoved: bounds.upperFromRemoved)
        if let reason = moveBounds(doubleton, to: bounds) { return .infeasible(reason) }
""",
"""            removedLower: xl[j], removedUpper: xu[j], keptLower: 0, keptUpper: 0, keptLowerAfter: 0,
            keptUpperAfter: 0, lowerFromRemoved: bounds.lowerFromRemoved,
            upperFromRemoved: bounds.upperFromRemoved)
        if let reason = moveBounds(doubleton, to: bounds) { return .infeasible(reason) }
"""),
    ("replace", T3,
"""                    cost: 3, column: [Presolve.DoubletonEntry(row: 1, coefficient: 1)], removedLower: 0,
                    removedUpper: 2, lowerFromRemoved: true, upperFromRemoved: true),
""",
"""                    cost: 3, column: [Presolve.DoubletonEntry(row: 1, coefficient: 1)], removedLower: 0,
                    removedUpper: 2, keptLower: 0, keptUpper: 5, keptLowerAfter: 1, keptUpperAfter: 2,
                    lowerFromRemoved: true, upperFromRemoved: true),
"""),
    ("append", "Tests/ZTronLPCoreTests/PresolveTests+Doubleton.swift", "s3-tests.swift"),
]
