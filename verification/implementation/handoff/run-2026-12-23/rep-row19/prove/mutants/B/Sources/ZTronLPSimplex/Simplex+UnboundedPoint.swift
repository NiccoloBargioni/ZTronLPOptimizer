// The point and the ray that come with "unbounded" (specification v0.2 §4.1 and §13.4; repair of the findings
// `anUnboundedAnswerHasAPointThatTheCheckerAccepts` and `aModelWithAnOptimumIsNotCalledUnbounded`).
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
// The same is asked where the checker accepts the first point. Of the 1,500 models 92 were called unbounded at
// such a point, and 33 of these have an optimum over the points that the checker accepts, 28 of them as
// given: the direction crosses a row or a bound by 4e-10 of its size at the most. Only the ray is in question
// there, and a right one is proved as a rule with nothing solved again. Whole numbers do not do for that:
// where the coefficients are typed in decimals, rows cancel along a ray up to their rounding only, and 726
// of 1,000 such models have none near theirs. The ray that the basis stands for is found in twice the
// working precision instead (`hasRayWithNoTolerance(beside:from:on:)`), as its vertex is in
// `holdsWithNoTolerance(_:on:isOptimal:)`.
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

    /// Whether `row` is a multiple of `other`, as long and without a zero, with nothing rounded: the products
    /// crosswise are the same to what their rounding leaves out (`multiple_of_crosswise` in
    /// `verification/lean/BasisRay.lean`). `false` where one is too small or too large to tell.
    static func isMultiple(_ row: [Double], of other: [Double]) -> Bool {
        guard let first = row.first, let start = other.first else { return false }
        return zip(row, other).allSatisfy { value, entry in
            let (one, two) = (twoProduct(first, entry), twoProduct(value, start))
            return one.0 == two.0 && one.1 == two.1 && one.0.isFinite
                && Swift.abs(one.0) >= SimplexConstants.exactProductFloor
        }
    }

    /// Whether `lp` has a ray with no tolerance beside `ray`, the direction that a run ended with at the vertex
    /// of `basis`.
    ///
    /// The entries of `ray` are rounded, and where the coefficients are typed in decimals the ray that they stand
    /// for is as a rule none in doubles, and none in whole numbers that `CompiledLP.wholeRay(near:)` finds. It is
    /// the solution of a linear system all the same: what is outside the basis moves as it does along `ray`, or
    /// rests where that is no more than the rounding of 0 (`rayRoundings`), and the basic columns and rows move as
    /// [A −I]·d = 0 then has it. That solution is found in twice the working precision, as the vertex is in
    /// `holdsWithNoTolerance(_:on:isOptimal:)`, with factors of its own. What rests outside the basis is at exactly 0
    /// in it.
    ///
    /// It is a ray (`unbounded_of_ray_rows` in `verification/lean/RayCheck.lean`) where nothing moves towards a
    /// bound that is there and the objective falls. Every sign has to be known beyond the error of its value
    /// (`corrected(_:residual:solved:)`), and the fall beyond the rounding of its terms too. Where a sign is not
    /// known, the entry has to be 0, and a count says so (`what_rests_is_zero` in
    /// `verification/lean/BasisRay.lean`): the rows that something which moves is in, less those that are a multiple
    /// of one that rests (`isMultiple(_:of:)`), are as many as the basic columns and rows that move. Those rows alone
    /// then have a solution with 0 in the other places, and there is no second one. `false` says nothing of
    /// the problem.
    /// O(one factorization, and a pass over the stored entries and a solve for each correction).
    func hasRayWithNoTolerance(beside ray: [Double], from basis: Basis, on lp: CompiledLP) -> Bool {
        guard ray.count == lp.n, ray.allSatisfy(\.isFinite), basis.basic.count == lp.m,
            basis.status.count == lp.n + lp.m
        else { return false }
        if lp.n >= 0 { return false }
        var factor = makeFactorization(rows: lp.m)
        do throws(NumericalError) { try factor.refactor(basic: basis.basic, lp: lp) } catch { return false }
        return SimplexConstants.rayRoundings.contains { rounding in
            Self.isRay(beside: ray, from: basis, on: lp, rounding: rounding) { factor.ftran(&$0) }
        }
    }

    /// `hasRayWithNoTolerance(beside:from:on:)` where what is outside `basis` rests up to `rounding` of the largest
    /// entry of `ray`, and of the size of a row's terms along it. `solved` solves with the matrix of the basis.
    private static func isRay(
        beside ray: [Double], from basis: Basis, on lp: CompiledLP, rounding: Double, solved: (inout [Double]) -> Void
    ) -> Bool {
        let (n, m, a) = (lp.n, lp.m, lp.a)
        let (lower, upper) = (lp.xl + lp.rl, lp.xu + lp.ru)
        let largest = ray.reduce(0) { Swift.max($0, Swift.abs($1)) }
        let columns = ray.map { Swift.abs($0) > rounding * largest ? $0 : 0 }
        let along = columns + lp.compensatedRowActivity(at: columns)
        var sizes = [Double](repeating: largest, count: n) + [Double](repeating: 0, count: m)
        for j in 0..<n where columns[j] != 0 {
            for p in a.colStart[j]..<a.colStart[j + 1] {
                sizes[n + Int(a.rowIndex[p])] += Swift.abs(a.values[p] * columns[j])
            }
        }
        var d = [(high: Double, low: Double)](repeating: (0, 0), count: n + m)
        for j in 0..<n + m where basis.status[j] != .basic && Swift.abs(along[j]) > rounding * sizes[j] {
            guard along[j] > 0 ? upper[j] == .infinity : lower[j] == -.infinity else { return false }
            d[j].high = along[j]
        }

        let head = basis.basic.map(Int.init)
        let solution = corrected(
            m,
            residual: { values in
                for k in 0..<m { d[head[k]] = values[k] }
                var rows = [CompensatedSum](repeating: CompensatedSum(), count: m)
                for j in 0..<n where d[j].high != 0 {
                    for p in a.colStart[j]..<a.colStart[j + 1] {
                        rows[Int(a.rowIndex[p])].addProduct(-a.values[p], d[j].high)
                        rows[Int(a.rowIndex[p])].addProduct(-a.values[p], d[j].low)
                    }
                }
                for i in 0..<m {
                    rows[i].add(d[n + i].high)
                    rows[i].add(d[n + i].low)
                }
                return rows.map(\.value)
            }, solved: solved)
        guard let solution else { return false }
        var errors = [Double](repeating: 0, count: n + m)
        var unknown: [Int] = []
        for k in 0..<m {
            let (value, j) = (solution.values[k], head[k])
            (d[j], errors[j]) = (value, solution.errors[k])
            if Swift.abs(value.high) <= 2 * errors[j] {
                unknown.append(j)
            } else {
                guard value.high > 0 ? upper[j] == .infinity : lower[j] == -.infinity else { return false }
            }
        }

        // The rows that what moves is in, against the basic ones that move.
        var isMet = [Bool](repeating: false, count: m)
        for j in unknown { d[j] = (0, 0) }
        for j in 0..<n where d[j].high != 0 {
            for p in a.colStart[j]..<a.colStart[j + 1] where a.values[p] != 0 { isMet[Int(a.rowIndex[p])] = true }
        }
        for i in 0..<m where d[n + i].high != 0 { isMet[i] = true }
        // A multiple of a row that rests is held by it, and asks for nothing.
        let open = unknown.filter { $0 >= n && isMet[$0 - n] }
        if !open.isEmpty {
            /// The entries of row `i` in the columns that move.
            func moving(_ i: Int) -> (columns: [Int32], values: [Double]) {
                let entries = (lp.aT.colStart[i]..<lp.aT.colStart[i + 1]).filter {
                    lp.aT.values[$0] != 0 && d[Int(lp.aT.rowIndex[$0])].high != 0
                }
                return (entries.map { lp.aT.rowIndex[$0] }, entries.map { lp.aT.values[$0] })
            }
            var held: [[Int32]: [[Double]]] = [:]
            for i in 0..<m where isMet[i] && basis.status[n + i] != .basic && d[n + i].high == 0 {
                let row = moving(i)
                held[row.columns, default: []].append(row.values)
            }
            for j in open {
                let row = moving(j - n)
                if held[row.columns]?.contains(where: { isMultiple(row.values, of: $0) }) ?? false { isMet[j - n] = false }
            }
        }
        let restIsZero = isMet.count { $0 } == m - unknown.count
        guard restIsZero || unknown.allSatisfy({ lower[$0] == -.infinity && upper[$0] == .infinity })
        else { return false }

        var fall = CompensatedSum()
        var doubt = 0.0
        for j in 0..<n where lp.c[j] != 0 {
            fall.addProduct(lp.c[j], d[j].high)
            fall.addProduct(lp.c[j], d[j].low)
            let error = restIsZero && d[j].high == 0 ? 0 : errors[j]
            doubt += Swift.abs(lp.c[j]) * (3 * error + Double.ulpOfOne * Swift.abs(d[j].high))
        }
        return fall.value < -doubt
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

    /// How the warnings of the runs with the costs begin. `miss` is what the point of the answer misses, in shares of
    /// what the checker allows: up to 1 it is the ray alone that is in question.
    private static func behindTheRay(_ miss: Double) -> String {
        if miss > 1 { return checkRefusesThePoint(miss) + rayIsNoProof }
        return "the checker accepts the point of \"unbounded\", which may miss a bound or a row by "
            + "\(SimplexConstants.checkTolerance) of the bound, but its ray holds within a tolerance, and nothing shows that "
            + "it holds with none: the problem was solved on from the basis of that answer with its costs and smaller "
            + "pivots, "
    }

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

    /// The warning of a solve that was unbounded by a ray that proves nothing, at a point that misses a bound or a
    /// row by `miss` times what the checker allows, and whose answer is that of a run with the costs and with
    /// every bound moved out by `share` of that: an optimum, or a point beside a ray in whole numbers. Its
    /// point misses one by `left` times that. Where the checker accepts the first point, the answer keeps it and has
    /// the ray alone from that run.
    static func behindTheRayWarning(
        _ miss: Double, boundsMovedOutBy share: Double, left: Double, isOptimal: Bool
    ) -> String {
        let ending: String
        if isOptimal {
            ending = "and the answer is the optimum of that run, whose basis holds with no tolerance and whose point misses "
                + "one by \(left) times that"
        } else if miss > 1 {
            ending = "and the answer has the point of that run, which misses one by \(left) times that, and its ray, which "
                + "holds with no tolerance"
        } else {
            ending = "and the answer is as it was but for its ray, which is that run's: beside it is one that holds with no "
                + "tolerance"
        }
        return behindTheRay(miss)
            + (share > 0
                ? "with every bound moved out by \(share) of it because no answer on the bounds as given holds with no "
                    + "tolerance, " : "")
            + ending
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
    /// the costs, because there is an accepted point and the ray proves nothing. The claim can be right: where
    /// the checker accepts the point, the warning says no more than that nothing proves it.
    static func notProvedWarning(_ miss: Double, runEnded ending: String, pointWasFound: Bool) -> String {
        (pointWasFound ? behindTheRay(miss) : checkRefusesThePoint(miss))
            + "and the last run ended \(ending); the answer is as it was, and "
            + (miss > 1 ? "is not proved" : "the claim is not proved")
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

    /// `answer`, an "unbounded" of a solve of `original`. It comes back as it is, and nothing is solved again, where
    /// the checker of specification v0.2 §13.4 accepts its point and a ray that holds with no tolerance is beside
    /// its own: one in whole numbers (`CompiledLP.wholeRay(near:)`), or the one that its basis stands for
    /// (`hasRayWithNoTolerance(beside:from:on:)`). Everywhere else it has what is proved in its place, if
    /// anything is:
    /// - "unbounded" at a point that the checker accepts, beside a ray that holds with no tolerance. Behind a
    ///   refused point only one in whole numbers counts. An accepted one stays the answer's, which then has the
    ///   ray of a later run;
    /// - "optimal" at a point that the checker accepts, from a basis that holds with no tolerance
    ///   (`holdsWithNoTolerance(_:on:isOptimal:)`) on the problem that was solved: `original`, or `original` with
    ///   every bound moved out by less than the checker allows. An optimum there says that the problem has one
    ///   over the points that the checker accepts: which columns improve does not depend on where a bound is;
    /// - "infeasible", where a certificate proves that there is no point with every side and every bound moved
    ///   out by all that the checker allows (`proofThatNonePasses(_:on:exactZeros:)`).
    ///
    /// In every other case the answer is as it was, its status, its ray and its point, and a warning says that it
    /// is not proved. A refused point goes on being refused.
    ///
    /// Behind a refused point the dual method first looks for one, with every cost at zero and under the same
    /// deadline, with the caller's scaling and then without. It starts from the basis of the answer, then from
    /// the one that the run before ended with, and after a run that failed from none. The point of a run is
    /// taken if the checker accepts it on `original` (`missByTheCheck`), however the run ended: nothing else is
    /// asked of a point. The answer can stand for a problem that no point holds, by less than the limit. A run
    /// then ends in a certificate, and the next has every bound moved out: by twice the share that undoes the
    /// certificate (`shareThatUndoes`), or half of the way to the most that leaves the run its own tolerance
    /// within the limit, if that is less. Where a certificate gives no such share, and after a run that ended
    /// with neither, the next run is the one without scaling, and after that the one at that most.
    ///
    /// A ray in whole numbers beside the answer's settles the rest. Where there is none, the primal method goes on
    /// from the point with the costs, scaled as the run that found it, or as the caller asks from the
    /// answer's own where the checker accepts that, with pivots down to
    /// `behindTheRayPivot`: on the bounds as given, then with every bound moved out as for the point, then by
    /// that most. The first of these runs that ends in one of the answers above has the last word. A vertex with
    /// entries of 1e7 can miss the limit by the rounding of its entries alone, though its basis holds. It is
    /// another one where the bounds are moved by another share: then half and a quarter of that most are
    /// tried as well.
    ///
    /// Each way has one warning, which says what was in question, and the record counts the work of all runs:
    /// at most `checkedRuns` without the costs and five with them. A problem that arrived with scale factors is
    /// not measured, nor one whose caller set a tolerance as wide as the limit, as in `withinTheCheck`.
    func unboundedWithinTheCheck(
        _ answer: SimplexAnalysis, on original: CompiledLP, context: SolveContext, sink: EventSink,
        started: UInt64, deadline: Deadline
    ) async throws -> SimplexAnalysis {
        guard case .unbounded = answer.status, let point = answer.primal, original.scaling == nil,
            tolerances.primalFeasibility < SimplexConstants.checkTolerance
        else { return answer }
        let miss = Self.missByTheCheck(point, on: original)
        guard miss.isFinite else { return answer }
        let ray = answer.primalRay.flatMap { original.wholeRay(near: $0) }
        let isAccepted = miss <= 1
        /// Whether `ray`, of the vertex of `basis`, is beside one that proves the claim at the answer's own point.
        func proves(_ ray: [Double]?, from basis: Basis) -> Bool {
            guard isAccepted, let ray else { return false }
            return hasRayWithNoTolerance(beside: ray, from: basis, on: original)
        }
        if isAccepted, ray != nil || proves(answer.primalRay, from: answer.basis) { return answer }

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

        let costless = original.withObjective([Double](repeating: 0, count: original.n))
        var share = 0.0
        var start: Basis? = answer.basis
        // Where the checker accepts the point of the answer, only its ray is in question.
        var found: Basis? = isAccepted ? answer.basis : nil
        var ending = ""
        var taken: (run: SimplexOutcome, text: String)? = nil
        for _ in 0..<(isAccepted ? 0 : SimplexConstants.checkedRuns) {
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

        // An accepted point, and no ray beside it that proves the claim.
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
                    run.primalRay = ray ?? (proves(run.primalRay, from: run.basis) ? run.primalRay : nil)
                    isProved = (isAccepted || left <= 1) && run.primalRay != nil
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
        var laterRay: [Double]? = nil
        if let taken, isAccepted, case .unbounded = taken.run.status {
            // A ray is one from every point: the answer keeps its own.
            laterRay = taken.run.primalRay
        } else if let taken {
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
            primalRay: laterRay ?? record.primalRay, dualRay: record.dualRay)
        result.postsolveChecks = answer.postsolveChecks
        result.postsolveViolation = answer.postsolveViolation
        result.postsolveRepairs = answer.postsolveRepairs
        return result
    }
}
