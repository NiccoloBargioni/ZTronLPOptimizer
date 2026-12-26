// Feasibility Jump (specification v0.2 §8.3): a local search for a feasible point that solves
// no LP, after Luteberget and Sartor (2023).

import ZTronLPCore
import ZTronLPNumerics

/// The state of one run of Feasibility Jump on a problem: a value for every column, inside its
/// bounds and integral on the integer columns.
struct FeasibilityJump: Sendable {
    /// The problem the run works on.
    let lp: CompiledLP
    /// The tolerances the run measures with.
    let tolerances: Tolerances
    /// Whether column j is an integer column.
    let isInteger: [Bool]
    /// The current value of every column.
    private(set) var values: [Double]
    /// The activity a_i·x of every row at the current values.
    private(set) var activity: [Double]
    /// The weight of every row. Whoever changes a weight keeps `weightedViolation` current, or
    /// calls `refreshTotals()` afterwards.
    var weights: [Double]
    /// The rows that are violated at the current values, those whose violation is above the
    /// feasibility tolerance, in no particular order. That no row is violated is read from
    /// here (`violatedRows.isEmpty`), not from `weightedViolation`.
    private(set) var violatedRows: [Int]
    /// Where row i stands in `violatedRows`; -1 when it is not violated.
    private(set) var violatedPosition: [Int]
    /// The work done so far, in stored entries of the matrix visited.
    private(set) var work: Int
    /// Σ w_i·violation_i over every row, at the current values and weights, each violation
    /// as it is. It need not be 0 when no row is violated: a row within the feasibility
    /// tolerance of its sides is not violated and still adds its distance.
    private(set) var weightedViolation: Double
    /// c·x at the current values, in the minimization form and without the constant.
    private(set) var objective: Double
    /// Σ violation_i over every row at the current values: `weightedViolation` as it would be
    /// with every weight at 1. `move(column:to:)` keeps it along the moved column, in the
    /// pass that keeps `weightedViolation`, so it costs no work of its own and carries
    /// rounding as that total does; no weight enters it, so a bump or a rescaling of the
    /// weights leaves it as it is.
    private(set) var unitViolation: Double
    /// The lowest `unitViolation` a run has seen: that of the start, and after every step of
    /// `run(budget:gate:)` the lower of it and the current one.
    private(set) var bestUnitViolation: Double
    /// What `work` was when `bestUnitViolation` was last lowered; at the start, the work of
    /// the start.
    private(set) var workAtBest: Int
    /// The weight of the objective beside the rows' violations.
    var objectiveWeight: Double
    /// What a violated row's weight grows by at the next local minimum.
    var increment: Double
    /// The run's generator: every random choice of the run is drawn from it.
    var generator: SplitMix64
    /// The jump value of every column as `recompute(column:)` last stored it: the value of
    /// `jumpValue(integer:)` for an integer column and of `jumpValue(continuous:)` for any
    /// other, at the values, weights and objective weight of that call. Nothing else writes
    /// it: a column that was never recomputed has its start value here, and a column is out
    /// of date once a column that shares a row with it has moved, a weight of one of its rows
    /// has changed, or the objective weight has.
    private(set) var jumpValue: [Double]
    /// For every column, what `weightedViolation + objectiveWeight·objective` would fall by if
    /// the column moved to its jump value, as `recompute(column:)` last stored it; 0 for a
    /// column that was never recomputed. It is current when the jump value is.
    private(set) var score: [Double]
    /// The columns whose stored score is positive, each once. `recompute(column:)` keeps the
    /// list: a column enters at the end when its score becomes positive, and one that leaves
    /// gives its place to the last. The order is therefore that of the run's history: it
    /// depends on the calls made and on nothing else, and it is not sorted.
    private(set) var good: [Int]
    /// Where column j stands in `good`; -1 when its stored score is not positive.
    private(set) var goodPosition: [Int]
    /// The point of the last local minimum at which no row was violated, as it was then;
    /// `nil` while there has been none. `bumpWeights()` stores it.
    private(set) var candidate: Candidate?
    /// The candidates `run(budget:gate:)` has kept, in the order found: the first candidate
    /// of the run, and after it every one whose objective improves on the last kept
    /// (`improves(_:on:)`). The objectives fall along the list, so the last is the best.
    private(set) var candidates: [Candidate]
    /// The columns that have moved since `bestUnitViolation` was last lowered, or since the
    /// start, each once, with the value each had then (`bestJournalValues`, place for place).
    private var bestJournalColumns: [Int]
    /// The values of the columns of `bestJournalColumns` at the best point.
    private var bestJournalValues: [Double]
    /// For every column, the number `bestSerial` had when the column was last put in the
    /// journal; 0 when it never was.
    private var bestStamp: [Int]
    /// The number of the journal in use; it starts at 1 and grows by 1 when the best is lowered.
    private var bestSerial: Int
    /// Whether `step()` has been called: its first call recomputes every column.
    private var started: Bool
    /// The number of the pass that last recomputed column j while it walked rows; a pass is
    /// one walk over a set of rows that recomputes each of their columns once.
    private var recomputedInPass: [Int]
    /// The number of the current pass; it grows by 1 when a pass begins.
    private var pass: Int
    /// The breakpoints of the column `breakpoints(column:)` was last called for, in no
    /// particular order until a jump value sorts them. The buffer has room for two ends of
    /// every entry of the longest column from the start, so filling it allocates nothing.
    private(set) var breakpointBuffer: [Breakpoint]
    /// The slope of that column's function to the left of all its breakpoints.
    private(set) var baseSlope: Double

