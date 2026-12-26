S = 'Tests/ZTronLPCoreTests/PRE15SwitchTests.swift'
D = 'Tests/ZTronLPCoreTests/PresolveMILPTests+Doubleton.swift'
P = 'Sources/ZTronLPCore/Model/Presolve.swift'
R = 'Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift'
EDITS = [
(S,
'''    /// Those five models under options that name no reading, with rule P8 alone, with the
    /// rules of v0.1 beside it, and with every default rule: the rule takes no pair of any of
    /// them, and none is answered infeasible. Red until 2026-12-25, when options that name no
    /// reading fixed three columns of the first and took a pair of each other (§13.17 item
    /// 106), and red again if the default is turned back.
    @Test func theDefaultTakesNoNearMultipleOfTheReviewsModels() {
        for (name, lp) in Self.reviewsModels {
            for rules in [Self.onlyP8, Self.v01WithP8, Presolve.Options.Rules.all] {
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                if case .infeasible(let reason) = pre.outcome {
                    Issue.record("\\(name), rules \\(rules.rawValue): answered infeasible: \\(reason)")
                    continue
                }
                let fired = pre.statistics.fired(.duplicateColumns)
                #expect(fired == 0, "\\(name), rules \\(rules.rawValue): \\(fired) firings of the rule")
            }
        }
    }
''',
'''    /// Those five models under options that name no reading, with rule P8 alone, with the
    /// rules of v0.1 beside it, and with every default rule: none is answered infeasible, and
    /// every near multiple stays in the reduced problem beside the column it is a near multiple
    /// of (columns 0 to 3 of the first model, 0 and 1 of the others). The rule takes no pair of
    /// the last four under any of the rules, and none of the first when it runs alone; beside
    /// the other rules it fires once on the first, on another pair: when the row `x_4 = 3300`
    /// has left, x_4 = (−1, −1) is a multiple of x_0 = (1, 1) to the bit and is merged into it,
    /// as under every reading. Red until 2026-12-25, when options that name no reading fixed
    /// three columns of the first and took a pair of each other (§13.17 item 106), and red
    /// again if the default is turned back.
    @Test func theDefaultTakesNoNearMultipleOfTheReviewsModels() {
        for (index, (name, lp)) in Self.reviewsModels.enumerated() {
            for rules in [Self.onlyP8, Self.v01WithP8, Presolve.Options.Rules.all] {
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                if case .infeasible(let reason) = pre.outcome {
                    Issue.record("\\(name), rules \\(rules.rawValue): answered infeasible: \\(reason)")
                    continue
                }
                let near = index == 0 ? [0, 1, 2, 3] : [0, 1]
                #expect(
                    near.allSatisfy { pre.columnOrigin.contains($0) },
                    "\\(name), rules \\(rules.rawValue): the columns left are \\(pre.columnOrigin)")
                let fired = pre.statistics.fired(.duplicateColumns)
                let expected = index == 0 && rules != Self.onlyP8 ? 1 : 0
                #expect(fired == expected, "\\(name), rules \\(rules.rawValue): \\(fired) firings of the rule")
                if expected == 1 {
                    let merges = pre.steps.compactMap { step -> (kept: Int, removed: Int, ratio: Double)? in
                        if case .mergedColumn(let kept, let removed, let ratio, _, _, _, _) = step { return (kept, removed, ratio) }
                        return nil
                    }
                    #expect(
                        merges.count == 1 && merges.first?.kept == 0 && merges.first?.removed == 4 && merges.first?.ratio == -1,
                        "\\(name), rules \\(rules.rawValue): \\(merges)")
                }
            }
        }
    }
'''),
(D,
'''        #expect(runsThatDiffer == -1, "\\(runsThatDiffer) of 100 runs differ between the readings")
''',
'''        #expect(runsThatDiffer == 8, "\\(runsThatDiffer) of 100 runs differ between the readings")
'''),
(D,
'''        #expect(linesThatDiffer == -1, "\\(linesThatDiffer) of \\(lines) lines differ between the readings")
''',
'''        #expect(linesThatDiffer == 21, "\\(linesThatDiffer) of \\(lines) lines differ between the readings")
'''),
# --- the two texts of the sources that carried numbers by another measure
(P,
'''            /// `RepairPRE15FindingTests`). Measured (§13.17 item 106): on 400 seeded
            /// problems with 2 to 12 near multiples of one column the dual simplex behind
            /// this reading calls 143 answers optimal that miss a row by more than 1e-7 or
            /// carry a reduced cost beyond 1e-7 on a bound that its column is not on (15
            /// with the near multiples left, as without presolve), and on the review's
            /// problem of three near multiples the presolve answers infeasible where there
            /// is a point.
            case acceptedInsideRange
''',
'''            /// `RepairPRE15FindingTests`). Measured (§13.17 item 106;
            /// `DefaultLeavesNearMultiplesTests`): on 400 seeded problems with 2 to 12 near
            /// multiples of one column, each written from a point of its own, the rule
            /// fires 1,786 times on 378 behind this reading, and the dual simplex then
            /// answers otherwise than without presolve on 224 (another word, or an
            /// objective more than a millionth away; on 151 two optima more than a
            /// hundredth apart) and calls 19 objectives optimal that are above the
            /// objective of that point (3 with the near multiples left, as without
            /// presolve); on the review's problem of three near multiples the presolve
            /// answers infeasible where there is a point.
            case acceptedInsideRange
'''),
(P,
'''            /// (41,436 columns leave against 41,671: among the 219 merges that are not made,
            /// 62 are of columns that are multiples as written with costs that are a
            /// rounded product as written, and no longer one after an earlier step of the
            /// run rounded them). No planted optimum is lost on either family. On the 400
            /// seeded problems above the engine gets the nearly parallel columns: the dual
            /// simplex ends 75 of them in a numerical failure, as without presolve, where
            /// it ends 53 behind `.acceptedInsideRange`.
            case left
''',
'''            /// (41,436 columns leave against 41,671). Of the 219 merges that are not made
            /// there, 207 are refused by the test of the costs alone: the working costs,
            /// which earlier steps of the run have moved, are no longer a rounded product;
            /// 58 of them are of columns that are multiples as written, 149 of columns that
            /// became multiples when rows left. Those are healthy pairs, and a reduction is
            /// what is lost: no planted optimum is lost on either family. On the 400 seeded
            /// problems above the engine gets the nearly parallel columns: the dual simplex
            /// ends 75 of them in a numerical failure, as without presolve, where it ends
            /// 53 behind `.acceptedInsideRange`
            /// (`DefaultLeavesNearMultiplesTests.whatTheDefaultDoesNotMergeOnTheWidePlantedProblems`
            /// and the test of the family beside it).
            case left
'''),
(R,
'''    /// - `.left` (the default): a rounded product only. The working costs are read, so a
    ///   pair whose costs were a rounded product as written is left where an earlier step
    ///   of the run has rounded one of them (62 merges of the 1,995 wide planted problems:
    ///   specification §13.17 item 106).
''',
'''    /// - `.left` (the default): a rounded product only. The working costs are read, so a
    ///   pair is left where earlier steps of the run have moved one of its costs by more
    ///   than that (207 merges of healthy pairs on the 1,995 wide planted problems, 58 of
    ///   them of columns that are multiples as written with costs that are a rounded
    ///   product as written: specification §13.17 item 106).
'''),
]
