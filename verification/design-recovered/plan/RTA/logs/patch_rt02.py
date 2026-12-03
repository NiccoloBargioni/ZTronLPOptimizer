"""Prototype edits for RT-02 (applied to the clone by hand; the plan files carry the same edits)."""
import sys

root = sys.argv[1]


def patch(path, pairs):
    full = root + "/" + path
    s = open(full, encoding="utf-8").read()
    for old, new in pairs:
        assert s.count(old) == 1, (path, s.count(old), old[:80])
        s = s.replace(old, new)
    open(full, "w", encoding="utf-8").write(s)


# --- ConditioningReport: stoppedBy -----------------------------------------------------------
patch("Sources/ZTronLPConditioning/ConditioningReport.swift", [
    ('''    /// True when the analyzed problem was a scaled working copy, so `suggestedScaling` holds
    /// the factors already applied to it rather than a suggestion.
    public let scalingIsApplied: Bool

''', '''    /// True when the analyzed problem was a scaled working copy, so `suggestedScaling` holds
    /// the factors already applied to it rather than a suggestion.
    public let scalingIsApplied: Bool
    /// Why the analysis did not finish, when it did not: its task was cancelled
    /// (`.cancelled`) or the time limit of its context passed (`.timeLimit`). `nil` for a
    /// complete report.
    ///
    /// A stopped report says nothing about the problem beyond its size: the ranges are
    /// `0...0`, the scale factors are all 1, there are no findings and no condition estimate,
    /// and `basisAnalysis` is `.noBasis` whether or not a basis was supplied. `summary` and
    /// `markdown` say that the analysis was stopped instead of "no warnings".
    public let stoppedBy: StopReason?

'''),
    ('''        findings: [Finding], omittedFindings: Int = 0, basisAnalysis: BasisAnalysisOutcome = .noBasis,
        dimensions: (rows: Int, columns: Int, nonzeros: Int) = (0, 0, 0), scalingIsApplied: Bool = false
    ) {
''', '''        findings: [Finding], omittedFindings: Int = 0, basisAnalysis: BasisAnalysisOutcome = .noBasis,
        dimensions: (rows: Int, columns: Int, nonzeros: Int) = (0, 0, 0), scalingIsApplied: Bool = false,
        stoppedBy: StopReason? = nil
    ) {
'''),
    ('''        self.scalingIsApplied = scalingIsApplied
    }
''', '''        self.scalingIsApplied = scalingIsApplied
        self.stoppedBy = stoppedBy
    }

    /// The report of an analysis that was stopped before it finished: the size of the problem
    /// and the reason, nothing else.
    static func stopped(by reason: StopReason, problem lp: CompiledLP) -> ConditioningReport {
        ConditioningReport(
            coefficientRange: (0...0, 0...0, 0...0, 0...0),
            suggestedScaling: ([Double](repeating: 1, count: lp.m), [Double](repeating: 1, count: lp.n)),
            basisConditionEstimate: nil, findings: [], dimensions: (lp.m, lp.n, lp.nnz), stoppedBy: reason)
    }

    /// "the solve was cancelled" or "the time limit passed", for the two texts below.
    private static func describe(_ reason: StopReason) -> String {
        switch reason {
        case .cancelled: return "the solve was cancelled"
        case .timeLimit: return "the time limit passed"
        default: return "it was stopped (\\(reason))"
        }
    }
'''),
    ('''    public var summary: String {
        var parts: [String] = []
''', '''    public var summary: String {
        if let stoppedBy {
            return "the conditioning analysis did not finish: \\(Self.describe(stoppedBy))"
        }
        var parts: [String] = []
'''),
    ('''        lines.append("Problem: \\(dimensions.rows) rows × \\(dimensions.columns) columns, \\(dimensions.nonzeros) nonzeros.")
        lines.append("")
''', '''        lines.append("Problem: \\(dimensions.rows) rows × \\(dimensions.columns) columns, \\(dimensions.nonzeros) nonzeros.")
        lines.append("")
        if let stoppedBy {
            lines.append("**Not analyzed.** \\(Self.describe(stoppedBy).prefix(1).uppercased() + Self.describe(stoppedBy).dropFirst()) before the analysis had finished: this report has no coefficient ranges, no scaling, no basis analysis and no findings.")
            return lines.joined(separator: "\\n") + "\\n"
        }
'''),
])

