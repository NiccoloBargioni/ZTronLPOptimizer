import ZTronLPCore
import ZTronLPNumerics

// "Infeasible" by a certificate that leaves columns out, or by none (specification v0.2 §4.3; repair of the
// findings `thePrimalSimplexFindsTheOptimumOfModel399` and `aModelWithAPointIsNotCalledInfeasible`, and of
// `aProblemWhosePointNeedsAllOfThreeNearMultiplesIsAnswered`).
//
// `CompiledLP.farkasCheck` skips the multiplier of a column that leans on a bound the column does not
// have where it is small beside the largest multiplier. What such a certificate proves is that the
// columns it skipped make up its whole value at every point
// (`left_out_columns_make_up_the_value` in `verification/lean/LeftOutColumns.lean`). That is
// no contradiction: 4.9e-12·x ≥ 2.7e-5 has the points from x = 5.6e6 on. The methods stop short
// of them because they take no pivot that small. So where such a multiplier is more than the
// rounding of its own terms, the solve goes on from the basis of the claim with smaller pivots, and
// the answer that it finds is taken where its basis holds with no tolerance.
//
// Where `farkasCheck` refuses the certificate, because a larger multiplier leans on what is not there or
// because its value is within its rounding, neither method has a pivot that it takes, nor a proof,
// and the solve ends in the failure `uncertifiedInfeasibility`. It goes on from there in the same way.

