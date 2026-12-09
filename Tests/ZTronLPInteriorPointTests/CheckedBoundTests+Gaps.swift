import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPTestSupport

// Row STB-03.4 of SPECIFICATION-v0.2 (§4.4): the two test gaps that the review of the step found
// (`verification/implementation/handoff/review-stb03-4/report.md`, items 1 and 2), and the
// three sentences it corrected (items 3, 4 and 5), shown on runs of the strategy.
//
// Item 1: any multipliers give a valid bound by weak duality, so what can make a reported bound
// pass the optimum is the sign of the result, the problem it is computed on and the constant c0.
// The models below have a constant in both signs and large against the gap, maximizing models
// whose maximum is positive, models that presolve changes, and a model that presolve shows to be
// unbounded. Item 2: the places of `InteriorPoint.solve` that set the bound of a stopped run are
// reached, and the test that reaches one counts that it did. One branch is not reached from
// outside: the lines that would take a crossover's duals first, since a stopped simplex reports
// none; the count of runs that carry them is 0. The owner's decision (2026-12-08, "Keep the
// iterate's") is that the bound is the iterate's in every case, and
// `aStopInTheFinishingSimplexFallsBackToTheIteratesDuals` asserts that.
//
// Stops come from a deterministic seam where there is one: `SolveContext.progress` receives the
// events of the solve, the solve waits for it, and a cancellation raised there is seen at the
// next check of the run; `maxIterations` is exact. No count below depends on the clock. Every
// check of validity is the row's: a bound is `nil` or does not pass the optimum by more than
// 1e-7·(1 + abs(optimum)) (above a minimum, below a maximum).

private let inf = Double.infinity

/// Solves `lp` in a task of its own, so that a cancellation raised by `cancelAt` ends that solve
/// and not the test. The listener runs on a task of the solve, which waits for it.
private func solve(
    _ lp: CompiledLP, with strategy: InteriorPoint, cancelAt: (@Sendable (SolverEvent) -> Bool)? = nil
) async throws -> InteriorPointAnalysis {
    var context = SolveContext()
    if let cancelAt {
        context.progress = { event in
            if cancelAt(event) { withUnsafeCurrentTask { $0?.cancel() } }
        }
    }
    let prepared = context
    return try await Task { try await strategy.solve(lp, context: prepared) }.value
}

/// True when `bound` passes `optimum` by more than the row's slack: above a minimum, below a
/// maximum.
private func passes(_ bound: Double, _ optimum: Double, _ sense: ObjectiveSense) -> Bool {
    let slack = 1e-7 * (1 + abs(optimum))
    return sense == .maximize ? bound < optimum - slack : bound > optimum + slack
}

/// The distance from a valid `bound` to `optimum`, in the model's sense.
private func gap(_ bound: Double, _ optimum: Double, _ sense: ObjectiveSense) -> Double {
    sense == .maximize ? bound - optimum : optimum - bound
}

/// The entries of `a` as triplets.
private func triplets(_ a: SparseCSC) -> [(row: Int, col: Int, value: Double)] {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for j in 0..<Int(a.cols) {
        for p in a.range(ofColumn: j) { entries.append((Int(a.rowIndex[p]), j, a.values[p])) }
    }
    return entries
}

/// A model of item 1: an LP of oracle 1 (`InstanceGenerator.constructedOptimum`, whose optimum is
/// known by construction) in the sense asked for, with the model's own constant `constant` added
/// to its objective. `CompiledLP` keeps the minimization form, so the stored c0 is `constant` for
/// a model that minimizes and `−constant` for one that maximizes. The optimum is in the model's
/// sense.
private func constantModel(
    rows: Int, columns: Int, seed: UInt64, maximize: Bool, constant: Double
) -> (lp: CompiledLP, optimum: Double) {
    var options = ConstructedOptions()
    options.density = max(0.02, min(0.5, 6.0 / Double(rows)))
    options.maximize = maximize
    let base = InstanceGenerator.constructedOptimum(rows: rows, columns: columns, seed: seed, options: options)
    let lp = base.lp
    let flip: Double = maximize ? -1 : 1
    let model = CompiledLP(
        a: lp.a, c: lp.c, c0: flip * constant, sense: lp.sense, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru)
    return (model, base.objective + constant)
}

