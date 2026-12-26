G = 'Tests/ZTronLPCoreTests/ReviewPRE15GroupFindingTests.swift'
EDITS = [
(G,
'''// multiple to the engine (`Presolve.Options.nearDuplicateColumns == .left`). The first test
// is as it was written, runs on those options and is green. The second cannot be asked of
// them: its premises are that the column is fixed, and its duals are those of the problem
// without the column. It names the reading `.acceptedInsideRange`, whose finding it is, and
// stays red for that reading. The finding as a caller of the default met it is in the
''',
'''// multiple to the engine (`Presolve.Options.nearDuplicateColumns == .left`). The first test
// is as it was written, runs on those options and is green; the test after it is the same
// test with the two readings named that take a near multiple, whose finding it is since that
// day, and stays red for both. The test of finding B cannot be asked of options that name no
// reading: its premises are that the column is fixed, and its duals are those of the problem
// without the column. It names the reading `.acceptedInsideRange`, whose finding it is, and
// stays red for that reading. The finding as a caller of the default met it is in the
'''),
(G,
'''        #expect(miss <= tolerance,
            "\\(steps.count) fixings into column 0 move row 1 by \\(miss) together, its removal tolerance is \\(tolerance)")
    }
''',
'''        #expect(miss <= tolerance,
            "\\(steps.count) fixings into column 0 move row 1 by \\(miss) together, its removal tolerance is \\(tolerance)")
    }

    /// Finding A under the readings that take a near multiple: the test above, line for line,
    /// with the reading named where that one runs on options that name none. Red for both, on
    /// purpose: since 2026-12-25 the finding is theirs, and neither is repaired (§13.17 item
    /// 106; a caller reaches them through `Presolve.run` with the reading named, and no engine
    /// of the package asks for one).
    @Test(arguments: [Presolve.Options.NearDuplicateColumns.accepted, .acceptedInsideRange])
    func severalNearMultiplesIntoOneColumnStayInsideTheRowToleranceWhereTheyAreTaken(
        _ reading: Presolve.Options.NearDuplicateColumns
    ) throws {
        let options = Presolve.Options(rules: [.duplicateColumns], nearDuplicateColumns: reading)
        let delta = 9e-11
        let range = 1100.0
        let lp = denseLP(
            rows: [[1, 1, 1, 1, -1], [1, 1 + delta, 1 + delta, 1 + delta, -1], [0, 0, 0, 0, 1]],
            rl: [0, 3 * range * delta, 3 * range], ru: [0, 3 * range * delta, 3 * range],
            c: [0, 1, 1, 1, 0], xl: [0, 0, 0, 0, -inf], xu: [inf, range, range, range, inf])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
        let halt = workspace.runPasses(stop: { false })
        try #require(halt == nil, "\\(reading): a feasible problem was declared infeasible")
        let pre = workspace.assemble()
        let tolerance = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options).removalTolerance(row: 1)
        #expect(tolerance == 1e-7, "the removal tolerance of row 1 is \\(tolerance)")
        let steps = Self.fixings(workspace.steps)
        var reducedPoint = [Double](repeating: 0, count: pre.columnOrigin.count)
        var keptK = 0.0
        for (position, origin) in pre.columnOrigin.enumerated() where (1...3).contains(Int(origin)) {
            reducedPoint[position] = range
            keptK += 1
        }
        for (position, origin) in pre.columnOrigin.enumerated() {
            if origin == 4 { reducedPoint[position] = 3 * range }
            if origin == 0 { reducedPoint[position] = 3 * range - range * keptK }
        }
        let x = pre.expandPrimal(reducedPoint)
        let miss = Swift.abs(Self.activity(lp, row: 1, at: x) - lp.rl[1])
        #expect(miss <= tolerance,
            "\\(reading): \\(steps.count) fixings into column 0 move row 1 by \\(miss) together, its removal tolerance is \\(tolerance)")
    }
'''),
]