# --- ConditioningAnalyzer: the gate -----------------------------------------------------------
patch("Sources/ZTronLPConditioning/ConditioningAnalyzer.swift", [
    ('''    ///   - context: supplies the thread count for the row statistics and the memory budget
    ///     that the dense basis factorization must fit.
''', '''    ///   - context: supplies the thread count for the row statistics, the memory budget that
    ///     the dense basis factorization must fit, and the time the analysis may take: it
    ///     stops `context.timeLimit` seconds after it starts, or when its task is cancelled,
    ///     and returns a report whose `stoppedBy` says so (a stop is a result here too).
'''),
    ('''    public static func analyze(
        _ lp: CompiledLP, basis: Basis? = nil, primal: [Double]? = nil, context: SolveContext = .init(),
        options: Options = .init(), budget: ConcurrencyBudget? = nil
    ) async -> ConditioningReport {
        let m = lp.m
        let n = lp.n
''', '''    public static func analyze(
        _ lp: CompiledLP, basis: Basis? = nil, primal: [Double]? = nil, context: SolveContext = .init(),
        options: Options = .init(), budget: ConcurrencyBudget? = nil
    ) async -> ConditioningReport {
        var gate = WorkGate(deadline: .after(seconds: context.timeLimit))
        do throws(StopSignal) {
            return try await analyze(
                lp, basis: basis, primal: primal, context: context, options: options, budget: budget, gate: &gate)
        } catch {
            return .stopped(by: error.stopReason, problem: lp)
        }
    }

    /// The analysis itself. It asks `gate` before each of its parts and inside the loops over
    /// columns and rows (rule L1) and throws the gate's signal; nothing it has found so far
    /// is kept then. What the gate cannot reach is the dense LU of the basis, one LAPACK call
    /// of ⅔·m³ flops (m ≤ 4,000), and the scale factors, at most 21 passes over the matrix.
    static func analyze(
        _ lp: CompiledLP, basis: Basis?, primal: [Double]?, context: SolveContext, options: Options,
        budget: ConcurrencyBudget?, gate: inout WorkGate
    ) async throws(StopSignal) -> ConditioningReport {
        try await gate.check()
        let m = lp.m
        let n = lp.n
'''),
    ('''        for j in 0..<n where isInteger[j] && lp.xl[j] == 0 && lp.xu[j] == 1 { isBinary[j] = true }
        for j in 0..<n {
            let entries = lp.a.colStart[j + 1] - lp.a.colStart[j]
''', '''        for j in 0..<n where isInteger[j] && lp.xl[j] == 0 && lp.xu[j] == 1 { isBinary[j] = true }
        try await gate.check()
        for j in 0..<n {
            try await gate.tick()
            let entries = lp.a.colStart[j + 1] - lp.a.colStart[j]
'''),
    ('''        let binaryMask = isBinary
        let parts = await parallelBlocks(count: m, blocks: blocks, budget: slots) { range in
            rowStatistics(lp, rows: range, isBinary: binaryMask, limit: limit)
        }
''', '''        let binaryMask = isBinary
        // A block runs on a task of its own and cannot share the gate: it asks a copy whether
        // to go on, and the gate itself is asked again when the blocks are back.
        let probe = gate
        try await gate.check()
        let parts = await parallelBlocks(count: m, blocks: blocks, budget: slots) { range in
            rowStatistics(lp, rows: range, isBinary: binaryMask, limit: limit) { probe.pendingStop != nil }
        }
        try await gate.check()
'''),
    ('''        for pair in parallelRows(lp, keys: keys) {
''', '''        let nearParallel = parallelRows(lp, keys: keys) { probe.pendingStop != nil }
        try await gate.check()
        for pair in nearParallel {
'''),
    ('''                outcome = .analyzed
                let factorization = factor(basis, lp)
''', '''                outcome = .analyzed
                try await gate.check()
                let factorization = factor(basis, lp)
                try await gate.check()
'''),
    ('''        // `CompiledLP.scaling`, i.e. the ones that were applied.
        let scaling = lp.scaling ?? Scaler.factors(for: lp, mode: .geometricEquilibration)
''', '''        // `CompiledLP.scaling`, i.e. the ones that were applied.
        try await gate.check()
        let scaling = lp.scaling ?? Scaler.factors(for: lp, mode: .geometricEquilibration)
        try await gate.check()
'''),
    ('''    static func rowStatistics(_ lp: CompiledLP, rows: Range<Int>, isBinary: [Bool], limit: Int) -> RowBlock {
        var block = RowBlock()
        let aT = lp.aT
        var magnitudes: [Double] = []
        for i in rows {
            let start = aT.colStart[i]
''', '''    ///
    /// `shouldStop` is asked every 64 rows; when it says yes the block ends where it is. The
    /// caller then stops as well, so what a cut-short block returns is never used.
    static func rowStatistics(
        _ lp: CompiledLP, rows: Range<Int>, isBinary: [Bool], limit: Int, shouldStop: () -> Bool = { false }
    ) -> RowBlock {
        var block = RowBlock()
        let aT = lp.aT
        var magnitudes: [Double] = []
        for i in rows {
            if (i - rows.lowerBound) % 64 == 0, shouldStop() { break }
            let start = aT.colStart[i]
'''),
    ('''    static func parallelRows(_ lp: CompiledLP, keys: [RowKey]) -> [(first: Int, second: Int, cosine: Double)] {
''', '''    ///
    /// `shouldStop` is asked every 64 rows, as in `rowStatistics`.
    static func parallelRows(
        _ lp: CompiledLP, keys: [RowKey], shouldStop: () -> Bool = { false }
    ) -> [(first: Int, second: Int, cosine: Double)] {
'''),
    ('''        for key in keys {
            var matched = false
            var checked: [Int] = []
''', '''        for (position, key) in keys.enumerated() {
            if position % 64 == 0, shouldStop() { break }
            var matched = false
            var checked: [Int] = []
'''),
])

