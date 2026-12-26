A = 'Tests/ZTronLPSimplexTests/DefaultLeavesNearMultiplesTests.swift'
B = 'Tests/ZTronLPInteriorPointTests/DefaultLeavesNearMultiplesInteriorPointTests.swift'
EDITS = [
(A,
'''        var apartByDefault: [String] = []
        var apartInsideRange = 0, farInsideRange = 0
        var failures = [0, 0, 0]
        var above = [0, 0, 0]
        var fired = 0, firedInsideRange = 0, modelsInsideRange = 0
''',
'''        var apartByDefault: [String] = []
        var apartInsideRange = 0, farInsideRange = 0
        var failures = [0, 0, 0]
        var above = [0, 0, 0]
        // Optimal behind the reading and not by the default, how many of those above the planted
        // point, and the other way round.
        var onlyInsideRange = 0, onlyInsideRangeAbove = 0, onlyByDefault = 0
        var fired = 0, firedInsideRange = 0, modelsInsideRange = 0
'''),
(A,
'''            if let how = SeededNearMultiples.apart(answers[0], answers[2], tolerance: 1e-9) { apartByDefault.append("\\(seed): \\(how)") }
''',
'''            let limit = planted + 1e-6 * Swift.max(1, Swift.abs(planted))
            if answers[1].status == .optimal, answers[0].status != .optimal {
                onlyInsideRange += 1
                if let value = answers[1].objectiveValue, value > limit { onlyInsideRangeAbove += 1 }
            }
            if answers[0].status == .optimal, answers[1].status != .optimal { onlyByDefault += 1 }
            if let how = SeededNearMultiples.apart(answers[0], answers[2], tolerance: 1e-9) { apartByDefault.append("\\(seed): \\(how)") }
'''),
(A,
'''            + "\\(apartInsideRange), of them optima more than a hundredth apart \\(farInsideRange)")
''',
'''            + "\\(apartInsideRange), of them optima more than a hundredth apart \\(farInsideRange); optimal inside range and not by the "
            + "default \\(onlyInsideRange) (\\(onlyInsideRangeAbove) of them above the planted point), the other way \\(onlyByDefault)")
'''),
(B,
'''        var apartByDefault: [String] = []
        var apartInsideRange = 0, farInsideRange = 0
        var failures = [0, 0, 0]
        var above = [0, 0, 0]
''',
'''        var apartByDefault: [String] = []
        var apartInsideRange = 0, farInsideRange = 0
        var failures = [0, 0, 0]
        var above = [0, 0, 0]
        var onlyInsideRange = 0, onlyInsideRangeAbove = 0, onlyByDefault = 0
'''),
(B,
'''            if let how = Self.apart(answers[0], answers[2], tolerance: 1e-9) { apartByDefault.append("\\(seed): \\(how)") }
''',
'''            let limit = planted + 1e-6 * Swift.max(1, Swift.abs(planted))
            if answers[1].status == .optimal, answers[0].status != .optimal {
                onlyInsideRange += 1
                if let value = answers[1].objectiveValue, value > limit { onlyInsideRangeAbove += 1 }
            }
            if answers[0].status == .optimal, answers[1].status != .optimal { onlyByDefault += 1 }
            if let how = Self.apart(answers[0], answers[2], tolerance: 1e-9) { apartByDefault.append("\\(seed): \\(how)") }
'''),
(B,
'''            + "\\(apartByDefault.prefix(5)), inside range \\(apartInsideRange), of them optima more than a hundredth apart \\(farInsideRange)")
''',
'''            + "\\(apartByDefault.prefix(5)), inside range \\(apartInsideRange), of them optima more than a hundredth apart \\(farInsideRange); "
            + "optimal inside range and not by the default \\(onlyInsideRange) (\\(onlyInsideRangeAbove) of them above the planted point), "
            + "the other way \\(onlyByDefault)")
'''),
]
