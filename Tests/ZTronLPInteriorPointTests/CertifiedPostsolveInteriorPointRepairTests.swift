import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

// Repair of step 6 of group DEF-01: what the interior point answers beside the second solve of a
// postsolved answer that does not hold (specification v0.2 §4.2, §13.1), a test for each mutant that
// the step's own tests let pass, and the twins of the tests that hold the behaviour of before.

private let inf = Double.infinity

/// `c` in the model's own sense.
private func denseLP(
    c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double]? = nil, xu: [Double]? = nil,
    sense: ObjectiveSense = .minimize
) -> CompiledLP {
    let n = c.count
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
    }
    let flip: Double = sense == .maximize ? -1 : 1
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: c.map { flip * $0 }, sense: sense,
        xl: xl ?? [Double](repeating: 0, count: n), xu: xu ?? [Double](repeating: .infinity, count: n),
        rl: rl, ru: ru)
}

/// An optimal answer without a basis: the point `x` and the duals `y`, in the minimization form.
private func point(_ x: [Double], duals y: [Double], on lp: CompiledLP) -> InteriorPointAnalysis {
    let flip: Double = lp.sense == .maximize ? -1 : 1
    let objective = lp.objective(at: x)
    return InteriorPointAnalysis(
        base: SolveRecord(
            status: .optimal, objectiveValue: objective, bound: objective, primal: x, dual: y.map { flip * $0 },
            reducedCosts: lp.reducedCosts(forDuals: y).map { flip * $0 }),
        iterations: 7, finalMu: 0, primalResidual: 0, dualResidual: 0, crossover: nil)
}

/// The certified postsolve on `answer`, after a presolve with `options`; `late`: the solve's five
/// seconds are over.
private func certified(
    _ answer: InteriorPointAnalysis, on lp: CompiledLP, tolerances: Tolerances = .default,
    options: Presolve.Options = Presolve.Options(), late: Bool = false
) async throws -> InteriorPointAnalysis {
    var context = SolveContext()
    context.timeLimit = late ? 5 : nil
    let pre = Presolve.run(lp, tolerances: tolerances, mode: .full, options: options)
    #expect(!pre.isIdentityMapping, "the presolve records no step")
    return try await InteriorPoint(tolerances: tolerances).certifiedAfterPostsolve(
        answer, presolve: pre, on: lp, context: context, sink: EventSink(nil),
        started: late ? Deadline.now - 6_000_000_000 : Deadline.now)
}

@Suite struct CertifiedPostsolveInteriorPointRepairTests {
    /// Models that presolve solves alone, their columns and rows with two bounds each.
    static func boxes(_ count: Int) -> [(lp: CompiledLP, optimum: Double)] {
        var models: [(lp: CompiledLP, optimum: Double)] = []
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next(_ bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
        for k in 0..<count {
            let n = 1 + next(4)
            let sense: ObjectiveSense = k % 2 == 0 ? .minimize : .maximize
            var c: [Double] = []
            var rows: [[Double]] = []
            var rl: [Double] = []
            var ru: [Double] = []
            var optimum = 0.0
            for j in 0..<n {
                let cost = Double(next(9) - 4)
                let a = Double(1 + next(4)) * (next(2) == 0 ? 1 : -1)
                let low = Double(next(5))
                let high = low + Double(1 + next(5))
                c.append(cost)
                var row = [Double](repeating: 0, count: n)
                row[j] = a
                rows.append(row)
                rl.append(Swift.min(a * low, a * high))
                ru.append(Swift.max(a * low, a * high))
                let ends = [cost * low, cost * high]
                optimum += (sense == .minimize ? ends.min() : ends.max()) ?? 0
            }
            let lp = denseLP(c: c, rows: rows, rl: rl, ru: ru, xu: [Double](repeating: 20, count: n), sense: sense)
            models.append((lp, optimum))
        }
        return models
    }

    /// Healthy (finding G): measured by its basis, the answer of a model that presolve solved alone
    /// holds and is not solved again.
    @Test func aModelThatPresolveSolvesAloneIsNotSolvedAgain() async throws {
        var solvedAlone = 0
        for (k, model) in Self.boxes(200).enumerated() {
            guard case .solved = Presolve.run(model.lp, tolerances: .default, mode: .full).outcome else { continue }
            solvedAlone += 1
            for crossover in [InteriorPoint.Crossover.lite, .none] {
                let answer = try await InteriorPoint(crossover: crossover).solve(model.lp)
                #expect(
                    answer.status == .optimal && answer.postsolveChecks == 1 && answer.postsolveRepairs == 0 && answer.crossover == nil,
                    "\(k), \(crossover): \(answer.status), \(String(describing: answer.postsolveViolation))")
                #expect(answer.objectiveValue == model.optimum, "\(k): \(String(describing: answer.objectiveValue)), \(model.optimum)")
            }
        }
        #expect(solvedAlone >= 150, "\(solvedAlone)")
        print("DEF-01 repair: \(solvedAlone) of 200 models solved by presolve alone, 0 second solves expected")
    }

