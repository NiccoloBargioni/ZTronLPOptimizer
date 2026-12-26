import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

// The refinement pass that ends an unlimited run (SimplexEngine.refine), the consistency of
// the tolerances, and the ratio tests' second look below the pivot tolerance.

/// Solves `lp` the way `Simplex.solve` does, with the engine handed to `configure` first. The
/// method concludes as `conclusion` says: the default's way unless a test names the other.
private func solve(
    _ lp: CompiledLP, _ method: Simplex.Method, iterationLimit: Int? = nil,
    conclusion: Simplex.Conclusion = Simplex().conclusion, configure: (inout SimplexEngine) -> Void = { _ in }
) async throws -> SimplexAnalysis {
    let strategy = Simplex(method, conclusion: conclusion)
    let original = lp.relaxed()
    let pre = Presolve.run(original, tolerances: strategy.tolerances, mode: .full)
    let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling)
    var engine = SimplexEngine(lp: scaled, strategy: strategy, factorization: strategy.makeFactorization(rows: scaled.m))
    configure(&engine)
    var gate = WorkGate(deadline: .none)
    let outcome = try await engine.run(
        method: method, warmStart: .none, cutoff: nil, iterationLimit: iterationLimit, gate: &gate)
    return Simplex.postsolved(outcome, presolve: pre, original: original, seconds: 0, warnings: [])
}

private func distanceFromOnes(_ analysis: SimplexAnalysis) -> Double {
    var worst = 0.0
    for value in analysis.primal ?? [.infinity] { worst = max(worst, abs(value - 1)) }
    return worst
}

@Suite struct RefinementTests {
    let hilbert = InstanceGenerator.hilbert(order: 8, form: .equality)

    /// What the pass is for. Without it the run stops on a basis that is optimal within the
    /// tolerances — every row holds to 1e-7 — and whose vertex is nowhere near the solution.
    @Test(arguments: bothMethods)
    func withoutThePassTheVertexIsOnlyOptimalWithinTheTolerances(_ method: Simplex.Method) async throws {
        let plain = try await solve(hilbert.lp, method) { $0.faults.skipRefinement = true }
        #expect(plain.status == .optimal)
        let x = try #require(plain.primal)
        let violation = hilbert.lp.maxViolation(at: x)
        #expect(violation.rows <= 1e-7 && violation.bounds <= 1e-7)
        #expect(abs(try #require(plain.objectiveValue) - hilbert.objective) <= 1e-8)
        #expect(distanceFromOnes(plain) > 0.1, "the vertex found without the pass is \(distanceFromOnes(plain)) from the solution")

        let refined = try await solve(hilbert.lp, method)
        #expect(refined.status == .optimal)
        #expect(distanceFromOnes(refined) <= 2e-5, "with the pass: \(distanceFromOnes(refined))")
        #expect(refined.iterations > plain.iterations)
        #expect(refined.basis.basic.filter { Int($0) < hilbert.lp.n }.count == hilbert.lp.n, "every column is basic at the solution")
        #expect(refined.method == method, "the pass does not change which method the analysis names")
    }

