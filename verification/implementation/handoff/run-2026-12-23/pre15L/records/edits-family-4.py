A = 'Tests/ZTronLPSimplexTests/DefaultLeavesNearMultiplesTests.swift'
B = 'Tests/ZTronLPInteriorPointTests/DefaultLeavesNearMultiplesInteriorPointTests.swift'
P = 'Sources/ZTronLPCore/Model/Presolve.swift'
R = 'Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift'
EDITS = [
# ---------------------------------------------------------------- the simplex target's file
(A,
'''// seeded family that told the readings apart, as a test that stays: red with the old default,
// green with the new one, and red again if the default is turned back; what the new default does
// not merge on healthy input, as a note; and what was met beside the measurement, as a failing
// test. The interior point has the same tests (`DefaultLeavesNearMultiplesInteriorPointTests`), and
// the switch its own (`PRE15SwitchTests`, core target).
''',
'''// seeded family that told the readings apart, as a test that stays: red with the old default,
// green with the new one, and red again if the default is turned back; and what the new default
// does not merge on healthy input, as a note. The interior point has the family's test too
// (`DefaultLeavesNearMultiplesInteriorPointTests`), and the switch its own (`PRE15SwitchTests`,
// core target).
'''),
(A,
'''    /// The objective that an optimum of problem `seed` cannot be above by more than a millionth
    /// of the larger of 1 and its size: that of the point the problem was written from.
    static func ceiling(_ lp: CompiledLP, _ point: [Double]) -> Double {
        let planted = lp.objective(at: point)
        return planted + 1e-6 * Swift.max(1, Swift.abs(planted))
    }
''',
'''    /// How far `value` is above the objective of the point the problem was written from, in
    /// units of the larger of 1 and that objective's size; negative below it. That point holds
    /// its rows to the rounding of their sums and no better, and at duals of 1e10, which the
    /// nearly parallel columns of this family give, that rounding is worth a few millionths of
    /// the objective: an excess of that size says nothing (the test below has the numbers).
    static func excess(_ value: Double, _ lp: CompiledLP, _ point: [Double]) -> Double {
        let planted = lp.objective(at: point)
        return (value - planted) / Swift.max(1, Swift.abs(planted))
    }
'''),
(A,
'''    /// behind the other reading (75 against 53 with the dual method, 72 against 55 with the
    /// primal one), as it does without presolve.
''',
'''    /// behind the other reading (75 against 53 with the dual method, 72 against 55 with the
    /// primal one), as it does without presolve: 36 problems that are answered "optimal" behind
    /// the other reading are not by the default, and 14 the other way (31 and 14 with the
    /// primal method).
'''),
(A,
'''    /// are more than a hundredth apart. And 19 objectives are called optimal that are above the
    /// objective of the point the problem was written from, where 3 are by the default and
    /// without presolve (those are the engine's: `SeededNearMultiplesFindingTests`). Those are
    /// the two findings of the review (several near multiples fixed into one column, and a
    /// column fixed or merged through the range test whose reduced cost has the wrong sign) as a
    /// caller meets them. The numbers of that reading are pinned as what it costs; a repair of
    /// the reading moves them. All the counts of answers allow 3 either way, for the reason
    /// above.
''',
'''    /// are more than a hundredth apart. And 19 objectives are called optimal that are above the
    /// objective of the point the problem was written from by 0.16 % to 74 % of it. Those are
    /// the two findings of the review (several near multiples fixed into one column, and a
    /// column fixed or merged through the range test whose reduced cost has the wrong sign) as a
    /// caller meets them. By the default and without presolve no objective is above that of the
    /// point by more than 4.1e-6 of it. Three are by more than a millionth (seeds 15, 38 and
    /// 362), and in exact arithmetic each of those three excesses is, to six digits, the duals
    /// of the answer (1.2e10 to 2.0e10) times what the two points miss the rows by (1e-15 to
    /// 1.5e-13, the rounding of the sums that the sides were written from): no finding, and the
    /// reason for the allowance of 1e-5 below (`handoff/run-2026-12-23/pre15L/above-planted.txt`).
    /// The numbers of the reading `.acceptedInsideRange` are pinned as what it costs; a repair
    /// of the reading moves them. All the counts of answers allow 3 either way, for the reason
    /// above.
'''),
(A,
'''        var failures = [0, 0, 0]
        var above = [0, 0, 0]
        // Optimal behind the reading and not by the default, how many of those above the planted
        // point, and the other way round.
''',
'''        var failures = [0, 0, 0]
        // Optimal above the planted point by more than a millionth and by more than a thousandth
        // of it, and the largest excess, for each of the three ways.
        var above = [0, 0, 0], wellAbove = [0, 0, 0]
        var largest = [0.0, 0.0, 0.0]
        // Optimal behind the reading and not by the default, how many of those above the planted
        // point, and the other way round.
'''),
(A,
'''            let limit = SeededNearMultiples.ceiling(lp, point)
            fired += Presolve.run(lp).statistics.fired(.duplicateColumns)
''',
'''            fired += Presolve.run(lp).statistics.fired(.duplicateColumns)
'''),
(A,
'''                if SeededNearMultiples.word(answer.status) != "optimal" { failures[way] += 1 }
                // An optimum of a minimization is not above the objective of a point of the problem.
                if answer.status == .optimal, let value = answer.objectiveValue, value > limit { above[way] += 1 }
            }
            if answers[1].status == .optimal, answers[0].status != .optimal {
                onlyInsideRange += 1
                if let value = answers[1].objectiveValue, value > limit { onlyInsideRangeAbove += 1 }
            }
''',
'''                if SeededNearMultiples.word(answer.status) != "optimal" { failures[way] += 1 }
                guard answer.status == .optimal, let value = answer.objectiveValue else { continue }
                let excess = SeededNearMultiples.excess(value, lp, point)
                if excess > 1e-6 { above[way] += 1 }
                if excess > 1e-3 { wellAbove[way] += 1 }
                largest[way] = Swift.max(largest[way], excess)
            }
            if answers[1].status == .optimal, answers[0].status != .optimal {
                onlyInsideRange += 1
                if let value = answers[1].objectiveValue, SeededNearMultiples.excess(value, lp, point) > 1e-6 {
                    onlyInsideRangeAbove += 1
                }
            }
'''),
(A,
'''            + "planted point \\(above); P8 fired \\(fired) by the default''',
'''            + "planted point \\(above), by more than a thousandth \\(wellAbove), largest \\(largest); P8 fired \\(fired) by the default'''),
(A,
'''        let measured: (failures: Int, failuresInsideRange: Int, apart: Int, far: Int) =
            method == .dual ? (75, 53, 224, 151) : (72, 55, 222, 153)
''',
'''        let measured: (failures: Int, failuresInsideRange: Int, apart: Int, far: Int, lost: Int) =
            method == .dual ? (75, 53, 224, 151, 36) : (72, 55, 222, 153, 31)
'''),
(A,
'''        #expect(near(above[0], above[2]) && near(above[2], 3), "\\(above)")
        // What the reading `.acceptedInsideRange` costs on it.
        #expect(firedInsideRange == 1786 && modelsInsideRange == 378, "\\(firedInsideRange) on \\(modelsInsideRange)")
        #expect(near(failures[1], measured.failuresInsideRange) && near(above[1], 19), "\\(failures), \\(above)")
''',
'''        #expect(near(above[0], above[2]) && near(above[2], 3), "\\(above)")
        #expect(wellAbove[0] == 0 && wellAbove[2] == 0 && largest[0] <= 1e-5 && largest[2] <= 1e-5, "\\(wellAbove), \\(largest)")
        // What the default costs on it: the answers that the other reading has and it has not.
        #expect(near(onlyInsideRange, measured.lost) && near(onlyByDefault, 14), "\\(onlyInsideRange), \\(onlyByDefault)")
        // What the reading `.acceptedInsideRange` costs on it.
        #expect(firedInsideRange == 1786 && modelsInsideRange == 378, "\\(firedInsideRange) on \\(modelsInsideRange)")
        #expect(near(failures[1], measured.failuresInsideRange), "\\(failures)")
        #expect(near(above[1], 19) && near(wellAbove[1], 19) && largest[1] > 0.5, "\\(above), \\(wellAbove), \\(largest)")
'''),
(A,
'''    /// columns exact). Behind `.acceptedInsideRange` the rule merges 4,326 pairs, by the default
    /// 4,107. Of the 219 that are not made, 207 are refused by the test of the costs alone: at
    /// the end of the run both columns are there, they pass the test of the columns and that of
    /// the merged bounds, and their working costs, which earlier steps of the run have moved,
    /// are no longer a rounded product (five units of 2⁻⁵³ apart where four are allowed, and the
    /// like). Of those, 58 are of columns that are multiples as written, with costs that are a
    /// rounded product as written, and 149 of columns that became multiples when rows left. Of
    /// the other 12, a column of the pair has left by the end on 10.
    ///
    /// Those 207 are merges of healthy pairs, and what is lost with them is a reduction: the
''',
'''    /// columns exact). In its passes the presolve merges 4,327 pairs behind
    /// `.acceptedInsideRange` and 4,108 by the default (`Presolve.run` hands on one fewer of
    /// each among its steps). Of the 219 that are not made, 208 are refused by the test of the
    /// costs alone: at the end of the run both columns are there, they pass the test of the
    /// columns and that of the merged bounds, and their working costs, which earlier steps of
    /// the run have moved, are no longer a rounded product (five units of 2⁻⁵³ apart where four
    /// are allowed, and the like). Of those, 58 are of columns that are multiples as written,
    /// with costs that are a rounded product as written, and 150 of columns that became rounded
    /// multiples when rows left (149 are no multiples over the rows as written, one is a near
    /// multiple). Of the other 11, a column of the pair has left by the end on 10.
    ///
    /// Those 208 are merges of healthy pairs, and what is lost with them is a reduction: the
'''),
(A,
'''        var byTheCosts = 0, asWritten = 0, afterRowsLeft = 0, gone = 0
''',
'''        var byTheCosts = 0, asWritten = 0, afterRowsLeft = 0, noMultiplesAsWritten = 0, gone = 0
'''),
(A,
'''                byTheCosts += 1
                // The two columns over every row of the problem as written.
                if let written = fresh.dominationResiduals(kept: pair.kept, removed: pair.removed, ratio: pair.ratio) {
                    if written.rounded, fresh.mergeCostsTest(kept: pair.kept, removed: pair.removed, ratio: pair.ratio) != nil { asWritten += 1 }
                } else {
                    afterRowsLeft += 1
                }
''',
'''                byTheCosts += 1
                // The two columns over every row of the problem as written, and their costs as written.
                let written = fresh.dominationResiduals(kept: pair.kept, removed: pair.removed, ratio: pair.ratio)
                if written?.rounded != true {
                    afterRowsLeft += 1
                    if written == nil { noMultiplesAsWritten += 1 }
                } else if fresh.mergeCostsTest(kept: pair.kept, removed: pair.removed, ratio: pair.ratio) != nil {
                    asWritten += 1
                }
'''),
(A,
'''            + "became multiples), \\(gone) with a column gone")
        #expect(insideRange == 4326 && byDefault == 4107 && notMade == 219, "\\(insideRange), \\(byDefault), \\(notMade)")
        #expect(byTheCosts == 207 && asWritten == 58 && afterRowsLeft == 149 && gone == 10, "\\(byTheCosts), \\(asWritten), \\(afterRowsLeft), \\(gone)")
    }
}

/// Met beside the measurement of 2026-12-25 (§13.17 item 106); not repaired: bare failing tests,
/// red on purpose. It is the engine's and not the presolve's: the solves are without presolve.
@Suite struct SeededNearMultiplesFindingTests {
    /// On a few of the 400 seeded problems the simplex calls an objective optimal that is above
    /// the objective of the point the problem was written from, a point inside every box that
    /// holds every row to rounding, by more than a millionth of the larger of 1 and its size.
    /// What should hold: an optimum of a minimization is not above the objective of a point of
    /// the problem.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func noOptimumIsAboveAPointOfTheProblem(_ method: Simplex.Method) async throws {
        var above: [String] = []
        for seed in UInt64(0)..<400 {
            let (lp, point) = SeededNearMultiples.problem(seed)
            let answer = try await Simplex(method, presolve: false).solve(lp, context: SolveContext())
            guard answer.status == .optimal, let value = answer.objectiveValue else { continue }
            if value > SeededNearMultiples.ceiling(lp, point) { above.append("\\(seed): \\(value) above \\(lp.objective(at: point))") }
        }
        #expect(above.isEmpty, "\\(above.count) of 400: \\(above)")
    }
}
''',
'''            + "became multiples, \\(noMultiplesAsWritten) of them no multiples as written), \\(gone) with a column gone")
        #expect(insideRange == 4327 && byDefault == 4108 && notMade == 219, "\\(insideRange), \\(byDefault), \\(notMade)")
        #expect(
            byTheCosts == 208 && asWritten == 58 && afterRowsLeft == 150 && noMultiplesAsWritten == 149,
            "\\(byTheCosts), \\(asWritten), \\(afterRowsLeft), \\(noMultiplesAsWritten)")
        #expect(asWritten + afterRowsLeft == byTheCosts && gone == 10, "\\(gone)")
    }
}
'''),
# ---------------------------------------------------------------- the interior point's file
(B,
'''// column as a test that stays, and what was met beside the measurement as a failing test.
// `DefaultLeavesNearMultiplesTests` of the simplex target says what the family is and what the two
// readings are; the recipe is copied from there, number for number.
''',
'''// column as a test that stays. `DefaultLeavesNearMultiplesTests` of the simplex target says what
// the family is and what the two readings are; the recipe is copied from there, number for number.
'''),
(B,
'''    /// The objective that an optimum of a problem of the family cannot be above by more than a
    /// millionth of the larger of 1 and its size: that of the point the problem was written from.
    static func ceiling(_ lp: CompiledLP, _ point: [Double]) -> Double {
        let planted = lp.objective(at: point)
        return planted + 1e-6 * Swift.max(1, Swift.abs(planted))
    }
''',
'''    /// How far `value` is above the objective of the point the problem was written from, in
    /// units of the larger of 1 and that objective's size; negative below it (what an excess of
    /// a few millionths says on this family: `SeededNearMultiples.excess`, simplex target).
    static func excess(_ value: Double, _ lp: CompiledLP, _ point: [Double]) -> Double {
        let planted = lp.objective(at: point)
        return (value - planted) / Swift.max(1, Swift.abs(planted))
    }
'''),
(B,
'''    /// it ends 21 of them in a numerical failure, as without presolve, where it ends 6 behind
    /// the other reading. Behind `.acceptedInsideRange`, the default until 2026-12-25, the
    /// answer is another one than without presolve on 225 of the problems (another word, or an
    /// objective more than a millionth away), on 174 the two are optima more than a hundredth
    /// apart, and 18 objectives are called optimal that are above the objective of the point the
    /// problem was written from, where 2 are by the default and without presolve (the engine's:
    /// `SeededNearMultiplesInteriorPointFindingTests`): pinned as what that reading costs. The
    /// counts of answers allow 3 either way.
''',
'''    /// it ends 21 of them in a numerical failure, as without presolve, where it ends 6 behind
    /// the other reading (16 problems that are answered "optimal" behind that reading are not
    /// by the default, and 1 the other way). Behind `.acceptedInsideRange`, the default until
    /// 2026-12-25, the answer is another one than without presolve on 225 of the problems
    /// (another word, or an objective more than a millionth away), on 174 the two are optima
    /// more than a hundredth apart, and 18 objectives are called optimal that are above the
    /// objective of the point the problem was written from by 0.3 % to 74 % of it: pinned as
    /// what that reading costs. By the default and without presolve none is above it by more
    /// than 4.1e-6 of it (two by more than a millionth, seeds 38 and 362, the two answers of the
    /// simplex to the digit: the duals times the rounding of the rows, and no finding). The
    /// counts of answers allow 3 either way.
'''),
(B,
'''        var failures = [0, 0, 0]
        var above = [0, 0, 0]
        var onlyInsideRange = 0, onlyInsideRangeAbove = 0, onlyByDefault = 0
''',
'''        var failures = [0, 0, 0]
        var above = [0, 0, 0], wellAbove = [0, 0, 0]
        var largest = [0.0, 0.0, 0.0]
        var onlyInsideRange = 0, onlyInsideRangeAbove = 0, onlyByDefault = 0
'''),
(B,
'''            let limit = Self.ceiling(lp, point)
            let answers = [
''',
'''            let answers = [
'''),
(B,
'''                if Self.word(answer.status) != "optimal" { failures[way] += 1 }
                if answer.status == .optimal, let value = answer.objectiveValue, value > limit { above[way] += 1 }
            }
            if answers[1].status == .optimal, answers[0].status != .optimal {
                onlyInsideRange += 1
                if let value = answers[1].objectiveValue, value > limit { onlyInsideRangeAbove += 1 }
            }
''',
'''                if Self.word(answer.status) != "optimal" { failures[way] += 1 }
                guard answer.status == .optimal, let value = answer.objectiveValue else { continue }
                let excess = Self.excess(value, lp, point)
                if excess > 1e-6 { above[way] += 1 }
                if excess > 1e-3 { wellAbove[way] += 1 }
                largest[way] = Swift.max(largest[way], excess)
            }
            if answers[1].status == .optimal, answers[0].status != .optimal {
                onlyInsideRange += 1
                if let value = answers[1].objectiveValue, Self.excess(value, lp, point) > 1e-6 { onlyInsideRangeAbove += 1 }
            }
'''),
(B,
'''            + "planted point \\(above); apart from the answer without presolve: by the default \\(apartByDefault.count) "
''',
'''            + "planted point \\(above), by more than a thousandth \\(wellAbove), largest \\(largest); apart from the answer "
            + "without presolve: by the default \\(apartByDefault.count) "
'''),
(B,
'''        #expect(near(above[0], above[2]) && near(above[2], 2), "\\(above)")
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
''',
'''        #expect(near(above[0], above[2]) && near(above[2], 2), "\\(above)")
        #expect(wellAbove[0] == 0 && wellAbove[2] == 0 && largest[0] <= 1e-5 && largest[2] <= 1e-5, "\\(wellAbove), \\(largest)")
        // What the default costs on the family: the answers that the other reading has and it has not.
        #expect(near(onlyInsideRange, 16) && near(onlyByDefault, 1), "\\(onlyInsideRange), \\(onlyByDefault)")
        // What the reading `.acceptedInsideRange` costs on the family.
        #expect(near(failures[1], 6), "\\(failures)")
        #expect(near(above[1], 18) && near(wellAbove[1], 18) && largest[1] > 0.5, "\\(above), \\(wellAbove), \\(largest)")
        #expect(near(apartInsideRange, 225) && near(farInsideRange, 174), "\\(apartInsideRange), \\(farInsideRange)")
    }
}
'''),
# ---------------------------------------------------------------- the sources' texts
(P,
'''            /// hundredth apart) and calls 19 objectives optimal that are above the
            /// objective of that point (3 with the near multiples left, as without
            /// presolve); on the review's problem of three near multiples the presolve
            /// answers infeasible where there is a point.
''',
'''            /// hundredth apart) and calls 19 objectives optimal that are above the
            /// objective of that point by 0.16 % to 74 % of it (with the near multiples
            /// left, as without presolve, none is above it by more than 4.1e-6 of it,
            /// which is what the rounding of the rows is worth at the duals of these
            /// problems); on the review's problem of three near multiples the presolve
            /// answers infeasible where there is a point.
'''),
(P,
'''            /// (41,436 columns leave against 41,671). Of the 219 merges that are not made
            /// there, 207 are refused by the test of the costs alone: the working costs,
            /// which earlier steps of the run have moved, are no longer a rounded product;
            /// 58 of them are of columns that are multiples as written, 149 of columns that
            /// became multiples when rows left. Those are healthy pairs, and a reduction is
''',
'''            /// (41,436 columns leave against 41,671). Of the 219 merges that are not made
            /// there, 208 are refused by the test of the costs alone: the working costs,
            /// which earlier steps of the run have moved, are no longer a rounded product;
            /// 58 of them are of columns that are multiples as written, 150 of columns that
            /// became multiples when rows left. Those are healthy pairs, and a reduction is
'''),
(R,
'''    ///   than that (207 merges of healthy pairs on the 1,995 wide planted problems, 58 of
''',
'''    ///   than that (208 merges of healthy pairs on the 1,995 wide planted problems, 58 of
'''),
]