    /// The defect (finding G): every dual that such a model has is turned in turn, and every turn
    /// that leaves wrong duals is found.
    @Test func everyTurnedDualOfAModelThatPresolveSolvesAloneIsFound() async throws {
        var found = 0
        for (k, model) in Self.boxes(40).enumerated() {
            let pre = Presolve.run(model.lp, tolerances: .default, mode: .full)
            guard case .solved = pre.outcome else { continue }
            let right = pre.expandDual([])
            for step in 0..<pre.stepCount {
                var turned = pre
                turned.postsolveFault = .flipDual(step: step)
                guard turned.expandDual([]) != right else { continue }
                for crossover in [InteriorPoint.Crossover.lite, .none] {
                    var strategy = InteriorPoint(crossover: crossover)
                    strategy.presolveOptions.postsolveFault = .flipDual(step: step)
                    let answer = try await strategy.solve(model.lp)
                    #expect(answer.status == .optimal && answer.postsolveRepairs == 1, "\(k), step \(step), \(crossover)")
                    #expect(InteriorPoint.postsolveViolation(of: answer, on: model.lp, tolerances: .default) == nil, "\(k), step \(step)")
                    #expect(answer.objectiveValue == model.optimum, "\(k): \(String(describing: answer.objectiveValue)), \(model.optimum)")
                    found += 1
                }
            }
        }
        #expect(found >= 60, "\(found)")
    }

    /// The defect (finding F), both claims: a second solve that proves its claim is the answer, and
    /// carries the certificate, whether the first answer was near or not.
    @Test func aSecondSolveThatProvesItsClaimIsTheAnswer() async throws {
        let infeasible = denseLP(c: [0], rows: [[1e3], [1]], rl: [-inf, 5e-8], ru: [0, inf], xl: [-inf], xu: [1])
        let answer = try await InteriorPoint().solve(infeasible)
        // The point is the one the second run ended on, as in every record of "infeasible".
        #expect(answer.status == .infeasible && answer.objectiveValue == nil && answer.primal == answer.crossover?.primal, "\(answer.status)")
        #expect(answer.crossover?.dualRay.map { infeasible.farkasCheck($0).certifies } == true)
        #expect(answer.postsolveRepairs == 1 && answer.defenses.map(\.kind) == [.postsolveRepaired], "\(answer.defenses)")
        #expect(answer.defenses.first?.detail.contains("the second solve's answer was taken") == true, "\(answer.defenses)")
        // x and y rise together for ever, at a cost of -c each unit; the row z >= 1 is presolve's.
        for cost in [1, 5e-7] {
            let falling = denseLP(c: [-cost, 0, 1], rows: [[1, -1, 0], [0, 0, 1]], rl: [-inf, 1], ru: [0, inf])
            let claimed = try await certified(point([0, 0, 1], duals: [0, 1], on: falling), on: falling)
            #expect(claimed.postsolveViolation?.dual == cost)
            #expect(claimed.status == .unbounded, "cost \(cost): \(claimed.status), \(claimed.warnings)")
            #expect(claimed.crossover?.primalRay.map { falling.rayCheck($0, tolerance: 1e-7) == nil } == true)
        }
    }

