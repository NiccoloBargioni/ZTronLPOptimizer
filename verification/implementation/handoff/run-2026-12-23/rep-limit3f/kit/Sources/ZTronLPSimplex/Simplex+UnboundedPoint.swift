// The point and the ray that come with "unbounded" (specification v0.2 §4.1 and §13.4; repair of the finding
// `anUnboundedAnswerHasAPointThatTheCheckerAccepts`).
//
// "Unbounded" says that a problem has a point and that a direction leads from it to ever better ones. The
// point is the vertex that the method ended on. It holds by the engine's tolerances, which grow with the size
// of a row's terms, and the limit of the checker does not. Of 1,500 seeded models of nearly parallel rows two
// were called unbounded at a point that misses a row by 1.09 and by 5.95 times that limit, without a word;
// `min −x` with `1000x − 1000y ≥ 1e-4`, `1000x − 1000y ≤ 0` and x, y ≥ 0 was at one that misses by 100 times.
//
// An optimum beyond the limit is looked for again with its costs (`Simplex.withinTheCheck`). Here the point
// is looked for first, in runs without the costs: the dual method can then start from any basis, and it ends at
// a point or with a certificate that there is none.
//
// A nearer point does not prove the claim: the direction has to be a ray, and one that holds within a
// tolerance is a proof of nothing. Of the 151 such answers on 114,390 seeded LP solves 105 had no ray in whole
// numbers near theirs, and 73 of these are of problems that have an optimum over the points that the checker
// accepts: the direction crosses a row by a little. So "unbounded" is said of the new point only beside a ray
// in whole numbers, which holds with no tolerance (`CompiledLP.wholeRay(near:)`). A ray is one from every point
// (`unbounded_of_ray_rows` in `verification/lean/RayCheck.lean`, whose conditions ask which bounds there are
// and not where). Where the answer has none, the problem is solved on from the point with its costs, and an
// optimum is taken where its basis holds with no tolerance. What is not proved in one of these ways is not
// made to look better: the answer keeps the point that the checker refuses.
//
// A certificate for such a problem weighs the columns along the ray, which have no bound there, with exactly 0:
// a multiplier that is known up to its rounding proves nothing of them. So the proof that the checker accepts
// no point leaves out what cancels exactly (`cancelsExactly`), and nothing else, and it tries the multipliers
// in whole numbers too (`wholeMultipliers`): 1000 and 3000 cancel with 3 and −1, not with 1 and the double
// that is nearest to −1/3.

import ZTronLPCore
import ZTronLPNumerics

extension Simplex {
    /// `lp` with the sides of every row and the bounds of every column moved out by `share` times what
    /// the checker allows there.
    static func withEveryBoundMovedOut(_ lp: CompiledLP, by share: Double) -> CompiledLP {
        withSidesMovedOut(lp, by: share).withColumnBounds(
            xl: lp.xl.map { $0 - share * allowedByTheCheck($0) }, xu: lp.xu.map { $0 + share * allowedByTheCheck($0) })
    }

