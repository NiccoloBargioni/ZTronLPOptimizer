#if !DEBUG
import Foundation
import Testing
import ZTronLPOptimizer

/// The stability findings of §2.3, each instance with the answer it must give (§10, "Named
/// MIPLIB instances"). Release builds only: the runs are minutes long unoptimized. Every test
/// is disabled, and reported as skipped, when `.corpora/miplib2017/collection.zip` is absent.
/// Serialized: the runs time themselves against limits, and the temporary-directory test must not
/// see another read's directory.
@Suite(.serialized, .enabled(if: MIPLIB2017Corpus.isAvailable, "the MIPLIB 2017 collection is not at .corpora/miplib2017/collection.zip"))
struct MIPLIB2017StabilityTests {
    /// STB-08.1: the helper reads `gt2`, which has 29 rows and 188 columns. A `nil` here, with the
    /// zip there, is a failure: the suite is disabled only for a missing zip.
    @Test func theHelperReadsGt2() throws {
        let lp = try MIPLIB2017Corpus.instance("gt2")
        #expect(lp != nil, "the zip is there and the helper returned nil")
        #expect(lp?.m == 29)
        #expect(lp?.n == 188)
    }

    /// Without the zip at the path it is given, the helper answers `nil`.
    @Test func aPathWithoutTheZipGivesNil() throws {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("no-such-folder-\(UUID().uuidString)/collection.zip")
        #expect(try MIPLIB2017Corpus.instance("gt2", zip: missing) == nil)
    }

    /// A zip that is there without the member is an error, not `nil`: a mistake in an instance's
    /// name must not read as a missing corpus.
    @Test func aNameThatIsNotAMemberThrows() {
        #expect(throws: MIPLIB2017Corpus.Failure.self) { try MIPLIB2017Corpus.instance("no-such-instance") }
    }