    /// A near answer that leaves an unproved "unbounded" open is not returned as optimal, as in the
    /// simplex. The loop of `UnboundedAfterRefusedRayTests` with one row divided by 10 and one column
    /// counted in threes, 0.1·x1 = 0.3·x4, beside a fixed column that is presolve's: the objective
    /// falls for ever, too little for `rayCheck`, and the doubles of 0.1 and 0.3 do not cancel along
    /// the loop, so no whole numbers prove it. The answer handed in misses by 3.6 or 7.2 tolerances on
    /// x5, which has no upper bound. (After a presolve that removes x5 the same answer holds: its
    /// reduced cost is one of 4.5e-8, within the tolerance, times `entry`.)
    @Test(arguments: [8.0, 16]) func aNearAnswerThatLeavesAnUnprovedClaimOpenIsNotKept(_ entry: Double) async throws {
        let q = 6.5 - 0x1p-26
        let lp = denseLP(
            c: [-19.5, q, q, 3 * q, 0, 1],
            rows: [[0.1, 0, 0, -0.3, 0, 0], [0, 1, 0, 0, -entry, 0], [0, -1, 1, 0, 0, 0], [0, 0, -1, 3, 0, 0]],
            rl: [0, 1, 0, 0], ru: [0, 1, 0, 0], xl: [0, 0, 0, 0, 0, 1], xu: [inf, inf, inf, inf, inf, 1])
        let ray = [entry, entry, entry, entry / 3, 1, 0]
        #expect((lp.rayCheck(ray) ?? .infinity) < 1e-15 && lp.wholeRay(near: ray) == nil)
        let start = [1, 1, 1, 1.0 / 3, 0, 1]
        let first = point(start, duals: [-195, 3 * q - 19.5, 2 * q - 19.5, q - 19.5], on: lp)
        let answer = try await certified(first, on: lp, options: Presolve.Options(rules: .fixedColumns))
        let missed = entry * 3 * 0x1p-26
        #expect(abs((answer.postsolveViolation?.dual ?? 0) - missed) <= 1e-12, "\(String(describing: answer.postsolveViolation))")
        #expect(answer.status == .numericalFailure(Simplex.unverifiedRay), "\(answer.status)")
        #expect(answer.objectiveValue == nil && answer.primal == nil && answer.crossover?.primalRay == nil)
        #expect(answer.defenses.last?.detail.contains("neither answer was taken") == true, "\(answer.defenses)")
        let explained = try await certified(first, on: lp)
        #expect(explained.status == .optimal && explained.postsolveViolation == nil && explained.postsolveRepairs == 0)
    }

    /// The branch that keeps the first answer: it is near, and the second solve has no time.
    @Test func withoutTimeLeftANearAnswerIsKept() async throws {
        let lp = denseLP(c: [1], rows: [[1]], rl: [2], ru: [inf])
        let near = point([2], duals: [1 + 5e-7], on: lp)
        let kept = try await certified(near, on: lp, late: true)
        #expect(kept.status == .optimal && kept.primal == [2] && kept.dual == near.dual && kept.crossover == nil, "\(kept.status)")
        #expect(kept.postsolveRepairs == 1 && kept.defenses.first?.detail.contains("the postsolved answer was kept") == true)
        #expect(kept.warnings.contains { $0.contains("which is no better") }, "\(kept.warnings)")
        let inTime = try await certified(near, on: lp)
        #expect(inTime.dual == [1] && inTime.status == .optimal && inTime.crossover?.status == .optimal)
    }

    /// The twin of `ReviewDEF01Step6ConfirmationTests.withoutTimeLeftTheFirstAnswerIsKept`, which
    /// asks for the wrong duals of an answer that is not near and is red since: with no time for the
    /// second solve such an answer is not returned, and the solve ends at its time limit.
    @Test func withoutTimeLeftAWrongAnswerIsNotReturned() async throws {
        let lp = denseLP(c: [1], rows: [[1]], rl: [2], ru: [inf], xu: [10])
        let late = try await certified(point([2], duals: [-1], on: lp), on: lp, late: true)
        #expect(late.status.stopReason == .timeLimit && late.dual == nil, "\(late.status)")
        #expect(late.postsolveRepairs == 1 && late.defenses.map(\.kind) == [.postsolveRepaired], "\(late.defenses)")
        #expect(late.warnings.contains { $0.contains("is not returned") }, "\(late.warnings)")
        #expect(late.iterations == 7)
    }

