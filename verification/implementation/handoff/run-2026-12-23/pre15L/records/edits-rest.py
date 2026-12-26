N = 'Tests/ZTronLPSimplexTests/NearMultipleRepairSimplexTests.swift'
Q = 'Tests/ZTronLPSimplexTests/NearMultipleMeasureNoteTests.swift'
FR = 'Tests/ZTronLPSimplexTests/ForcingRowSlackSolveTests.swift'
P14 = 'Tests/ZTronLPBranchAndBoundTests/ReviewPRE14GroupMeasurementTests.swift'
EDITS = [
# --- the planted copies: both readings, the default first
(N,
'''    /// Healthy input: 1,000 planted LPs with duplicated and nearly duplicated columns. Every one is
    /// answered with the planted optimum and a reduced cost of the right sign on every column, in
    /// one solve, and the rule fires as often as before the repair, 6,470 times. Before it seeds 29
    /// and 307 were solved twice, for a column that presolve recorded as improving forever.
    @Test func theCopiesOfColumnsAreTakenAndTheOptimaStay() async throws {
        var taken = 0
        var twice: [UInt64] = []
        for seed in UInt64(0)..<1000 {
            let (lp, objective) = Self.family(seed)
            taken += Presolve.run(lp).statistics.fired(.duplicateColumns)
            let answer = try await Simplex().solve(lp)
            #expect(answer.status == .optimal, "seed \\(seed): \\(answer.status)")
            let off = Swift.abs((answer.objectiveValue ?? .nan) - objective) / (1 + Swift.abs(objective))
            #expect(off <= 1e-6, "seed \\(seed): \\(String(describing: answer.objectiveValue)) for \\(objective)")
            #expect(Self.costsOnNoBound(lp, x: answer.primal ?? [], y: answer.dual ?? []) == 0, "seed \\(seed)")
            if answer.postsolveRepairs > 0 || answer.warnings.contains(Simplex.refusedPresolveRay) { twice.append(seed) }
        }
        #expect(taken == 6470, "\\(taken)")
        #expect(twice.isEmpty, "\\(twice)")
    }
''',
'''    /// Healthy input: 1,000 planted LPs with duplicated and nearly duplicated columns. Every one is
    /// answered with the planted optimum and a reduced cost of the right sign on every column, in
    /// one solve, and the rule fires as often as before the repair, 6,470 times. Before it seeds 29
    /// and 307 were solved twice, for a column that presolve recorded as improving forever.
    ///
    /// Read again on 2026-12-25 (§13.17 item 106): the 6,470 are the firings behind the reading
    /// `.acceptedInsideRange`, which options that name no reading were until then. By the default
    /// the rule leaves the nearly duplicated columns to the engine and fires 2,842 times, on the
    /// copies that are multiples as written. Both are asked, the default first, and what the first
    /// paragraph says holds for each.
    @Test func theCopiesOfColumnsAreTakenAndTheOptimaStay() async throws {
        let ways: [(reading: Presolve.Options.NearDuplicateColumns?, fired: Int)] = [(nil, 2842), (.acceptedInsideRange, 6470)]
        for (reading, fired) in ways {
            var strategy = Simplex()
            if let reading { strategy.presolveOptions.nearDuplicateColumns = reading }
            let name = reading.map { "\\($0)" } ?? "the default"
            var taken = 0
            var twice: [UInt64] = []
            for seed in UInt64(0)..<1000 {
                let (lp, objective) = Self.family(seed)
                taken += Presolve.run(lp, options: strategy.presolveOptions).statistics.fired(.duplicateColumns)
                let answer = try await strategy.solve(lp)
                #expect(answer.status == .optimal, "\\(name), seed \\(seed): \\(answer.status)")
                let off = Swift.abs((answer.objectiveValue ?? .nan) - objective) / (1 + Swift.abs(objective))
                #expect(off <= 1e-6, "\\(name), seed \\(seed): \\(String(describing: answer.objectiveValue)) for \\(objective)")
                #expect(Self.costsOnNoBound(lp, x: answer.primal ?? [], y: answer.dual ?? []) == 0, "\\(name), seed \\(seed)")
                if answer.postsolveRepairs > 0 || answer.warnings.contains(Simplex.refusedPresolveRay) { twice.append(seed) }
            }
            #expect(taken == fired, "\\(name): \\(taken)")
            #expect(twice.isEmpty, "\\(name): \\(twice)")
        }
    }
'''),
# --- the measure note: both tests name the reading they measured
(Q,
'''// the objective is another matter: the row tolerances times the duals, which is much where the
// duals are large.
''',
'''// the objective is another matter: the row tolerances times the duals, which is much where the
// duals are large.
//
// Since 2026-12-25 (§13.17 item 106) options that name no reading leave a near multiple to the
// engine. Both tests name the reading they measured, `.acceptedInsideRange`, where they ran "by
// the default" until then; their numbers are as they were.
'''),
(Q,
'''            xu: [inf, 10, inf])
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .optimal, "\\(answer.status)")
        let x = try #require(answer.primal), y = try #require(answer.dual)
        var cost = lp.c[1]
''',
'''            xu: [inf, 10, inf])
        var strategy = Simplex(method)
        strategy.presolveOptions.nearDuplicateColumns = .acceptedInsideRange
        let answer = try await strategy.solve(lp)
        #expect(answer.status == .optimal, "\\(answer.status)")
        let x = try #require(answer.primal), y = try #require(answer.dual)
        var cost = lp.c[1]
'''),
(Q,
'''    /// (255 of the 1,995; rows and columns over 4, 6 and 8 decades), each solved three ways: by the
    /// default, with the near multiples left to the engine (`nearDuplicateColumns == .left`), and
    /// without presolve. Counted by the review's reading''',
'''    /// (255 of the 1,995; rows and columns over 4, 6 and 8 decades), each solved three ways: with the
    /// near multiples taken inside their range (`nearDuplicateColumns == .acceptedInsideRange`, "the
    /// default" of this text, which it was when this was measured), with the near multiples left to
    /// the engine (`nearDuplicateColumns == .left`), and
    /// without presolve. Counted by the review's reading'''),
(Q,
'''            var strategy = way == 2 ? Simplex(.dual, presolve: false) : Simplex()
            if way == 1 { strategy.presolveOptions.nearDuplicateColumns = .left }
''',
'''            var strategy = way == 2 ? Simplex(.dual, presolve: false) : Simplex()
            if way == 0 { strategy.presolveOptions.nearDuplicateColumns = .acceptedInsideRange }
            if way == 1 { strategy.presolveOptions.nearDuplicateColumns = .left }
'''),
(Q,
'''        print("NEARMEASURE the first slice, by the default, near multiples left, without presolve: \\(seen); "
''',
'''        print("NEARMEASURE the first slice, near multiples taken inside their range, left, without presolve: \\(seen); "
'''),
# --- the forcing rows of the wide planted family
(FR,
'''    /// the last place of terms of 1e12, which the plain tolerance of the first test refused). In the planted
    /// optimum every column of the planted ones is at its bound.
''',
'''    /// the last place of terms of 1e12, which the plain tolerance of the first test refused). In the planted
    /// optimum every column of the planted ones is at its bound.
    ///
    /// Read again on 2026-12-25 (§13.17 item 106), 4,331 rows until then: rule P8 leaves a near multiple
    /// of a column, and near costs with it, to the engine by default, and in problem 2999 a third row
    /// is taken as forcing where a merge of two columns is no longer made (two rows before). It is not
    /// one of the planted ones. Behind the reading of before, `.acceptedInsideRange`, the count is the
    /// old one, which the last line holds.
'''),
(FR,
'''        #expect((taken, planted, moved) == (4331, 3970, 0), "taken \\(taken), planted \\(planted), moved \\(moved)")
''',
'''        #expect((taken, planted, moved) == (4332, 3970, 0), "taken \\(taken), planted \\(planted), moved \\(moved)")
        var takenInsideRange = 0
        for k in 0..<3334 where (k / 5) % 5 >= 2 {
            let pre = Presolve.run(ReviewDEF01Group.healthy(k).lp, options: Presolve.Options(nearDuplicateColumns: .acceptedInsideRange))
            for case .forcingRow in pre.steps { takenInsideRange += 1 }
        }
        #expect(takenInsideRange == 4331, "\\(takenInsideRange)")
'''),
# --- the verdicts of rule P7 on the PRE-14 families
(P14,
'''    /// themselves. No answer to the 339 moved: the simplex's is that of the solve without
    /// presolve either way, and the interior point's is "infeasible" on each, as before.
''',
'''    /// themselves. No answer to the 339 moved: the simplex's is that of the solve without
    /// presolve either way, and the interior point's is "infeasible" on each, as before.
    ///
    /// Read again on 2026-12-25 (§13.17 item 106), 338 verdicts until then: rule P8 leaves a near
    /// multiple of a column to the engine by default. On seed 617 the two rows were multiples of
    /// one another only after rule P8 had fixed such a column at 0; the problem is handed on
    /// now, and both engines call it infeasible themselves, as they do without presolve. Among
    /// the 313 its place is taken by seed 23, on which rule P7 gives its verdict as before and
    /// the rules without P7 gave one of their own only behind a near multiple that rule P8 had
    /// taken. The other counts are what they were.
'''),
(P14,
'''        #expect(verdicts == 338 && onlyWithTheRule == 313, "\\(verdicts), \\(onlyWithTheRule)")
''',
'''        #expect(verdicts == 337 && onlyWithTheRule == 313, "\\(verdicts), \\(onlyWithTheRule)")
'''),
]