/// A model of item 1 that presolve changes. To an LP of oracle 1 are appended: two fixed
/// columns, each in rows whose bounds are moved by its activity, so the known point still holds;
/// a column in no row with a positive cost and a lower bound of 2, which presolve sets there; and
/// a row `2·x_j ≤ 2·(x*_j + 2)` on a column with no upper bound, which holds strictly at the
/// known point and which presolve turns into an upper bound of that column. The share of the
/// objective of the three removed columns, in the minimization form, is `share`: presolve moves
/// it into the constant of the problem it hands on. The known point, extended, and the known
/// duals with 0 for the new row, are still an optimal pair. With `unbounded`, one more column in
/// no row, with a cost that improves forever: the model is then unbounded, and presolve says so.
private func presolvedModel(
    rows: Int, columns: Int, seed: UInt64, maximize: Bool, share: Double, unbounded: Bool = false
) -> (lp: CompiledLP, optimum: Double) {
    var options = ConstructedOptions()
    options.density = max(0.02, min(0.5, 6.0 / Double(rows)))
    options.maximize = maximize
    let base = InstanceGenerator.constructedOptimum(rows: rows, columns: columns, seed: seed, options: options)
    let lp = base.lp
    let m = lp.m
    let n = lp.n
    var entries = triplets(lp.a)
    var c = lp.c
    var xl = lp.xl
    var xu = lp.xu
    var rl = lp.rl
    var ru = lp.ru
    var rng = SeededGenerator(seed: seed ^ 0x5eed)
    // The fixed columns: (value, share of the objective, rows).
    let fixed: [(value: Double, share: Double, rows: Int)] = [(2.5, share, 2), (-1.5, -share / 4, 1)]
    for (k, column) in fixed.enumerated() {
        let j = n + k
        var used: Set<Int> = []
        while used.count < min(column.rows, m) { used.insert(rng.integer(in: 0...(m - 1))) }
        for i in used.sorted() {
            let a = (rng.chance(0.5) ? 1.0 : -1.0) * rng.uniform(in: 0.5...4)
            entries.append((i, j, a))
            rl[i] += a * column.value
            ru[i] += a * column.value
        }
        c.append(column.share / column.value)
        xl.append(column.value)
        xu.append(column.value)
    }
    // The column in no row, at its lower bound of 2 with a positive cost.
    c.append(share / 4 / 2)
    xl.append(2)
    xu.append(inf)
    if unbounded {
        // A cost that improves forever: no bound is valid for the model.
        c.append(-1)
        xl.append(0)
        xu.append(inf)
    }
    // The singleton row, on the first column with no upper bound.
    var rowCount = m
    if let j = (0..<n).first(where: { lp.xu[$0] == inf && lp.xl[$0] > -inf }) {
        entries.append((m, j, 2))
        rl.append(-inf)
        ru.append(2 * (base.primal[j] + 2))
        rowCount += 1
    }
    let flip: Double = maximize ? -1 : 1
    let model = CompiledLP(
        a: SparseCSC.fromTriplets(rows: rowCount, cols: c.count, entries), c: c, c0: 0, sense: lp.sense,
        xl: xl, xu: xu, rl: rl, ru: ru)
    // The share is in the minimization form; the optimum is in the model's sense.
    return (model, base.objective + flip * share)
}

/// min Σx + 5, or max 5 − Σx, with x_0 + x_i ≥ 1 for i = 1…20 and every column in [0, 10]:
/// column 0 is in every row, so the worker warns that the normal equations will be dense
/// before it computes its starting point. Every column has both bounds, so every y gives a
/// bound, and that of y = 0 is the constant, 5. Presolve leaves the model as it is. The
/// minimum is 6 and the maximum 4 (x_0 = 1, the rest 0).
private func denseBoxedModel(maximize: Bool) -> (lp: CompiledLP, optimum: Double) {
    let m = 20
    var entries: [(row: Int, col: Int, value: Double)] = []
    for i in 0..<m {
        entries.append((i, 0, 1))
        entries.append((i, i + 1, 1))
    }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: m + 1, entries), c: [Double](repeating: 1, count: m + 1),
        c0: maximize ? -5 : 5, sense: maximize ? .maximize : .minimize,
        xl: [Double](repeating: 0, count: m + 1), xu: [Double](repeating: 10, count: m + 1),
        rl: [Double](repeating: 1, count: m), ru: [Double](repeating: inf, count: m))
    return (lp, maximize ? 4 : 6)
}

/// The checked bound of y = 0 on `lp`, as the model reports it.
private func boundOfZero(_ lp: CompiledLP) -> Double? {
    lp.dualBound(y: [Double](repeating: 0, count: lp.m)).map { lp.reportedObjective($0.bound) }
}