    /// The pass can only improve an answer: with no pivots to spend it gives up, and the run
    /// returns to the basis it had proved optimal.
    @Test(arguments: bothMethods)
    func aPassThatCannotFinishLeavesTheAnswerAsItWas(_ method: Simplex.Method) async throws {
        let plain = try await solve(hilbert.lp, method) { $0.faults.skipRefinement = true }
        let abandoned = try await solve(hilbert.lp, method) { $0.faults.refinementIterationLimit = 0 }
        #expect(abandoned.status == .optimal)
        #expect(abandoned.basis == plain.basis)
        #expect(abandoned.iterations == plain.iterations)
        let (x, y) = (try #require(abandoned.primal), try #require(plain.primal))
        for j in x.indices { #expect(abs(x[j] - y[j]) <= 1e-9 * (1 + abs(y[j]))) }
        let duals = try #require(abandoned.dual)
        let reference = try #require(plain.dual)
        for i in duals.indices { #expect(abs(duals[i] - reference[i]) <= 1e-9 * (1 + abs(reference[i]))) }
    }

    /// A cancellation that lands inside the pass costs nothing: the run returns the answer it
    /// had, restored from a copy, and does not stop to factor a basis again. Of a method that
    /// concluded after a factorization built afresh (`.afterRefactoring`): the pass begins on
    /// a factorization without updates. After a conclusion on kept factors, the default, the
    /// pass first builds the factorization it works on, and a stop inside it comes after
    /// that one.
    @Test(arguments: bothMethods)
    func aStopInsideThePassKeepsTheAnswerAndRefactorsNothing(_ method: Simplex.Method) async throws {
        let plain = try await solve(hilbert.lp, method, conclusion: .afterRefactoring) { $0.faults.skipRefinement = true }
        let stopped = try await solve(hilbert.lp, method, conclusion: .afterRefactoring) {
            $0.faults.stopInsideRefinement = true
        }
        #expect(stopped.status == .optimal)
        #expect(stopped.basis == plain.basis)
        #expect(stopped.iterations == plain.iterations)
        #expect(stopped.refactorizations == plain.refactorizations, "a stop must not pay for a factorization")
        #expect(stopped.primal == plain.primal)
        #expect(stopped.dual == plain.dual)
        #expect(stopped.reducedCosts == plain.reducedCosts)
        #expect(stopped.objectiveValue == plain.objectiveValue)
    }

    /// A run with an iteration budget is one of many related solves — a branch-and-bound
    /// node, a probe, a look of CP-SAT's propagator — and ends where it always did.
    @Test func runsWithAnIterationBudgetAreNotRefined() async throws {
        let plain = try await solve(hilbert.lp, .dual) { $0.faults.skipRefinement = true }
        let node = try await solve(hilbert.lp, .dual, iterationLimit: 100_000)
        #expect(node.status == .optimal)
        #expect(node.basis == plain.basis)
        #expect(node.iterations == plain.iterations)
    }

    /// On problems whose first optimal basis is optimal at the tighter tolerances as well —
    /// the usual case — the pass changes nothing and says nothing.
    @Test func wellConditionedProblemsAreLeftAlone() async throws {
        var lps: [(String, CompiledLP)] = []
        for name in ["afiro", "sc50a", "adlittle", "blend", "share2b"] { lps.append((name, try NetlibFixtures.load(name))) }
        var options = ConstructedOptions()
        options.degenerate = true
        options.rangeRows = true
        for seed in 0..<20 {
            lps.append(("constructed \(seed)", InstanceGenerator.constructedOptimum(rows: 10 + seed, columns: 16 + 2 * seed, seed: UInt64(seed), options: options).lp))
        }
        // Badly scaled problems are full of violations of 1e-10 that are rounding, not
        // structure; the pass must not chase them.
        options = ConstructedOptions()
        options.scaleSpread = 6
        for seed in 0..<40 {
            lps.append(("scaled \(seed)", InstanceGenerator.constructedOptimum(rows: 8 + seed % 25, columns: 12 + seed % 40, seed: UInt64(seed), options: options).lp))
        }
        for (name, lp) in lps {
            for method in bothMethods {
                let plain = try await solve(lp, method) { $0.faults.skipRefinement = true }
                let refined = try await solve(lp, method)
                #expect(refined.status == plain.status, "\(name) \(method)")
                #expect(refined.iterations == plain.iterations, "\(name) \(method): \(plain.iterations) → \(refined.iterations) pivots")
                #expect(refined.basis == plain.basis, "\(name) \(method)")
                #expect(refined.warnings == plain.warnings, "\(name) \(method): \(refined.warnings)")
            }
        }
    }

    /// The condition estimate behind the warning works with a factorization that has none of
    /// its own (sparse QR), and agrees with the dense one in order of magnitude.
    @Test func theConditionEstimateDoesNotNeedADenseBasis() async throws {
        let lp = Scaler.scale(hilbert.lp, mode: .none)
        var estimates: [Double] = []
        for factorization in [Simplex.Factorization.denseLU, .sparseQR] {
            let strategy = Simplex(.dual, factorization: factorization, presolve: false, scaling: .none)
            var engine = SimplexEngine(lp: lp, strategy: strategy, factorization: strategy.makeFactorization(rows: lp.m))
            var gate = WorkGate(deadline: .none)
            let outcome = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            #expect(outcome.status == .optimal)
            let estimate = engine.basisConditionEstimate()
            estimates.append(try #require(estimate))
        }
        // κ₁ of the 8 × 8 Hilbert matrix is 3.4e10.
        for estimate in estimates { #expect(estimate > 3e9 && estimate < 3e11, "estimate \(estimate)") }
    }
}

@Suite struct ToleranceConsistencyTests {
    @Test func theDefaultsAreConsistentAsTheyAre() {
        let defaults = Tolerances()
        #expect(defaults.consistent == defaults)
    }

    /// Lower feasibility tolerances pull the pivot tolerance and the Harris slack down with
    /// them; tolerances a caller set lower still are kept.
    @Test func lowerFeasibilityTolerancesPullTheOthersDown() {
        var tolerances = Tolerances()
        tolerances.primalFeasibility = 1e-10
        let consistent = tolerances.consistent
        #expect(consistent.primalFeasibility == 1e-10)
        #expect(consistent.dualFeasibility == 1e-7)
        #expect(consistent.pivot == 1e-10)
        #expect(abs(consistent.harris - 1e-12) <= 1e-24)
        #expect(consistent.integrality == tolerances.integrality && consistent.dropZero == tolerances.dropZero)

        tolerances.pivot = 1e-12
        tolerances.harris = 1e-15
        #expect(tolerances.consistent.pivot == 1e-12)
        #expect(tolerances.consistent.harris == 1e-15)
    }
}

@Suite struct SmallPivotTests {
    /// One row, `x0 + 1e-9·x1 ≥ 1` with x0 ≤ 0.5: only x1, through an entry far below the
    /// pivot tolerance, can make it feasible. A ratio test that drops that entry reads the
    /// row as a proof of infeasibility; the problem is feasible, at x1 = 5e8.
    @Test(arguments: bothMethods)
    func aRowThatOnlyASmallEntryCanRepairIsNotAProofOfInfeasibility(_ method: Simplex.Method) async throws {
        let lp = denseLP(c: [1, 1e-9], rows: [[1, 1e-9]], rl: [1], ru: [inf], xu: [0.5, inf])
        let analysis = try await Simplex(method, presolve: false, scaling: .none).solve(lp)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        let x = try #require(analysis.primal)
        let violation = lp.maxViolation(at: x)
        #expect(violation.rows <= 1e-7 && violation.bounds <= 1e-7, "x = \(x)")
        #expect(abs(try #require(analysis.objectiveValue) - 1) <= 1e-7)
    }

    /// The same shape with nothing that can help is still infeasible, with its certificate.
    @Test(arguments: bothMethods)
    func aRowNothingCanRepairStillProvesInfeasibility(_ method: Simplex.Method) async throws {
        let lp = denseLP(c: [1, 1], rows: [[1, 1]], rl: [1], ru: [inf], xu: [0.25, 0.25])
        let analysis = try await Simplex(method, presolve: false, scaling: .none).solve(lp)
        #expect(analysis.status == .infeasible)
        let ray = try #require(analysis.dualRay)
        #expect(farkasGap(lp, ray) > 1e-9)
    }
}

// MARK: - The residual correction (specification v0.2 §4.3, STB-04.6)

/// Runs `method` on `lp` the way `Simplex.solve` prepares it, without the refinement pass, and
/// hands the engine as the run left it to `body`. The method concludes as `conclusion` says.
private func withUnrefinedVertex(
    _ lp: CompiledLP, _ method: Simplex.Method, conclusion: Simplex.Conclusion = Simplex().conclusion,
    _ body: (inout SimplexEngine, SimplexOutcome) throws -> Void
) async throws {
    let strategy = Simplex(method, conclusion: conclusion)
    let pre = Presolve.run(lp.relaxed(), tolerances: strategy.tolerances, mode: .full)
    let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling)
    var engine = SimplexEngine(lp: scaled, strategy: strategy, factorization: strategy.makeFactorization(rows: scaled.m))
    engine.faults.skipRefinement = true
    var gate = WorkGate(deadline: .none)
    let outcome = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
    try body(&engine, outcome)
}

/// The Hilbert family of the row: orders 6 to 10, every form, both methods (40 runs).
private func onTheHilbertFamily(
    conclusion: Simplex.Conclusion = Simplex().conclusion,
    _ body: (String, inout SimplexEngine, SimplexOutcome) throws -> Void
) async throws {
    for order in 6...10 {
        for form in HilbertForm.allCases {
            for method in bothMethods {
                let lp = InstanceGenerator.hilbert(order: order, form: form).lp
                try await withUnrefinedVertex(lp, method, conclusion: conclusion) { engine, outcome in
                    try body("order \(order), \(form.rawValue), \(method)", &engine, outcome)
                }
            }
        }
    }
}

/// The sum of `terms`, rounded at the end and not on the way: Shewchuk's partials, kept exact
/// as in Hettinger's `msum` recipe, then added in a plain sum. Python's `math.fsum` rounds that
/// last sum correctly; this one does not. Within a unit in the last place of the result,
/// whatever cancels, in the 1.6 million cases of the review of STB-04.6 (finding 10; the worst
/// was 0.72 of a unit), which is a measurement, not a proof. It shares no code with
/// `CompensatedSum`.
private func sumRoundedAtTheEnd(_ terms: [Double]) -> Double {
    var partials: [Double] = []
    for term in terms {
        var x = term
        var kept: [Double] = []
        for partial in partials {
            var y = partial
            if abs(x) < abs(y) { swap(&x, &y) }
            let high = x + y
            let low = y - (high - x)
            if low != 0 { kept.append(low) }
            x = high
        }
        kept.append(x)
        partials = kept
    }
    var total = 0.0
    for partial in partials { total += partial }
    return total
}

/// The residual [A −I]·x of the engine's iterates, one entry per row: every product enters
/// with what its rounding left out (one fused multiply-add), and the row is summed by
/// `sumRoundedAtTheEnd`. The measure the tests hold `residualCorrection` against.
private func residual(of engine: borrowing SimplexEngine) -> [Double] {
    let (n, m) = (engine.n, engine.m)
    let a = engine.lp.a
    let x = engine.x
    var terms = [[Double]](repeating: [], count: m)
    for j in 0..<n {
        for p in a.colStart[j]..<a.colStart[j + 1] {
            let product = a.values[p] * x[j]
            terms[Int(a.rowIndex[p])] += [product, (-product).addingProduct(a.values[p], x[j])]
        }
    }
    var rows = [Double](repeating: 0, count: m)
    for i in 0..<m { rows[i] = sumRoundedAtTheEnd(terms[i] + [-x[n + i]]) }
    return rows
}

/// The rounding floor of each row at the engine's iterates: `4·ulp(Σ_j |a_ij·x_j|)` (§4.3).
private func floors(of engine: borrowing SimplexEngine) -> [Double] {
    engine.lp.roundingFloors(at: Array(engine.x[0..<engine.n]))
}

private func largest(_ values: [Double]) -> Double {
    var worst = 0.0
    for value in values { worst = max(worst, abs(value)) }
    return worst
}

/// Moves every basic value off the vertex by 1e-6·(1 + its magnitude), with alternating signs:
/// a millionth of its size for a large value, 1e-6 for a value at 0.
private func disturbBasicValues(of engine: inout SimplexEngine) {
    for k in 0..<engine.m {
        let j = Int(engine.head[k])
        engine.x[j] += (k % 2 == 0 ? 1e-6 : -1e-6) * (1 + abs(engine.x[j]))
    }
}

@Suite struct ResidualCorrectionTests {
    /// The row's test. On the Hilbert family solved without the refinement pass, one call
    /// returns the residual as it was and lowers it by a factor of 4 or more, unless every
    /// row was already under its rounding floor.
    @Test func oneCorrectionReducesTheResidual() async throws {
        try await onTheHilbertFamily { name, engine, outcome in
            #expect(outcome.status == .optimal, "\(name)")
            let rows = residual(of: engine)
            let floor = floors(of: engine)
            let before = largest(rows)
            var alreadyUnder = true
            for i in rows.indices where abs(rows[i]) > floor[i] { alreadyUnder = false }
            let returned = engine.residualCorrection()
            #expect(abs(returned - before) <= 1e-9 * before, "\(name): returned \(returned), the residual was \(before)")
            let after = largest(residual(of: engine))
            #expect(after <= before / 4 || alreadyUnder, "\(name): \(before) → \(after)")
        }
    }

    /// What the row's test cannot see. On the whole family a run without the pass already ends
    /// on a vertex whose residual is under the rounding floor in every row, so the second half
    /// of the row's "or" holds before anything is corrected: its condition is true of a call
    /// that changes nothing. And the first half alone is false of the family: in some runs
    /// one call does not lower the residual by a factor of 4. The correction itself is tested
    /// on a disturbed vertex, below. (Of a run that concludes after a factorization built
    /// afresh, `.afterRefactoring`, as the engine did when this was measured. A run that
    /// concludes on kept factors, the default, ends on values computed through the updates,
    /// and on this family some rows are then above their floor.)
    @Test func demonstration_onTheHilbertFamilyEveryRowIsAlreadyUnderItsFloor() async throws {
        var runs = 0
        var loweredByFour = 0
        try await onTheHilbertFamily(conclusion: .afterRefactoring) { name, engine, _ in
            let rows = residual(of: engine)
            let floor = floors(of: engine)
            for i in rows.indices {
                #expect(abs(rows[i]) <= floor[i], "\(name), row \(i): \(rows[i]) against a floor of \(floor[i])")
            }
            runs += 1
            _ = engine.residualCorrection()
            if largest(residual(of: engine)) <= largest(rows) / 4 { loweredByFour += 1 }
        }
        #expect(runs == 40)
        #expect(loweredByFour < runs, "one call lowered the residual by a factor of 4 in \(loweredByFour) of \(runs) runs")
    }

    /// A residual under the floor stays under it: a call on the vertex of a run leaves every
    /// row under the floor it had.
    @Test func aResidualUnderTheFloorStaysUnderIt() async throws {
        try await onTheHilbertFamily { name, engine, _ in
            let floor = floors(of: engine)
            _ = engine.residualCorrection()
            let rows = residual(of: engine)
            for i in rows.indices {
                #expect(abs(rows[i]) <= floor[i], "\(name), row \(i): \(rows[i]) against a floor of \(floor[i])")
            }
        }
    }

    /// The correction, where there is something to correct. Every basic value is moved off the
    /// vertex by 1e-6·(1 + its magnitude): the residual stands far above the floor, and one
    /// call returns it as it was, lowers it by far more than a factor of 4, and moves the
    /// basic values only.
    @Test func aDisturbedVertexIsCorrectedInOneCall() async throws {
        try await onTheHilbertFamily { name, engine, _ in
            disturbBasicValues(of: &engine)
            let start = engine.x
            let basis = engine.basis
            let before = largest(residual(of: engine))
            let floor = largest(floors(of: engine))
            // What one call leaves is rounding, up to a fraction of the floor (0.13 of the largest
            // floor at most, measured at STB-04.6), so "after ≤ 1e-6·before" below can hold only
            // where the disturbance leaves more than about 1e6 floors: the precondition asks for
            // 1e7 (review of STB-04.6, finding 11; 1.4e8 at least, measured).
            #expect(before > 1e7 * floor, "\(name): the disturbance leaves \(before), the largest floor is \(floor)")
            let returned = engine.residualCorrection()
            #expect(abs(returned - before) <= 1e-9 * before, "\(name): returned \(returned), the residual was \(before)")
            let after = largest(residual(of: engine))
            #expect(after <= before / 4, "\(name): \(before) → \(after)")
            #expect(after <= 1e-6 * before, "\(name): \(before) → \(after)")
            for j in 0..<engine.total where engine.pos[j] < 0 {
                #expect(engine.x[j] == start[j], "\(name): the nonbasic column \(j) moved")
            }
            #expect(engine.basis == basis, "\(name)")
        }
    }

    /// A second call finds what the first one left and has little to add: the residual it
    /// returns is the one measured after the first.
    @Test func aSecondCallReturnsWhatTheFirstLeft() async throws {
        try await onTheHilbertFamily { name, engine, _ in
            disturbBasicValues(of: &engine)
            _ = engine.residualCorrection()
            let left = largest(residual(of: engine))
            let returned = engine.residualCorrection()
            #expect(abs(returned - left) <= 1e-9 * left, "\(name): returned \(returned), the first call left \(left)")
        }
    }

    /// Without a factorization of the basis there is nothing to solve with: the residual is
    /// returned and the iterates stay as they are.
    @Test func withoutAFactorizationOfTheBasisNothingIsCorrected() async throws {
        let lp = InstanceGenerator.hilbert(order: 8, form: .equality).lp
        try await withUnrefinedVertex(lp, .dual) { engine, _ in
            disturbBasicValues(of: &engine)
            engine.hasFactor = false
            let start = engine.x
            let before = largest(residual(of: engine))
            let returned = engine.residualCorrection()
            #expect(abs(returned - before) <= 1e-9 * before, "returned \(returned), the residual is \(before)")
            #expect(engine.x == start)
        }
    }

    /// A residual that is not finite is returned as infinity, and nothing is corrected: a
    /// correction made from it would put a value that is not a number into every basic column.
    @Test(arguments: [Double.infinity, -Double.infinity, Double.nan, Double.greatestFiniteMagnitude])
    func aResidualThatIsNotFiniteCorrectsNothing(_ value: Double) async throws {
        let lp = InstanceGenerator.hilbert(order: 8, form: .equality).lp
        try await withUnrefinedVertex(lp, .dual) { engine, _ in
            // One value that is not finite; or every structural value the largest double, whose
            // products are finite and whose row sums overflow.
            if value.isFinite {
                for j in 0..<engine.n { engine.x[j] = value }
            } else {
                engine.x[Int(engine.head[0])] = value
            }
            let start = engine.x.map(\.bitPattern)
            #expect(engine.residualCorrection() == .infinity)
            #expect(engine.x.map(\.bitPattern) == start)
        }
    }
}

// MARK: - The residual refinement that ends the pass (specification v0.2 §4.3, STB-04.7)

/// Runs `method` on `lp` the way `Simplex.solve` prepares it, with the engine handed to
/// `configure` first, and hands `body` the engine as the run left it and the public record
/// made from the run's outcome. The method concludes as `conclusion` says.
private func withVertex(
    _ lp: CompiledLP, _ method: Simplex.Method, conclusion: Simplex.Conclusion = Simplex().conclusion,
    configure: (inout SimplexEngine) -> Void, _ body: (inout SimplexEngine, SimplexAnalysis) throws -> Void
) async throws {
    let strategy = Simplex(method, conclusion: conclusion)
    let original = lp.relaxed()
    let pre = Presolve.run(original, tolerances: strategy.tolerances, mode: .full)
    let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling)
    var engine = SimplexEngine(lp: scaled, strategy: strategy, factorization: strategy.makeFactorization(rows: scaled.m))
    configure(&engine)
    var gate = WorkGate(deadline: .none)
    let outcome = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
    let analysis = Simplex.postsolved(outcome, presolve: pre, original: original, seconds: 0, warnings: [])
    try body(&engine, analysis)
}

/// Hilbert LPs of the given orders, every form, both methods, each run as `withVertex` runs
/// it. The row's family is orders 6 to 10: 40 runs.
private func onHilbertRuns(
    orders: ClosedRange<Int> = 6...10, configure: (inout SimplexEngine) -> Void,
    _ body: (String, CompiledLP, inout SimplexEngine, SimplexAnalysis) throws -> Void
) async throws {
    for order in orders {
        for form in HilbertForm.allCases {
            for method in bothMethods {
                let lp = InstanceGenerator.hilbert(order: order, form: form).lp
                try await withVertex(lp, method, configure: configure) { engine, analysis in
                    try body("order \(order), \(form.rawValue), \(method)", lp, &engine, analysis)
                }
            }
        }
    }
}

/// A run without the refinement pass.
private func unrefined(_ engine: inout SimplexEngine) { engine.faults.skipRefinement = true }

/// A run as it is by default, with the pass.
private func refined(_ engine: inout SimplexEngine) {}

/// A run whose pass has no pivot to spend: where it would pivot, it gives up.
private func abandoned(_ engine: inout SimplexEngine) { engine.faults.refinementIterationLimit = 0 }

/// The largest rounding floor of the problem as given at a returned point (§4.3).
private func largestFloor(of lp: CompiledLP, at x: [Double]) -> Double {
    largest(lp.relaxed().roundingFloors(at: x))
}

/// The largest row violation of the problem as given at `x`, the rows summed plainly
/// (`rowActivity`): the record's row measure before the fix cycle of the closing review of
/// group STB-04 (A3) made it compensated. A NaN counts as infinity, as in `maxViolation`.
private func plainRowViolation(of lp: CompiledLP, at x: [Double]) -> Double {
    let given = lp.relaxed()
    let activity = given.rowActivity(x)
    var worst = 0.0
    for i in 0..<given.m {
        worst = max(worst, given.rl[i] - activity[i], activity[i] - given.ru[i])
        if activity[i].isNaN || given.rl[i].isNaN || given.ru[i].isNaN { worst = .infinity }
    }
    return worst
}

@Suite struct ResidualRefinementTests {
    /// The row's test. On the Hilbert family the row violation the record reports is at most
    /// 1e-6 or the largest rounding floor, and it is not above the value of the run without
    /// the pass. "Not above" is read to the floor: the violation is under the largest rounding
    /// floor, or it is not above the unrefined one. The reading was taken when the record's
    /// rows were summed plainly, and the plain sum's rounding put the refined violation above
    /// the unrefined one in some runs, under the floor (the first demonstration below). Since
    /// the record's measure is compensated (the fix cycle of the closing review of group
    /// STB-04, A3), the row's words hold on the family without the floor
    /// (`onTheFamilyTheRefinedViolationIsNotAboveTheUnrefinedOne`).
    ///
    /// This test does not see the loop: it passes on the code as it was before the step.
    @Test func theResidualIsRefinedToTheFloor() async throws {
        var plain: [String: Double] = [:]
        try await onHilbertRuns(configure: unrefined) { name, _, _, analysis in
            plain[name] = analysis.violation?.rows
        }
        var runs = 0
        try await onHilbertRuns(configure: refined) { name, lp, _, analysis in
            runs += 1
            #expect(analysis.status == .optimal, "\(name)")
            guard let violation = analysis.violation, let x = analysis.primal, let before = plain[name] else {
                Issue.record("\(name): a run without a point or without a violation")
                return
            }
            let floor = largestFloor(of: lp, at: x)
            #expect(violation.rows <= max(Violation.reportThreshold, floor), "\(name): \(violation.rows), the floor is \(floor)")
            #expect(
                violation.rows <= max(before, floor),
                "\(name): \(violation.rows) with the pass, \(before) without it, the floor is \(floor)")
        }
        #expect(runs == 40)
    }

    /// What changed when the record's measure became compensated (the fix cycle of the closing
    /// review of group STB-04, A3), and why "not above" was read to the floor. Measured with
    /// the rows summed plainly (`rowActivity`, the record's measure before), the violation with
    /// the pass is above the one without it in some runs of the family (8 of 40, measured on 2026-12-09), each
    /// time under the largest rounding floor; measured with `maxViolation`, as the record now
    /// is, it is above in none.
    @Test func demonstration_onlyThePlainSumPutsTheRefinedViolationAboveTheUnrefinedOne() async throws {
        var unrefinedPoint: [String: [Double]] = [:]
        var unrefinedRecord: [String: Double] = [:]
        try await onHilbertRuns(configure: unrefined) { name, _, _, analysis in
            unrefinedPoint[name] = analysis.primal
            unrefinedRecord[name] = analysis.violation?.rows
        }
        var runs = 0
        var abovePlainly = 0
        var aboveMeasured = 0
        try await onHilbertRuns(configure: refined) { name, lp, _, analysis in
            guard let x = analysis.primal, let x0 = unrefinedPoint[name], let violation = analysis.violation,
                  let before = unrefinedRecord[name]
            else {
                Issue.record("\(name): a run without a point or without a violation")
                return
            }
            runs += 1
            let after = plainRowViolation(of: lp, at: x)
            let plainBefore = plainRowViolation(of: lp, at: x0)
            if after > plainBefore {
                abovePlainly += 1
                let floor = largestFloor(of: lp, at: x)
                #expect(after <= floor, "\(name): \(after) with the pass, \(plainBefore) without it, the floor is \(floor)")
            }
            if violation.rows > before { aboveMeasured += 1 }
        }
        #expect(runs == 40)
        #expect(abovePlainly > 0, "summed plainly, in no run of the family is the refined violation above the unrefined one")
        #expect(aboveMeasured == 0, "measured with maxViolation, the refined violation is above the unrefined one in \(aboveMeasured) runs")
    }

    /// The row's words read exactly, without the floor: on the Hilbert family the row violation
    /// the record reports with the pass is never above the value of the run under
    /// `skipRefinement` (40 runs). True since the record's measure is compensated (the fix
    /// cycle of the closing review of group STB-04, A3); a confirmation of that family, not a
    /// bound. On orders 6 to 14 one run that keeps its basis was above the larger of the
    /// unrefined violation and the largest rounding floor until STB-05.5, and none is since
    /// (`aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun`, in this suite: it
    /// has no witness left, and nothing proves it).
    @Test func onTheFamilyTheRefinedViolationIsNotAboveTheUnrefinedOne() async throws {
        var unrefinedRecord: [String: Double] = [:]
        try await onHilbertRuns(configure: unrefined) { name, _, _, analysis in
            unrefinedRecord[name] = analysis.violation?.rows
        }
        var runs = 0
        try await onHilbertRuns(configure: refined) { name, _, _, analysis in
            guard let violation = analysis.violation, let before = unrefinedRecord[name] else {
                Issue.record("\(name): a run without a violation")
                return
            }
            runs += 1
            #expect(violation.rows <= before, "\(name): \(violation.rows) with the pass, \(before) without it")
        }
        #expect(runs == 40)
    }

    /// What the correction does not reach. In some runs of the family the reported violation
    /// stays above the largest rounding floor after the pass. In each of them every row of the
    /// engine's residual is under its floor, and a basic value lies outside one of its bounds
    /// by more than the largest floor and by no more than the feasibility tolerance: what the
    /// record reports there is not a residual.
    @Test func demonstration_whereTheViolationStaysAboveTheFloorTheResidualIsUnderIt() async throws {
        var above = 0
        try await onHilbertRuns(configure: refined) { name, lp, engine, analysis in
            guard let violation = analysis.violation, let x = analysis.primal else { return }
            guard violation.rows > largestFloor(of: lp, at: x) else { return }
            above += 1
            let rows = residual(of: engine)
            let floor = floors(of: engine)
            for i in rows.indices {
                #expect(abs(rows[i]) <= floor[i], "\(name), row \(i): \(rows[i]) against a floor of \(floor[i])")
            }
            var excess = 0.0
            for k in 0..<engine.m {
                let j = Int(engine.head[k])
                excess = max(excess, engine.lower[j] - engine.x[j], engine.x[j] - engine.upper[j])
            }
            #expect(excess > largest(floor), "\(name): no basic value is outside a bound by more than \(excess)")
            #expect(excess <= engine.tol.primalFeasibility, "\(name): a basic value is outside a bound by \(excess)")
        }
        #expect(above > 0, "in no run of the family does the violation stay above the floor")
    }

    /// The loop is the row's sentence: a first call, a second one, and a third when the
    /// residual the second call returns is at most a quarter of the one the first returned.
    /// On the vertices of the family, as the runs without the pass leave them and moved off the
    /// vertex, the loop leaves the iterates those calls leave, bit for bit; both lengths occur.
    /// The calls are written out as the step read the row: the test holds the loop to that
    /// reading, not to the count of corrections of §4.3.
    @Test func theCorrectionIsRepeatedWhileTheResidualFallsByFour() async throws {
        for disturbed in [false, true] {
            var byHand: [String: [Double]] = [:]
            var twoCalls = 0
            var threeCalls = 0
            try await onHilbertRuns(configure: unrefined) { name, _, engine, _ in
                if disturbed { disturbBasicValues(of: &engine) }
                let first = engine.residualCorrection()
                let second = engine.residualCorrection()
                if second <= first / 4 {
                    _ = engine.residualCorrection()
                    threeCalls += 1
                } else {
                    twoCalls += 1
                }
                byHand[name] = engine.x
            }
            try await onHilbertRuns(configure: unrefined) { name, _, engine, _ in
                if disturbed { disturbBasicValues(of: &engine) }
                engine.refineResidual()
                #expect(engine.x == byHand[name], "\(name), disturbed: \(disturbed)")
            }
            #expect(threeCalls > 0, "disturbed: \(disturbed): no run takes a third call")
            if !disturbed { #expect(twoCalls > 0, "no run of the family stops after its second call") }
        }
    }

    /// The loop corrects. On a vertex whose basic values were moved off it, the residual it
    /// leaves is a millionth of the one it found or less, and only basic values have moved.
    @Test func aDisturbedVertexIsRefinedByTheLoop() async throws {
        try await onHilbertRuns(configure: unrefined) { name, _, engine, _ in
            disturbBasicValues(of: &engine)
            let start = engine.x
            let basis = engine.basis
            let before = largest(residual(of: engine))
            engine.refineResidual()
            let after = largest(residual(of: engine))
            #expect(after <= 1e-6 * before, "\(name): \(before) → \(after)")
            for j in 0..<engine.total where engine.pos[j] < 0 {
                #expect(engine.x[j] == start[j], "\(name): the nonbasic column \(j) moved")
            }
            #expect(engine.basis == basis, "\(name)")
        }
    }

    /// What the last call leaves. No call measures the correction of the last one, and in
    /// general the residual it leaves is not determined by what the calls returned
    /// (`result_residual_not_determined_by_measurements` in
    /// `verification/lean/ResidualRefinementLoop.lean`). On the vertices of the family, as the
    /// runs without the pass leave them and moved off the vertex, it is no more than the last
    /// residual a call returned, to a millionth of it.
    @Test func onTheFamilyTheLastCorrectionLeavesNoMoreThanTheLastResidualReturned() async throws {
        var runs = 0
        var raised: [String] = []
        for disturbed in [false, true] {
            var last: [String: Double] = [:]
            try await onHilbertRuns(configure: unrefined) { name, _, engine, _ in
                if disturbed { disturbBasicValues(of: &engine) }
                let first = engine.residualCorrection()
                var returned = engine.residualCorrection()
                if returned <= first / 4 { returned = engine.residualCorrection() }
                last[name] = returned
            }
            try await onHilbertRuns(configure: unrefined) { name, _, engine, _ in
                if disturbed { disturbBasicValues(of: &engine) }
                engine.refineResidual()
                let left = largest(residual(of: engine))
                runs += 1
                if let returned = last[name], left > returned * (1 + 1e-6) {
                    raised.append("\(name)\(disturbed ? ", disturbed" : ""): \(returned) → \(left)")
                }
            }
        }
        #expect(runs == 80)
        #expect(
            raised.isEmpty,
            "the last correction raised the residual in \(raised.count) of \(runs) runs, among them \(raised.prefix(4))")
    }

    /// `refine` calls the loop on the vertex of a basis that is optimal at the tighter
    /// tolerances as well. Where the run with the pass makes no pivot more than the run
    /// without it, its iterates are those of the unrefined run after the loop, bit for bit;
    /// and in some of those runs the loop has moved them.
    @Test func aRunThatKeepsItsBasisEndsOnTheRefinedVertex() async throws {
        var before: [String: (x: [Double], head: [Int32], iterations: Int)] = [:]
        var byHand: [String: [Double]] = [:]
        try await onHilbertRuns(configure: unrefined) { name, _, engine, _ in
            before[name] = (engine.x, engine.head, engine.iterations)
            engine.refineResidual()
            byHand[name] = engine.x
        }
        var compared = 0
        var moved = 0
        try await onHilbertRuns(configure: refined) { name, _, engine, _ in
            guard let start = before[name], engine.iterations == start.iterations, engine.head == start.head else { return }
            compared += 1
            #expect(engine.x == byHand[name], "\(name)")
            if engine.x != start.x { moved += 1 }
        }
        #expect(compared > 0, "no run of the family keeps its basis")
        #expect(moved > 0, "the pass left every vertex it kept as the unrefined run has it")
    }

    /// `refine` calls the loop where the pass gives up and the run returns to the basis it
    /// started from: the iterates are those of the unrefined run, on a fresh factorization of
    /// its basis, after the loop, bit for bit; and in some runs the loop has moved them.
    @Test func aPassThatGivesUpEndsOnTheRefinedVertex() async throws {
        var before: [String: [Double]] = [:]
        var byHand: [String: [Double]] = [:]
        try await onHilbertRuns(configure: unrefined) { name, _, engine, _ in
            before[name] = engine.x
            try engine.refactorize()
            engine.refineResidual()
            byHand[name] = engine.x
        }
        var moved = 0
        try await onHilbertRuns(configure: abandoned) { name, _, engine, analysis in
            #expect(analysis.status == .optimal, "\(name)")
            #expect(engine.x == byHand[name], "\(name)")
            if engine.x != before[name] { moved += 1 }
        }
        #expect(moved > 0, "the pass left every vertex it returned to as the unrefined run has it")
    }

    /// The loop, seen in a record. x is in [0, 1], y in [1, 2], and the row is
    /// 1e12·x − 1e12·y ≥ 1e-3: one unit in the last place of x is 2.2e-4 in the row, and no
    /// point satisfies the model (it asks x − y ≥ 1e-15 where x ≤ 1 ≤ y). The run without the
    /// pass returns the row missed by more than 1e-6. The run with the pass returns x further
    /// above its bound (5 units in the last place where it was 4, when the step was built),
    /// within 8 of them, and the row met to 1e-6: the row's violation has gone into the
    /// column's. That it is the loop which moves x is seen in the run against the stub
    /// (`handoff/redgreen-stb04/stb04.7-red.txt`): this test compares a run without the pass
    /// with a run with it.
    @Test(arguments: bothMethods)
    func aLargeTermRowIsMetAfterThePass(_ method: Simplex.Method) async throws {
        let lp = denseLP(c: [1, 1], rows: [[1e12, -1e12]], rl: [1e-3], ru: [inf], xl: [0, 1], xu: [1, 2])
        try await withVertex(lp, method, configure: unrefined) { _, analysis in
            #expect(analysis.status == .optimal, "\(analysis.status)")
            #expect(
                (analysis.violation?.rows ?? 0) > Violation.reportThreshold,
                "without the pass: \(String(describing: analysis.violation))")
        }
        try await withVertex(lp, method, configure: refined) { _, analysis in
            #expect(analysis.status == .optimal, "\(analysis.status)")
            #expect(
                (analysis.violation?.rows ?? .infinity) <= Violation.reportThreshold,
                "with the pass: \(String(describing: analysis.violation))")
            #expect(
                (analysis.violation?.bounds ?? .infinity) <= 8 * (1.0).ulp,
                "with the pass: \(String(describing: analysis.violation))")
        }
    }

    /// Where a call corrects nothing the loop changes nothing: without a factorization of the
    /// basis, and on a residual that is not finite.
    @Test func whereACallCorrectsNothingTheLoopChangesNothing() async throws {
        let lp = InstanceGenerator.hilbert(order: 8, form: .equality).lp
        try await withVertex(lp, .dual, configure: unrefined) { engine, _ in
            disturbBasicValues(of: &engine)
            engine.hasFactor = false
            let start = engine.x
            engine.refineResidual()
            #expect(engine.x == start)
        }
        try await withVertex(lp, .dual, configure: unrefined) { engine, _ in
            engine.x[Int(engine.head[0])] = .infinity
            let start = engine.x.map(\.bitPattern)
            engine.refineResidual()
            #expect(engine.x.map(\.bitPattern) == start)
        }
    }
}