    /// A point at which no row is violated: the value of every column, and c·x there in the
    /// minimization form and without the constant, summed over the columns in their order
    /// when the point was stored.
    struct Candidate: Sendable, Equatable {
        /// The value of every column.
        let values: [Double]
        /// c·x of `values`, without the constant of the objective.
        let objective: Double
    }

    /// What one step of a run did.
    enum Step: Sendable, Hashable {
        /// A column moved to its jump value.
        case moved
        /// No column was good and a row was violated: the weights of the violated rows grew.
        case bumped
        /// No column was good and no row was violated: the point was stored as a candidate
        /// and the objective weight grew.
        case candidate
    }

    /// Why a run ended.
    enum RunEnd: Sendable, Hashable {
        /// The work reached the run's budget.
        case budget
        /// More than a quarter of the budget was spent since the violation at unit weights
        /// was last lower than ever before in the run.
        case stalled
        /// The gate signalled a stop: a cancellation, a raised flag or a deadline.
        case stopped
    }

    /// One run of a search: its index, the work it did, the start included, and why it ended.
    struct RunRecord: Sendable, Equatable {
        /// The run's index: 0 for the first run of a search, and one more for every restart.
        let index: Int
        /// The run's `work` when it ended.
        let work: Int
        /// Why the run ended.
        let end: RunEnd
    }

    /// What a search did: the candidates it kept, the best first, and its runs in the order
    /// it made them.
    struct SearchRecord: Sendable, Equatable {
        /// The candidates kept, in the order of their objectives, the lowest first: each
        /// improves on the one after it (`improves(_:on:)`), so no two are as good, and each
        /// was found before the one in front of it.
        var candidates: [Candidate]
        /// The runs made.
        var runs: [RunRecord]
    }

    /// How many columns a move is chosen among.
    static var samples: Int { BranchAndBoundConstants.feasibilityJumpSamples }
    /// The probability that a move takes the first column drawn.
    static var randomMoveProbability: Double { BranchAndBoundConstants.feasibilityJumpRandomMoveProbability }
    /// What `increment` is multiplied by at every local minimum.
    static var incrementGrowth: Double { BranchAndBoundConstants.feasibilityJumpIncrementGrowth }
    /// The weight above which all the weights are rescaled.
    static var weightLimit: Double { BranchAndBoundConstants.feasibilityJumpWeightLimit }
    /// What a rescaling multiplies the weights by.
    static var weightRescale: Double { BranchAndBoundConstants.feasibilityJumpWeightRescale }
    /// The work a search of effort 1 may do on a problem without a stored entry.
    static var baseWork: Int { BranchAndBoundConstants.feasibilityJumpBaseWork }
    /// The work a search of effort 1 may do more for every stored entry of the matrix.
    static var workPerNonzero: Int { BranchAndBoundConstants.feasibilityJumpWorkPerNonzero }
    /// What a candidate's objective must be lower by than the best kept, relative to its own
    /// magnitude or to 1, to be kept.
    static var minimumImprovement: Double { BranchAndBoundConstants.feasibilityJumpMinimumImprovement }
    /// The part of its budget a run may spend without progress: the budget divided by this.
    static var stallDivisor: Int { BranchAndBoundConstants.feasibilityJumpStallDivisor }
    /// The work after which a run makes its gate look at the clock and the stop flag.
    static var checkInterval: Int { BranchAndBoundConstants.feasibilityJumpCheckInterval }

    /// The most that one `step()` adds to `work` when no column of `lp.a` has two stored
    /// entries in one row, which is true of every matrix built by `SparseCSC.fromTriplets`
    /// or by `compile`: the columns a move draws, the columns and the rows once each for a
    /// candidate and a rescaling, and four passes over the stored entries (the first step's
    /// recomputation of every column, the rows walked, the columns recomputed, and a
    /// rescaling's recomputation). With D the most stored entries a column has in one row,
    /// the bound is samples + n + m + (3 + D)·nnz (`verification/lean/FeasibilityJumpWork.lean`,
    /// `step_le_D`; `dup_counterexample` is a column that repeats a row and passes this limit).
    var stepWorkLimit: Int { Self.samples + lp.n + lp.m + 4 * lp.nnz }