/// The stall model of `StoppedCrossoverTests` written as a maximization, "maximize 100 − cᵀx": the
/// numbers the engines see are the same, the reported values are 100 minus the minimum's.
private func maximizingTwin(_ lp: CompiledLP) -> CompiledLP {
    CompiledLP(a: lp.a, c: lp.c, c0: -100, sense: .maximize, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru)
}

extension CheckedBoundTests {
    /// Review item 1, the sign of the result and the constant (mutants M2, M3, M4 and M6 of
    /// `stb03.4-review-mutants.py`). Sixteen LPs of oracle 1, half of them maximizing, each with
    /// a constant of ±1000·(10 + abs(optimum without it)): far larger than the gap at a stop, so
    /// a constant counted twice or not at all moves a bound past the optimum, and every maximum
    /// with a positive constant is positive, so a bound reported in the minimization form
    /// (−bound) lies below it. At 1, 3 and 6 iterations a bound is `nil` or does not pass the
    /// optimum. The counts say how many stopped runs of each kind report a bound closer to the
    /// optimum than the constant is large.
    @Test func theConstantAndTheSenseAreCountedOnceAtAStop() async throws {
        var withABound: [String: Int] = [:]
        var stopped = 0
        var free = 0
        for k in 0..<16 {
            let maximize = k % 2 == 1
            let sign: Double = (k / 2) % 2 == 0 ? 1 : -1
            let rows = 10 + 3 * k
            let seed = 34_041 + UInt64(k)
            let plain = constantModel(rows: rows, columns: rows + 12, seed: seed, maximize: maximize, constant: 0)
            let constant = sign * 1000 * (10 + abs(plain.optimum))
            let (lp, optimum) = constantModel(
                rows: rows, columns: rows + 12, seed: seed, maximize: maximize, constant: constant)
            let label = "model \(k) (\(lp.sense), constant \(constant))"
            // The known optimum, checked against a run of the strategy that ends optimal.
            let solved = try await InteriorPoint().solve(lp)
            if solved.status == .optimal, let objective = solved.objectiveValue,
               abs(objective - optimum) <= 1e-7 * (1 + abs(optimum)) {
                free += 1
            } else {
                Issue.record("\(label): a free run gives \(solved.status), \(String(describing: solved.objectiveValue)); the optimum is \(optimum)")
            }
            for limit in [1, 3, 6] {
                let analysis = try await InteriorPoint(maxIterations: limit).solve(lp)
                guard analysis.status == .noSolution(stoppedBy: .iterationLimit) else { continue }
                stopped += 1
                guard let bound = analysis.bound else { continue }
                #expect(!passes(bound, optimum, lp.sense), "\(label), limit \(limit): bound \(bound), optimum \(optimum)")
                let kind = "\(maximize ? "max" : "min")\(sign > 0 ? "+" : "-")"
                if gap(bound, optimum, lp.sense) < abs(constant) {
                    withABound[kind, default: 0] += 1
                    if maximize, sign > 0, optimum > 0 { withABound["max>0", default: 0] += 1 }
                }
            }
        }
        let kinds = ["min+", "min-", "max+", "max-", "max>0"]
        print("theConstantAndTheSenseAreCountedOnceAtAStop: \(free) of 16 optima confirmed by a free run; \(stopped) of 48 runs stop at their limit; with a bound closer than the constant: " + kinds.map { "\($0) \(withABound[$0, default: 0])" }.joined(separator: ", "))
        for kind in kinds {
            #expect(withABound[kind, default: 0] > 0, "no stopped run of kind \(kind) reports a bound")
        }
    }