// MARK: - After the review of STB-04.7 (2026-12-09)

/// An engine on `lp` as it is given: no presolve, no scaling.
private func plainEngine(_ lp: CompiledLP, _ method: Simplex.Method) -> SimplexEngine {
    let strategy = Simplex(method, presolve: false, scaling: .none)
    let unscaled = Scaler.scale(lp, mode: .none)
    return SimplexEngine(lp: unscaled, strategy: strategy, factorization: strategy.makeFactorization(rows: unscaled.m))
}

extension ResidualRefinementTests {
    /// The row's words, on Hilbert LPs of orders 6 to 14: a run with the pass that keeps the
    /// basis of the run without it reports a row violation that is at most the unrefined one,
    /// or at most the largest rounding floor (the reading of the row's test: a maximum).
    /// Written as a finding of STB-04.7, in a suite of findings, and red until STB-05.5: one
    /// run failed it (order 13, free columns, the dual method), above the unrefined violation
    /// by one unit in the last place, an eighth of the floor. Since STB-05.5 that run reaches
    /// its optimum through dual phase 1, in 25 iterations where it took 26, at a vertex where
    /// the two violations are equal, and no run of orders 6 to 14 fails it (measured
    /// 2026-12-09). It passes because its only witness is gone; nothing was repaired, and the
    /// property is not proved: the put-back of the loop (`refineResidual`) compares the basic
    /// values' excess over their bounds, not the row violation, so a correction that raises
    /// the violation is kept. In the run that failed `refine` did not refactor at its entry,
    /// so the two runs differed by the loop alone; in a run where it does they would differ by
    /// the recomputed vertex as well.
    @Test func aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun() async throws {
        var plain: [String: SimplexAnalysis] = [:]
        try await onHilbertRuns(orders: 6...14, configure: unrefined) { name, _, _, analysis in
            plain[name] = analysis
        }
        var kept = 0
        try await onHilbertRuns(orders: 6...14, configure: refined) { name, lp, _, analysis in
            guard let before = plain[name], analysis.basis == before.basis, analysis.iterations == before.iterations else { return }
            guard let violation = analysis.violation, let unrefined = before.violation, let x = analysis.primal else { return }
            kept += 1
            let floor = largestFloor(of: lp, at: x)
            #expect(
                violation.rows <= max(unrefined.rows, floor),
                "\(name): \(violation.rows) with the pass, \(unrefined.rows) without it, the floor is \(floor)")
        }
        #expect(kept > 0, "no run keeps its basis")
    }

    /// Demonstration for the review's finding 3 (review of STB-04.7), as it stands since
    /// STB-05.5. The row's words can be read two ways: the violation with the pass is at most
    /// the larger of the unrefined one and the largest rounding floor (a maximum, the reading
    /// of the row's test), or at most their sum, which is the looser reading: a run above the
    /// maximum can be under the sum. Before STB-05.5 one run that keeps its basis on Hilbert
    /// LPs of orders 6 to 14 was above the maximum and under the sum (order 13, free columns,
    /// the dual method), so the words held only read as a sum. Since STB-05.5 no run that keeps
    /// its basis is above either (16 of the 72 runs keep it; measured 2026-12-09).
    @Test func demonstration_onOrders6To14NoRunIsAboveEitherReading() async throws {
        var plain: [String: SimplexAnalysis] = [:]
        try await onHilbertRuns(orders: 6...14, configure: unrefined) { name, _, _, analysis in
            plain[name] = analysis
        }
        var kept = 0
        var aboveTheMaximum = 0
        var aboveTheSum = 0
        try await onHilbertRuns(orders: 6...14, configure: refined) { name, lp, _, analysis in
            guard let before = plain[name], analysis.basis == before.basis, analysis.iterations == before.iterations else { return }
            guard let violation = analysis.violation, let unrefined = before.violation, let x = analysis.primal else { return }
            kept += 1
            let floor = largestFloor(of: lp, at: x)
            if violation.rows > max(unrefined.rows, floor) { aboveTheMaximum += 1 }
            if violation.rows > unrefined.rows + floor { aboveTheSum += 1 }
        }
        #expect(kept == 16, "\(kept) runs keep their basis")
        #expect(aboveTheMaximum == 0 && aboveTheSum == 0, "above the maximum \(aboveTheMaximum), above the sum \(aboveTheSum)")
    }
}