    /// Mutant M1: a second answer that is optimal and violates the problem by itself is not taken as
    /// one that holds. At a primal tolerance of 5e-17 one rounding of a row is such a violation.
    @Test func aSecondAnswerWithAViolationOfItsOwnDoesNotHold() async throws {
        var tight = Tolerances()
        tight.primalFeasibility = 5e-17
        var seen = 0
        var state: UInt64 = 88_172_645_463_325_252
        func unit(_ low: Double, _ high: Double) -> Double {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return low + (high - low) * Double(state >> 11) * 0x1p-53
        }
        for k in 0..<600 where seen < 6 {
            let lp = denseLP(
                c: [1, 2, 1], rows: [[unit(0.1, 1), unit(0.1, 1), 0], [unit(0.1, 1), -unit(0.1, 1), 0], [0, 0, 1]],
                rl: [unit(0.3, 0.9), unit(0.01, 0.05), 0.5], ru: [inf, inf, inf])
            var context = SolveContext()
            let start = [10.0, 0, 0.5]
            context.warmStart = .primalPoint(start)
            let second = try await Simplex(.dual, presolve: false, tolerances: tight).solve(lp, context: context)
            guard second.status == .optimal, Simplex.postsolveViolation(of: second, on: lp, tolerances: tight) != nil else { continue }
            seen += 1
            // Far: the duals 0 leave no wrong sign, and minus them do.
            let far = try await certified(point(start, duals: [-1, 0, 1], on: lp), on: lp, tolerances: tight)
            #expect(far.status == .optimal && far.dual == second.dual, "\(k): \(far.status)")
            #expect(far.warnings.contains { $0.contains("which misses by less") }, "\(k): \(far.warnings)")
            // Near: 5 dual tolerances, in the row that the second solve must lean on.
            let near = try await certified(point(start, duals: [-5e-7, 0, 1], on: lp), on: lp, tolerances: tight)
            #expect(near.status == .optimal && near.dual == [-5e-7, 0, 1] && near.crossover == nil, "\(k): \(near.status)")
            #expect(near.warnings.contains { $0.contains("optimal with") && $0.contains("which is no better") }, "\(k): \(near.warnings)")
        }
        #expect(seen == 6, "\(seen) second answers with a violation of their own")
    }

    /// Mutant M4: the second solve starts from the answer's point and does the work of that start,
    /// less than from nothing.
    @Test func theSecondSolveStartsFromThePoint() async throws {
        var fromThePoint = 0
        var asExpected = 0
        var cold = 0
        for member in InteriorPointPresolveRoundTripTests.plantedFamily(count: 12).members {
            let lp = member.planted.lp
            let clean = try await InteriorPoint().solve(lp)
            guard clean.postsolveChecks == 1, let x = clean.primal, let dual = clean.dual else { continue }
            let flip: Double = lp.sense == .maximize ? -1 : 1
            let answer = try await certified(point(x, duals: dual.map { -flip * $0 }, on: lp), on: lp)
            #expect(answer.status == .optimal && answer.postsolveRepairs == 1, "seed \(member.seed): \(answer.status)")
            var context = SolveContext()
            context.warmStart = .primalPoint(x)
            let strategy = Simplex(.dual, presolve: false)
            fromThePoint += answer.crossover?.iterations ?? 0
            asExpected += try await strategy.solve(lp, context: context).iterations
            cold += try await strategy.solve(lp).iterations
        }
        #expect(fromThePoint == asExpected && fromThePoint < cold, "\(fromThePoint), \(asExpected), from nothing \(cold)")
        print("DEF-01 repair: second solves from the point \(fromThePoint) iterations, from nothing \(cold)")
    }