    /// A run on `lp`, the one of index `run` under `seed`: its generator starts from
    /// `seed ^ (run &* 0x9E37_79B9_7F4A_7C15)`, so equal seeds and indices draw equal numbers.
    /// Each column starts at its entry of `start` moved into the column's bounds,
    /// or, when `start` is `nil` or the entry is not a finite number, at the bound nearer zero
    /// (the lower one when both are as near; 0 for a free column). The value of an integer
    /// column is then rounded to the nearest integer and moved between the integers next inside
    /// its bounds; when no integer lies between the bounds it is the one below the upper bound.
    ///
    /// - Precondition: a given `start` has one entry for each column.
    init(lp: CompiledLP, tolerances: Tolerances, seed: UInt64, run: Int, start: [Double]? = nil) {
        precondition(start == nil || start?.count == lp.n, "a start point must have one entry for each column")
        self.lp = lp
        self.tolerances = tolerances
        isInteger = lp.integerMask()
        var values = [Double](repeating: 0, count: lp.n)
        for j in 0..<lp.n {
            let lower = lp.xl[j]
            let upper = lp.xu[j]
            var value = Self.boundNearerZero(lower, upper)
            if let given = start?[j], given.isFinite { value = Swift.min(Swift.max(given, lower), upper) }
            if isInteger[j] {
                value = Swift.min(Swift.max(value.rounded(), lower.rounded(.up)), upper.rounded(.down))
            }
            values[j] = value
        }
        self.values = values
        // Row i of the matrix is column i of the transpose, its columns ascending.
        let rows = lp.aT
        var activity = [Double](repeating: 0, count: lp.m)
        for i in 0..<lp.m {
            var sum = 0.0
            for p in rows.colStart[i]..<rows.colStart[i + 1] { sum += rows.values[p] * values[Int(rows.rowIndex[p])] }
            activity[i] = sum
        }
        self.activity = activity
        weights = [Double](repeating: 1, count: lp.m)
        violatedRows = []
        violatedPosition = [Int](repeating: -1, count: lp.m)
        work = lp.nnz
        weightedViolation = 0
        objective = 0
        unitViolation = 0
        bestUnitViolation = 0
        workAtBest = work
        objectiveWeight = 0
        increment = 1
        generator = SplitMix64(state: seed ^ (UInt64(truncatingIfNeeded: run) &* SplitMix64.step))
        jumpValue = values
        score = [Double](repeating: 0, count: lp.n)
        good = []
        goodPosition = [Int](repeating: -1, count: lp.n)
        candidate = nil
        candidates = []
        bestJournalColumns = []
        bestJournalValues = []
        bestStamp = [Int](repeating: 0, count: lp.n)
        bestSerial = 1
        started = false
        recomputedInPass = [Int](repeating: 0, count: lp.n)
        pass = 0
        var longest = 0
        for j in 0..<lp.n { longest = Swift.max(longest, lp.a.count(inColumn: j)) }
        breakpointBuffer = []
        breakpointBuffer.reserveCapacity(2 * longest)
        baseSlope = 0
        for i in 0..<lp.m { noteViolation(row: i) }
        refreshTotals()
        bestUnitViolation = unitViolation
    }

    /// Takes steps (`step()`) until one of three things ends the run, and says which.
    ///
    /// - The work: no step begins once `work` has reached `budget`. A step is not cut short,
    ///   so `work` at return is below `budget + stepWorkLimit` when no column has two stored
    ///   entries in one row and the budget is above −(samples + n + m + 3·nnz); when the
    ///   start alone has used the budget up, or the budget is 0 or below, no step is taken.
    /// - A stop: the gate is asked before every step, and a signal it throws ends the run
    ///   there. `gate.tick()` asks it; the gate counts those calls and reads the clock only
    ///   every so many of them, more the cheaper the last ones were. So once `checkInterval`
    ///   work has been done since the gate was last made to look, or since the run began, the
    ///   work of building its start included, `gate.check()` makes it look whatever its count. That the
    ///   run then does less than `checkInterval` work and one step more between two looks is
    ///   what the rule is for; it is not proved (§13.17 item 54 (k)). A step is not cut short. The signal is not thrown on and the state is
    ///   that of the last step.
    /// - No progress: after every step the violation at unit weights (`unitViolation`) is
    ///   compared with the lowest the run has seen, and a lower one becomes the new best.
    ///   No step begins once more than `budget / stallDivisor` work has been done since the
    ///   best was last lowered, or since the start when it never was.
    ///
    /// A step that stores a candidate adds it to `candidates` when it is the run's first or
    /// improves on the last one kept (`improves(_:on:)`); `bestPoint()` is the point of the
    /// best violation at unit weights. Every step adds at least 1 to `work`, so the run ends
    /// whatever the problem. The run reads no clock itself.
    @discardableResult
    mutating func run(budget: Int, gate: inout WorkGate) async -> RunEnd {
        let patience = budget / Self.stallDivisor
        // What `work` was when the gate was last made to look; the start's work counts.
        var checkedAt = 0
        while work < budget {
            if work - workAtBest > patience { return .stalled }
            do {
                if work - checkedAt >= Self.checkInterval {
                    checkedAt = work
                    try await gate.check()
                } else {
                    try await gate.tick()
                }
            } catch { return .stopped }
            let kind = step()
            if unitViolation < bestUnitViolation {
                bestUnitViolation = unitViolation
                workAtBest = work
                bestSerial += 1
                bestJournalColumns.removeAll(keepingCapacity: true)
                bestJournalValues.removeAll(keepingCapacity: true)
            }
            if kind == .candidate, let found = candidate,
                Self.improves(found.objective, on: candidates.last?.objective ?? .infinity)
            {
                candidates.append(found)
            }
        }
        return .budget
    }

    /// The point at which `unitViolation` was lowest: the values the columns had when
    /// `run(budget:gate:)` last lowered `bestUnitViolation`, and the start point when it
    /// never did. It is the current point with every column that has moved since put back,
    /// which `move(column:to:)` notes once for each such column, so reading it visits each
    /// column once and a move pays a constant for it.
    func bestPoint() -> [Double] {
        var point = values
        for k in bestJournalColumns.indices { point[bestJournalColumns[k]] = bestJournalValues[k] }
        return point
    }

    /// Whether a candidate of objective `objective` is kept beside one of objective `best`:
    /// when it is lower by more than `minimumImprovement` times the larger of 1 and its own
    /// magnitude. Any finite objective improves on `+∞`, which stands for no candidate. The
    /// objectives compared are those of candidates, each the cost of its own point.
    static func improves(_ objective: Double, on best: Double) -> Bool {
        (best - objective) / Swift.max(1, abs(objective)) > minimumImprovement
    }