// Findings 1, 4 and 6 of the review of STB-04.7, written as failing tests in
// `ResidualRefinementFindingTests` and repaired by the fix cycle of the closing review of group
// STB-04 (2026-12-09; its finding 1 and its list of what stays open): green, moved here
// unchanged.
extension ResidualRefinementTests {
    /// The review's finding 1. `refine` judges the vertex, then the loop moves its basic values,
    /// and nothing compares them with their bounds again. Two equations whose matrix has a
    /// condition number of 2.7e10, started on the basis of both columns, which is optimal as
    /// it stands. On wide bounds the pass moves the second column by more than twice the
    /// feasibility tolerance. With that column's bound set on the value the run without the
    /// pass computes, on the side the pass moves it to, the run without the pass is optimal
    /// with every value inside its bounds and both rows met. What should hold: the run with
    /// the pass leaves no basic value outside a bound by more than the tolerance.
    @Test(arguments: bothMethods)
    func afterThePassEveryBasicValueIsWithinTheToleranceOfItsBounds(_ method: Simplex.Method) async throws {
        let rows = [[1.3113825612459489, 0.7653535352582266], [1.3162673499331454, 0.7682044123410995]]
        let b = [4.153472193008351, 4.16894352454849]
        let bothColumns = WarmStart.basis(Basis(status: [.basic, .basic, .fixed, .fixed], basic: [0, 1]))
        /// The run on the bounds given, with or without the pass: the two columns' values, the
        /// largest excess of a basic value over a bound beyond the tolerance, the violation.
        func run(xl: [Double], xu: [Double], pass: Bool) async throws -> (x: [Double], excess: Double, violation: Violation) {
            let lp = denseLP(c: [1, 1], rows: rows, rl: b, ru: b, xl: xl, xu: xu)
            var engine = plainEngine(lp, method)
            engine.faults.skipRefinement = !pass
            var gate = WorkGate(deadline: .none)
            let outcome = try await engine.run(method: method, warmStart: bothColumns, cutoff: nil, iterationLimit: nil, gate: &gate)
            #expect(outcome.status == .optimal, "\(outcome.status)")
            #expect(engine.head == [0, 1], "the basis is the two columns; \(engine.head)")
            let x = Array(engine.x[0..<2])
            return (x, engine.primalInfeasibility().max, Violation(of: x, on: lp))
        }
        let tolerance = Simplex(method, presolve: false, scaling: .none).tolerances.primalFeasibility
        let computed = try await run(xl: [0, 0], xu: [10, 10], pass: false)
        let corrected = try await run(xl: [0, 0], xu: [10, 10], pass: true)
        let moved = corrected.x[1] - computed.x[1]
        #expect(abs(moved) > 2 * tolerance, "on wide bounds the pass moves the second column by \(moved)")

        var xl = [0.0, 0.0]
        var xu = [10.0, 10.0]
        if moved < 0 { xl[1] = computed.x[1] } else { xu[1] = computed.x[1] }
        let without = try await run(xl: xl, xu: xu, pass: false)
        #expect(without.excess == 0 && without.violation.bounds == 0, "without the pass: \(without)")
        #expect(without.violation.rows <= 1e-12, "without the pass: \(without)")

        let with = try await run(xl: xl, xu: xu, pass: true)
        #expect(with.excess == 0, "with the pass a basic value is \(with.excess) outside its bound; the tolerance is \(tolerance)")
        #expect(with.violation.bounds <= tolerance, "with the pass: \(with.violation)")
    }