    /// The temporary directory of a read is removed, whether the read succeeds or not. Each read
    /// is given a folder of its own as its temporary root, so that a read of another suite running
    /// at the same time cannot be seen (review of group STB-08, finding 5), and the folder is empty
    /// after a read that succeeds and after one that fails once the directory exists: a zip whose
    /// one member, `notgzip.mps.gz`, is plain text, which `gunzip` refuses.
    @Test func theTemporaryDirectoryIsRemoved() throws {
        let files = FileManager.default
        func folder(_ prefix: String) throws -> URL {
            let url = files.temporaryDirectory.appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
            try files.createDirectory(at: url, withIntermediateDirectories: false)
            return url
        }
        let root = try folder("stb08-root")
        defer { try? files.removeItem(at: root) }
        let lp = try MIPLIB2017Corpus.instance("gt2", temporaryRoot: root)
        #expect(lp != nil)
        #expect(try files.contentsOfDirectory(atPath: root.path) == [], "after a read that succeeds")

        let work = try folder("stb08-work")
        defer { try? files.removeItem(at: work) }
        let member = work.appendingPathComponent("notgzip.mps.gz")
        try Data("this is not gzip\n".utf8).write(to: member)
        let zip = work.appendingPathComponent("collection.zip")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.arguments = ["-q", "-j", zip.path, member.path]
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0, "zip ended with status \(process.terminationStatus)")
        #expect(throws: MIPLIB2017Corpus.Failure.self) {
            try MIPLIB2017Corpus.instance("notgzip", zip: zip, temporaryRoot: root)
        }
        #expect(try files.contentsOfDirectory(atPath: root.path) == [], "after a read that fails")
    }

    // MARK: STB-08.2: dual simplex, 120 s

    /// The time the two dual-simplex runs may take (§2.3, RC6). A run that stops at it does not
    /// answer the question: its status is the limit's, and neither test reads that as a pass.
    static let dualLimit = 120.0

    /// `supportcase35`: the dual simplex answered `unbounded`; the optimum is −76,800 (§2.3 RC6;
    /// §4.1, §4.2).
    @Test func supportcase35IsBounded() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("supportcase35"))
        var context = SolveContext()
        context.timeLimit = Self.dualLimit
        let result = try await Simplex(.dual).solve(lp, context: context)
        print("STB-08.2 supportcase35: status \(result.status), objective \(String(describing: result.objectiveValue)), iterations \(result.iterations), \(result.seconds) s, warnings \(result.warnings)")
        #expect(result.status == .optimal, "supportcase35: \(result.status)")
        let optimum = -76_800.0
        // A missing objective is NaN, which is within no tolerance.
        let error = abs((result.objectiveValue ?? .nan) - optimum) / abs(optimum)
        #expect(error <= 1e-6, "supportcase35: objective \(String(describing: result.objectiveValue)), expected \(optimum)")
    }

    /// `ab67-40-100`: the dual simplex ended in a numerical failure (§2.3 RC6, §4.5 to §4.7).
    /// The row asks that the status is not one. A run that stops at the time limit has not
    /// answered either, so it fails the second expectation (the row's words, read as: an answer).
    @Test func ab67IsNotANumericalFailure() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("ab67-40-100"))
        var context = SolveContext()
        context.timeLimit = Self.dualLimit
        let result = try await Simplex(.dual).solve(lp, context: context)
        print("STB-08.2 ab67-40-100: status \(result.status), objective \(String(describing: result.objectiveValue)), iterations \(result.iterations), \(result.seconds) s, warnings \(result.warnings)")
        var failure: String?
        if case .numericalFailure(let reason) = result.status { failure = reason }
        #expect(failure == nil, "ab67-40-100: numerical failure: \(failure ?? "")")
        // A run that reaches the limit is not an answer either.
        #expect(result.status.stopReason != .timeLimit, "ab67-40-100: stopped by the time limit, \(result.status)")
    }

    /// `ab67-40-100`, the answer it must give (§10; review of group STB-08, finding 6): the row's
    /// test above lets a wrong claim (`.unbounded`, `.infeasible`) or a stop at another limit
    /// pass. The relaxation's optimum is at most the integer optimum −11186253442 (MIPLIB's), so
    /// the answer is `.optimal`, not stopped, with an objective at most that, within 1e-9 relative
    /// (measured: −11552655490.99).
    @Test func ab67AnswersAnOptimumAtMostTheIntegerOptimum() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("ab67-40-100"))
        var context = SolveContext()
        context.timeLimit = Self.dualLimit
        let result = try await Simplex(.dual).solve(lp, context: context)
        print("STB-08.2 ab67-40-100 (answer): status \(result.status), objective \(String(describing: result.objectiveValue)), \(result.seconds) s")
        #expect(result.status == .optimal, "ab67-40-100: \(result.status)")
        #expect(result.status.stopReason == nil, "ab67-40-100: \(result.status)")
        let integerOptimum = -11_186_253_442.0
        // A missing objective is NaN, which is at most nothing.
        let objective = result.objectiveValue ?? .nan
        #expect(objective <= integerOptimum * (1 - 1e-9), "ab67-40-100: objective \(objective), integer optimum \(integerOptimum)")
    }

    // MARK: STB-08.3: the points accepted at the rounding floor, 60 s each

    /// An instance and the engine the row runs it with.
    struct AcceptedPointCase: Sendable, CustomTestStringConvertible {
        enum Engine: Sendable { case dualSimplex, interiorPoint }
        let name: String
        let engine: Engine
        /// Whether the engine presolves: the engines' default, which every instance of the row
        /// takes; the model of `aPointAboveTheFloorPassesByTheWarningNamingItsRow` needs it off.
        var presolve = true
        var testDescription: String { "\(name), \(engine)" }
    }

    /// The row of `lp` with the largest excess over its bounds at `x`, that excess, and that row's
    /// rounding floor: the record's measure (`CompiledLP.maxViolation(at:)`) and §4.3's floor.
    /// The activities are the compensated ones, as the record's; the first row wins a tie. A row
    /// that holds has the excess 0, as in the record's measure, which starts from 0: a row held
    /// with slack is not a negative excess (review of group STB-08, finding 1).
    static func worstRow(of lp: CompiledLP, at x: [Double]) -> (row: Int, excess: Double, floor: Double)? {
        let activity = lp.compensatedRowActivity(at: x)
        let floors = lp.roundingFloors(at: x)
        var worst: (row: Int, excess: Double, floor: Double)?
        for i in 0..<lp.m {
            let excess = max(0, lp.rl[i] - activity[i], activity[i] - lp.ru[i])
            if worst == nil || excess > worst!.excess { worst = (i, excess, floors[i]) }
        }
        return worst
    }

    /// §4.3, on an instance of §2.3 whose returned point missed rows by 1.2e-5 to 1.1e2: the point
    /// the engine returns misses no row by more than `max(1e-6, floor)`, where the floor is the
    /// rounding floor of the row with the largest excess (the row `violation.rows` is of); or the
    /// record's warning names that row ("a bound of row … is exceeded by …").
    ///
    /// Read so: a run without a point (no solution at the limit, a numerical failure) is a
    /// failure, not a pass for lack of anything to check; a record without `violation` is one too.
    /// The other reading, that such a run has nothing to answer for, would let an instance that
    /// no longer returns a point pass.
    static func checkAcceptedPoint(_ item: AcceptedPointCase) async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance(item.name))
        try await checkAcceptedPoint(item, on: lp)
    }

    /// `checkAcceptedPoint` on `lp`, a model in hand. True where the point passed by the record's
    /// warning naming its worst row, not by being at the floor.
    @discardableResult
    static func checkAcceptedPoint(_ item: AcceptedPointCase, on lp: CompiledLP) async throws -> Bool {
        var context = SolveContext()
        context.timeLimit = 60
        let result: any SolutionAnalysis
        switch item.engine {
        case .dualSimplex: result = try await Simplex(.dual, presolve: item.presolve).solve(lp, context: context)
        case .interiorPoint: result = try await InteriorPoint(presolve: item.presolve).solve(lp, context: context)
        }
        let worst = result.primal.flatMap { Self.worstRow(of: lp, at: $0) }
        print("STB-08.3 \(item.name) \(item.engine): status \(result.status), objective \(String(describing: result.objectiveValue)), \(result.seconds) s, violation \(String(describing: result.violation)), worst row \(worst.map { lp.names.row($0.row) } ?? "-") excess \(worst?.excess ?? .nan) floor \(worst?.floor ?? .nan), warnings \(result.warnings)")
        return checkRecord(result, of: lp, name: item.name)
    }

    /// The assertions of `checkAcceptedPoint` on `result`, a record of `lp`. True where the point
    /// passed by the warning naming its worst row.
    @discardableResult
    static func checkRecord(_ result: any SolutionAnalysis, of lp: CompiledLP, name: String) -> Bool {
        let x = result.primal
        let worst = x.flatMap { Self.worstRow(of: lp, at: $0) }
        #expect(x != nil, "\(name): no point returned, status \(result.status)")
        #expect(result.violation != nil, "\(name): the record carries no violation")
        guard let worst, let violation = result.violation else { return false }
        // The record's number is the measure of §4.3 on the problem as given.
        #expect(violation.rows == worst.excess, "\(name): record \(violation.rows), measured \(worst.excess)")
        if worst.excess > max(Violation.reportThreshold, worst.floor) {
            let named = "a bound of row \(lp.names.row(worst.row)) is exceeded by "
            #expect(result.warnings.contains { $0.contains(named) },
                "\(name): row \(lp.names.row(worst.row)) is missed by \(worst.excess), above max(1e-6, floor \(worst.floor)), and no warning names it: \(result.warnings)")
            return true
        }
        return false
    }

    /// Review of group STB-08, finding 1: at a point where every row of `gt2` holds with slack, the
    /// record's `violation.rows` is 0 (`CompiledLP.maxViolation(at:)` counts no excess below 0), and
    /// the check must take it as it is. The point is a vertex of `gt2`'s relaxation with every row
    /// moved inward by 1, so that each row of `gt2` holds there with a slack of 1 or more.
    @Test func aPointThatHoldsEveryRowWithSlackPassesTheRecordCheck() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("gt2"))
        let inward = CompiledLP(
            a: lp.a, c: lp.c, xl: lp.xl, xu: lp.xu, rl: lp.rl.map { $0 + 1 }, ru: lp.ru.map { $0 - 1 })
        let vertex = try await Simplex(.dual).solve(inward)
        let x = try #require(vertex.primal, "the rows moved inward: \(vertex.status)")
        let activity = lp.compensatedRowActivity(at: x)
        for i in 0..<lp.m {
            try #require(activity[i] > lp.rl[i] && activity[i] < lp.ru[i], "row \(lp.names.row(i)) is not held with slack")
        }
        let measured = lp.maxViolation(at: x)
        let record = SolveRecord(status: .optimal, primal: x, violation: Violation(bounds: measured.bounds, rows: measured.rows))
        Self.checkRecord(record, of: lp, name: "gt2, every row with slack")
    }

    /// The instances of the row whose point is at the floor on every run now: `neos-585467` with
    /// the dual simplex, `bley_xs1` and `neos-3135526-osun` with the interior point. `osun` since
    /// the fix cycle of the review of group STB-08 (finding 3): its crossover's vertex, which met
    /// the scaled problem, missed row R1288 by 5.4e-5 on the problem before scaling; it is now
    /// measured there and solved again without scaling, and the answer misses no row by more
    /// than 4.8e-10. The one other fails, and is in `MIPLIB2017StabilityFindingTests`:
    /// `neos-3421095-cinca`, on some runs.
    static let acceptedPointCases: [AcceptedPointCase] = [
        .init(name: "neos-585467", engine: .dualSimplex),
        .init(name: "bley_xs1", engine: .interiorPoint),
        .init(name: "neos-3135526-osun", engine: .interiorPoint),
    ]

    @Test(arguments: acceptedPointCases)
    func acceptedPointsAreAtTheFloor(_ item: AcceptedPointCase) async throws {
        try await Self.checkAcceptedPoint(item)
    }

    /// Review of group STB-08, finding 8: the alternative of `checkAcceptedPoint`, "or the record
    /// carries the warning of §4.3 naming that row", seen to pass. The model is the large-term row
    /// of `CrossoverRoundingFloorWarningTests` (the interior point's test target): x and y fixed at
    /// 1, the row `balance` 1e12·x − 1e12·y ≥ 1e-3, solved by the interior point without presolve.
    /// The crossover's vertex (1, 1) misses the row by 1e-3, above max(1e-6, its floor 2^-10), and
    /// its record names the row.
    @Test func aPointAboveTheFloorPassesByTheWarningNamingItsRow() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1e12), (row: 0, col: 1, value: -1e12)]),
            c: [1, 1], xl: [1, 1], xu: [1, 1], rl: [1e-3], ru: [.infinity],
            names: LPNames(columns: ["x", "y"], rows: ["balance"]))
        let item = AcceptedPointCase(name: "balance", engine: .interiorPoint, presolve: false)
        let byWarning = try await Self.checkAcceptedPoint(item, on: lp)
        #expect(byWarning, "the point was not above the floor: the warning's alternative was not taken")
    }

    /// The interior point is not deterministic today (review of group STB-08, finding 4, measured
    /// in its fix cycle, 2026-12-09, not repaired). On `neos-3421095-cinca` the worker stops after
    /// the same 37 iterations on every run, and its iterate differs bit for bit from run to run
    /// in one process: 14 runs gave 14 iterates. One normal-equations matrix of that problem
    /// (A·Aᵀ + 1e-8·I of the presolved, scaled problem), factored and solved by Accelerate 50
    /// times, gave 50 different solutions. With `VECLIB_MAXIMUM_THREADS=1` in the environment the
    /// 14 iterates were one, and so were the 50 solutions: the differences come from the threads
    /// of Accelerate's sparse factorization. The package does not set the variable. Whether the
    /// crossover's vertex of cinca misses rows before scaling depends on the iterate; on one
    /// thread it does on every run (`MIPLIB2017StabilityFindingTests`). Here the worker is run
    /// four times: with the variable at 1 the iterates are one, with it unset there are more.
    /// Another value was not measured, and is only printed.
    @Test func demonstration_theInteriorIterateOfCincaChangesFromRunToRunUnlessAccelerateRunsOnOneThread() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("neos-3421095-cinca")).relaxed()
        let strategy = InteriorPoint()
        let pre = Presolve.run(lp, tolerances: strategy.tolerances, mode: .full)
        let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling)
        var iterates = Set<[UInt64]>()
        for _ in 0..<4 {
            var gate = WorkGate(deadline: Deadline.after(seconds: 60))
            let outcome = try await strategy.runInteriorPoint(on: scaled, context: SolveContext(), sink: nil, gate: &gate)
            iterates.insert((outcome.x + outcome.y).map(\.bitPattern))
        }
        let threads = ProcessInfo.processInfo.environment["VECLIB_MAXIMUM_THREADS"]
        print("STB-08 finding 4: neos-3421095-cinca, VECLIB_MAXIMUM_THREADS=\(threads ?? "unset"): \(iterates.count) different iterates in 4 runs")
        if threads == "1" {
            #expect(iterates.count == 1, "one thread: \(iterates.count) different iterates in 4 runs")
        } else if threads == nil {
            #expect(iterates.count > 1, "the iterate was the same on 4 runs: the interior point may have become deterministic")
        }
    }

    // MARK: STB-08.4: the reference of the row

    /// The reference of row STB-08.4, 520.2562364680399, is MIPLIB's optimum of `shiftreg5-1`
    /// with its integer columns. The relaxation of the file as it is read has its optimum above
    /// it, and a relaxation's optimum is at most the integer optimum of the same problem: a
    /// correct bound of the relaxation fails the row's test
    /// (`MIPLIB2017StabilityFindingTests.aStoppedRunClaimsNoBoundAboveTheOptimum`). Measured in
    /// the fix cycle of the review of group STB-08 (2026-12-09): GLPK 5.0's simplex, apart from
    /// this package, reads the same 31424 rows, 48736 columns and 157504 nonzeros and finds the
    /// relaxation's optimum at 520.839888 (its KKT report: primal errors 3e-14, dual errors up
    /// to 5.2e-8). Here the interior point without crossover converges, and its duals prove by
    /// weak duality (`CompiledLP.dualBound`, `verification/lean/DualBound.lean`) the bound
    /// 520.83988788, with multipliers of 4.8e-9 in all dropped where their bound is infinite. A
    /// drop can leave a bound above the minimum (§13.17 item 13 (b)), by the multiplier times a
    /// value that has no limit on that side: 0.58 needs a value near 1.2e8. That is why the
    /// independent solve is cited.
    @Test func theRelaxationOfShiftregHasABoundAboveTheReferenceOfTheRow() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("shiftreg5-1"))
        var context = SolveContext()
        context.timeLimit = 60
        let result = try await InteriorPoint(crossover: .none).solve(lp, context: context)
        print("STB-08.4 shiftreg5-1 (reference): status \(result.status), objective \(String(describing: result.objectiveValue)), \(result.seconds) s")
        #expect(result.status == .optimal, "shiftreg5-1 without crossover: \(result.status)")
        let dual = try #require(result.dual, "shiftreg5-1: no duals, \(result.status)")
        let proved = try #require(lp.dualBound(y: dual), "shiftreg5-1: the duals prove no bound")
        print("STB-08.4 shiftreg5-1 (reference): proved bound \(proved.bound), dropped \(proved.droppedMultipliers)")
        let reference = 520.2562364680399
        #expect(proved.bound > reference + 0.5, "shiftreg5-1: proved bound \(proved.bound), reference \(reference)")
        #expect(proved.droppedMultipliers <= 1e-8, "shiftreg5-1: dropped \(proved.droppedMultipliers)")
    }
}
#endif
