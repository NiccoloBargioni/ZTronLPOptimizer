import sys

root = sys.argv[1]


def rep(path, old, new):
    s = open(root + "/" + path).read()
    assert s.count(old) == 1, (path, s.count(old), old[:60])
    open(root + "/" + path, "w").write(s.replace(old, new))


rep(
    "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift",
    """    /// `basisHash` is rebuilt. The basic values, the duals and the reduced costs are not
    /// touched: each method computes them at its start, from the nonbasic values and the
    /// costs as they are then.
    ///
    /// The dual steepest-edge weights stay when every exchange since they were last set to 1
    /// updated them. They are the squared norms of the rows of B⁻¹ in the engine's order and
    /// do not read a bound, a cost or a nonbasic status, so the parent's are the child's.
    /// Weights that an exchange left behind (`dualWeightsStale`) begin again from 1, and the
    /// primal pricing weights always do (`resetPricingWeights`): both as after `loadBasis`.
""",
    """    /// `basisHash` is rebuilt. The basic values, the duals and the reduced costs are not
    /// touched here. The dual method computes all three at its start. The primal method
    /// computes the basic values, and the duals only when its start is primal feasible; its
    /// phase-1 duals come at its first pass, after the limit test. So a primal run stopped at
    /// a limit of 0 on an infeasible start returns the multipliers the engine held.
    ///
    /// The dual steepest-edge weights stay when every exchange since they were last set to 1
    /// updated them. They are the dual loop's running values for the squared norms of the
    /// rows of B⁻¹, position by position in the engine's order: the norms themselves, as far
    /// as rounding and the loop's lower clip allow, when they were last set to 1 at the
    /// all-logical basis, where 1 is the norm of every row; set to 1 at another basis they
    /// need not be the norms. They read no bound, cost or nonbasic status, so the parent's
    /// serve the child. Weights that an exchange left behind (`dualWeightsStale`) begin again
    /// from 1, and the primal pricing weights always do (`resetPricingWeights`): both as
    /// after `loadBasis`.
""",
)

rep(
    "Sources/ZTronLPSimplex/SimplexEngine.swift",
    """    /// True when basic columns were exchanged without `dse` since the weights were last set to
    /// 1: the primal method and the push of crossover exchange them so, the dual method
    /// updates the weights at each of its pivots. Weights left behind in that way belong to
    /// the columns that sat at their positions before. A start on the factorization the engine
    /// holds (`keepFactorization(takingStatusesOf:)`) then begins them again from 1, as a
    /// loaded basis does.
""",
    """    /// True when basic columns may have been exchanged without `dse` since the weights were
    /// last set to 1: the primal method and the push of crossover exchange them so, the dual
    /// method updates the weights at each of its pivots. It also stays true after the reset to
    /// 1 that ends the push of crossover, which costs one more reset. Weights left behind in
    /// that way belong to the columns that sat at their positions before. A start on the
    /// factorization the engine holds (`keepFactorization(takingStatusesOf:)`) then begins
    /// them again from 1, as a loaded basis does.
""",
)

path = root + "/Tests/ZTronLPSimplexTests/HotStartTests.swift"
s = open(path).read().rstrip()
assert s.endswith("}")
s = s[:-1].rstrip() + "\n"
s += '''
    // MARK: - Settled findings

    /// What the dual weights a hot start keeps are: the engine's own, position by position,
    /// which the start does not change. Weights that were last set to 1 at the all-logical
    /// basis, and that the dual method alone has updated since, are the squared norms of the
    /// rows of B⁻¹. Weights that a cold start set to 1 at another basis need not be: on this
    /// model, after the dual method has solved the child from them, one still misses its norm
    /// by more than half.
    @Test func aHotStartKeepsTheEnginesDualWeightsWhichAreTheRowNormsWhenTheyBeganAtTheAllLogicalBasis() async throws {
        let lp = Self.model(seed: 11)
        // No perturbation, so that the dual method alone pivots.
        let strategy = Simplex(.dual, perturbation: .off)
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        let root = try await Self.solveRoot(&engine, method: .dual)
        #expect(root.status == .optimal)
        #expect(root.finalMethod == .dual)
        guard let (down, _) = Self.branching(lp, at: root) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }
        /// The largest distance of a weight of `engine` from the squared norm of its row of
        /// B⁻¹, taken from the engine's factorization, relative to the larger of 1 and the norm.
        func misfit(_ engine: borrowing SimplexEngine) -> Double {
            var worst = 0.0
            for k in 0..<engine.m {
                var row = [Double](repeating: 0, count: engine.m)
                row[k] = 1
                engine.factor.btran(&row)
                let norm = row.reduce(0) { $0 + $1 * $1 }
                worst = Swift.max(worst, Swift.abs(engine.dse[k] - norm) / Swift.max(1, norm))
            }
            return worst
        }

        // The root's engine began at the all-logical basis: its weights are the norms.
        let rootStale = engine.dualWeightsStale
        #expect(!rootStale)
        let control = misfit(engine)
        #expect(control <= 1e-6, "weights from the all-logical basis miss the norms by \\(control)")
        // A hot start keeps them, bit for bit, on the factorization they belong to.
        let rootWeights = engine.dse
        engine.prepare(.incremental(parent: root.basis, changes: [down]))
        #expect(engine.hotStarts == 1)
        #expect(engine.dse.map(\\.bitPattern) == rootWeights.map(\\.bitPattern))
        let kept = misfit(engine)
        #expect(kept == control)

        // A cold start from the root's basis, which is not the all-logical one, sets the
        // weights to 1, and the dual method updates them from there to the child's optimum.
        var cold = strategy.makeEngine(for: lp, context: SolveContext())
        let child = try await Self.node(&cold, method: .dual, parent: root.basis, changes: [down])
        #expect(child.outcome.status == .optimal)
        #expect(child.outcome.finalMethod == .dual)
        #expect(cold.coldStarts == 1)
        let stale = cold.dualWeightsStale
        #expect(!stale)
        // The hot start of its own child keeps those weights too, bit for bit.
        let childWeights = cold.dse
        cold.prepare(.incremental(parent: child.outcome.basis, changes: [down]))
        #expect(cold.hotStarts == 1)
        #expect(cold.dse.map(\\.bitPattern) == childWeights.map(\\.bitPattern))
        // They are not the norms.
        let worst = misfit(cold)
        #expect(worst > 0.5, "the kept weights are within \\(worst) of the norms")
    }
}
'''
open(path, "w").write(s)
