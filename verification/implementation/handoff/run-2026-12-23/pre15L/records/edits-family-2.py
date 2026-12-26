A = 'Tests/ZTronLPSimplexTests/DefaultLeavesNearMultiplesTests.swift'
B = 'Tests/ZTronLPInteriorPointTests/DefaultLeavesNearMultiplesInteriorPointTests.swift'
EDITS = [
(A,
'''    /// holds every row to rounding, by more than a millionth of the larger of 1 and its size.
    /// The columns of these problems are parallel but for 1e-10 of their entries, the duals are
    /// large for it, and a reduced cost of the wrong sign passes as a rounding of its terms. What
    /// should hold: an optimum of a minimization is not above the objective of a point of the
    /// problem.
''',
'''    /// holds every row to rounding, by more than a millionth of the larger of 1 and its size.
    /// What should hold: an optimum of a minimization is not above the objective of a point of
    /// the problem.
'''),
(B,
'''// The default of `Presolve.Options.nearDuplicateColumns` since 2026-12-25, `.left` (specification
// v0.2 §13.17 item 106), through the interior point: the seeded family of near multiples of a
// column as a test that stays. `DefaultLeavesNearMultiplesTests` of the simplex target says what
// the family is and what the two readings are; the recipe is copied from there, number for number.
''',
'''// The default of `Presolve.Options.nearDuplicateColumns` since 2026-12-25, `.left` (specification
// v0.2 §13.17 item 106), through the interior point: the seeded family of near multiples of a
// column as a test that stays, and what was met beside the measurement as a failing test.
// `DefaultLeavesNearMultiplesTests` of the simplex target says what the family is and what the two
// readings are; the recipe is copied from there, number for number.
'''),
(B,
'''    /// The 400 problems through the interior point, three ways. By the default each answer is
    /// the one without presolve (the same word and, where that is "optimal", the same objective;
    /// to the digit when this was measured, and the test allows 1e-9 of it and three problems);
    /// it ends 21 of them in a numerical failure, as without presolve, where it ends 6 behind
    /// the other reading. Behind `.acceptedInsideRange`, the default until 2026-12-25, the
    /// answer is another one than without presolve on more than half of the problems, and on
    /// more than 150 the two optima are more than a hundredth apart: pinned as what that reading
    /// costs.
''',
'''    /// The objective that an optimum of a problem of the family cannot be above by more than a
    /// millionth of the larger of 1 and its size: that of the point the problem was written from.
    static func ceiling(_ lp: CompiledLP, _ point: [Double]) -> Double {
        let planted = lp.objective(at: point)
        return planted + 1e-6 * Swift.max(1, Swift.abs(planted))
    }

    /// The 400 problems through the interior point, three ways. By the default each answer is
    /// the one without presolve (the same word and, where that is "optimal", the same objective;
    /// to the digit when this was measured, and the test allows 1e-9 of it and three problems);
    /// it ends 21 of them in a numerical failure, as without presolve, where it ends 6 behind
    /// the other reading. Behind `.acceptedInsideRange`, the default until 2026-12-25, the
    /// answer is another one than without presolve on 225 of the problems (another word, or an
    /// objective more than a millionth away), on 174 the two are optima more than a hundredth
    /// apart, and 18 objectives are called optimal that are above the objective of the point the
    /// problem was written from, where 2 are by the default and without presolve (the engine's:
    /// `SeededNearMultiplesInteriorPointFindingTests`): pinned as what that reading costs. The
    /// counts of answers allow 3 either way.
'''),
(B,
'''            let miss = lp.maxViolation(at: point)
            #expect(miss.bounds == 0 && miss.rows <= 1e-9, "seed \\(seed): the planted point misses by \\(miss)")
            let planted = lp.objective(at: point)
            let answers = [
''',
'''            let miss = lp.maxViolation(at: point)
            #expect(miss.bounds == 0 && miss.rows <= 1e-9, "seed \\(seed): the planted point misses by \\(miss)")
            let limit = Self.ceiling(lp, point)
            let answers = [
'''),
(B,
'''                if answer.status == .optimal, let value = answer.objectiveValue,
                    value > planted + 1e-6 * Swift.max(1, Swift.abs(planted))
                {
                    above[way] += 1
                }
            }
            let limit = planted + 1e-6 * Swift.max(1, Swift.abs(planted))
            if answers[1].status == .optimal, answers[0].status != .optimal {
''',
'''                if answer.status == .optimal, let value = answer.objectiveValue, value > limit { above[way] += 1 }
            }
            if answers[1].status == .optimal, answers[0].status != .optimal {
'''),
(B,
'''        #expect(apartByDefault.count <= 3, "\\(apartByDefault.count) of 400: \\(apartByDefault.prefix(8))")
        #expect(apartInsideRange >= 200 && farInsideRange >= 150, "\\(apartInsideRange), \\(farInsideRange)")
    }
}
''',
'''        func near(_ a: Int, _ b: Int) -> Bool { Swift.abs(a - b) <= 3 }
        // The default: the answers of the engine alone.
        #expect(apartByDefault.count <= 3, "\\(apartByDefault.count) of 400: \\(apartByDefault.prefix(8))")
        #expect(near(failures[0], failures[2]) && near(failures[2], 21), "\\(failures)")
        #expect(near(above[0], above[2]) && near(above[2], 2), "\\(above)")
        // What the reading `.acceptedInsideRange` costs on the family.
        #expect(near(failures[1], 6) && near(above[1], 18), "\\(failures), \\(above)")
        #expect(near(apartInsideRange, 225) && near(farInsideRange, 174), "\\(apartInsideRange), \\(farInsideRange)")
    }
}

/// Met beside the measurement of 2026-12-25 (§13.17 item 106); not repaired: a bare failing test,
/// red on purpose. It is the engine's and not the presolve's: the solves are without presolve.
@Suite struct SeededNearMultiplesInteriorPointFindingTests {
    /// On a few of the 400 seeded problems the interior point calls an objective optimal that is
    /// above the objective of the point the problem was written from, a point inside every box
    /// that holds every row to rounding, by more than a millionth of the larger of 1 and its
    /// size. What should hold: an optimum of a minimization is not above the objective of a
    /// point of the problem.
    @Test func noOptimumIsAboveAPointOfTheProblem() async throws {
        var above: [String] = []
        for seed in UInt64(0)..<400 {
            let (lp, point) = DefaultLeavesNearMultiplesInteriorPointTests.problem(seed)
            let answer = try await InteriorPoint(presolve: false).solve(lp, context: SolveContext())
            guard answer.status == .optimal, let value = answer.objectiveValue else { continue }
            if value > DefaultLeavesNearMultiplesInteriorPointTests.ceiling(lp, point) {
                above.append("\\(seed): \\(value) above \\(lp.objective(at: point))")
            }
        }
        #expect(above.isEmpty, "\\(above.count) of 400: \\(above)")
    }
}
'''),
]