    /// The work a search of effort `effort` may do on `lp`: `effort × (baseWork +
    /// workPerNonzero·nnz)`, rounded toward 0; 0 when that is below 1 or `effort` is not a
    /// number, and the largest integer when it is beyond the integers.
    static func budget(lp: CompiledLP, effort: Double) -> Int {
        let units = effort * Double(baseWork + workPerNonzero * lp.nnz)
        guard units >= 1 else { return 0 }
        return units < Double(Int.max) ? Int(units) : Int.max
    }

    /// The candidates a search finds on `lp`, the best first: those of `searchRecord`, which
    /// describes the search. Each has passed `IncumbentRule.admits` on `lp`.
    static func search(
        lp: CompiledLP, tolerances: Tolerances = .default, seed: UInt64, effort: Double, gate: inout WorkGate
    ) async -> [Candidate] {
        await searchRecord(lp: lp, tolerances: tolerances, seed: seed, effort: effort, gate: &gate).candidates
    }

    /// Runs Feasibility Jump on `lp` until `budget(lp:effort:)` work is done, in one run
    /// after another, and returns the candidates kept and the runs made.
    ///
    /// Run 0 starts from the default start point. Run r ≥ 1 is a new run of index r, so with
    /// every weight at 1, the objective weight at 0 and its own generator, started from the
    /// best point of run r − 1: the last candidate that run kept, its best, or, when it kept
    /// none, the point of its lowest violation at unit weights (`bestPoint()`). Each run is
    /// given what the runs before it left of the budget, its start's work included, and ends
    /// as `run(budget:gate:)` says; so the work of all runs is at least the budget, unless a
    /// stop ends the search, and below the budget plus `stepWorkLimit` when no column of
    /// `lp.a` has two stored entries in one row. A run costs at least 1 work unless it is
    /// stopped, so the search ends.
    ///
    /// A candidate of a run is kept when it improves on every candidate kept before it, in
    /// this run or an earlier one (`improves(_:on:)`), and `IncumbentRule.admits` holds for
    /// its point on `lp` at the feasibility tolerance of `tolerances`. A restart finds its
    /// start point again and it is not kept twice; a point the rule refuses is dropped and
    /// does not raise the bar of later runs; within its own run it does, and the next run
    /// starts from it when it was its run's last kept candidate. The rule is asked once for
    /// each candidate
    /// that improves, and its pass over the matrix is not counted in any run's work. The
    /// candidates are returned in the order of their objectives, the lowest first, which is
    /// the reverse of the order found.
    ///
    /// A stop signal of the gate ends the run it arrives in and the search with it; what was
    /// kept until then is returned. With a budget of 0 no run is made. The result depends on
    /// the problem, the tolerances, the seed and the effort, and, through the moment of a
    /// stop alone, on the gate.
    static func searchRecord(
        lp: CompiledLP, tolerances: Tolerances = .default, seed: UInt64, effort: Double, gate: inout WorkGate
    ) async -> SearchRecord {
        var record = SearchRecord(candidates: [], runs: [])
        var remaining = budget(lp: lp, effort: effort)
        var start: [Double]? = nil
        var best = Double.infinity
        var index = 0
        while remaining > 0 {
            var engine = FeasibilityJump(lp: lp, tolerances: tolerances, seed: seed, run: index, start: start)
            let end = await engine.run(budget: remaining, gate: &gate)
            record.runs.append(RunRecord(index: index, work: engine.work, end: end))
            for found in engine.candidates
            where improves(found.objective, on: best)
                && IncumbentRule.admits(found.values, on: lp, feasibility: tolerances.primalFeasibility)
            {
                record.candidates.append(found)
                best = found.objective
            }
            if end == .stopped { break }
            remaining -= engine.work
            start = engine.candidates.last?.values ?? engine.bestPoint()
            index += 1
        }
        record.candidates.reverse()
        return record
    }

    /// Computes `weightedViolation`, `unitViolation` and `objective` anew from the values,
    /// the activities and the weights: the first two over every row, violated or not, the
    /// third over every column.
    mutating func refreshTotals() {
        var violation = 0.0
        var unit = 0.0
        for i in 0..<lp.m {
            let distance = self.violation(row: i)
            violation += weights[i] * distance
            unit += distance
        }
        weightedViolation = violation
        unitViolation = unit
        var cost = 0.0
        for j in 0..<lp.n { cost += lp.c[j] * values[j] }
        objective = cost
    }

    /// Gives column `column` the value `value` and brings the activities, the list of violated
    /// rows and the two totals up to date along the column: the activity of each of its rows
    /// changes by the entry times the change of the value, `weightedViolation` by the row's
    /// weight times the change of its violation, `unitViolation` by that change, and
    /// `objective` by the cost times the change of the value. The value the column had is
    /// noted for `bestPoint()` when this is the column's first move since the best point.
    /// `work` grows by the column's stored entries. The value is taken as it is: keeping it
    /// inside the bounds, and integral on an integer column, is the caller's part.
    mutating func move(column: Int, to value: Double) {
        let delta = value - values[column]
        if bestStamp[column] != bestSerial {
            bestStamp[column] = bestSerial
            bestJournalColumns.append(column)
            bestJournalValues.append(values[column])
        }
        values[column] = value
        objective += lp.c[column] * delta
        let entries = lp.a.range(ofColumn: column)
        for p in entries {
            let row = Int(lp.a.rowIndex[p])
            let before = violation(row: row)
            activity[row] += lp.a.values[p] * delta
            let change = violation(row: row) - before
            weightedViolation += weights[row] * change
            unitViolation += change
            noteViolation(row: row)
        }
        work += entries.count
    }