# --- Conditioned: the analysis runs inside what is left of the time limit ----------------------
patch("Sources/ZTronLPOptimizer/Conditioned.swift", [
    ('''/// wrapped solve ends in `.numericalFailure`, the report's summary is also reported as a
/// `SolverEvent.warning` before `.finished`.
''', '''/// wrapped solve ends in `.numericalFailure`, the report's summary is also reported as a
/// `SolverEvent.warning` before `.finished`.
///
/// The analysis is part of the solve: it runs inside what is left of `SolveContext.timeLimit`
/// and stops when the task is cancelled. A stop is a result and returns with what exists, so
/// when the wrapped solve comes back cancelled or out of time nothing is analyzed; the
/// analysis then carries a report whose `stoppedBy` says why and which holds nothing else.
'''),
    ('''        let started = Deadline.now
        let sink = EventSink(context.progress)
        await sink.emit(.started(engine: engineName, rows: problem.m, columns: problem.n, nonzeros: problem.nnz))
        // The wrapped strategy is a nested solve: `.finished` belongs to this one, which still
''', '''        let started = Deadline.now
        let deadline = Deadline.after(seconds: context.timeLimit)
        let sink = EventSink(context.progress)
        await sink.emit(.started(engine: engineName, rows: problem.m, columns: problem.n, nonzeros: problem.nnz))
        // The wrapped strategy is a nested solve: `.finished` belongs to this one, which still
'''),
    ('''        let report = await ConditioningAnalyzer.analyze(problem, after: analysis, context: context.silenced())
''', '''        // The analyzer gets what is left of the time limit — nothing, when the wrapped solve
        // used it up — and sees the cancellation of this task; it checks both before it
        // starts, so a stopped solve returns here without any analysis (rule L1).
        var remaining = context.silenced()
        remaining.timeLimit = deadline.remainingSeconds
        let report = await ConditioningAnalyzer.analyze(problem, after: analysis, context: remaining)
'''),
])
print("patched")