    /// Review item 1, the problem the bound is computed on and the constant presolve makes
    /// (mutant M7). Twelve models of `presolvedModel`, half of them maximizing: presolve removes
    /// two fixed columns, a column in no row and a singleton row, and moves a share of
    /// 1000·(10 + abs(optimum)) of the objective into the constant of the problem it hands on.
    /// The bound of a stop is the checked bound on the problem as given, so that share is
    /// counted once, in the columns that hold it. Presolve on (where it changes the model,
    /// counted) and off (review item 2, path d). At 1, 3 and 6 iterations a bound is `nil` or
    /// does not pass the optimum. (Mutant M1, the bound on the presolved problem, is not seen
    /// here: on a bounded model that problem has the same optimum, and the expansion of the
    /// multipliers gives the original the same bound up to rounding;
    /// `anUnboundedModelGetsNoBoundAtAStop` is where the two differ.)
    @Test func whatPresolveRemovesIsCountedOnceAtAStop() async throws {
        var changed = 0
        var free = 0
        var stopped = [true: 0, false: 0]
        var withABound = [true: 0, false: 0]
        var maximizingWithABound = 0
        for k in 0..<12 {
            let maximize = k % 2 == 1
            let rows = 12 + 3 * k
            let seed = 34_042 + 7 * UInt64(k)
            let plain = constantModel(rows: rows, columns: rows + 10, seed: seed, maximize: maximize, constant: 0)
            let share = 1000 * (10 + abs(plain.optimum))
            let (lp, optimum) = presolvedModel(
                rows: rows, columns: rows + 10, seed: seed, maximize: maximize, share: share)
            let label = "model \(k) (\(lp.sense), share \(share))"
            let pre = Presolve.run(lp)
            if pre.removedRows > 0 && pre.removedColumns >= 3 && pre.reduced.c0 != lp.c0 { changed += 1 }
            let solved = try await InteriorPoint().solve(lp)
            if solved.status == .optimal, let objective = solved.objectiveValue,
               abs(objective - optimum) <= 1e-7 * (1 + abs(optimum)) {
                free += 1
            } else {
                Issue.record("\(label): a free run gives \(solved.status), \(String(describing: solved.objectiveValue)); the optimum is \(optimum)")
            }
            for presolve in [true, false] {
                for limit in [1, 3, 6] {
                    let analysis = try await InteriorPoint(maxIterations: limit, presolve: presolve).solve(lp)
                    guard analysis.status == .noSolution(stoppedBy: .iterationLimit) else { continue }
                    stopped[presolve, default: 0] += 1
                    guard let bound = analysis.bound else { continue }
                    #expect(
                        !passes(bound, optimum, lp.sense),
                        "\(label), presolve \(presolve), limit \(limit): bound \(bound), optimum \(optimum)")
                    if gap(bound, optimum, lp.sense) < share {
                        withABound[presolve, default: 0] += 1
                        if maximize && presolve { maximizingWithABound += 1 }
                    }
                }
            }
        }
        print("whatPresolveRemovesIsCountedOnceAtAStop: presolve changes \(changed) of 12 models, \(free) optima confirmed by a free run; presolve on: \(stopped[true]!) of 36 runs stop, \(withABound[true]!) with a bound closer than the share (\(maximizingWithABound) of them maximizing); presolve off: \(stopped[false]!) stop, \(withABound[false]!) with such a bound")
        #expect(changed == 12, "presolve changed \(changed) of 12 models")
        #expect(withABound[true]! > 0 && maximizingWithABound > 0 && withABound[false]! > 0)
    }

    /// Review item 1, the problem the bound is computed on (mutant M1). Where presolve finds a
    /// column in no row whose cost improves forever, it removes that column and the problem it
    /// hands on is bounded; the model is not. No finite number is a valid bound on an unbounded
    /// model (it would pass the minimum, −∞, or the maximum, +∞), so every stop answers without
    /// a bound: the checked bound on the problem as given meets the column's cost against its
    /// missing bound. The count of the bounded twins (the same models without that column) says
    /// that the iterate at those stops does give a bound on the problem presolve hands on.
    @Test func anUnboundedModelGetsNoBoundAtAStop() async throws {
        var stopped = 0
        var twinsWithABound = 0
        for k in 0..<8 {
            let maximize = k % 2 == 1
            let rows = 12 + 4 * k
            let seed = 34_043 + 11 * UInt64(k)
            let (lp, _) = presolvedModel(
                rows: rows, columns: rows + 10, seed: seed, maximize: maximize, share: 10, unbounded: true)
            let (twin, _) = presolvedModel(rows: rows, columns: rows + 10, seed: seed, maximize: maximize, share: 10)
            #expect(Presolve.run(lp).unboundedColumn == lp.n - 1, "model \(k)")
            for limit in [1, 3, 6, 10] {
                let analysis = try await InteriorPoint(maxIterations: limit).solve(lp)
                guard analysis.status == .noSolution(stoppedBy: .iterationLimit) else { continue }
                stopped += 1
                #expect(analysis.bound == nil, "model \(k) (\(lp.sense)), limit \(limit): bound \(String(describing: analysis.bound)) on an unbounded model")
                let other = try await InteriorPoint(maxIterations: limit).solve(twin)
                if other.status == .noSolution(stoppedBy: .iterationLimit), other.bound != nil { twinsWithABound += 1 }
            }
        }
        print("anUnboundedModelGetsNoBoundAtAStop: \(stopped) of 32 runs stop at their limit; their bounded twins report a bound at \(twinsWithABound) of them")
        #expect(stopped > 0 && twinsWithABound > 0)
    }

    /// Review item 2, paths a, d and e: a stop during the iterations of runs that do not stall,
    /// raised by a cancellation at the event of iteration k (1, 3, 6), which the run sees at its
    /// next check, before the factorization of that iteration: `.noSolution(stoppedBy:
    /// .cancelled)` with k iterations and no crossover, from the `.stopped` case of `solve`. On
    /// the models of item 1 (constants in both signs, both senses), with the default strategy,
    /// with `presolve: false` and with `crossover: .none`; for the last two also at an
    /// iteration limit of 3 and 6. A bound is `nil` or does not pass the optimum.
    @Test func aStopDuringTheIterationsGivesAValidBound() async throws {
        let strategies: [(name: String, strategy: InteriorPoint)] = [
            ("default", InteriorPoint()), ("presolve off", InteriorPoint(presolve: false)),
            ("crossover none", InteriorPoint(crossover: .none)),
        ]
        var cancelled: [String: Int] = [:]
        var cancelledWithABound: [String: Int] = [:]
        var limited: [String: Int] = [:]
        var limitedWithABound: [String: Int] = [:]
        for k in 0..<8 {
            let maximize = k % 2 == 1
            let sign: Double = (k / 2) % 2 == 0 ? 1 : -1
            let rows = 14 + 4 * k
            let seed = 34_044 + 13 * UInt64(k)
            let plain = constantModel(rows: rows, columns: rows + 15, seed: seed, maximize: maximize, constant: 0)
            let (lp, optimum) = constantModel(
                rows: rows, columns: rows + 15, seed: seed, maximize: maximize,
                constant: sign * 1000 * (10 + abs(plain.optimum)))
            for (name, strategy) in strategies {
                for iteration in [1, 3, 6] {
                    let analysis = try await solve(lp, with: strategy) { event in
                        if case .ipmIteration(let index, _, _, _) = event { return index == iteration }
                        return false
                    }
                    guard analysis.status == .noSolution(stoppedBy: .cancelled) else { continue }
                    #expect(analysis.iterations == iteration && analysis.crossover == nil, "model \(k), \(name)")
                    cancelled[name, default: 0] += 1
                    guard let bound = analysis.bound else { continue }
                    cancelledWithABound[name, default: 0] += 1
                    #expect(!passes(bound, optimum, lp.sense), "model \(k), \(name), cancelled at \(iteration): bound \(bound), optimum \(optimum)")
                }
                guard name != "default" else { continue }
                for limit in [3, 6] {
                    let configured = name == "presolve off"
                        ? InteriorPoint(maxIterations: limit, presolve: false)
                        : InteriorPoint(crossover: .none, maxIterations: limit)
                    let analysis = try await configured.solve(lp)
                    guard analysis.status == .noSolution(stoppedBy: .iterationLimit) else { continue }
                    limited[name, default: 0] += 1
                    guard let bound = analysis.bound else { continue }
                    limitedWithABound[name, default: 0] += 1
                    #expect(!passes(bound, optimum, lp.sense), "model \(k), \(name), limit \(limit): bound \(bound), optimum \(optimum)")
                }
            }
        }
        let names = strategies.map(\.name)
        print("aStopDuringTheIterationsGivesAValidBound: cancelled (of 24 each) " + names.map { "\($0) \(cancelled[$0, default: 0]) (\(cancelledWithABound[$0, default: 0]) with a bound)" }.joined(separator: ", ") + "; at a limit (of 16 each) " + names.dropFirst().map { "\($0) \(limited[$0, default: 0]) (\(limitedWithABound[$0, default: 0]) with a bound)" }.joined(separator: ", "))
        for name in names {
            #expect(cancelledWithABound[name, default: 0] > 0, "\(name): no cancelled run with a bound")
        }
        for name in names.dropFirst() {
            #expect(limitedWithABound[name, default: 0] > 0, "\(name): no run stopped at its limit with a bound")
        }
    }

    /// Review item 2, path c, and the demonstration of the sentence that review item 4
    /// corrected: a run stopped before its first iterate holds y = 0 only until its starting
    /// point is computed. On `denseBoxedModel` (both senses, presolve on and off):
    /// - a cancellation at the worker's warning about the dense column, which comes before the
    ///   starting point, ends the run at the first check of the starting point: 0 iterations,
    ///   a final μ of 0, residuals of infinity (no iterate was measured), and the bound of
    ///   y = 0, the bound of the columns' own bounds and the constant (5);
    /// - a cancellation at the event of iteration 0, and `maxIterations: 0`, end the run after
    ///   its starting point, with 0 iterations as well: μ and the residuals are the starting
    ///   point's, and the bound, which does not pass the optimum, is not the bound of y = 0.
    ///   (The cancellation is seen at the check before that iteration's factorization; the
    ///   loop's own first check, which the review names, comes just before the event, and no
    ///   event falls between it and the starting point. Both hold the starting point's y.)
    @Test func aStopBeforeTheFirstIterateHoldsZeroOrTheStartingPoint() async throws {
        var heldZero = 0
        var heldTheStart = 0
        for maximize in [false, true] {
            let (lp, optimum) = denseBoxedModel(maximize: maximize)
            let zero = try #require(boundOfZero(lp))
            #expect(zero == 5)
            for presolve in [true, false] {
                let strategy = InteriorPoint(presolve: presolve)
                let label = "\(lp.sense), presolve \(presolve)"
                let early = try await solve(lp, with: strategy) { event in
                    if case .warning(let text) = event { return text.contains("30%") }
                    return false
                }
                #expect(early.status == .noSolution(stoppedBy: .cancelled), "\(label): \(early.status)")
                #expect(early.iterations == 0 && early.finalMu == 0 && early.primalResidual == inf, "\(label)")
                #expect(early.crossover == nil)
                if early.bound == zero { heldZero += 1 }
                #expect(early.bound == zero, "\(label): bound \(String(describing: early.bound)), of y = 0 \(zero)")

                let atZero = try await solve(lp, with: strategy) { event in
                    if case .ipmIteration(let index, _, _, _) = event { return index == 0 }
                    return false
                }
                let limited = try await InteriorPoint(maxIterations: 0, presolve: presolve).solve(lp)
                for (stop, analysis) in [("cancelled at iteration 0", atZero), ("maxIterations 0", limited)] {
                    #expect(analysis.status.stopReason != nil && !analysis.status.hasSolution, "\(label), \(stop): \(analysis.status)")
                    #expect(analysis.iterations == 0, "\(label), \(stop): \(analysis.iterations) iterations")
                    #expect(analysis.finalMu > 0 && analysis.primalResidual.isFinite, "\(label), \(stop)")
                    let bound = try #require(analysis.bound, "\(label), \(stop)")
                    #expect(!passes(bound, optimum, lp.sense), "\(label), \(stop): bound \(bound), optimum \(optimum)")
                    #expect(bound != zero, "\(label), \(stop): the bound of y = 0")
                    if bound != zero { heldTheStart += 1 }
                }
            }
        }
        print("aStopBeforeTheFirstIterateHoldsZeroOrTheStartingPoint: \(heldZero) of 4 runs stopped before the starting point report the bound of y = 0; \(heldTheStart) of 8 runs stopped after it, with 0 iterations, report another valid bound")
        #expect(heldZero == 4 && heldTheStart == 8)
    }

    /// Review item 2, path h, and the demonstration of the sentence that review item 3
    /// corrected: a run stopped in presolve or scaling holds no multipliers and answers
    /// `.noSolution` without a bound. On `denseBoxedModel`, where y = 0 gives a bound (5): a
    /// cancellation at `.started` (presolve on: the stop is in presolve; off: in scaling), at
    /// `.presolved` (in scaling), and a time limit of 0 (presolve on and off). Each answers with
    /// no bound, 0 iterations and no crossover; a run stopped a moment later, by the worker's
    /// warning about the dense column, has the bound of y = 0.
    @Test func aStopInPresolveOrScalingHasNoBound() async throws {
        var setUpStops = 0
        for maximize in [false, true] {
            let (lp, _) = denseBoxedModel(maximize: maximize)
            var runs: [(String, InteriorPointAnalysis)] = []
            for presolve in [true, false] {
                let strategy = InteriorPoint(presolve: presolve)
                runs.append((
                    "presolve \(presolve), cancelled at .started",
                    try await solve(lp, with: strategy) { event in
                        if case .started = event { return true }
                        return false
                    }))
                var expired = SolveContext()
                expired.timeLimit = 0
                runs.append(("presolve \(presolve), time limit 0", try await strategy.solve(lp, context: expired)))
            }
            runs.append((
                "cancelled at .presolved",
                try await solve(lp, with: InteriorPoint()) { event in
                    if case .presolved = event { return true }
                    return false
                }))
            for (label, analysis) in runs {
                #expect(analysis.status.stopReason != nil && !analysis.status.hasSolution, "\(lp.sense), \(label): \(analysis.status)")
                #expect(analysis.bound == nil, "\(lp.sense), \(label): bound \(String(describing: analysis.bound))")
                #expect(analysis.iterations == 0 && analysis.crossover == nil && analysis.primalResidual == inf, "\(lp.sense), \(label)")
                if analysis.bound == nil && analysis.status.stopReason != nil { setUpStops += 1 }
            }
            let later = try await solve(lp, with: InteriorPoint()) { event in
                if case .warning(let text) = event { return text.contains("30%") }
                return false
            }
            #expect(later.bound != nil && later.bound == boundOfZero(lp), "\(lp.sense): \(String(describing: later.bound))")
        }
        print("aStopInPresolveOrScalingHasNoBound: \(setUpStops) of 10 runs stopped in presolve or scaling answer without a bound")
        #expect(setUpStops == 10)
    }

    /// Review item 2, path b: a run whose iterations converged, whose crossover is stopped and
    /// whose interior point violates the problem as given; the second place in `solve` that
    /// takes the bound of a stopped crossover. On LPs of oracle 1 scaled by 1e9 (rows and
    /// bounds), "converged" is the worker's relative test, and the iterate can miss a row of the
    /// model by more than the tolerance. A cancellation at the event of the iteration that
    /// converges (the count of a free run) stops the simplex that follows at its first check,
    /// within 64 of its iterations; only models whose free crossover needs 100 or more are
    /// taken. Those answer `.noSolution(stoppedBy: .cancelled)` with the stopped simplex beside
    /// them and a bound that does not pass the optimum, or, where the interior point holds, the
    /// interior solution with its objective as its bound.
    @Test func aConvergedRunWhoseCrossoverIsStoppedGivesAValidBound() async throws {
        let suite = InstanceGenerator.constructedSuite(count: 12, seed: 77)
        var taken = 0
        var violating = 0
        var violatingWithABound = 0
        var interiorReturned = 0
        for (k, instance) in suite.enumerated() {
            let s = 1e9
            let base = instance.lp
            let lp = CompiledLP(
                a: base.a, c: base.c, c0: 0, sense: base.sense, xl: base.xl.map { $0 * s }, xu: base.xu.map { $0 * s },
                rl: base.rl.map { $0 * s }, ru: base.ru.map { $0 * s })
            let optimum = instance.objective * s
            let free = try await solve(lp, with: InteriorPoint())
            guard free.status == .optimal, let crossover = free.crossover, crossover.iterations >= 100,
                  !free.warnings.contains(where: { $0.contains("stalled") || $0.contains("did not converge") })
            else { continue }
            taken += 1
            let converged = free.iterations
            let analysis = try await solve(lp, with: InteriorPoint()) { event in
                if case .ipmIteration(let index, _, _, _) = event { return index == converged }
                return false
            }
            let label = "model \(k)"
            #expect(analysis.iterations == converged, "\(label)")
            let simplex = try #require(analysis.crossover, "\(label): \(analysis.status)")
            #expect(simplex.status.stopReason == .cancelled && !simplex.status.isOptimal, "\(label): \(simplex.status)")
            switch analysis.status {
            case .noSolution(stoppedBy: .cancelled):
                #expect(analysis.warnings.contains { $0.contains("violates the problem as given") }, "\(label)")
                violating += 1
                if let bound = analysis.bound {
                    violatingWithABound += 1
                    #expect(!passes(bound, optimum, lp.sense), "\(label): bound \(bound), optimum \(optimum)")
                }
            case .optimal:
                interiorReturned += 1
                #expect(analysis.bound == analysis.objectiveValue, "\(label)")
            default:
                Issue.record("\(label): \(analysis.status)")
            }
        }
        print("aConvergedRunWhoseCrossoverIsStoppedGivesAValidBound: \(taken) of 12 models taken; \(violating) answer .noSolution beside the stopped crossover, \(violatingWithABound) of them with a bound; \(interiorReturned) return the interior solution")
        #expect(violatingWithABound > 0)
    }

    /// Review item 2, paths f and g, the demonstration of the sentence that review item 5
    /// corrected, and the attempt on mutant M5. The stall model of `StoppedCrossoverTests`
    /// ((8, 30) and (8, 60)) and a maximizing twin of the first; the iterations stall and a
    /// simplex finishes from the last iterate. Stops: a cancellation at the warning that the
    /// iterations stalled (the simplex stops within its first 64 iterations, in its phase 1:
    /// `.noSolution(stoppedBy:)` straight from it, path f), at its event of iteration 0 (phase
    /// 1), and at its first event in phase 2 (on (8, 60) at least 64 iterations before it ends:
    /// `.feasible(stoppedBy:)`, which the strategy answers as `.noSolution`).
    ///
    /// The answer's bound is the checked bound of the interior iterate's duals on the problem
    /// as given, in every case (row STB-03.4 as the owner decided it on 2026-12-08: "Keep the
    /// iterate's"; path g): it equals the bound of a run of the same model stopped at
    /// `maxIterations` equal to the iterations of the stall, which holds the same iterate. A
    /// stopped simplex reports no duals (its record has `dual` only when it is optimal), and
    /// the count says that none of these did; were one to carry them, the bound would still
    /// have to be the iterate's. The simplex's own bound, in `crossover`, is another number:
    /// the answer's need not be it.
    @Test func aStopInTheFinishingSimplexFallsBackToTheIteratesDuals() async throws {
        let models: [(name: String, lp: CompiledLP)] = [
            ("(8, 30)", stallPlusAssignment(hilbert: 8, assignment: 30)),
            ("(8, 30) maximized", maximizingTwin(stallPlusAssignment(hilbert: 8, assignment: 30))),
            ("(8, 60)", stallPlusAssignment(hilbert: 8, assignment: 60)),
        ]
        let stops: [(name: String, at: @Sendable (SolverEvent) -> Bool)] = [
            ("the stall warning", { event in
                if case .warning(let text) = event { return text.contains("stalled") }
                return false
            }),
            ("simplex iteration 0", { event in
                if case .simplexIteration(let index, _, _, _) = event { return index == 0 }
                return false
            }),
            ("the first event of phase 2", { event in
                if case .simplexIteration(_, _, _, let phase) = event { return phase == 2 }
                return false
            }),
        ]
        var stoppedInTheSimplex = 0
        var straightFromTheSimplex = 0
        var stoppedFeasible = 0
        var ofTheIterate = 0
        var withCrossoverDuals = 0
        var notTheSimplexBound = 0
        var maximizingWithABound = 0
        for (name, lp) in models {
            let free = try await solve(lp, with: InteriorPoint())
            try #require(free.status == .optimal && free.crossover != nil, "\(name): free run \(free.status)")
            #expect(free.warnings.contains { $0.contains("stalled") }, "\(name): the iterations did not stall")
            let optimum = try #require(free.objectiveValue, "\(name)")
            let atTheStall = try await InteriorPoint(maxIterations: free.iterations).solve(lp)
            #expect(atTheStall.status == .noSolution(stoppedBy: .iterationLimit), "\(name): \(atTheStall.status)")
            for (stop, at) in stops {
                let analysis = try await solve(lp, with: InteriorPoint(), cancelAt: at)
                let label = "\(name), cancelled at \(stop)"
                guard case .noSolution = analysis.status, let simplex = analysis.crossover else { continue }
                stoppedInTheSimplex += 1
                #expect(analysis.iterations == free.iterations, "\(label)")
                if case .noSolution(stoppedBy: .cancelled) = simplex.status { straightFromTheSimplex += 1 }
                if case .feasible(stoppedBy: .cancelled) = simplex.status { stoppedFeasible += 1 }
                if simplex.dual != nil { withCrossoverDuals += 1 }
                if analysis.bound == atTheStall.bound { ofTheIterate += 1 }
                #expect(analysis.bound == atTheStall.bound, "\(label): bound \(String(describing: analysis.bound)), of the iterate \(String(describing: atTheStall.bound))")
                guard let bound = analysis.bound else { continue }
                #expect(!passes(bound, optimum, lp.sense), "\(label): bound \(bound), optimum \(optimum)")
                if bound != simplex.bound { notTheSimplexBound += 1 }
                if lp.sense == .maximize && optimum > 0 { maximizingWithABound += 1 }
            }
        }
        print("aStopInTheFinishingSimplexFallsBackToTheIteratesDuals: \(stoppedInTheSimplex) of 9 runs stop in the finishing simplex (\(straightFromTheSimplex) answered .noSolution by it, \(stoppedFeasible) stopped at a feasible vertex); \(withCrossoverDuals) carry the crossover's duals, \(ofTheIterate) report the bound of the iterate; \(notTheSimplexBound) report a bound other than the simplex's own; \(maximizingWithABound) maximizing with a bound")
        #expect(straightFromTheSimplex > 0 && stoppedFeasible > 0 && ofTheIterate == stoppedInTheSimplex)
        #expect(notTheSimplexBound > 0 && maximizingWithABound > 0)
    }
}