    /// Gives column `column` the value `value` as `move(column:to:)` does, and then recomputes
    /// the jump value and the score of every column the move can have put out of date: the
    /// moved column, and every column of each of its rows. A stored score is computed from
    /// the column's own value and bounds, the activities and the weights of the column's own
    /// rows, and the objective weight, and from nothing else (`recompute(column:)`); a move
    /// changes the moved column's value and the activities of its rows alone. So when every
    /// stored jump value and score was current before the call, every one is current after
    /// it. A move that leaves the value as it is changes no activity, and nothing is
    /// recomputed.
    ///
    /// A column that stands in several of the rows is recomputed once. `work` grows by what
    /// the move adds, by the stored entries of each row walked, and by what each
    /// recomputation adds.
    mutating func jump(column: Int, to value: Double) {
        let stays = value == values[column]
        move(column: column, to: value)
        if stays { return }
        pass += 1
        recomputedInPass[column] = pass
        recompute(column: column)
        for p in lp.a.range(ofColumn: column) { recomputeColumns(ofRow: Int(lp.a.rowIndex[p])) }
    }

    /// One step of the run. When a column is good, the one `sampleMove()` returns moves to
    /// its stored jump value (`jump(column:to:)`), and the step is `moved`. Otherwise the
    /// point is a local minimum and `bumpWeights()` handles it: the step is `bumped` when a
    /// row is violated and `candidate` when none is, and `candidate` then holds the point.
    /// After a bump no move is forced: the next step moves a column if one became good.
    ///
    /// The first step of a run recomputes every column before anything else, so that the
    /// stored jump values and scores are current from then on, as long as the columns move
    /// and the weights change through `step()`, `jump(column:to:)` and `bumpWeights()` alone.
    ///
    /// Every step adds at least 1 to `work`: a move draws at least one column, and
    /// `bumpWeights()` counts 1 for its call. A caller that ends a run on `work` therefore
    /// ends it, whatever the problem. The step itself looks at no budget and no deadline.
    mutating func step() -> Step {
        if !started {
            started = true
            for column in 0..<lp.n { recompute(column: column) }
        }
        if let column = sampleMove() {
            jump(column: column, to: jumpValue[column])
            return .moved
        }
        let feasible = violatedRows.isEmpty
        bumpWeights()
        return feasible ? .candidate : .bumped
    }

    /// What a local minimum, a point where no column is good, does to the weights.
    ///
    /// With a violated row: the weight of every violated row grows by `increment`.
    /// `weightedViolation` follows each weight, and every column of a violated row is
    /// recomputed once all the weights are written, a column of several such rows once: a
    /// weight enters the scores of its row's columns and of no other.
    ///
    /// With no violated row (`violatedRows.isEmpty`) the point is a candidate: its values and
    /// its cost c·x, summed anew over the columns and not read from the running `objective`
    /// (which keeps the rounding of every move made), are stored as `candidate`, in place of
    /// the one stored before,
    /// `objectiveWeight` grows by `increment`, and every column is recomputed, since the
    /// objective weight enters every score.
    ///
    /// Either way `increment` is then multiplied by `incrementGrowth`, and stored jump values
    /// and scores that were current before the call are current after it. When a weight this
    /// call raised, a row's or the objective's, is above `weightLimit`, every weight,
    /// `increment`, `objectiveWeight` and `weightedViolation` are multiplied by
    /// `weightRescale` after that, and every column is recomputed.
    ///
    /// `work` grows by 1 for the call; by the stored entries of each violated row, or by the
    /// number of columns for a candidate; by what each recomputation adds; and by the number
    /// of rows more when the weights are rescaled. The 1 is what makes a call cost work when
    /// no violated row has an entry, or when there is no column.
    mutating func bumpWeights() {
        work += 1
        pass += 1
        var rescale = false
        if violatedRows.isEmpty {
            var cost = 0.0
            for column in 0..<lp.n { cost += lp.c[column] * values[column] }
            candidate = Candidate(values: values, objective: cost)
            objectiveWeight += increment
            rescale = objectiveWeight > Self.weightLimit
            work += lp.n
            for column in 0..<lp.n { recompute(column: column) }
        }
        for row in violatedRows {
            weights[row] += increment
            weightedViolation += increment * violation(row: row)
            if weights[row] > Self.weightLimit { rescale = true }
        }
        for row in violatedRows { recomputeColumns(ofRow: row) }
        increment *= Self.incrementGrowth
        if rescale { rescaleWeights() }
    }

    /// Multiplies every weight, `increment`, `objectiveWeight` and `weightedViolation` by
    /// `weightRescale`, and recomputes every column: the scores are computed anew from the
    /// scaled weights, not scaled. `work` grows by the number of rows and by what the
    /// recomputations add.
    private mutating func rescaleWeights() {
        let scale = Self.weightRescale
        for row in 0..<lp.m { weights[row] *= scale }
        increment *= scale
        objectiveWeight *= scale
        weightedViolation *= scale
        work += lp.m
        for column in 0..<lp.n { recompute(column: column) }
    }