    /// The review's finding 4. The loop asks for a factorization of the basis (`hasFactor`),
    /// not for one without updates, which `warnIfIllConditioned` asks for. After an accepted
    /// pass the factorization can carry updates (the methods stop refactoring to verify
    /// "optimal" after their eighth verification), and a solve on updated factors is a solve
    /// with another matrix. No run of these tests ends there, so the state is made by hand: an
    /// update that changes no column (the column of position 0 enters in its own place).
    /// What should hold: the loop does not solve on a factorization that carries updates. It
    /// leaves the iterates as they are, or the factorization is made afresh first. (The vertex
    /// is one concluded after a factorization built afresh, so that the update made by hand
    /// is the only one; a run that concludes on kept factors ends with updates of its own.)
    @Test func theLoopDoesNotSolveOnAFactorizationThatCarriesUpdates() async throws {
        let lp = InstanceGenerator.hilbert(order: 8, form: .equality).lp
        try await withVertex(lp, .dual, conclusion: .afterRefactoring, configure: unrefined) { engine, _ in
            engine.ftranColumn(Int(engine.head[0]))
            try engine.factor.update(alpha: engine.alpha, leaving: 0)
            #expect(engine.factor.updatesSinceRefactor == 1)
            let start = engine.x
            engine.refineResidual()
            #expect(
                engine.x == start || engine.factor.updatesSinceRefactor == 0,
                "the loop moved the iterates on a factorization with \(engine.factor.updatesSinceRefactor) update")
        }
    }

    /// The review's finding 6 (and finding 3 of the review of STB-04.6). A residual that is
    /// finite can have a correction that is not: the solve multiplies it by the inverse. The
    /// logical of a row is moved to 1e305, where its row's residual is about 1e305, finite.
    /// What should hold: the loop writes no value that is not finite into the iterates.
    @Test func aFiniteResidualLeavesEveryValueFinite() async throws {
        let lp = InstanceGenerator.hilbert(order: 8, form: .equality).lp
        try await withVertex(lp, .dual, configure: unrefined) { engine, _ in
            guard let row = (0..<engine.m).first(where: { engine.pos[engine.n + $0] < 0 }) else {
                Issue.record("every logical is basic")
                return
            }
            engine.x[engine.n + row] = 1e305
            #expect(largest(residual(of: engine)).isFinite, "the residual is finite before the loop")
            let before = engine.x
            #expect(before.indices.filter { !before[$0].isFinite }.isEmpty, "every value is finite before the loop")
            engine.refineResidual()
            let after = engine.x
            let notFinite = after.indices.filter { !after[$0].isFinite }
            #expect(notFinite.isEmpty, "after the loop the values of columns \(notFinite) are not finite")
        }
    }
}

