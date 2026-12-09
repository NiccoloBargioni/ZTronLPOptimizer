import Testing
import ZTronLPOptimizer

// Every engine's answer carries the absolute violation of the point it returns (specification
// v0.2 §4.3, step STB-04.3): what `CompiledLP.maxViolation(at:)` measures for that point on the
// problem as it was given to `solve`. The simplex fills it since STB-04.2. This step fills the
// records that `InteriorPoint`, `BranchAndBound` (its incumbent) and `CPSAT` build themselves.

@Suite struct ViolationRecordTests {
    /// What the record must hold for the point it returns.
    static func measured(_ lp: CompiledLP, at x: [Double]) -> Violation {
        let violation = lp.maxViolation(at: x)
        return Violation(bounds: violation.bounds, rows: violation.rows)
    }

    /// A problem with dense rows and columns x ≥ 0.
    static func dense(c: [Double], rows: [[Double]], rl: [Double], ru: [Double]) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c,
            xl: [Double](repeating: 0, count: c.count), xu: [Double](repeating: .infinity, count: c.count),
            rl: rl, ru: ru)
    }

    /// min x + 2y over integer x, y in [0, 10] with 3 ≤ x + y ≤ 5: a model every strategy
    /// takes. Its optimum, and that of its LP relaxation, is (3, 0).
    static let small = CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1.0), (0, 1, 1.0)]), c: [1, 2],
        xl: [0, 0], xu: [10, 10], rl: [3], ru: [5], integerColumns: [0, 1])

    /// What a test reads of an answer, whatever its type.
    struct Answer {
        let name: String
        let status: SolveStatus
        let primal: [Double]?
        let violation: Violation?

        init(_ name: String, _ analysis: some SolutionAnalysis) {
            self.name = name
            status = analysis.status
            primal = analysis.primal
            violation = analysis.violation
        }
    }

    /// The row's test: the four strategies, and the interior point without crossover, whose
    /// answer is the interior point's own record and not a copy of the simplex's.
    @Test func everyEngineReportsItsViolation() async throws {
        let lp = Self.small
        let answers = [
            Answer("Simplex", try await Simplex().solve(lp)),
            Answer("InteriorPoint", try await InteriorPoint().solve(lp)),
            Answer("InteriorPoint(crossover: .none)", try await InteriorPoint(crossover: .none).solve(lp)),
            Answer("BranchAndBound", try await BranchAndBound().solve(lp)),
            Answer("CPSAT", try await CPSAT().solve(lp)),
        ]
        for answer in answers {
            #expect(answer.status == .optimal, "\(answer.name): \(answer.status)")
            #expect(answer.primal != nil, "\(answer.name): no point")
            #expect(answer.violation != nil, "\(answer.name): a point and no violation")
            // The value is the measure of the returned point on the problem as given.
            if let x = answer.primal {
                #expect(answer.violation == Self.measured(lp, at: x), "\(answer.name)")
            }
        }
    }

    /// The records `InteriorPoint` builds with a point and without the simplex, besides the
    /// interior optimum of the test above. Three places of `InteriorPoint.solve` build them, and
    /// each is reached here once (review of STB-04.3, finding 3):
    /// - a model presolve solves completely, `case .solved`: its optimum (`bounded`), and
    ///   "unbounded" along a column that is in no row (`alone`, and `beside`, the same place
    ///   with a column presolve fixes beside it);
    /// - "unbounded" for such a column beside rows that the iterations solve (`rows`).
    ///
    /// `case .solved` returns before the setting `crossover` is read, so the models presolve
    /// solves are run with one setting: `.lite` and `.none` take the same lines there.
    @Test func theInteriorPointsOwnRecordsCarryTheirViolation() async throws {
        let inf = Double.infinity
        // min x + 2y with the singleton rows x ≥ 1 and y ≥ 2: presolve fixes both columns.
        let bounded = Self.dense(c: [1, 2], rows: [[1, 0], [0, 1]], rl: [1, 2], ru: [inf, inf])
        // z is in no row and improves forever: alone, and beside a column presolve fixes.
        let alone = Self.dense(c: [-1], rows: [], rl: [], ru: [])
        let beside = Self.dense(c: [1, -1], rows: [[1, 0]], rl: [1], ru: [inf])
        for (lp, status) in [(bounded, SolveStatus.optimal), (alone, .unbounded), (beside, .unbounded)] {
            #expect(Presolve.run(lp).outcome == .solved, "rows \(lp.m), columns \(lp.n)")
            let analysis = try await InteriorPoint().solve(lp)
            #expect(analysis.status == status, "\(analysis.status)")
            #expect(analysis.iterations == 0 && analysis.crossover == nil)
            #expect(analysis.primal != nil, "\(status): no point")
            #expect(analysis.violation != nil, "\(status): a point and no violation")
            if let x = analysis.primal {
                #expect(analysis.violation == Self.measured(lp, at: x), "\(status)")
            }
        }

        // min x + y + w − z with 1 ≤ x + 2y + 3w ≤ 4 and 1 ≤ 3x + 2y + w ≤ 4: z is in no row
        // and improves forever, and presolve leaves the two rows to the iterations.
        let rows = Self.dense(
            c: [1, 1, 1, -1], rows: [[1, 2, 3, 0], [3, 2, 1, 0]], rl: [1, 1], ru: [4, 4])
        let pre = Presolve.run(rows)
        #expect(pre.outcome == .reduced && pre.unboundedColumn == 3)
        let analysis = try await InteriorPoint(crossover: .none).solve(rows)
        #expect(analysis.status == .unbounded, "\(analysis.status)")
        #expect(analysis.iterations > 0, "the iterations did not run")
        #expect(analysis.primal != nil, "no point")
        #expect(analysis.violation != nil, "a point and no violation")
        if let x = analysis.primal {
            #expect(analysis.violation == Self.measured(rows, at: x))
        }
    }

    /// As built, shown as it is: the row names the incumbent of `BranchAndBound`. With the
    /// simplex node engine (the default, the case shown here), the analysis of its root LP
    /// (`BranchAndBoundAnalysis.root`) is built by `SimplexEngine.analysis(from:seconds:)` on
    /// the problem the engine holds, which no row of the group names: it has a point and no
    /// violation. With the interior-point node engine it is another record: see the next
    /// demonstration. Whether `root` should carry a violation is open.
    @Test func demonstration_theRootAnalysisOfBranchAndBoundHasAPointAndNoViolation() async throws {
        let analysis = try await BranchAndBound().solve(Self.small)
        #expect(analysis.status == .optimal)
        #expect(analysis.root.primal != nil)
        #expect(analysis.root.violation == nil)
    }

    /// As built, shown as it is (review of STB-04.3, finding 2): with the interior-point node
    /// engine, when the interior point solves the root, `BranchAndBoundAnalysis.root` is the
    /// interior point's own analysis (`InteriorPoint.rootAnalysis`), and that record carries a
    /// violation since STB-04.2 and STB-04.3. By reading `NodeLPStrategy.swift` (`solveRoot`
    /// solves `w.lp`) and `BranchAndBound.swift` (the worker is made on `lp`, the copy the
    /// bound-only presolve tightened), that violation is measured on the tightened copy (its
    /// relaxation, `original` in `InteriorPoint.solve`), while the answer's own is measured on
    /// the problem as given. On this model the root's point measures (0, 0) on both, so this
    /// test does not show which problem it is measured on; that is by reading only. Whether
    /// `root` should carry a violation, and measured on what, is open.
    @Test func demonstration_withTheInteriorPointEngineTheRootAnalysisCarriesAViolation() async throws {
        let analysis = try await BranchAndBound(engine: InteriorPoint()).solve(Self.small)
        #expect(analysis.status == .optimal)
        #expect(analysis.root.status == .optimal)
        #expect(analysis.root.primal != nil)
        #expect(analysis.root.violation != nil)
        let tightened = Presolve.run(Self.small, tolerances: .default, mode: .boundsOnly).reduced
        if let x = analysis.root.primal {
            // The same value on both problems here.
            #expect(analysis.root.violation == Self.measured(tightened, at: x))
            #expect(analysis.root.violation == Self.measured(Self.small, at: x))
        }
    }

    /// Review of STB-04.3, finding 1: an answer without a point has no violation (§4.3: `nil`
    /// when the answer has no point). In `BranchAndBound` and `CPSAT` one builder serves the
    /// answers with and without a point; in `InteriorPoint` the records without a point are
    /// built apart. Each answer below is reached deterministically: an infeasible model, a
    /// time limit of 0, which has passed at the solve's first check, or an iteration limit.
    @Test func anAnswerWithoutAPointHasNoViolation() async throws {
        let inf = Double.infinity
        func integer(_ rows: [[Double]], rl: [Double], ru: [Double], xl: [Double] = [0, 0], xu: [Double] = [1, 1]) -> CompiledLP {
            var entries: [(row: Int, col: Int, value: Double)] = []
            for (i, row) in rows.enumerated() {
                for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
            }
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: rows.count, cols: 2, entries), c: [1, 2], xl: xl, xu: xu,
                rl: rl, ru: ru, integerColumns: [0, 1])
        }
        // Integer x, y. The singleton rows x ≥ 3 and x ≤ 2: presolve (or the bound-only
        // presolve of branch and bound) finds them crossed.
        let singletons = integer([[1, 0], [1, 0]], rl: [3, -inf], ru: [inf, 2], xu: [10, 10])
        // x + y ≥ 3 and x + y ≤ 2: the LP relaxation is infeasible.
        let relaxation = integer([[1, 1], [1, 1]], rl: [3, -inf], ru: [inf, 2], xu: [10, 10])
        // 2x + 2y = 1 over x, y in {0, 1}: the relaxation is feasible, no integer point is.
        let parity = integer([[2, 2]], rl: [1], ru: [1])
        // A lower bound above its upper bound.
        let crossed = integer([[1, 1]], rl: [0], ru: [inf], xl: [1, 0], xu: [0, 1])
        var expired = SolveContext()
        expired.timeLimit = 0

        var answers: [(Answer, expected: SolveStatus)] = []
        for (name, lp) in [("singletons", singletons), ("relaxation", relaxation), ("parity", parity), ("crossed", crossed)] {
            answers.append((Answer("BranchAndBound, \(name)", try await BranchAndBound().solve(lp)), .infeasible))
            answers.append((Answer("CPSAT, \(name)", try await CPSAT().solve(lp)), .infeasible))
        }
        for (name, lp) in [("singletons", singletons), ("crossed", crossed)] {
            answers.append((Answer("InteriorPoint, \(name)", try await InteriorPoint().solve(lp)), .infeasible))
        }
        answers.append((
            Answer("BranchAndBound, time limit 0", try await BranchAndBound().solve(Self.small, context: expired)),
            .noSolution(stoppedBy: .timeLimit)))
        answers.append((
            Answer("CPSAT, time limit 0", try await CPSAT(deterministic: true).solve(Self.small, context: expired)),
            .noSolution(stoppedBy: .timeLimit)))
        answers.append((
            Answer("InteriorPoint, time limit 0", try await InteriorPoint().solve(Self.small, context: expired)),
            .noSolution(stoppedBy: .timeLimit)))
        answers.append((
            Answer("InteriorPoint(maxIterations: 1)", try await InteriorPoint(maxIterations: 1).solve(Self.small)),
            .noSolution(stoppedBy: .iterationLimit)))
        for (answer, expected) in answers {
            #expect(answer.status == expected, "\(answer.name): \(answer.status)")
            #expect(answer.primal == nil, "\(answer.name): a point")
            #expect(answer.violation == nil, "\(answer.name): \(String(describing: answer.violation))")
        }
    }

    /// Review of STB-04.3, finding 3: the record `InteriorPoint` returns when the iterations
    /// converged, crossover-lite ended neither optimal nor infeasible, and the interior point
    /// holds on the problem as given: the branch that warns "crossover-lite ended with …;
    /// returning the interior solution". The model is an assignment block with tied costs (the
    /// one of `stallPlusAssignment` in `ZTronLPInteriorPointTests`, without its Hilbert block):
    /// the iterations converge, and the crossover that follows needs 64 pivots or more. A
    /// cancellation at the event of the iteration that converges (the count of a free run;
    /// the iterations check nothing more after that event) is seen at the crossover's first
    /// check, which comes within 64 of its ticks (the longest stride of `WorkGate`), so before
    /// it ends. No clock is read. The point measures a non-zero violation of its rows.
    @Test func theInteriorSolutionKeptAfterAStoppedCrossoverCarriesItsViolation() async throws {
        let lp = Self.assignment(30)
        let free = try await Self.solve(lp, with: InteriorPoint())
        let crossed = try #require(free.crossover, "free run: \(free.status)")
        try #require(free.status == .optimal && crossed.iterations >= 64, "free run: \(free.status), \(crossed.iterations) pivots")
        #expect(!free.warnings.contains { $0.contains("stalled") || $0.contains("did not converge") })
        let converged = free.iterations
        let analysis = try await Self.solve(lp, with: InteriorPoint()) { event in
            if case .ipmIteration(let index, _, _, _) = event { return index == converged }
            return false
        }
        #expect(analysis.iterations == converged)
        #expect(analysis.crossover?.status.stopReason == .cancelled, "\(String(describing: analysis.crossover?.status))")
        // The branch was reached: its warning.
        try #require(
            analysis.warnings.contains { $0.contains("crossover-lite ended with") && $0.contains("returning the interior solution") },
            "\(analysis.status): \(analysis.warnings)")
        #expect(analysis.status == .optimal)
        let x = try #require(analysis.primal)
        #expect(analysis.violation != nil, "a point and no violation")
        #expect(analysis.violation == Self.measured(lp, at: x))
    }

    /// An assignment problem of `size` workers and tasks with tied costs, x ≥ 0.
    static func assignment(_ size: Int) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        var c: [Double] = []
        for i in 0..<size {
            for j in 0..<size {
                c.append(Double((i * 7 + j * 3) % 4))
                entries.append((i, i * size + j, 1))
                entries.append((size + j, i * size + j, 1))
            }
        }
        let n = size * size
        let ones = [Double](repeating: 1, count: 2 * size)
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2 * size, cols: n, entries), c: c,
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: .infinity, count: n), rl: ones, ru: ones)
    }

    /// Solves `lp` in a task of its own, so that a cancellation raised by `cancelAt` ends that
    /// solve and not the test. The listener runs on a task of the solve, which waits for it, and
    /// the cancellation is seen at the next check of the run.
    static func solve(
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
}