extension Simplex {
    /// Whether `proof`, a certificate that `CompiledLP.farkasCheck` accepts, leaves out a column whose
    /// multiplier is more than `leftOutShare` of the sizes of its terms: the multiplier leans on a bound
    /// that the column does not have, and it is not the rounding of those terms. A multiplier of a row
    /// that leans on a side the row does not have counts as 0, as there. O(stored entries + rows).
    static func leavesOutAColumn(_ proof: [Double], of lp: CompiledLP) -> Bool {
        guard proof.count == lp.m else { return false }
        let y = proof.indices.map { (proof[$0] > 0 ? lp.rl[$0] : lp.ru[$0]).isFinite ? proof[$0] : 0 }
        return (0..<lp.n).contains { j in
            guard !(lp.xl[j].isFinite && lp.xu[j].isFinite) else { return false }
            var multiplier = CompensatedSum()
            var size = 0.0
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                multiplier.addProduct(lp.a.values[p], y[Int(lp.a.rowIndex[p])])
                size += Swift.abs(lp.a.values[p] * y[Int(lp.a.rowIndex[p])])
            }
            let bound = multiplier.value > 0 ? lp.xu[j] : lp.xl[j]
            return !bound.isFinite && Swift.abs(multiplier.value) > SimplexConstants.leftOutShare * size
        }
    }

    /// The solution of a linear system by corrections: each is `solved` for the residual that the
    /// values so far leave, which `residual` sums in twice the working precision, and each value is kept
    /// as two doubles.
    ///
    /// A correction leaves about the condition number times the unit roundoff of the one before. They end
    /// where they are down to `correctionRounding` of the largest value, which is then the error of each
    /// value (`errors`), or where they stop falling, at what the residual itself rounds away: there each
    /// value is taken to be known to within four times the larger of its last two corrections. `nil` where
    /// they stop above `correctionFloor` of the largest value, or are still falling after
    /// `mostCorrections`: the system is too badly conditioned for the factors at hand.
    static func corrected(
        _ count: Int, residual: ([(high: Double, low: Double)]) -> [Double], solved: (inout [Double]) -> Void
    ) -> (values: [(high: Double, low: Double)], errors: [Double])? {
        var values = [(high: Double, low: Double)](repeating: (0, 0), count: count)
        var last = [Double](repeating: 0, count: count)
        var before = Double.infinity
        for _ in 0..<SimplexConstants.mostCorrections {
            var step = residual(values)
            solved(&step)
            var (size, largest) = (0.0, 0.0)
            for k in 0..<count {
                guard step[k].isFinite else { return nil }
                let (sum, error) = twoSum(values[k].high, step[k])
                let (high, low) = twoSum(sum, error + values[k].low)
                values[k] = (high, low)
                size = Swift.max(size, Swift.abs(step[k]))
                largest = Swift.max(largest, Swift.abs(high))
            }
            let least = SimplexConstants.correctionRounding * largest
            if size <= least { return (values, step.map { _ in least }) }
            if size > before / 2 {
                guard size <= SimplexConstants.correctionFloor * largest else { return nil }
                return (values, zip(last, step).map { Swift.max(4 * Swift.max(Swift.abs($0), Swift.abs($1)), least) })
            }
            (before, last) = (size, step)
        }
        return nil
    }

    /// Whether the vertex of `basis` is a point of `lp`, and with `isOptimal` an optimum, with no
    /// tolerance: every basic value is within its bounds and every reduced cost has the sign of the
    /// bound its column or row is on, in twice the working precision. What the last places there
    /// cannot tell counts as held.
    ///
    /// The basic values and the row duals are solved for on the basis as it is, whatever a run made of
    /// them, with factors of their own (`corrected(_:residual:solved:)`). A basis that cannot be
    /// factored, or is too badly conditioned, does not pass. An engine's run is asked for no more than
    /// its tolerances, and far out that lets a point through that is none: one that misses a row by 1e-9
    /// of a problem that has no point. The numbers are taken as stored: a vertex with more sides than it
    /// needs, typed in decimals, can miss one by the last place of a number, and does not pass.
    /// O(one factorization, and a pass over the stored entries and a solve for each correction).
    func holdsWithNoTolerance(_ basis: Basis, on lp: CompiledLP, isOptimal: Bool) -> Bool {
        let (n, m, a) = (lp.n, lp.m, lp.a)
        guard basis.basic.count == m, basis.status.count == n + m else { return false }
        var factor = makeFactorization(rows: m)
        do throws(NumericalError) { try factor.refactor(basic: basis.basic, lp: lp) } catch { return false }
        let head = basis.basic.map(Int.init)
        let (lower, upper) = (lp.xl + lp.rl, lp.xu + lp.ru)

        // [A −I]·x = 0 with every other column and row at its bound, or a free one at 0.
        var x = (0..<n + m).map { j -> (high: Double, low: Double) in
            switch basis.status[j] {
            case .basic, .free: return (0, 0)
            case .atLower, .fixed: return (lower[j], 0)
            case .atUpper: return (upper[j], 0)
            }
        }
        let point = Self.corrected(
            m,
            residual: { values in
                for k in 0..<m { x[head[k]] = values[k] }
                var rows = [CompensatedSum](repeating: CompensatedSum(), count: m)
                for j in 0..<n where x[j].high != 0 {
                    for p in a.colStart[j]..<a.colStart[j + 1] {
                        rows[Int(a.rowIndex[p])].addProduct(-a.values[p], x[j].high)
                        rows[Int(a.rowIndex[p])].addProduct(-a.values[p], x[j].low)
                    }
                }
                for i in 0..<m {
                    rows[i].add(x[n + i].high)
                    rows[i].add(x[n + i].low)
                }
                return rows.map(\.value)
            }, solved: { factor.ftran(&$0) })
        guard let point else { return false }
        for k in 0..<m {
            let (value, error, j) = (point.values[k], point.errors[k], head[k])
            guard (lower[j] - value.high) - value.low <= error, (value.high - upper[j]) + value.low <= error else {
                return false
            }
        }
        guard isOptimal else { return true }

        /// The reduced cost of column or row `j` at the duals `y`.
        func reducedCost(_ j: Int, _ y: [(high: Double, low: Double)]) -> Double {
            guard j < n else { return y[j - n].high + y[j - n].low }
            var sum = CompensatedSum()
            sum.add(lp.c[j])
            for p in a.colStart[j]..<a.colStart[j + 1] {
                sum.addProduct(-a.values[p], y[Int(a.rowIndex[p])].high)
                sum.addProduct(-a.values[p], y[Int(a.rowIndex[p])].low)
            }
            return sum.value
        }
        guard let duals = Self.corrected(
            m, residual: { y in head.map { reducedCost($0, y) } }, solved: { factor.btran(&$0) })
        else { return false }
        return (0..<n + m).allSatisfy { j in
            guard basis.status[j] != .basic, lower[j] != upper[j] else { return true }
            let cost = reducedCost(j, duals.values)
            var error = 0.0
            if j < n {
                for p in a.colStart[j]..<a.colStart[j + 1] {
                    error += Swift.abs(a.values[p]) * duals.errors[Int(a.rowIndex[p])]
                }
            } else {
                error = duals.errors[j - n]
            }
            switch basis.status[j] {
            case .atLower: return cost >= -error
            case .atUpper: return cost <= error
            default: return Swift.abs(cost) <= error
            }
        }
    }

    /// What is open in a claim of "infeasible" that `pastTheCertificate` goes on from.
    private enum OpenClaim {
        /// Its certificate leaves a column out (`leavesOutAColumn(_:of:)`), and the bounds that the rows show do
        /// not make a proof of it.
        case leavesAColumnOut
        /// Nothing proves it: the solve ended in the failure `uncertifiedInfeasibility`.
        case hasNoCertificate
    }

    /// What is open in `answer`, the answer of a solve of `lp`; `nil` for a claim that is proved, and for
    /// every other answer.
    private static func openClaim(of answer: SimplexAnalysis, on lp: CompiledLP) -> OpenClaim? {
        if answer.status == .numericalFailure(uncertifiedInfeasibility) { return .hasNoCertificate }
        guard case .infeasible = answer.status, let proof = answer.dualRay, leavesOutAColumn(proof, of: lp),
            !provesWithNothingLeftOut(proof, thatNoPointHolds: withTheBoundsThatRowsShow(lp))
        else { return nil }
        return .leavesAColumnOut
    }

    /// "the certificate of …": how the warnings of `pastTheCertificate` begin where there is one.
    private static let certificateLeavesOut =
        "the certificate of \"infeasible\" leaves out a multiplier that leans on a bound its column does not have, and "
        + "shows only how far out a point has to be: the problem was solved on from the basis of that answer with "
        + "smaller pivots, "

    /// The warning of a solve that was "infeasible" by a certificate that leaves a column out, and whose
    /// answer is the optimum, or the ray, that the run past it ended on.
    static let pointPastTheCertificateWarning = certificateLeavesOut
        + "and the answer is that run's, whose basis holds with no tolerance"

    /// The warning of a solve that was "infeasible" by a certificate that leaves a column out, and is by
    /// one that leaves out nothing but rounding, of the run past it.
    static let betterCertificateWarning = certificateLeavesOut
        + "and the answer is that run's, infeasible, by a certificate that leaves out nothing but rounding"

    /// The warning of a solve that is "infeasible" by a certificate that leaves a column out, where the
    /// run past it ended `ending` and showed neither a point nor that there is none.
    static func notPastTheCertificateWarning(runEnded ending: String) -> String {
        certificateLeavesOut + "and that run ended \(ending); the answer is as it was, and is not proved"
    }

    /// "infeasible" was concluded …: how the warnings of `pastTheCertificate` begin where the solve ended in
    /// `uncertifiedInfeasibility`.
    private static let claimHasNoCertificate =
        "\"infeasible\" was concluded and no dual ray proves it: the problem was solved on from the basis of that run "
        + "with smaller pivots, "

    /// The warning of a solve that had concluded "infeasible" without a proof, and whose answer is the optimum,
    /// or the ray, that the run past it ended on.
    static let pointPastTheClaimWarning = claimHasNoCertificate
        + "and the answer is that run's, whose basis holds with no tolerance"

    /// The warning of a solve that had concluded "infeasible" without a proof, and is infeasible by the
    /// certificate of the run past it, which proves it with nothing left out.
    static let proofPastTheClaimWarning = claimHasNoCertificate
        + "and the answer is that run's, infeasible, by a certificate that proves it with nothing left out"

    /// The warning of a solve that concluded "infeasible" without a proof, where the run past it ended `ending`
    /// and showed neither a point nor that there is none: the failure stands.
    static func notPastTheClaimWarning(runEnded ending: String) -> String {
        claimHasNoCertificate + "and that run ended \(ending); the answer is as it was"
    }

    /// How the run past `claim` ended where its answer is not taken, in the words of the warning.
    private static func pastEnding(of run: SimplexOutcome, own: OptimalityViolation?, claim: OpenClaim) -> String {
        switch run.status {
        case .infeasible where claim == .hasNoCertificate:
            return "infeasible, by a certificate that is no proof once nothing is left out of it"
        case .infeasible: return "infeasible, by a certificate that leaves a column out too"
        case .unbounded: return "unbounded, by a ray or at a vertex that holds within a tolerance only"
        case .optimal where own == nil: return "optimal at a vertex that is optimal within a tolerance only"
        default: return repairEnding(of: run, own: own)
        }
    }

    /// `answer`, the answer of a solve of `original`; where it is "infeasible" by a certificate that
    /// leaves a column out (`leavesOutAColumn(_:of:)`), or the failure of a solve that concluded
    /// "infeasible" and has no certificate (`uncertifiedInfeasibility`), the answer that is found past it, if
    /// one is.
    ///
    /// A certificate that leaves a column out can be the whole of a proof all the same: where the rows show a
    /// bound for the column, and it holds with nothing left out
    /// (`provesWithNothingLeftOut(_:thatNoPointHolds:)`), the answer stands. Otherwise, and where there is
    /// no certificate, the dual method goes on from the basis of the claim, on the problem as
    /// given, scaled as the solve is, under the same deadline. It takes pivots down to a hundredth of
    /// the smallest that the solve takes, and its feasibility tolerances are as much tighter
    /// (`pastCertificateTolerance`): the value of such a certificate can be a few times the solve's
    /// tolerance, and a point that misses the rows by that much makes up a part of it
    /// (`what_a_short_point_misses` in `verification/lean/LeftOutColumns.lean`).
    ///
    /// The answer of that run is taken where it is
    /// - optimal, by the solve's own measure (`ownViolation`), at a point that the checker of
    ///   specification v0.2 §13.4 accepts, and its basis is optimal with no tolerance
    ///   (`holdsWithNoTolerance(_:on:isOptimal:)`);
    /// - "unbounded", by a ray that holds with no tolerance (`CompiledLP.wholeRay(near:)`), from a
    ///   vertex that does;
    /// - "infeasible", where the answer was, by a certificate that leaves out nothing but rounding. The claim
    ///   is then as good as one that is not looked at here, and that is no proof either: of 1,104 such
    ///   answers on seeded models of nearly parallel rows, 46 are of models that have a point, the nearest
    ///   8e8 out;
    /// - "infeasible", where the answer was the failure, by a proof with nothing left out
    ///   (`certificate_proves` in `verification/lean/SideRounding.lean`): what was not established becomes a
    ///   claim only where it is one of exact arithmetic.
    ///
    /// In every other case the answer is as it was, the failure with its status word for word. So no claim that
    /// a solve ended with becomes a failure here, no answer but such a claim is looked at, and a model
    /// without a point keeps its "infeasible", because no basis of it holds. Each way has its warning, and
    /// the record counts the work of both runs. A problem that arrived with scale factors is left alone: its
    /// numbers are not those of the point.
    func pastTheCertificate(
        _ answer: SimplexAnalysis, on original: CompiledLP, context: SolveContext, sink: EventSink, started: UInt64,
        deadline: Deadline
    ) async throws -> SimplexAnalysis {
        guard original.scaling == nil, let claim = Self.openClaim(of: answer, on: original) else { return answer }

        let tight = SimplexConstants.pastCertificateTolerance
        let strategy = Simplex(
            .dual, pricing: pricing, factorization: factorization, perturbation: perturbation,
            maxIterations: Swift.min(
                SimplexConstants.checkedRunIterations, iterationCap(rows: original.m, columns: original.n)),
            presolve: false, scaling: scaling,
            tolerances: .refined(from: tolerances, primal: tight, dual: tight, pivot: tight), conclusion: conclusion,
            rebuildSolveErrorTolerance: rebuildSolveErrorTolerance)
        // The factors of the scaling are powers of two: the copy is the problem, with nothing rounded.
        let scaled = Scaler.scale(original, mode: scaling)
        var gate = WorkGate(deadline: deadline)
        var engine = strategy.engine(on: scaled, given: original, context: context, sink: sink)
        var run = try await engine.run(
            method: .dual, warmStart: .incremental(parent: answer.basis, changes: []), cutoff: nil, iterationLimit: nil,
            gate: &gate)

        let own = Self.ownViolation(of: run, on: original, tolerances: tolerances)
        let ending = Self.pastEnding(of: run, own: own, claim: claim)
        var text: String
        switch claim {
        case .leavesAColumnOut: text = Self.notPastTheCertificateWarning(runEnded: ending)
        case .hasNoCertificate: text = Self.notPastTheClaimWarning(runEnded: ending)
        }
        var isTaken = false
        switch run.status {
        case .optimal:
            isTaken = own == nil && Self.missByTheCheck(run.x, on: original) <= 1
                && strategy.holdsWithNoTolerance(run.basis, on: scaled, isOptimal: true)
        case .unbounded:
            guard let ray = run.primalRay.flatMap({ original.wholeRay(near: $0) }) else { break }
            run.primalRay = ray
            isTaken = Self.missByTheCheck(run.x, on: original) <= 1
                && strategy.holdsWithNoTolerance(run.basis, on: scaled, isOptimal: false)
        case .infeasible:
            let rays = run.dualRay.map { ray in [ray, ray.map { -$0 }] } ?? []
            guard
                let better = rays.first(where: { ray in
                    guard original.farkasCheck(ray).certifies else { return false }
                    switch claim {
                    case .leavesAColumnOut: return !Self.leavesOutAColumn(ray, of: original)
                    case .hasNoCertificate:
                        return Self.provesWithNothingLeftOut(
                            ray, thatNoPointHolds: Self.withTheBoundsThatRowsShow(original))
                    }
                })
            else { break }
            run.dualRay = better
            isTaken = true
        default: break
        }

        var record = answer
        var warnings = run.warnings
        if isTaken {
            switch (claim, run.status) {
            case (.leavesAColumnOut, .infeasible): text = Self.betterCertificateWarning
            case (.leavesAColumnOut, _): text = Self.pointPastTheCertificateWarning
            case (.hasNoCertificate, .infeasible): text = Self.proofPastTheClaimWarning
            case (.hasNoCertificate, _): text = Self.pointPastTheClaimWarning
            }
            let (found, floorWarning) = Self.postsolvedWithRoundingFloorWarning(
                run, presolve: .identity(original), original: original, seconds: 0, warnings: [],
                infeasiblePointViolation: infeasiblePointViolation, relativeRule: tolerances,
                rayTolerance: tolerances.dualFeasibility)
            if let floorWarning {
                await sink.warn(floorWarning)
                warnings.append(floorWarning)
            }
            record = found
        }
        await sink.warn(text)
        var base = record.base
        base.seconds = secondsSince(started)
        base.warnings = answer.warnings + [text] + warnings + engine.defenseLog.warnings
        base.defenses = answer.defenses + engine.defenseLog.events
        var result = SimplexAnalysis(
            base: base, method: record.method, basis: record.basis, iterations: answer.iterations + run.iterations,
            phase1Iterations: answer.phase1Iterations + run.phase1Iterations,
            refactorizations: answer.refactorizations + run.refactorizations, degeneracy: record.degeneracy,
            primalRay: record.primalRay, dualRay: record.dualRay)
        result.postsolveChecks = answer.postsolveChecks
        result.postsolveViolation = answer.postsolveViolation
        result.postsolveRepairs = answer.postsolveRepairs
        return result
    }
}