// MARK: - The fix cycle of the closing review of group STB-04 (2026-12-09)

/// The largest excess of a basic value over its working bounds, and whether every basic value
/// is finite: what the put-back of `refineResidual` compares, written here without its code.
private func basicExcess(of engine: borrowing SimplexEngine) -> (finite: Bool, largest: Double) {
    var finite = true
    var largest = 0.0
    for k in 0..<engine.m {
        let j = Int(engine.head[k])
        let value = engine.x[j]
        guard value.isFinite else {
            finite = false
            continue
        }
        largest = max(largest, engine.lower[j] - value, value - engine.upper[j])
    }
    return (finite, largest)
}

/// The calls of the loop written out as `theCorrectionIsRepeatedWhileTheResidualFallsByFour`
/// writes them: a first call, a second, and a third when the second returned at most a quarter
/// of the first. No put-back.
private func loopWithoutPutBack(_ engine: inout SimplexEngine) {
    let first = engine.residualCorrection()
    guard first.isFinite else { return }
    let second = engine.residualCorrection()
    if second.isFinite, second <= first / 4 { _ = engine.residualCorrection() }
}

/// The number written after `phrase` in `text`, read up to the next space.
private func number(after phrase: String, in text: String) -> Double? {
    guard let range = text.range(of: phrase) else { return nil }
    return Double(String(text[range.upperBound...].prefix { !$0.isWhitespace }))
}

/// A run whose residual loop is left out, the rest of the pass kept.
private func withoutTheLoop(_ engine: inout SimplexEngine) { engine.faults.skipResidualRefinement = true }

/// The two equations of `afterThePassEveryBasicValueIsWithinTheToleranceOfItsBounds` (condition
/// number 2.7e10), started on the basis of both columns, run on an engine without presolve and
/// scaling: the engine as the run left it goes to `body`.
private func onTheTwoEquations(
    _ method: Simplex.Method, costs: [Double] = [1, 1], xl: [Double], xu: [Double], pass: Bool,
    _ body: (inout SimplexEngine, SimplexOutcome) throws -> Void
) async throws {
    let rows = [[1.3113825612459489, 0.7653535352582266], [1.3162673499331454, 0.7682044123410995]]
    let b = [4.153472193008351, 4.16894352454849]
    let lp = denseLP(c: costs, rows: rows, rl: b, ru: b, xl: xl, xu: xu)
    var engine = plainEngine(lp, method)
    engine.faults.skipRefinement = !pass
    var gate = WorkGate(deadline: .none)
    let outcome = try await engine.run(
        method: method, warmStart: .basis(Basis(status: [.basic, .basic, .fixed, .fixed], basic: [0, 1])),
        cutoff: nil, iterationLimit: nil, gate: &gate)
    try body(&engine, outcome)
}

/// The second column's value as the run without the pass computes it on the bounds [0, 10],
/// and the side the residual loop moves it to there (−1 or 1).
private func computedValueAndSide(_ method: Simplex.Method, costs: [Double] = [1, 1]) async throws -> (value: Double, side: Double) {
    var computed = 0.0
    var corrected = 0.0
    try await onTheTwoEquations(method, costs: costs, xl: [0, 0], xu: [10, 10], pass: false) { engine, _ in
        computed = engine.x[1]
    }
    try await onTheTwoEquations(method, costs: costs, xl: [0, 0], xu: [10, 10], pass: true) { engine, _ in
        corrected = engine.x[1]
    }
    return (computed, corrected < computed ? -1 : 1)
}