    /// Whether the entries of column `j` of `lp`, each times the multiplier of its row in `y`, sum to exactly
    /// 0. The sum keeps what its steps round away in a second one, whose own steps have to round nothing
    /// away: `true` is a proof, and `false` says nothing.
    static func cancelsExactly(_ j: Int, of lp: CompiledLP, weighedWith y: [Double]) -> Bool {
        var (high, low) = (0.0, 0.0)
        for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
            let (entry, weight) = (lp.a.values[p], y[Int(lp.a.rowIndex[p])])
            if entry == 0 || weight == 0 { continue }
            let (product, error) = twoProduct(entry, weight)
            guard Swift.abs(product) >= SimplexConstants.exactProductFloor else { return false }
            let (sum, lost) = twoSum(high, product)
            let (part, first) = twoSum(low, error)
            let (rest, second) = twoSum(part, lost)
            guard first == 0, second == 0 else { return false }
            (high, low) = (sum, rest)
        }
        return high == -low
    }

    /// The whole numbers that `multipliers`, one for each row of `lp`, are in proportion to up to their
    /// rounding, where they lean on no side that a row does not have and on no bound that a column does not
    /// have, in exact arithmetic; `nil` where none were found.
    ///
    /// Such numbers are a ray of the problem that has a column for each row of `lp` and a row for each of its
    /// columns, and that one is asked for it (`CompiledLP.wholeRay(near:)`). They are no certificate by
    /// themselves: their value has still to be positive (`provesWithNothingLeftOut`).
    static func wholeMultipliers(near multipliers: [Double], on lp: CompiledLP) -> [Double]? {
        let inf = Double.infinity
        let turned = CompiledLP(
            a: lp.aT, c: multipliers.map { $0 > 0 ? -1 : 1 },
            xl: lp.ru.map { $0 < inf ? -inf : 0 }, xu: lp.rl.map { $0 > -inf ? inf : 0 },
            rl: lp.xl.map { $0 > -inf ? -inf : 0 }, ru: lp.xu.map { $0 < inf ? inf : 0 })
        return turned.wholeRay(near: multipliers)
    }

    /// "the point of …": how the warnings of `unboundedWithinTheCheck` begin.
    private static func checkRefusesThePoint(_ miss: Double) -> String {
        "the point of \"unbounded\" misses a bound or a row by \(miss) times the \(SimplexConstants.checkTolerance) of "
            + "the bound that the checker allows: another was looked for without the costs, from the basis of that "
            + "answer, "
    }

    /// How those warnings go on where a point was found and the ray proves nothing.
    private static let rayIsNoProof =
        "and one was found, but the ray holds within a tolerance only: the problem was solved on from there with its "
        + "costs and smaller pivots, "

    /// The warning of a solve that is unbounded, whose point missed a bound or a row by `miss` times what the
    /// checker allows, and which returns the point of a run with every bound moved out by `share` of that,
    /// which misses one by `left` times that, beside a ray in whole numbers.
    static func acceptedPointWarning(_ miss: Double, boundsMovedOutBy share: Double, left: Double) -> String {
        checkRefusesThePoint(miss)
            + (share > 0
                ? "with every bound moved out by \(share) of it because none was found on the bounds as given, " : "")
            + "and the answer has that one, which misses one by \(left) times that, and a ray that holds with no "
            + "tolerance"
    }

    /// The warning of a solve that was unbounded by a ray that proves nothing, at a point that missed a bound or a
    /// row by `miss` times what the checker allows, and whose answer is that of a run with the costs and with
    /// every bound moved out by `share` of that: an optimum, or a point beside a ray in whole numbers. Its
    /// point misses one by `left` times that.
    static func behindTheRayWarning(
        _ miss: Double, boundsMovedOutBy share: Double, left: Double, isOptimal: Bool
    ) -> String {
        checkRefusesThePoint(miss) + rayIsNoProof
            + (share > 0
                ? "with every bound moved out by \(share) of it because no answer on the bounds as given holds with no "
                    + "tolerance, " : "")
            + (isOptimal
                ? "and the answer is the optimum of that run, whose basis holds with no tolerance and whose point misses "
                    + "one by \(left) times that"
                : "and the answer has the point of that run, which misses one by \(left) times that, and its ray, which "
                    + "holds with no tolerance")
    }

    /// The warning of a solve that was unbounded, whose point missed a bound or a row by `miss` times what the
    /// checker allows, and which ends "infeasible" because the checker accepts no point.
    static func noPointBehindTheRayWarning(_ miss: Double) -> String {
        checkRefusesThePoint(miss)
            + "and the answer is infeasible, by a certificate that holds with the sides of all rows and the bounds of "
            + "all columns moved out by as much as the checker allows: it accepts no point"
    }

    /// The warning of a solve that is unbounded, whose point misses a bound or a row by `miss` times what the
    /// checker allows, where nothing else was proved. The last run ended `ending`; with `pointWasFound` it had
    /// the costs, because an accepted point was found and the ray proves nothing.
    static func notProvedWarning(_ miss: Double, runEnded ending: String, pointWasFound: Bool) -> String {
        checkRefusesThePoint(miss) + (pointWasFound ? rayIsNoProof : "")
            + "and the last run ended \(ending); the answer is as it was, and is not proved"
    }

    /// How a run with the costs ended whose answer is not taken, in the words of the warning. `left` is what its
    /// point misses, in shares of what the checker allows.
    private static func behindEnding(
        of run: SimplexOutcome, own: OptimalityViolation?, left: Double, hasRay: Bool
    ) -> String {
        switch run.status {
        case .optimal where own == nil && left <= 1:
            return "optimal at a vertex that is optimal within a tolerance only"
        case .optimal where own == nil: return "optimal at a point that misses one by \(left) times that"
        case .unbounded where hasRay: return "unbounded at a point that misses one by \(left) times that"
        case .unbounded: return "unbounded, by a ray that holds within a tolerance only"
        default: return repairEnding(of: run, own: own)
        }
    }

    /// `answer`, an "unbounded" of a solve of `original` at a point that the checker of specification v0.2 §13.4
    /// refuses, with what is proved in its place, if anything is:
    /// - "unbounded" at a point that the checker accepts, beside a ray in whole numbers, which holds with no
    ///   tolerance (`CompiledLP.wholeRay(near:)`);
    /// - "optimal" at a point that the checker accepts, from a basis that holds with no tolerance
    ///   (`holdsWithNoTolerance(_:on:isOptimal:)`) on the problem that was solved: `original`, or `original` with
    ///   every bound moved out by less than the checker allows. An optimum there says that the problem has one
    ///   over the points that the checker accepts: which columns improve does not depend on where a bound is;
    /// - "infeasible", where a certificate proves that there is no point with every side and every bound moved
    ///   out by all that the checker allows (`proofThatNonePasses(_:on:exactZeros:)`).
    ///
    /// In every other case the answer is as it was, its status, its ray and the refused point: the
    /// checker goes on refusing what is not proved.
    ///
    /// First the dual method looks for a point, with every cost at zero and under the same deadline, with the
    /// caller's scaling and then without. It starts from the basis of the answer, then from the one that the
    /// run before ended with, and after a run that failed from none. The point of a run is taken if the
    /// checker accepts it on `original` (`missByTheCheck`), however the run ended: nothing else is asked of a
    /// point. The answer can stand for a problem that no point holds, by less than the limit. A run then ends in
    /// a certificate, and the next has every bound moved out: by twice the share that undoes the certificate
    /// (`shareThatUndoes`), or half of the way to the most that leaves the run its own tolerance within the
    /// limit, if that is less. Where a certificate gives no such share, and after a run that ended with
    /// neither, the next run is the one without scaling, and after that the one at that most.
    ///
    /// A ray in whole numbers beside the answer's settles the rest. Where there is none, the primal method goes on
    /// from the point with the costs, scaled as the run that found it, with pivots down to
    /// `behindTheRayPivot`: on the bounds as given, then with every bound moved out as for the point, then by
    /// that most. The first of these runs that ends in one of the answers above has the last word. A vertex with
    /// entries of 1e7 can miss the limit by the rounding of its entries alone, though its basis holds. It is
    /// another one where the bounds are moved by another share: then half and a quarter of that most are
    /// tried as well.
    ///
    /// Each way has one warning, which names the miss, and the record counts the work of all runs: at most
    /// `checkedRuns` without the costs and five with them. An answer whose point the checker accepts comes back
    /// as it is, and nothing is solved again. A problem that arrived with scale factors is not measured, nor
    /// one whose caller set a tolerance as wide as the limit, as in `withinTheCheck`.
    func unboundedWithinTheCheck(
        _ answer: SimplexAnalysis, on original: CompiledLP, context: SolveContext, sink: EventSink,
        started: UInt64, deadline: Deadline
    ) async throws -> SimplexAnalysis {
        guard case .unbounded = answer.status, let point = answer.primal, original.scaling == nil,
            tolerances.primalFeasibility < SimplexConstants.checkTolerance
        else { return answer }
        let miss = Self.missByTheCheck(point, on: original)
        guard miss > 1, miss.isFinite else { return answer }

        let tight = SimplexConstants.unboundedPointTolerance
        let most = 1 - tight / SimplexConstants.checkTolerance
        var gate = WorkGate(deadline: deadline)
        var work = (iterations: answer.iterations, phase1: answer.phase1Iterations, factors: answer.refactorizations)
        var warnings: [String] = []
        var log = DefenseLog()
        var mode = scaling

        /// A run on `problem` with every bound moved out by `share`, and what it ran by. The progress of such a run
        /// would name an objective that is not the problem's: no listener, and what it warns of is handed on here.
        func solve(
            _ problem: CompiledLP, share: Double, by method: Method, pivot: Double, from start: Basis?
        ) async throws -> (run: SimplexOutcome, strategy: Simplex, moved: CompiledLP, scaled: CompiledLP) {
            let strategy = Simplex(
                method, pricing: pricing, factorization: factorization, perturbation: perturbation,
                maxIterations: Swift.min(
                    SimplexConstants.checkedRunIterations, iterationCap(rows: original.m, columns: original.n)),
                presolve: false, scaling: mode,
                tolerances: .refined(from: tolerances, primal: tight, dual: tight, pivot: pivot), conclusion: conclusion,
                rebuildSolveErrorTolerance: rebuildSolveErrorTolerance)
            let moved = share > 0 ? Self.withEveryBoundMovedOut(problem, by: share) : problem
            // The factors of the scaling are powers of two: the copy is the problem, with nothing rounded.
            let scaled = Scaler.scale(moved, mode: mode)
            var engine = strategy.engine(on: scaled, given: moved, context: context, sink: nil)
            let run = try await engine.run(
                method: method, warmStart: start.map { .incremental(parent: $0, changes: []) } ?? .none, cutoff: nil,
                iterationLimit: nil, gate: &gate)
            work = (
                work.iterations + run.iterations, work.phase1 + run.phase1Iterations,
                work.factors + run.refactorizations)
            for warning in run.warnings { await sink.warn(warning) }
            warnings += run.warnings
            log.merge(engine.defenseLog)
            return (run, strategy, moved, scaled)
        }

        let ray = answer.primalRay.flatMap { original.wholeRay(near: $0) }
        let costless = original.withObjective([Double](repeating: 0, count: original.n))
        var share = 0.0
        var start: Basis? = answer.basis
        var found: Basis? = nil
        var ending = ""
        var taken: (run: SimplexOutcome, text: String)? = nil
        for _ in 0..<SimplexConstants.checkedRuns {
            var run = try await solve(costless, share: share, by: .dual, pivot: tight, from: start).run
            ending = Self.repairEnding(of: run, own: nil)
            if run.hasPrimalPoint {
                let left = Self.missByTheCheck(run.x, on: original)
                if left <= 1 {
                    found = run.basis
                    if let ray {
                        run.status = .unbounded
                        (run.primalRay, run.dualRay, run.dualBound) = (ray, nil, nil)
                        taken = (run, Self.acceptedPointWarning(miss, boundsMovedOutBy: share, left: left))
                    }
                    break
                }
                if case .optimal = run.status { ending = "at a point that misses one by \(left) times that" }
                start = run.basis
            }
            if case .stopped = run.status { break }
            // A failure can lie in the basis: 10⁴ and 3·10⁴ in two rows had one from the answer's and none cold.
            if case .numericalFailure = run.status { start = nil }
            if case .infeasible = run.status, let ray = run.dualRay,
                let least = Self.shareThatUndoes(ray, on: original) {
                ending = "infeasible, by a certificate that holds until the sides of the rows are moved out by "
                    + "\(least) times that"
                if least > 1, let proof = Self.proofThatNonePasses(ray, on: original, exactZeros: true),
                    original.farkasCheck(proof).certifies {
                    run.dualRay = proof
                    taken = (run, Self.noPointBehindTheRayWarning(miss))
                    break
                }
                if least > share, least < most {
                    share = Swift.min(2 * least, (least + most) / 2)
                    continue
                }
            }
            if mode != .none {
                mode = .none
            } else if share < most {
                share = most
            } else {
                break
            }
        }

        // An accepted point, and no ray that proves the claim beside it.
        if let found, taken == nil {
            var shares = Set([0, share, most]).sorted()
            var next = 0
            while next < shares.count {
                let share = shares[next]
                next += 1
                let last = try await solve(
                    original, share: share, by: .primal, pivot: SimplexConstants.behindTheRayPivot, from: found)
                var run = last.run
                let left = run.hasPrimalPoint ? Self.missByTheCheck(run.x, on: original) : .infinity
                let own = Self.ownViolation(of: run, on: last.moved, tolerances: tolerances)
                let ray = run.primalRay.flatMap { original.wholeRay(near: $0) }
                ending = Self.behindEnding(of: run, own: own, left: left, hasRay: ray != nil)
                var isProved = false
                switch run.status {
                case .optimal:
                    let holds = own == nil && last.strategy.holdsWithNoTolerance(run.basis, on: last.scaled, isOptimal: true)
                    isProved = holds && left <= 1
                    // The rounding of the vertex alone is in the way, and that of another one is another.
                    if holds, left > 1, !shares.contains(most / 4) { shares += [most / 2, most / 4] }
                case .unbounded:
                    isProved = left <= 1 && ray != nil
                    run.primalRay = ray
                default: break
                }
                if isProved {
                    let isOptimal = run.status == .optimal
                    taken = (run, Self.behindTheRayWarning(miss, boundsMovedOutBy: share, left: left, isOptimal: isOptimal))
                    break
                }
                if case .stopped = run.status { break }
            }
        }

        let text = taken?.text ?? Self.notProvedWarning(miss, runEnded: ending, pointWasFound: found != nil)
        await sink.warn(text)
        var record = answer
        var said = answer.warnings
        if let taken {
            let (found, floorWarning) = Self.postsolvedWithRoundingFloorWarning(
                taken.run, presolve: .identity(original), original: original, seconds: 0, warnings: [],
                infeasiblePointViolation: infeasiblePointViolation, relativeRule: tolerances,
                rayTolerance: tolerances.dualFeasibility)
            if let floorWarning {
                await sink.warn(floorWarning)
                warnings.append(floorWarning)
            }
            // What the first record says of the rows its point missed is not said of this one.
            let old = Self.roundingFloorWarning(
                for: point, violation: answer.violation, on: original, tolerances: tolerances)
            said.removeAll { $0 == old }
            record = found
        }
        var base = record.base
        base.seconds = secondsSince(started)
        base.warnings = said + [text] + warnings + log.warnings
        base.defenses = answer.defenses + log.events
        var result = SimplexAnalysis(
            base: base, method: record.method, basis: record.basis, iterations: work.iterations,
            phase1Iterations: work.phase1, refactorizations: work.factors, degeneracy: record.degeneracy,
            primalRay: record.primalRay, dualRay: record.dualRay)
        result.postsolveChecks = answer.postsolveChecks
        result.postsolveViolation = answer.postsolveViolation
        result.postsolveRepairs = answer.postsolveRepairs
        return result
    }
}