    /// Recomputes every column with an entry in row `row` that the current pass has not
    /// recomputed yet, and marks it as recomputed in the pass. `work` grows by the row's
    /// stored entries and by what each recomputation adds.
    private mutating func recomputeColumns(ofRow row: Int) {
        let entries = lp.aT.colStart[row]..<lp.aT.colStart[row + 1]
        for p in entries {
            let column = Int(lp.aT.rowIndex[p])
            if recomputedInPass[column] == pass { continue }
            recomputedInPass[column] = pass
            recompute(column: column)
        }
        work += entries.count
    }

    /// How far the activity of row `row` is outside the row's sides at the current values:
    /// max(rl − activity, activity − ru, 0), as it is. In a column's value it is the larger
    /// of three affine functions, so it is convex. A row is violated, and in `violatedRows`,
    /// exactly when this is above the feasibility tolerance.
    func violation(row: Int) -> Double {
        Swift.max(lp.rl[row] - activity[row], activity[row] - lp.ru[row], 0)
    }

    /// The values of a column for which row `row` holds while every other column keeps its
    /// value, as the two ends of a closed interval; an end is infinite where the row has no
    /// side to give it. `entry` is the place of the column's entry in the row as `lp.aT`
    /// stores it. With `rest` the row's activity without the column and a the entry, the ends
    /// are (rl − rest)/a and (ru − rest)/a, in this order for a positive entry and swapped for
    /// a negative one (`verification/lean/FeasibilityJump.lean`, `A_interval`).
    func rowInterval(row: Int, entry: Int) -> (lo: Double, hi: Double) {
        interval(row: row, coefficient: lp.aT.values[entry], column: Int(lp.aT.rowIndex[entry]))
    }

    /// The interval of `rowInterval(row:entry:)` for the entry `coefficient` of column `column`
    /// in row `row`. An entry that is 0 leaves the row as it is whatever the column's value:
    /// the interval is then the whole line when the row holds and the empty one, (+∞, −∞),
    /// when it does not, and has no finite end either way.
    private func interval(row: Int, coefficient: Double, column: Int) -> (lo: Double, hi: Double) {
        let rest = activity[row] - coefficient * values[column]
        if coefficient > 0 { return ((lp.rl[row] - rest) / coefficient, (lp.ru[row] - rest) / coefficient) }
        if coefficient < 0 { return ((lp.ru[row] - rest) / coefficient, (lp.rl[row] - rest) / coefficient) }
        return lp.rl[row] <= rest && rest <= lp.ru[row] ? (-.infinity, .infinity) : (.infinity, -.infinity)
    }

    /// Collects the breakpoints of column `column` into `breakpointBuffer`, replacing what it
    /// held, and sets `baseSlope`. The column's function is that of its value v alone,
    /// objectiveWeight·c·v + Σ w_i·violation_i(v) over the column's rows, every other column
    /// staying where it is. Row i adds w_i·abs(a_i) times the distance of v from the row's
    /// interval, so the slope rises by w_i·abs(a_i) at each finite end of that interval, and to
    /// the left of every end it is objectiveWeight·c minus those products over the rows with
    /// a finite lower end (`verification/lean/FeasibilityJump.lean`, `B_model`, `B_jump` and
    /// `C3_base`). That holds for a row whose sides are in order. A row with its lower side
    /// above its upper one gives its two ends like any other, the lower end above the upper
    /// one, and is then counted by the sum of the distances from its two ends, which is not
    /// its violation between them.
    mutating func breakpoints(column: Int) {
        breakpointBuffer.removeAll(keepingCapacity: true)
        var slope = objectiveWeight * lp.c[column]
        for p in lp.a.range(ofColumn: column) {
            let row = Int(lp.a.rowIndex[p])
            let coefficient = lp.a.values[p]
            let ends = interval(row: row, coefficient: coefficient, column: column)
            let change = weights[row] * abs(coefficient)
            if ends.lo.isFinite {
                slope -= change
                breakpointBuffer.append(Breakpoint(value: ends.lo, slope: change))
            }
            if ends.hi.isFinite { breakpointBuffer.append(Breakpoint(value: ends.hi, slope: change)) }
        }
        baseSlope = slope
    }