extension ResidualRefinementTests {
    /// Closing review of group STB-04, finding 1: the put-back refuses no healthy correction.
    /// On the vertices of the Hilbert family, as the runs without the pass leave them and moved
    /// off the vertex (80 runs), the loop's calls written out leave every basic value finite
    /// and within max(tolerance, the start's largest excess) of its bounds, the put-back's test
    /// (`ResidualRefinementGuard.lean`, `guarded_keeps_an_acceptable_correction`), and the loop
    /// leaves exactly those values: the correction is kept in every run, and it moved them.
    @Test func onTheHilbertFamilyEveryCorrectionIsKept() async throws {
        var runs = 0
        var moved = 0
        for disturbed in [false, true] {
            try await onHilbertRuns(configure: unrefined) { name, _, engine, _ in
                if disturbed { disturbBasicValues(of: &engine) }
                runs += 1
                let start = engine.x
                let before = basicExcess(of: engine)
                loopWithoutPutBack(&engine)
                let corrected = engine.x
                let after = basicExcess(of: engine)
                #expect(
                    after.finite && after.largest <= max(engine.tol.primalFeasibility, before.largest),
                    "\(name), disturbed: \(disturbed): \(before) → \(after)")
                engine.x = start
                engine.refineResidual()
                #expect(engine.x == corrected, "\(name), disturbed: \(disturbed): the correction was not kept")
                if corrected != start { moved += 1 }
            }
        }
        #expect(runs == 80)
        #expect(moved == runs, "the loop moved the values in \(moved) of \(runs) runs")
    }

    /// Closing review of group STB-04, finding 1: where the corrected point is not acceptable the
    /// values the loop started from are put back, bit for bit. The two equations, with the second
    /// column's bound on the value the run without the pass computes: the loop's calls written
    /// out leave that column outside its bound by more than the tolerance; `refineResidual`
    /// leaves every value as it found it (`guarded_puts_back_the_start`).
    @Test(arguments: bothMethods)
    func aCorrectionThatLeavesABoundIsPutBackBitForBit(_ method: Simplex.Method) async throws {
        let (value, side) = try await computedValueAndSide(method)
        let xl = [0.0, side < 0 ? value : 0]
        let xu = [10.0, side < 0 ? 10 : value]
        try await onTheTwoEquations(method, xl: xl, xu: xu, pass: false) { engine, outcome in
            #expect(outcome.status == .optimal, "\(outcome.status)")
            #expect(engine.head == [0, 1], "\(engine.head)")
            let start = engine.x
            #expect(basicExcess(of: engine).largest <= 0, "the start is inside its bounds")
            loopWithoutPutBack(&engine)
            let left = basicExcess(of: engine)
            #expect(left.largest > engine.tol.primalFeasibility, "without the put-back the column is \(left.largest) outside")
            engine.x = start
            engine.refineResidual()
            #expect(engine.x.map(\.bitPattern) == start.map(\.bitPattern), "\(start) → \(engine.x)")
        }
    }

    /// Closing review of group STB-04, finding 1 (finding 6 of the review of STB-04.7): a
    /// correction that is not finite is put back, bit for bit. The model of
    /// `aFiniteResidualLeavesEveryValueFinite`: the logical of a row at 1e305; the loop's calls
    /// written out leave values that are not finite; `refineResidual` leaves every value as it
    /// found it.
    @Test func aCorrectionThatIsNotFiniteIsPutBackBitForBit() async throws {
        let lp = InstanceGenerator.hilbert(order: 8, form: .equality).lp
        try await withVertex(lp, .dual, configure: unrefined) { engine, _ in
            guard let row = (0..<engine.m).first(where: { engine.pos[engine.n + $0] < 0 }) else {
                Issue.record("every logical is basic")
                return
            }
            engine.x[engine.n + row] = 1e305
            let start = engine.x
            loopWithoutPutBack(&engine)
            #expect(!basicExcess(of: engine).finite, "without the put-back every value is finite")
            engine.x = start
            engine.refineResidual()
            #expect(engine.x.map(\.bitPattern) == start.map(\.bitPattern))
        }
    }

    /// Closing review of group STB-04, finding 3: the number in `refine`'s warning "a violation
    /// of … remains" is the answer's. The two equations with costs (0, 0), so that the tightened
    /// dual tolerance is 1e-10, and the second column's bound 5e-9 inside the value the run
    /// without the pass computes, on the side the loop moves it to: the vertex is feasible at
    /// 1e-7 and misses by 5e-9 at the tightened tolerance; the pass has nothing to pivot on
    /// (both logicals are fixed) and gives up. What should hold: the violation the warning names
    /// is at least the largest excess of a basic value of the answer as the run returns it.
    @Test(arguments: bothMethods)
    func theViolationTheWarningNamesIsTheAnswers(_ method: Simplex.Method) async throws {
        let (value, side) = try await computedValueAndSide(method, costs: [0, 0])
        let xl = [0.0, side < 0 ? value + 5e-9 : 0]
        let xu = [10.0, side < 0 ? 10 : value - 5e-9]
        try await onTheTwoEquations(method, costs: [0, 0], xl: xl, xu: xu, pass: true) { engine, outcome in
            #expect(outcome.status == .optimal, "\(outcome.status)")
            let named = outcome.warnings.compactMap { number(after: "a violation of ", in: $0) }
            #expect(named.count == 1, "\(outcome.warnings)")
            let excess = basicExcess(of: engine)
            #expect(excess.finite)
            for violation in named {
                #expect(
                    violation >= excess.largest,
                    "the warning names \(violation); a basic value of the answer is \(excess.largest) outside its bound")
            }
        }
    }

    /// Closing review of group STB-04, finding 3, on the Hilbert family: where the pass gives up
    /// and `refine` warns that a violation remains, the violation it names is at least the
    /// largest excess of a basic value of the answer as the run returns it.
    @Test func onTheFamilyTheViolationTheWarningNamesIsTheAnswers() async throws {
        var warned = 0
        try await onHilbertRuns(configure: abandoned) { name, _, engine, analysis in
            for text in analysis.warnings {
                guard let violation = number(after: "a violation of ", in: text) else { continue }
                warned += 1
                let excess = basicExcess(of: engine)
                #expect(
                    violation >= excess.largest,
                    "\(name): the warning names \(violation); a basic value of the answer is \(excess.largest) outside its bound")
            }
        }
        #expect(warned > 0, "no run of the family warns that a violation remains")
    }

    /// Closing review of group STB-04, finding 3 (mutant (c) of the review of STB-04.7, finding
    /// 5): the number in `refine`'s warning of how far an accepted pass "moved the solution by
    /// up to" is the answer's. On the Hilbert family, where the run without the pass ends on a
    /// fresh factorization (so that the pass starts from its vertex) and the run with it carries
    /// the warning, the number is at least the largest relative move of a structural value from
    /// that vertex to the answer as the run returns it.
    @Test func theMoveTheWarningNamesIsTheAnswers() async throws {
        var start: [String: [Double]] = [:]
        try await onHilbertRuns(configure: unrefined) { name, _, engine, _ in
            if engine.hasFactor, engine.factor.updatesSinceRefactor == 0 { start[name] = Array(engine.x[0..<engine.n]) }
        }
        var warned = 0
        try await onHilbertRuns(configure: refined) { name, _, engine, analysis in
            guard let x0 = start[name] else { return }
            for text in analysis.warnings {
                guard let named = number(after: "moved the solution by up to ", in: text) else { continue }
                warned += 1
                var moved = 0.0
                for j in 0..<engine.n { moved = max(moved, abs(engine.x[j] - x0[j]) / (1 + abs(x0[j]))) }
                #expect(named >= moved, "\(name): the warning names \(named); the answer moved by \(moved)")
            }
        }
        #expect(warned > 0, "no run of the family warns that the pass moved the solution")
    }

    /// Closing review of group STB-04, finding 4: `refine` ends on the loop at its exit "rounding
    /// at the level of the tolerances". The Hilbert matrix of order 6 as equations over free
    /// columns, with its point and its row duals at a million, `size·(1, …, 1)`: the rounding a
    /// vertex is computed with is above both feasibility tolerances, which leaves the pass
    /// nothing to refine. The run with the loop ends on the values the run without it
    /// (`faults.skipResidualRefinement`) leaves after the loop, bit for bit, and the loop moved
    /// them. Kills the mutant that removes the call at that exit (`records/mutants.tsv`).
    @Test(arguments: bothMethods)
    func whereRoundingLeavesNothingToRefineTheAnswerEndsOnTheLoop(_ method: Simplex.Method) async throws {
        let size = 1e6
        let order = 6
        let h = (0..<order).map { i in (0..<order).map { j in 1 / Double(i + j + 1) } }
        let b = h.map { row in row.reduce(0) { $0 + $1 * size } }
        let c = (0..<order).map { j in (0..<order).reduce(0.0) { $0 + h[$1][j] * size } }
        let free = [Double](repeating: inf, count: order)
        let lp = denseLP(c: c, rows: h, rl: b, ru: b, xl: free.map { -$0 }, xu: free)

        var gate = WorkGate(deadline: .none)
        var hooked = plainEngine(lp, method)
        withoutTheLoop(&hooked)
        let first = try await hooked.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(first.status == .optimal, "\(first.status)")
        // The exit: `refine`'s own test, on the vertex it left.
        let scales = hooked.refinementScales()
        let roundoff = SimplexEngine.refinementNoiseFactor * Double.ulpOfOne
        let strict = Tolerances.refined(
            from: hooked.tol, primal: max(SimplexEngine.refinedTolerance, roundoff * scales.primal),
            dual: max(SimplexEngine.refinedTolerance, roundoff * scales.dual), pivot: SimplexEngine.refinedTolerance)
        #expect(
            strict.primalFeasibility >= hooked.tol.primalFeasibility && strict.dualFeasibility >= hooked.tol.dualFeasibility,
            "the run does not leave `refine` where rounding leaves nothing to refine: \(scales)")
        let unlooped = hooked.x
        hooked.faults.skipResidualRefinement = false
        hooked.refineResidual()
        let byHand = hooked.x

        var plain = plainEngine(lp, method)
        let second = try await plain.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(second.status == .optimal, "\(second.status)")
        #expect(plain.head == hooked.head && plain.iterations == hooked.iterations)
        #expect(plain.x == byHand, "the answer is not the values after the loop")
        #expect(byHand != unlooped, "the loop moved nothing, so this model cannot see it")
    }

    /// Closing review of group STB-04, finding 4: `refine` ends on the loop where the pass is
    /// accepted. On the Hilbert family, in the runs whose pass pivots to another basis (a pass
    /// that gives up returns to the basis it started from), the run with the loop ends on the
    /// values the run without it leaves after the loop, bit for bit, and in some of them the
    /// loop moved them. Kills the mutant that keeps the end call only where the pass gave up
    /// (`records/mutants.tsv`).
    @Test func anAcceptedPassEndsOnTheLoop() async throws {
        var heads: [String: [Int32]] = [:]
        try await onHilbertRuns(configure: unrefined) { name, _, engine, _ in heads[name] = engine.head }
        var unlooped: [String: [Double]] = [:]
        var byHand: [String: [Double]] = [:]
        try await onHilbertRuns(configure: withoutTheLoop) { name, _, engine, _ in
            unlooped[name] = engine.x
            engine.faults.skipResidualRefinement = false
            engine.refineResidual()
            byHand[name] = engine.x
        }
        var accepted = 0
        var moved = 0
        try await onHilbertRuns(configure: refined) { name, _, engine, analysis in
            guard let head = heads[name], engine.head != head else { return }
            accepted += 1
            #expect(analysis.status == .optimal, "\(name): \(analysis.status)")
            #expect(engine.x == byHand[name], "\(name): the answer is not the values after the loop")
            if byHand[name] != unlooped[name] { moved += 1 }
        }
        #expect(accepted > 0, "no pass of the family is accepted on another basis")
        #expect(moved > 0, "the loop moved nothing after an accepted pass")
    }

    /// Closing review of group STB-04, finding 6: the fall the loop asks of the residual from
    /// one call to the next is a named constant, `SimplexEngine.residualRefinementFall`, the
    /// factor 4 of §4.3.
    @Test func theFallTheLoopAsksForIsTheNamedFactor() {
        #expect(SimplexEngine.residualRefinementFall == 4)
    }
}

