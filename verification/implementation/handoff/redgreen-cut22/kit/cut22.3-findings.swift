
    // MARK: Group CUT-22 (MIR in the loop): what the row's own test measured

    /// Row CUT-22.3 (high; specification v0.2 §13.17, item 48, with the family `.mir`). The
    /// row: "`BranchAndBound` reaches the objective of `mixedOptimum` to 1e-6 with `mir` on
    /// and off". On two of the 100 small mixed models of CUT-19.1 that the row's test takes,
    /// the search with `mir` alone gives up: `.numericalFailure`, "a node LP solution is
    /// integral within the integrality tolerance, but its integral point violates the problem
    /// as given and no integer column is left to branch on" (model 4 at the node x3 ≥ 3,
    /// x1 = 0; model 20 at the node x6 ≥ 4), with both simplex engines and whatever the gap.
    /// Without cuts the search is optimal on both, and with every family on as well. Every
    /// cut the loop applied holds at every point of its model (`mirCutsAreValidInTheLoop`,
    /// part 1): what fails is the tree's rule for a point that is integral within the
    /// tolerance, which the LP with the cuts reaches, as in item 48 for the default cuts.
    @Test(arguments: [4, 20]) func theSearchWithMIRAloneLosesNoAnswer(_ k: Int) async throws {
        let lp = MIRCutTests.mixedModel(k)
        let reference = try #require(try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP))
        let off = try await BranchAndBound(cuts: .none).solve(lp)
        #expect(off.status == .optimal && abs((off.objectiveValue ?? .nan) - reference.objective) <= 1e-6)
        let on = try await BranchAndBound(cuts: MIRCutTests.onlyMIR).solve(lp)
        #expect(on.status == .optimal, "model \(k): \(on.status)")
        #expect(
            abs((on.objectiveValue ?? .nan) - reference.objective) <= 1e-6,
            "model \(k): \(String(describing: on.objectiveValue)), the oracle \(reference.objective)")
    }

    /// Row CUT-22.3 (low; §13.17, item 52 (a)). On model 94 of the same family the search
    /// with `mir` alone ends `.optimal` at 43.93843527, where the optimum is 43.93843685:
    /// 1.6e-6 below it in a minimization, where the row has 1e-6. The integers are the right
    /// ones (1, 4, −2). The point is that of the loop's last re-solve, which the tree takes as
    /// its root (§6.8): it misses a row of the model by 6.8e-8, inside the allowance of 1e-7
    /// by which the search admits a point, and on this model that much of a row is worth
    /// 1.6e-6 of the objective. Without cuts the search ends at the exact vertex. The bound
    /// reported, 43.93843513, is below the optimum, as it must be.
    @Test func theSearchWithMIRReachesTheOptimumToTheRowsTolerance() async throws {
        let lp = MIRCutTests.mixedModel(94)
        let reference = try #require(try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP))
        let on = try await BranchAndBound(cuts: MIRCutTests.onlyMIR).solve(lp)
        #expect(on.status == .optimal)
        let objective = on.objectiveValue ?? .nan
        #expect(abs(objective - reference.objective) <= 1e-6, "\(objective), the oracle \(reference.objective)")
    }