    /// The value of column `column` between its bounds at which the column's function (the one
    /// of `breakpoints(column:)`) is least, the column taken as continuous. The bounds are
    /// those of `bounds(ofColumn:)`. The breakpoints are sorted and the slope is followed
    /// from the lower bound upward: the value is the first point, the lower bound or a
    /// breakpoint, to the right of which the slope is not negative, and the upper bound when
    /// there is none below it (`verification/lean/FeasibilityJump.lean`, `C2_min`, `C4_gap`
    /// and `C4_walk`).
    ///
    /// When the function has no least value, because it falls without end toward a bound that
    /// is infinite, the value is the breakpoint inside the bounds nearest that side, the other
    /// bound when there is no such breakpoint, and the current value when that bound is
    /// infinite too. The result is always finite.
    ///
    /// Where the function is level on a stretch of least values, the value is the one of the
    /// stretch nearest the current value: the current value itself when it lies on the
    /// stretch (`E_flat` of the same file: every point of the stretch is as good). A stretch
    /// is level when the slope on it, as the sum of the products computed here, is exactly 0;
    /// a slope that is 0 only up to rounding counts as rising or falling, and the value is
    /// then an end of the stretch.
    ///
    /// `breakpointBuffer` is left holding the column's breakpoints in ascending order. The
    /// sort is in place and takes on the order of k·log₂ k comparisons for k breakpoints;
    /// it is not counted in `work`.
    mutating func jumpValue(continuous column: Int) -> Double {
        breakpoints(column: column)
        sortBreakpoints()
        let (lower, upper) = bounds(ofColumn: column)
        let count = breakpointBuffer.count
        var slope = baseSlope
        var next = 0
        // The slope to the right of the lower bound: every end at or below the bound is in it.
        while next < count && breakpointBuffer[next].value <= lower {
            slope += breakpointBuffer[next].slope
            next += 1
        }
        // `point` is where the slope last changed, `slope` the slope to the right of it.
        var point = lower
        while slope < 0 && next < count && breakpointBuffer[next].value < upper {
            point = breakpointBuffer[next].value
            while next < count && breakpointBuffer[next].value == point {
                slope += breakpointBuffer[next].slope
                next += 1
            }
        }
        var value = point
        if slope < 0 {
            // The function falls as far as the upper bound, or without end.
            if upper.isFinite { value = upper }
        } else if slope == 0 {
            // The function is level from `point` to the first breakpoint that raises the slope,
            // or to the upper bound: every value between is as good as `point`.
            var end = upper
            while slope == 0 && next < count && breakpointBuffer[next].value < upper {
                let reached = breakpointBuffer[next].value
                while next < count && breakpointBuffer[next].value == reached {
                    slope += breakpointBuffer[next].slope
                    next += 1
                }
                if slope > 0 { end = reached }
            }
            value = Swift.min(Swift.max(values[column], point), end)
        } else if !point.isFinite {
            // The function does not fall from −∞ on: it has no first point.
            value = next < count && breakpointBuffer[next].value < upper ? breakpointBuffer[next].value : upper
        }
        if !value.isFinite { value = values[column] }
        return Swift.min(value, upper)
    }

    /// The integer between the bounds of column `column` at which the column's function is
    /// least. With p the value of `jumpValue(continuous:)` between the integers next inside
    /// the bounds, it is the better of the two integers around p, ⌊p⌋ and ⌈p⌉, each judged by
    /// the function itself: the function is convex, so no other integer is better
    /// (`verification/lean/FeasibilityJump.lean`, `E_jump`). When the function has no least
    /// value, p and the two integers are still inside the bounds. The two integers are equally
    /// good when their two changes of the total, as `change(column:to:)` computes them, are
    /// equal; the one nearer the current value is then taken, and the smaller one when they
    /// are as near.
    mutating func jumpValue(integer column: Int) -> Double {
        integerJump(column: column).value
    }

    /// The value of `jumpValue(integer:)` for column `column`, and what the total would
    /// change by if the column moved there (`change(column:to:)`).
    private mutating func integerJump(column: Int) -> (value: Double, change: Double) {
        let point = jumpValue(continuous: column)
        let below = point.rounded(.down)
        let above = point.rounded(.up)
        let changeBelow = change(column: column, to: below)
        if below == above { return (below, changeBelow) }
        let changeAbove = change(column: column, to: above)
        if changeAbove < changeBelow { return (above, changeAbove) }
        if changeBelow < changeAbove { return (below, changeBelow) }
        let current = values[column]
        return abs(above - current) < abs(below - current) ? (above, changeAbove) : (below, changeBelow)
    }

    /// What `weightedViolation + objectiveWeight·objective` would change by if column
    /// `column` moved to `value`: the column's function at `value` less the function at the
    /// current value. Every term is computed as `move(column:to:)` computes it, so the
    /// result agrees with the change of the two totals around that move to rounding. It is
    /// exactly 0 for the current value.
    private func change(column: Int, to value: Double) -> Double {
        let delta = value - values[column]
        var change = objectiveWeight * lp.c[column] * delta
        for p in lp.a.range(ofColumn: column) {
            let row = Int(lp.a.rowIndex[p])
            let moved = activity[row] + lp.a.values[p] * delta
            change += weights[row] * (Swift.max(lp.rl[row] - moved, moved - lp.ru[row], 0) - violation(row: row))
        }
        return change
    }

    /// Stores the jump value of column `column` and its score: the value of
    /// `jumpValue(integer:)` for an integer column and of `jumpValue(continuous:)` for any
    /// other, and what `weightedViolation + objectiveWeight·objective` would fall by if the
    /// column moved there. The score is computed term by term as `move(column:to:)` changes
    /// the two totals, so it agrees with the fall measured around that move to rounding. It
    /// is exactly 0 when the jump value is the current value, and nothing here keeps it from
    /// being negative. The column is in `good` afterwards exactly when the score is above 0.
    /// `work` grows by the column's stored entries; the passes over the column beyond the
    /// first and the sort of the breakpoints are not counted.
    mutating func recompute(column: Int) {
        if isInteger[column] {
            let jump = integerJump(column: column)
            jumpValue[column] = jump.value
            score[column] = 0 - jump.change
        } else {
            let value = jumpValue(continuous: column)
            jumpValue[column] = value
            score[column] = 0 - change(column: column, to: value)
        }
        noteScore(column: column)
        work += lp.a.count(inColumn: column)
    }