    /// The twin of `ReviewDEF01Step6FindingTests.withoutCrossoverTheAnswerHasNoVertexAndNoBasis`,
    /// which holds the sentences of before: `Crossover.none` and `crossover` say now that the answer
    /// of a second solve is a vertex, and it is.
    @Test func aRepairedAnswerWithoutCrossoverIsTheVertexOfTheSecondSolve() async throws {
        let lp = denseLP(c: [1], rows: [[1]], rl: [2], ru: [inf], xu: [10])
        var strategy = InteriorPoint(crossover: .none)
        strategy.presolveOptions.postsolveFault = .flipDual(step: 0)
        let answer = try await strategy.solve(lp)
        #expect(answer.postsolveRepairs == 1 && answer.status == .optimal && answer.dual == [1])
        #expect(answer.crossover?.status == .optimal && answer.crossover?.primal == answer.primal && answer.finalBasis != nil)
        let clean = try await InteriorPoint(crossover: .none).solve(lp)
        #expect(clean.postsolveRepairs == 0 && clean.crossover == nil && clean.finalBasis == nil)
    }

    /// The run without presolve that answers where the presolve is given up is in the numbers of the
    /// problem that arrived, as in the simplex (`CertifiedPostsolveScaledProblemTests.givenUp`): max 3x
    /// + 5000y + 1e-9·z with x <= 4, 2000y <= 12, 3x + 2000y <= 18, whose record of z proves nothing.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func theRunWithoutPresolveAnswersInTheNumbersThatArrived(_ crossover: InteriorPoint.Crossover) async throws {
        let plain = denseLP(
            c: [3, 5000, 1e-9], rows: [[1, 0, 0], [0, 2000, 0], [3, 2000, 0]], rl: [-inf, -inf, -inf], ru: [4, 12, 18],
            sense: .maximize)
        let arrived = Scaler.scale(plain, mode: .geometricEquilibration)
        #expect(arrived.scaling?.columns.contains { $0 != 1 } == true)
        let answer = try await InteriorPoint(crossover: crossover).solve(arrived)
        #expect(answer.postsolveChecks == 0 && answer.warnings.contains { $0.contains("without presolve") }, "\(answer.warnings)")
        #expect(answer.status == .optimal && abs((answer.objectiveValue ?? .nan) - 36) <= 1e-6, "\(answer.status), \(String(describing: answer.objectiveValue))")
        let numbers = arrived.withoutScaleFactors
        #expect(InteriorPoint.postsolveViolation(of: answer, on: numbers, tolerances: .default) == nil)
        #expect(abs(numbers.objective(at: answer.primal ?? []) - 36) <= 1e-6, "\(String(describing: answer.primal))")
    }

    /// Finding C in the interior point: a problem that arrives with scale factors is measured, and
    /// a turned dual is found.
    @Test func aProblemThatArrivesScaledIsMeasured() async throws {
        for member in InteriorPointPresolveRoundTripTests.plantedFamily(count: 8).members {
            let lp = Scaler.scale(member.planted.lp, mode: .geometricEquilibration)
            let clean = try await InteriorPoint().solve(lp)
            #expect(clean.status == .optimal && clean.postsolveRepairs == 0, "seed \(member.seed): \(clean.status), \(String(describing: clean.postsolveViolation))")
            guard clean.postsolveChecks == 1 else { continue }
            let pre = Presolve.run(lp, tolerances: .default, mode: .full)
            guard let step = try await CertifiedPostsolveInteriorPointTests.stepWithTheLargestDual(pre, of: lp) else { continue }
            var strategy = InteriorPoint()
            strategy.presolveOptions.postsolveFault = .flipDual(step: step)
            let answer = try await strategy.solve(lp)
            #expect(answer.status == .optimal && answer.postsolveRepairs == 1, "seed \(member.seed), step \(step)")
            let expected = clean.objectiveValue ?? .nan
            #expect(abs((answer.objectiveValue ?? .nan) - expected) <= 1e-6 * max(1, abs(expected)), "seed \(member.seed)")
        }
    }
}