// MARK: - The fix cycle of the closing review of group STB-04, B5

extension ResidualCorrectionTests {
    /// Finding 4 (b) to (d) of the review of STB-04.6: three mutants of `residualCorrection` passed
    /// every test, because on the Hilbert family every nonbasic structural value is 0, a plain sum
    /// already lands under the floor, and the disturbed residuals stand near 1e-6 relative. Here
    /// one row, every column fixed: 1e12·x₀ + 0.1·(x₁ + … + x₅₀₀) + 1e31·z ≥ 0, with x at 1 and z
    /// at 1e-31, so the basis is the row's logical and the run computes its value with a plain
    /// sum in column order. Each 0.1 added to about 1e12 rounds away a fifth of a unit in the
    /// last place, about 2.4e-5, and the 500 of them about 1.2e-2: some 25 times the row's floor,
    /// 4·ulp(1e12 + 51) = 2⁻¹¹. What should hold: after one call the row is under its floor,
    /// measured exactly. It is not with a correction built from a plain sum (b), with corrections
    /// under 1e-12 relative left out (c: 1.2e-2 against a logical of 1e12), nor with z, whose value
    /// is under 1e-30, left out of the sum (d: its term is 1).
    @Test func aRowWhosePlainSumMissesByMoreThanItsFloorIsUnderItAfterOneCall() async throws {
        let small = 500
        let n = small + 2
        let coefficients = [1e12] + [Double](repeating: 0.1, count: small) + [1e31]
        let entries = coefficients.enumerated().map { (row: 0, col: $0.offset, value: $0.element) }
        var fixed = [Double](repeating: 1, count: n)
        fixed[n - 1] = 1e-31
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: n, entries), c: [Double](repeating: 0, count: n),
            xl: fixed, xu: fixed, rl: [0], ru: [.infinity])
        for method in bothMethods {
            var engine = plainEngine(lp, method)
            engine.faults.skipRefinement = true
            var gate = WorkGate(deadline: .none)
            let outcome = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            #expect(outcome.status == .optimal, "\(method): \(outcome.status)")
            #expect(engine.pos[n] >= 0, "\(method): the row's logical is basic")
            let floor = floors(of: engine)[0]
            let before = abs(residual(of: engine)[0])
            #expect(before > 10 * floor, "\(method): the run's sum leaves \(before), the floor is \(floor)")
            // A plain residual in the same order, less the logical, returns 0: the rounding is
            // the whole of what the run's own sum left (the doc comment of `residualCorrection`).
            var plain = 0.0
            for (j, coefficient) in coefficients.enumerated() { plain += coefficient * engine.x[j] }
            #expect(plain - engine.x[n] == 0, "\(method): a plain residual of \(plain - engine.x[n])")
            _ = engine.residualCorrection()
            let after = abs(residual(of: engine)[0])
            #expect(after <= floor, "\(method): \(before) → \(after), the floor is \(floor)")
        }
    }
}

// MARK: - The fix cycle of the closing review of group STB-04, B9: two of the owner's choices

extension ResidualCorrectionTests {
    /// Finding 1 of the review of STB-04.6 (the owner's): the row's "one call lowers the
    /// residual by a factor of 4 or more, or it was already under the floor" is false in general
    /// for doubles. The reviewer's basis (1 b): U, unit upper triangular with −1 above the
    /// diagonal, of order 56 to 60. Every pivot is 1, so the factorization accepts it, and its
    /// condition number is about 2^m. The rows are U·x = s, s fixed in [−1, 1], the columns free,
    /// the costs 0: a run started on the basis of every column is optimal there. With the basic
    /// values set to 0 the residual is −s, far above the floors at 0; one call corrects it, and
    /// the residual after is above a quarter of the one before, and above it (measured: from 1
    /// to between 1.1 and 4.5 at each of the five orders).
    @Test func demonstration_onABasisTheFactorizationAcceptsOneCallCanFailToLowerTheResidual() async throws {
        var notLowered = 0
        var raised = 0
        for m in 56...60 {
            var entries: [(row: Int, col: Int, value: Double)] = []
            for i in 0..<m {
                entries.append((row: i, col: i, value: 1))
                for j in (i + 1)..<m { entries.append((row: i, col: j, value: -1)) }
            }
            let s = (0..<m).map { Double(($0 * 37) % 19 - 9) / 9 }
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: m, entries), c: [Double](repeating: 0, count: m),
                xl: [Double](repeating: -.infinity, count: m), xu: [Double](repeating: .infinity, count: m),
                rl: s, ru: s)
            var engine = plainEngine(lp, .primal)
            engine.faults.skipRefinement = true
            let every = Basis(
                status: [BasisStatus](repeating: .basic, count: m) + [BasisStatus](repeating: .fixed, count: m),
                basic: (0..<m).map { Int32($0) })
            var gate = WorkGate(deadline: .none)
            let outcome = try await engine.run(
                method: .primal, warmStart: .basis(every), cutoff: nil, iterationLimit: nil, gate: &gate)
            try #require(outcome.status == .optimal, "order \(m): \(outcome.status)")
            try #require(engine.head.sorted() == (0..<m).map { Int32($0) }, "order \(m): the basis is every column")
            for j in 0..<m { engine.x[j] = 0 }
            let floor = floors(of: engine)
            let rows = residual(of: engine)
            #expect(rows.indices.allSatisfy { abs(rows[$0]) > floor[$0] || rows[$0] == 0 }, "order \(m)")
            let before = largest(rows)
            _ = engine.residualCorrection()
            let after = largest(residual(of: engine))
            if after > before / 4 { notLowered += 1 }
            if after > before { raised += 1 }
        }
        #expect(notLowered > 0, "one call lowered the residual by a factor of 4 at every order")
        #expect(raised > 0, "one call raised the residual at no order")
    }
}

extension ResidualRefinementTests {
    /// Finding 8 of the review of STB-04.7 (the owner's): a run whose two feasibility
    /// tolerances are both at `SimplexEngine.refinedTolerance` (1e-10) or under leaves `refine`
    /// at its first line, so the residual loop never runs: with the loop and without it
    /// (`faults.skipResidualRefinement`) the run ends on the same values, bit for bit. At the
    /// default tolerances the loop moves them (the control). Hilbert order 8, equality form.
    @Test func demonstration_atTheRefinedToleranceTheAnswerGetsNoResidualCorrection() async throws {
        let lp = InstanceGenerator.hilbert(order: 8, form: .equality).lp
        func values(_ tolerances: Tolerances, loop: Bool) async throws -> [UInt64] {
            let strategy = Simplex(.dual, tolerances: tolerances)
            let pre = Presolve.run(lp.relaxed(), tolerances: strategy.tolerances, mode: .full)
            let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling)
            var engine = SimplexEngine(
                lp: scaled, strategy: strategy, factorization: strategy.makeFactorization(rows: scaled.m))
            engine.faults.skipResidualRefinement = !loop
            var gate = WorkGate(deadline: .none)
            _ = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            return engine.x.map(\.bitPattern)
        }
        var tight = Tolerances()
        tight.primalFeasibility = SimplexEngine.refinedTolerance
        tight.dualFeasibility = SimplexEngine.refinedTolerance
        let tightWith = try await values(tight, loop: true)
        let tightWithout = try await values(tight, loop: false)
        #expect(tightWith == tightWithout, "at the refined tolerance the loop changed the values")
        let defaultWith = try await values(Tolerances(), loop: true)
        let defaultWithout = try await values(Tolerances(), loop: false)
        #expect(defaultWith != defaultWithout, "at the default tolerances the loop moved nothing")
    }
}