    /// The column to move next, or `nil` when no column is good. Columns are drawn from
    /// `good` with equal chances and with repeats, `min(samples, good.count)` of them, and
    /// the one whose stored score is highest is returned, the lower column among equal
    /// scores. With probability `randomMoveProbability` the first column drawn is returned
    /// instead, whatever its score, and no other is drawn.
    ///
    /// The generator is consulted in this order: one uniform number, which decides between
    /// the two cases, then one index into `good` for each column drawn. When `good` is empty
    /// it is not consulted. The result therefore depends on the generator's state, on `good`
    /// in its order and on the stored scores, and on nothing else. `work` grows by the number
    /// of columns drawn.
    mutating func sampleMove() -> Int? {
        let count = good.count
        guard count > 0 else { return nil }
        let takeFirst = generator.nextUniform() < Self.randomMoveProbability
        var best = good[generator.nextIndex(below: count)]
        let draws = takeFirst ? 1 : Swift.min(Self.samples, count)
        for _ in 1..<draws {
            let column = good[generator.nextIndex(below: count)]
            if score[column] > score[best] || (score[column] == score[best] && column < best) { best = column }
        }
        work += draws
        return best
    }

    /// Puts column `column` into the list of good columns when its stored score is above 0 and
    /// it is not listed, and takes it out when it is listed and its score is not above 0, in
    /// constant time: a column taken out gives its place to the last one of the list.
    private mutating func noteScore(column: Int) {
        let position = goodPosition[column]
        if score[column] > 0 {
            guard position < 0 else { return }
            goodPosition[column] = good.count
            good.append(column)
        } else if position >= 0 {
            let last = good[good.count - 1]
            good[position] = last
            goodPosition[last] = position
            good.removeLast()
            goodPosition[column] = -1
        }
    }

    /// The bounds a jump value of column `column` stays between: the column's own, and for an
    /// integer column the integers next inside them, as the start point takes them. When the
    /// lower one is above the upper one, a jump value is the upper one.
    private func bounds(ofColumn column: Int) -> (lower: Double, upper: Double) {
        isInteger[column]
            ? (lp.xl[column].rounded(.up), lp.xu[column].rounded(.down)) : (lp.xl[column], lp.xu[column])
    }

    /// Puts the breakpoints of the buffer in ascending order of their values, in place and
    /// without allocating: a heap sort. Breakpoints of equal value end in an order that
    /// depends on the buffer's contents alone.
    private mutating func sortBreakpoints() {
        let count = breakpointBuffer.count
        var root = count / 2
        while root > 0 {
            root -= 1
            siftBreakpointDown(from: root, below: count)
        }
        var end = count
        while end > 1 {
            end -= 1
            breakpointBuffer.swapAt(0, end)
            siftBreakpointDown(from: 0, below: end)
        }
    }

    /// Moves the breakpoint at `start` down the heap that the buffer's first `end` places
    /// hold, the largest value on top, until neither of its children is larger.
    private mutating func siftBreakpointDown(from start: Int, below end: Int) {
        var parent = start
        while true {
            var child = 2 * parent + 1
            guard child < end else { return }
            if child + 1 < end && breakpointBuffer[child].value < breakpointBuffer[child + 1].value { child += 1 }
            guard breakpointBuffer[parent].value < breakpointBuffer[child].value else { return }
            breakpointBuffer.swapAt(parent, child)
            parent = child
        }
    }

    /// Puts row `row` into the list of violated rows when it is violated and not listed, and
    /// takes it out when it is listed and not violated, in constant time: a row taken out
    /// gives its place to the last one of the list.
    private mutating func noteViolation(row: Int) {
        let position = violatedPosition[row]
        if violation(row: row) > tolerances.primalFeasibility {
            guard position < 0 else { return }
            violatedPosition[row] = violatedRows.count
            violatedRows.append(row)
        } else if position >= 0 {
            let last = violatedRows[violatedRows.count - 1]
            violatedRows[position] = last
            violatedPosition[last] = position
            violatedRows.removeLast()
            violatedPosition[row] = -1
        }
    }

    /// The finite bound of smaller magnitude, the lower one when both are as near; 0 when
    /// neither is finite.
    private static func boundNearerZero(_ lower: Double, _ upper: Double) -> Double {
        if lower.isFinite && upper.isFinite { return abs(upper) < abs(lower) ? upper : lower }
        if lower.isFinite { return lower }
        if upper.isFinite { return upper }
        return 0
    }
}

/// A value of a column at which the slope of the column's function changes: the end of a
/// row's interval, and what the slope rises by there.
struct Breakpoint: Sendable, Equatable {
    /// The value of the column.
    var value: Double
    /// What the slope rises by at the value: the row's weight times the magnitude of its entry.
    var slope: Double
}

/// The SplitMix64 generator (Steele, Lea and Flood, 2014): a stream of numbers that depends on
/// the state it starts from and on nothing else.
struct SplitMix64: Sendable {
    /// What the state grows by at every draw.
    static let step: UInt64 = 0x9E37_79B9_7F4A_7C15

    /// The state; each draw advances it by `step`.
    private(set) var state: UInt64

    /// A generator that starts from `state`.
    init(state: UInt64) {
        self.state = state
    }

    /// The next 64 bits.
    mutating func next() -> UInt64 {
        state &+= Self.step
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// The next number uniform in [0, 1): the upper 53 bits of a draw, as a multiple of 2⁻⁵³.
    mutating func nextUniform() -> Double {
        Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }

    /// The next index in `0..<bound`: a draw's remainder by `bound`.
    ///
    /// - Precondition: `bound` is positive.
    mutating func nextIndex(below bound: Int) -> Int {
        precondition(bound > 0, "an index is drawn below a positive bound")
        return Int(next() % UInt64(bound))
    }
}
