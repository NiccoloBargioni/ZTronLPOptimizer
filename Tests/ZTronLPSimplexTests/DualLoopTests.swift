import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// The loops of the simplex methods without allocation or sorting (specification v0.2 §5.10,
/// group SPX-01): what the group pins before it changes how the loops work, and what each of
/// its steps adds.
@Suite struct DualLoopTests {
    /// The options of the group's runs. Everything that chooses a pivot is named, so that a
    /// later default cannot move a sequence that is pinned: the pricing, the factorization, the
    /// perturbation rule, the scaling and the conclusion (`.onKeptFactors`, the default since
    /// SPX-04.7).
    static func strategy(_ method: Simplex.Method, scaling: ScalingMode = .geometricEquilibration) -> Simplex {
        Simplex(
            method, pricing: .devex, factorization: .denseLU, perturbation: .onStall, scaling: scaling,
            conclusion: .onKeptFactors)
    }

    /// One run of `method` from the all-logical basis on an engine of its own, as
    /// `makeEngine(for:context:)` builds it (no presolve; the problem scaled by `scaling`), and
    /// the engine's trace hash after it; from SPX-01.6 also the residual checks the engine made
    /// and whether one is left due.
    static func traced(
        _ lp: CompiledLP, _ method: Simplex.Method, scaling: ScalingMode = .geometricEquilibration,
        iterationLimit: Int? = nil
    ) async throws -> (hash: UInt64, outcome: SimplexOutcome, checks: Int, due: Bool) {
        var engine = strategy(method, scaling: scaling).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(
            method: method, warmStart: .none, cutoff: nil, iterationLimit: iterationLimit, gate: &gate)
        return (engine.pivotTraceHash, outcome, engine.residualChecks, engine.residualCheckDue)
    }

    // MARK: - SPX-01.1: the trace hash and the order of ties

    /// Row SPX-01.1: two different LPs give different hashes and one LP solved twice gives the
    /// same, with both methods. The LPs are relaxations of random knapsack models, feasible and
    /// bounded; a run that pivots leaves a hash that is not 0.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theTraceHashChangesWithThePivots(_ method: Simplex.Method) async throws {
        let one = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 1, upper: 3)
        let other = InstanceGenerator.randomMILP(rows: 9, columns: 15, seed: 2, upper: 3)
        let first = try await Self.traced(one, method)
        let again = try await Self.traced(one, method)
        let second = try await Self.traced(other, method)
        #expect(first.outcome.status == .optimal && second.outcome.status == .optimal)
        #expect(first.hash == again.hash, "one LP solved twice: \(first.hash) and \(again.hash)")
        #expect(first.hash != second.hash, "two LPs: \(first.hash) and \(second.hash)")
        #expect(
            first.hash != 0 && second.hash != 0,
            "\(first.outcome.iterations) and \(second.outcome.iterations) iterations: \(first.hash), \(second.hash)")
    }

    /// The fold reads the order of the pivots and which column entered: the same two pivots in
    /// the other order, and one pivot with its two columns exchanged, give other hashes. And
    /// `exchange` folds (entering, leaving) into the engine's hash, run after run: minimize x
    /// with x ≥ 1 is one pivot of the dual method, column 0 for the logical of row 0, which is
    /// column 1. No run resets the hash; a caller's 0 does.
    @Test func theTraceHashFoldsEachExchangeInItsOrder() async throws {
        func fold(_ hash: UInt64, _ q: Int, _ p: Int) -> UInt64 { SimplexEngine.foldPivot(hash, entering: q, leaving: p) }
        #expect(fold(fold(0, 3, 7), 5, 9) != fold(fold(0, 5, 9), 3, 7))
        #expect(fold(0, 3, 7) != fold(0, 7, 3))
        #expect(fold(0, 3, 7) != 0 && fold(fold(0, 3, 7), 3, 7) != fold(0, 3, 7))

        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(0, 0, 1)]), c: [1], xl: [0], xu: [Double.infinity],
            rl: [1], ru: [Double.infinity])
        var engine = Self.strategy(.dual).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let first = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 100, gate: &gate)
        #expect(first.status == .optimal && first.iterations == 1)
        let once = engine.pivotTraceHash
        #expect(once == fold(0, 0, 1) && once != 0, "\(once)")
        let second = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 100, gate: &gate)
        #expect(second.iterations == 1)
        let twice = engine.pivotTraceHash
        #expect(twice == fold(once, 0, 1) && twice != once, "\(twice)")
        engine.pivotTraceHash = 0
        _ = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 100, gate: &gate)
        let afresh = engine.pivotTraceHash
        #expect(afresh == once, "\(afresh)")
    }

    /// The order of the breakpoints of the dual ratio test (`breakpointPrecedes`): by ratio,
    /// and at equal ratios by column. It is a total order: −0 is 0, +∞ is a ratio like another,
    /// and a ratio that is not a number comes after every number, two of them by column. So a
    /// list has one sorted order, however it arrives.
    @Test func theBreakpointOrderIsRatioThenColumn() {
        let precedes = SimplexEngine.breakpointPrecedes
        #expect(precedes(1, 9, 2, 0) && !precedes(2, 0, 1, 9))
        #expect(precedes(1, 3, 1, 4) && !precedes(1, 4, 1, 3))
        #expect(!precedes(1, 3, 1, 3))
        #expect(precedes(0, 2, -0.0, 5) && !precedes(-0.0, 5, 0, 2))
        #expect(precedes(1e300, 7, .infinity, 0) && precedes(.infinity, 0, .infinity, 1))
        #expect(precedes(.infinity, 9, .nan, 0) && !precedes(.nan, 0, .infinity, 9))
        #expect(precedes(.nan, 1, .nan, 2) && !precedes(.nan, 2, .nan, 1))

        // 600 breakpoints on six ratios, each ratio on a hundred columns.
        let values: [Double] = [0, 0.25, 1, 3, .infinity, .nan]
        var items = (0..<600).map { (ratio: values[$0 % 6], column: Int32($0)) }
        let expected = (0..<6).flatMap { value in stride(from: value, to: 600, by: 6).map { Int32($0) } }
        var state: UInt64 = 7
        for shuffle in 0..<3 {
            for i in stride(from: items.count - 1, to: 0, by: -1) {
                state = SimplexEngine.mix(state)
                items.swapAt(i, Int(state % UInt64(i + 1)))
            }
            let sorted = items.sorted { precedes($0.ratio, $0.column, $1.ratio, $1.column) }
            let columns = sorted.map(\.column)
            #expect(columns == expected, "shuffle \(shuffle)")
        }
    }

    /// The tie rule of the Harris pass (`harrisPrefers`): the larger magnitude, then the
    /// smaller ratio, then the lower column. A magnitude that is not a number is preferred to
    /// nothing.
    @Test func theHarrisPassPrefersMagnitudeThenRatioThenColumn() {
        func prefers(_ a: (Double, Double, Int32), to b: (Double, Double, Int32)) -> Bool {
            SimplexEngine.harrisPrefers(
                magnitude: a.0, ratio: a.1, column: a.2, toMagnitude: b.0, heldRatio: b.1, heldColumn: b.2)
        }
        #expect(prefers((2, 5, 9), to: (1, 0, 0)) && !prefers((1, 0, 0), to: (2, 5, 9)))
        #expect(prefers((2, 1, 9), to: (2, 3, 0)) && !prefers((2, 3, 0), to: (2, 1, 9)))
        #expect(prefers((2, 1, 4), to: (2, 1, 6)) && !prefers((2, 1, 6), to: (2, 1, 4)))
        #expect(!prefers((2, 1, 4), to: (2, 1, 4)))
        #expect(!prefers((.nan, 0, 0), to: (1, 1, 1)))
    }

    /// The order in the loop itself, on a tie that the order of arrival decided before the
    /// step. 24 rows, so that a pivot row from two rows is computed row-wise and its columns
    /// arrive in the order of `rowTouched`. Columns v, x, u (0, 1, 2), each at least 0, costs
    /// 1, 1, 3; row 0: x + u ≥ 4; row 1: v/2 + x/2 ≥ 3; every other row holds a column of its
    /// own, at its bound. The first pivot brings x in for the logical of row 0. For row 1 the
    /// candidates are then that logical and v, both with the entry 1/2 and the ratio 2; the
    /// logical arrives first. The lower column, v, enters.
    @Test func aTieOfRatioAndMagnitudeEntersTheLowerColumn() async throws {
        let m = 24
        let n = m + 1
        var entries: [(row: Int, col: Int, value: Double)] = [(0, 1, 1), (0, 2, 1), (1, 0, 0.5), (1, 1, 0.5)]
        for k in 2..<m { entries.append((k, k + 1, 1)) }
        var c = [Double](repeating: 1, count: n)
        c[2] = 3
        var rl = [Double](repeating: 0, count: m)
        rl[0] = 4
        rl[1] = 3
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: .infinity, count: n), rl: rl, ru: [Double](repeating: .infinity, count: m))
        let run = try await Self.traced(lp, .dual, scaling: .none, iterationLimit: 2)
        let first = SimplexEngine.foldPivot(0, entering: 1, leaving: n)
        let lowerColumn = SimplexEngine.foldPivot(first, entering: 0, leaving: n + 1)
        let logical = SimplexEngine.foldPivot(first, entering: n, leaving: n + 1)
        #expect(run.outcome.iterations == 2 && lowerColumn != logical)
        #expect(
            run.hash == lowerColumn,
            "\(run.hash == logical ? "the logical of row 0 entered, the first to arrive" : "another sequence: \(run.hash)")")
    }

    // MARK: - SPX-01.2: the pivot sequence on netlib is pinned

    /// One pinned run: a netlib instance, the method, and the trace hash of the run.
    struct Pin: Sendable, CustomTestStringConvertible {
        let name: String
        let method: Simplex.Method
        let hash: UInt64
        init(_ name: String, _ method: Simplex.Method, _ hash: UInt64) {
            self.name = name
            self.method = method
            self.hash = hash
        }
        var testDescription: String { "\(name) \(method)" }
    }

    /// The trace hashes of the 13 netlib instances with both methods, read in step SPX-01.2
    /// (2026-12-22, debug build, after SPX-01.1 made the order of the ratio test explicit; the
    /// same 26 values as before it). What the engine sees: the file as read, relaxed, with no
    /// presolve, scaled by `makeEngine(for:context:)` with the geometric equilibration, one
    /// thread, started from the all-logical basis. What chooses the pivots is named in
    /// `strategy`: Devex pricing, the dense LU, the perturbation `.onStall`, the conclusion
    /// `.onKeptFactors`. The counts beside each value are the run's, for the reader: only the
    /// hash is compared. On blend, sc105, sc50a and sc50b the two methods make the same pivots.
    static let pins: [Pin] = [
        Pin("adlittle", .dual, 0xbc32_af57_94f4_df7e),  // 71 iterations, 18 in phase 1, 2 factorizations
        Pin("adlittle", .primal, 0xaa9c_1aa5_7be5_e7c2),  // 116 iterations, 21 in phase 1, 3 factorizations
        Pin("afiro", .dual, 0x7b76_ce64_162f_e570),  // 20 iterations, 12 in phase 1, 2 factorizations
        Pin("afiro", .primal, 0x1eb5_80b2_5470_3127),  // 16 iterations, 6 in phase 1, 2 factorizations
        Pin("beaconfd", .dual, 0xa824_c32d_1551_41f0),  // 106 iterations, 0 in phase 1, 3 factorizations
        Pin("beaconfd", .primal, 0x645e_7c3b_52e5_a0a9),  // 115 iterations, 94 in phase 1, 3 factorizations
        Pin("blend", .dual, 0x8e3c_9080_0c39_e0dd),  // 88 iterations, 0 in phase 1, 2 factorizations
        Pin("blend", .primal, 0x8e3c_9080_0c39_e0dd),  // 88 iterations, 0 in phase 1, 2 factorizations
        Pin("degen2", .dual, 0x354a_8cab_11e0_f3b1),  // 609 iterations, 118 in phase 1, 8 factorizations
        Pin("degen2", .primal, 0xa4dd_4ecc_6d4b_1414),  // 1011 iterations, 567 in phase 1, 12 factorizations
        Pin("israel", .dual, 0xd632_3ec8_2b46_b7e6),  // 128 iterations, 12 in phase 1, 3 factorizations
        Pin("israel", .primal, 0x34ba_27bf_b5c5_2d0a),  // 135 iterations, 7 in phase 1, 3 factorizations
        Pin("kb2", .dual, 0x599c_996d_24e6_ffd9),  // 57 iterations, 0 in phase 1, 2 factorizations
        Pin("kb2", .primal, 0xd61a_7ee8_dc6a_0a16),  // 58 iterations, 0 in phase 1, 3 factorizations
        Pin("sc105", .dual, 0x2d98_7569_e68a_aee0),  // 99 iterations, 0 in phase 1, 2 factorizations
        Pin("sc105", .primal, 0x2d98_7569_e68a_aee0),  // 99 iterations, 0 in phase 1, 2 factorizations
        Pin("sc50a", .dual, 0xd2be_a918_e860_04f7),  // 49 iterations, 0 in phase 1, 2 factorizations
        Pin("sc50a", .primal, 0xd2be_a918_e860_04f7),  // 49 iterations, 0 in phase 1, 2 factorizations
        Pin("sc50b", .dual, 0x7461_cdcd_2eb4_8a46),  // 49 iterations, 0 in phase 1, 2 factorizations
        Pin("sc50b", .primal, 0x7461_cdcd_2eb4_8a46),  // 49 iterations, 0 in phase 1, 2 factorizations
        Pin("scagr7", .dual, 0x451b_3d25_dd74_59eb),  // 167 iterations, 44 in phase 1, 3 factorizations
        Pin("scagr7", .primal, 0x819d_05b4_4b3f_6721),  // 161 iterations, 131 in phase 1, 3 factorizations
        Pin("share2b", .dual, 0xbfeb_e182_7e1d_1391),  // 111 iterations, 22 in phase 1, 3 factorizations
        Pin("share2b", .primal, 0x5dbe_c11d_ffbd_f0f5),  // 106 iterations, 59 in phase 1, 3 factorizations
        Pin("stocfor1", .dual, 0x0709_8def_12eb_923c),  // 150 iterations, 130 in phase 1, 3 factorizations
        Pin("stocfor1", .primal, 0xb819_9526_0ff9_f23d),  // 98 iterations, 73 in phase 1, 2 factorizations
    ]

    /// Row SPX-01.2: the pivots of the 26 runs, in their order, are the pinned ones. Every
    /// later step of the group has to leave this test as it is. A run that ends anywhere but
    /// at the published optimum is reported apart from its hash.
    @Test(arguments: pins)
    func thePivotSequenceOnNetlibIsPinned(_ pin: Pin) async throws {
        let lp = try NetlibFixtures.load(pin.name)
        let run = try await Self.traced(lp, pin.method)
        let outcome = run.outcome
        let read = "0x" + String(run.hash, radix: 16)
        print(
            "SPX-01 PIN \(pin.name) \(pin.method) \(read) iterations \(outcome.iterations) phase1 \(outcome.phase1Iterations) factorizations \(outcome.refactorizations) checks \(run.checks)")
        let published = ReferenceValues.netlib.first { $0.name == pin.name }?.optimalObjective
        #expect(outcome.status == .optimal, "\(pin.name), \(pin.method): \(outcome.status)")
        #expect(
            published.map { abs(outcome.objective - $0) <= 1e-6 * max(1, abs($0)) } == true,
            "\(pin.name), \(pin.method): objective \(outcome.objective), published \(String(describing: published))")
        #expect(
            run.hash == pin.hash,
            "\(pin.name), \(pin.method): the run's hash is \(read), pinned 0x\(String(pin.hash, radix: 16)); \(outcome.iterations) iterations")
    }

    /// The table has one pin for each netlib instance and method.
    @Test func thePinsCoverEveryNetlibInstanceWithBothMethods() {
        let keys = Set(Self.pins.map { "\($0.name) \($0.method)" })
        #expect(Self.pins.count == 2 * NetlibFixtures.names.count && keys.count == Self.pins.count)
        for name in NetlibFixtures.names {
            #expect(keys.contains("\(name) \(Simplex.Method.dual)") && keys.contains("\(name) \(Simplex.Method.primal)"), "\(name)")
        }
    }

    // MARK: - SPX-01.3: the buffers of the dual loop belong to the engine

    /// minimize Σ x_k with x_k ≥ 0 and row k: `entry`·x_k ≥ 1, for k < rows. From the
    /// all-logical basis, which is dual feasible, the dual loop makes one pivot a row.
    static func aColumnForEachRow(_ rows: Int, entry: Double = 1) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows, cols: rows, (0..<rows).map { (row: $0, col: $0, value: entry) }),
            c: [Double](repeating: 1, count: rows), xl: [Double](repeating: 0, count: rows),
            xu: [Double](repeating: .infinity, count: rows), rl: [Double](repeating: 1, count: rows),
            ru: [Double](repeating: .infinity, count: rows))
    }

    /// Row SPX-01.3, on degen2, the largest of the 13 netlib instances (444 rows, 534
    /// columns; the dual method's run takes 609 iterations): the capacity of the engine's
    /// candidate buffer does not change between iteration 100 and the end. The capacity at
    /// iteration 100 is read on a second engine that its iteration limit stops there: the two
    /// runs are the same pivot for pivot, and the loop has no hook for a test. A second run of
    /// the engine, as a hot start makes one, finds the buffers as the first left them.
    @Test func theCandidateBufferIsReused() async throws {
        let lp = try NetlibFixtures.load("degen2")
        var gate = WorkGate(deadline: .none)
        var stopped = Self.strategy(.dual).makeEngine(for: lp, context: SolveContext())
        let early = try await stopped.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 100, gate: &gate)
        var whole = Self.strategy(.dual).makeEngine(for: lp, context: SolveContext())
        let late = try await whole.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let at100 = (candidates: stopped.candidateBuffer.capacity, flips: stopped.flipBuffer.capacity)
        let atEnd = (candidates: whole.candidateBuffer.capacity, flips: whole.flipBuffer.capacity)
        let record: Comment =
            "degen2, dual: capacities \(at100) after \(early.iterations) iterations, \(atEnd) after \(late.iterations) (\(late.status))"
        print("SPX-01.3 \(record)")
        #expect(early.iterations == 100 && late.status == .optimal && late.iterations > 100, record)
        #expect(at100.candidates > 0, record)
        // Room for a breakpoint in each nonbasic column, from the first entry of the loop:
        // grown on demand the capacity was 148 at iteration 100 and 596 at the end.
        #expect(at100.candidates >= lp.n && at100.flips >= lp.n, record)
        #expect(at100.candidates == atEnd.candidates && at100.flips == atEnd.flips, record)
        _ = try await whole.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let again = (candidates: whole.candidateBuffer.capacity, flips: whole.flipBuffer.capacity)
        #expect(again == atEnd, "a second run: \(again), the first \(atEnd)")
    }

    /// The rows the dual loop sets aside are a flag for each row and the list of the flags
    /// set: a row is listed once, and clearing walks the list and keeps its storage.
    @Test func theRejectedRowsAreClearedByTheirList() {
        var engine = Self.strategy(.dual).makeEngine(for: Self.aColumnForEachRow(8), context: SolveContext())
        let atFirst = engine.rejectedRows
        #expect(atFirst == [Bool](repeating: false, count: 8) && engine.rejectedList.isEmpty)
        engine.rejectRow(5)
        engine.rejectRow(2)
        engine.rejectRow(5)
        let listed = engine.rejectedList
        let flagged = engine.rejectedRows
        #expect(listed == [5, 2], "\(listed)")
        #expect(flagged.indices.filter { flagged[$0] } == [2, 5], "\(flagged)")
        let capacity = engine.rejectedList.capacity
        engine.clearRejectedRows()
        let cleared = engine.rejectedRows
        #expect(!cleared.contains(true) && engine.rejectedList.isEmpty, "\(cleared), \(engine.rejectedList)")
        #expect(engine.rejectedList.capacity == capacity && capacity > 0)
    }

    /// A run of the dual loop starts with no row set aside, whatever an earlier one left: the
    /// flags are the engine's now and outlive a run. With every row set aside before it, the
    /// run makes the pivots of a fresh engine and leaves no flag.
    @Test func aRunOfTheDualLoopStartsWithNoRejectedRow() async throws {
        let lp = Self.aColumnForEachRow(8)
        let fresh = try await Self.traced(lp, .dual)
        var engine = Self.strategy(.dual).makeEngine(for: lp, context: SolveContext())
        for r in 0..<8 { engine.rejectRow(r) }
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let hash = engine.pivotTraceHash
        let flags = engine.rejectedRows
        #expect(fresh.outcome.status == .optimal && fresh.outcome.iterations == 8)
        #expect(outcome.status == .optimal && outcome.iterations == 8 && hash == fresh.hash, "\(outcome.status), \(outcome.iterations)")
        #expect(!flags.contains(true) && engine.rejectedList.isEmpty, "\(flags)")
    }

    // MARK: - SPX-01.4: a heap over the candidate buffer

    /// `count` candidates on the columns 0 ..< count in a shuffled order, each with one of
    /// `ratios`, so that ratios repeat, and an entry of its own, which the order does not read.
    static func shuffledCandidates(_ count: Int, ratios: [Double], seed: UInt64) -> [DualCandidate] {
        var generator = SeededGenerator(seed: seed)
        var items = (0..<count).map { column in
            DualCandidate(
                column: Int32(column), entry: Double.random(in: 0.5...2, using: &generator),
                ratio: ratios[Int.random(in: 0..<ratios.count, using: &generator)])
        }
        items.shuffle(using: &generator)
        return items
    }

    static func inOrder(_ items: [DualCandidate]) -> [DualCandidate] {
        items.sorted { SimplexEngine.breakpointPrecedes($0.ratio, $0.column, $1.ratio, $1.column) }
    }

    /// Row SPX-01.4: 1,000 random candidates on 40 ratios, 25 to a ratio on average, come out
    /// of the heap in the order the sort of SPX-01.1 gives, each with its own entry; the pops
    /// leave the buffer empty with the storage it had.
    @Test func theHeapPopsInRatioThenColumnOrder() {
        var engine = Self.strategy(.dual).makeEngine(for: Self.aColumnForEachRow(2), context: SolveContext())
        let ratios = (0..<40).map { Double($0 * $0) / 64 }
        for seed in [1, 2, 3] as [UInt64] {
            let items = Self.shuffledCandidates(1_000, ratios: ratios, seed: seed)
            let sorted = Self.inOrder(items)
            engine.candidateBuffer = items
            engine.heapifyCandidates()
            let capacity = engine.candidateBuffer.capacity
            var popped: [DualCandidate] = []
            for _ in 0..<1_000 { popped.append(engine.popMinCandidate()) }
            let left = engine.candidateBuffer.count
            #expect(popped.map(\.column) == sorted.map(\.column), "seed \(seed)")
            #expect(popped.map(\.ratio) == sorted.map(\.ratio) && popped.map(\.entry) == sorted.map(\.entry), "seed \(seed)")
            #expect(left == 0 && engine.candidateBuffer.capacity == capacity, "seed \(seed): \(left) left")
        }
    }

    /// What the heap is between two pops, and what it does with ratios the loop does not
    /// make. After 300 pops of 1,000 the buffer holds the other 700 and is a heap: no entry
    /// comes before its parent. An infinite ratio is a ratio like another and one that is no
    /// number comes after every number, as in the order of SPX-01.1, so the pops are still the
    /// sorted order. Buffers of 0 to 3 entries come out in order too.
    @Test func theHeapKeepsTheRestInOrderWhateverTheRatios() {
        var engine = Self.strategy(.dual).makeEngine(for: Self.aColumnForEachRow(2), context: SolveContext())
        let ratios: [Double] = [0, 0.5, 0.5, 1, 7, 1e300, .infinity, .nan]
        let items = Self.shuffledCandidates(1_000, ratios: ratios, seed: 4)
        let sorted = Self.inOrder(items)
        engine.candidateBuffer = items
        engine.heapifyCandidates()
        var popped: [Int32] = []
        for _ in 0..<300 { popped.append(engine.popMinCandidate().column) }
        let rest = engine.candidateBuffer
        #expect(popped == sorted[..<300].map(\.column))
        #expect(rest.map(\.column).sorted() == sorted[300...].map(\.column).sorted())
        let outOfPlace = rest.indices.dropFirst().filter { k in
            SimplexEngine.breakpointPrecedes(rest[k].ratio, rest[k].column, rest[(k - 1) / 2].ratio, rest[(k - 1) / 2].column)
        }
        #expect(outOfPlace.isEmpty, "\(outOfPlace.count) entries come before their parents")
        for _ in 300..<1_000 { popped.append(engine.popMinCandidate().column) }
        #expect(popped == sorted.map(\.column) && items.contains { $0.ratio.isNaN } && items.contains { $0.ratio == .infinity })

        for count in 0...3 {
            for seed in [5, 6, 7] as [UInt64] {
                let few = Self.shuffledCandidates(count, ratios: [1, 1, 2], seed: seed)
                engine.candidateBuffer = few
                engine.heapifyCandidates()
                var columns: [Int32] = []
                for _ in 0..<count { columns.append(engine.popMinCandidate().column) }
                #expect(columns == Self.inOrder(few).map(\.column), "\(count) entries, seed \(seed)")
            }
        }
    }

    // MARK: - SPX-01.5: the long step pops from the heap, the Harris pass scans the rest

    /// The ratio test as the loop made it on a sorted array, until step SPX-01.5: the long
    /// step walks the breakpoints in order while its flip condition holds and more than one
    /// is left, and the Harris pass walks the rest in order and takes a strictly larger
    /// magnitude (under Bland's rule the lowest column).
    static func sortedChoice(
        _ items: [DualCandidate], gap start: Double, status: [BasisStatus], lower: [Double], upper: [Double],
        feasibility: Double, dualTolerance: Double, bland: Bool
    ) -> (entering: Int, flips: [Int32], gap: Double) {
        let candidates = inOrder(items)
        var gap = start
        var firstRemaining = 0
        var flips: [Int32] = []
        while firstRemaining < candidates.count - 1 {
            let candidate = candidates[firstRemaining]
            let j = Int(candidate.column)
            let range = upper[j] - lower[j]
            guard status[j] != .free, range < .infinity else { break }
            let reduction = abs(candidate.entry) * range
            if gap - reduction <= feasibility { break }
            gap -= reduction
            flips.append(candidate.column)
            firstRemaining += 1
        }
        var ratioMax = Double.infinity
        for k in firstRemaining..<candidates.count {
            let limit = candidates[k].ratio + dualTolerance / abs(candidates[k].entry)
            if limit < ratioMax { ratioMax = limit }
        }
        var chosen = -1
        var bestMagnitude = 0.0
        for k in firstRemaining..<candidates.count where candidates[k].ratio <= ratioMax {
            let magnitude = abs(candidates[k].entry)
            if bland {
                if chosen < 0 || candidates[k].column < candidates[chosen].column { chosen = k }
            } else if magnitude > bestMagnitude {
                bestMagnitude = magnitude
                chosen = k
            }
        }
        if chosen < 0 { chosen = firstRemaining }
        return (Int(candidates[chosen].column), flips, gap)
    }

    /// Row SPX-01.5, on the ratio test alone: for 2,000 random sets of breakpoints with ties
    /// of ratio and of magnitude, the choice from the heap and the unordered scan is the one
    /// the sorted array gave: the entering column, the flipped columns in their order, and
    /// what is left of the gap, bit for bit. The engine is one row over 40 columns, a quarter
    /// each boxed by 1, boxed by 2.5, bounded below only, and free; a quarter of the sets is
    /// chosen under Bland's rule.
    @Test func theHeapAndTheScanChooseWhatTheSortedArrayChose() {
        let columns = 40
        let width: [Double] = [1, 2.5, .infinity, .infinity]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: columns, (0..<columns).map { (row: 0, col: $0, value: 1) }),
            c: [Double](repeating: 1, count: columns), xl: (0..<columns).map { $0 % 4 == 3 ? -Double.infinity : 0 },
            xu: (0..<columns).map { width[$0 % 4] }, rl: [1], ru: [Double.infinity])
        var engine = Self.strategy(.dual, scaling: .none).makeEngine(for: lp, context: SolveContext())
        let status = engine.status, lower = engine.lower, upper = engine.upper
        let feasibility = engine.tol.primalFeasibility, dualTolerance = engine.tol.dualFeasibility
        #expect((0..<columns).allSatisfy { (status[$0] == .free) == ($0 % 4 == 3) && upper[$0] - lower[$0] == width[$0 % 4] })

        var generator = SeededGenerator(seed: 5)
        let bases: [Double] = [0, 0.5, 0.5, 1, 2]
        let offsets: [Double] = [0, 0, 0, 1e-9, 3e-8]
        let magnitudes: [Double] = [0.5, 1, 1, 2]
        var differing: [String] = []
        var withFlips = 0, underBland = 0, withTies = 0
        for trial in 0..<2_000 {
            let count = Int.random(in: 1...columns, using: &generator)
            var order = Array(0..<columns)
            order.shuffle(using: &generator)
            let items = order.prefix(count).map { column in
                DualCandidate(
                    column: Int32(column), entry: magnitudes[Int.random(in: 0..<4, using: &generator)],
                    ratio: bases[Int.random(in: 0..<5, using: &generator)] + offsets[Int.random(in: 0..<5, using: &generator)])
            }
            let start = [0.3, 2, 6, 15, 40][Int.random(in: 0..<5, using: &generator)] * Double.random(in: 0.5...1, using: &generator)
            let bland = trial % 4 == 3
            let expected = Self.sortedChoice(
                items, gap: start, status: status, lower: lower, upper: upper, feasibility: feasibility,
                dualTolerance: dualTolerance, bland: bland)
            engine.blandRemaining = bland ? 5 : 0
            engine.candidateBuffer = items
            var gap = start
            let entering = engine.chooseDualEntering(gap: &gap)
            let flips = engine.flipBuffer
            if entering != expected.entering || flips != expected.flips || gap != expected.gap {
                differing.append("trial \(trial): \(entering) after \(flips) with \(gap) left, sorted \(expected)")
            }
            if !expected.flips.isEmpty { withFlips += 1 }
            if bland { underBland += 1 }
            if Set(items.map(\.ratio)).count < items.count { withTies += 1 }
        }
        #expect(differing.isEmpty, "\(differing.count) of 2,000 differ; the first: \(differing.prefix(3))")
        #expect(withFlips > 500 && underBland == 500 && withTies > 1_500, "\(withFlips) with flips, \(withTies) with ties")
    }

    // MARK: - SPX-01.6: the dual loop checks the residual when a check is due, not every 50 iterations

    /// Row SPX-01.6: a pivot of 1e-8 still brings one residual check, at the top of the next
    /// iteration. The dual method's model is minimize x with 1e-8·x ≥ 1, the primal method's
    /// minimize −x with 1e-8·x ≤ 1, unscaled: one pivot each, on that entry. Stopped by its
    /// iteration limit right after the pivot, the engine holds the check as due; the whole run
    /// makes one check more than the same run on an entry of 1e-6, which is no small pivot.
    /// The count is the engine's (`residualChecks`: every call of `checkResidual`).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aSmallPivotStillTriggersTheResidualCheck(_ method: Simplex.Method) async throws {
        func model(_ entry: Double) -> CompiledLP {
            method == .dual
                ? Self.aColumnForEachRow(1, entry: entry)
                : CompiledLP(
                    a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(0, 0, entry)]), c: [-1], xl: [0], xu: [Double.infinity],
                    rl: [-Double.infinity], ru: [1])
        }
        let stopped = try await Self.traced(model(1e-8), method, scaling: .none, iterationLimit: 1)
        let small = try await Self.traced(model(1e-8), method, scaling: .none)
        let large = try await Self.traced(model(1e-6), method, scaling: .none)
        let record: Comment =
            "\(method): \(small.checks) checks with the pivot of 1e-8 (\(small.outcome.status), \(small.outcome.iterations) iterations), \(large.checks) with 1e-6 (\(large.outcome.status), \(large.outcome.iterations)); stopped after \(stopped.outcome.iterations): \(stopped.checks) checks, due \(stopped.due)"
        print("SPX-01.6 \(record)")
        #expect(stopped.outcome.iterations == 1 && small.outcome.iterations == 1 && large.outcome.iterations == 1, record)
        #expect(small.outcome.status == .optimal && large.outcome.status == .optimal, record)
        #expect(stopped.due, record)
        #expect(!small.due && !large.due, record)
        #expect(small.checks == large.checks + 1, record)
    }

    /// The rule the row deletes: the dual loop no longer checks the residual every 50
    /// iterations. 60 rows with a column each are 60 pivots of size 1 on one factorization
    /// (the dense LU is built anew after 100 updates); the run makes the checks of the run of
    /// 40 rows, where it made one more, at the top of the iteration after the fiftieth.
    @Test func theDualLoopChecksTheResidualOnlyWhenACheckIsDue() async throws {
        let short = try await Self.traced(Self.aColumnForEachRow(40), .dual, scaling: .none)
        let long = try await Self.traced(Self.aColumnForEachRow(60), .dual, scaling: .none)
        let record: Comment =
            "\(long.checks) checks in \(long.outcome.iterations) iterations and \(long.outcome.refactorizations) factorizations, \(short.checks) in \(short.outcome.iterations) and \(short.outcome.refactorizations)"
        print("SPX-01.6 \(record)")
        #expect(short.outcome.status == .optimal && long.outcome.status == .optimal, record)
        #expect(short.outcome.iterations == 40 && long.outcome.iterations == 60, record)
        #expect(short.outcome.refactorizations == long.outcome.refactorizations, record)
        #expect(long.checks == short.checks && long.checks > 0, record)
    }

    /// What lowers a check that is due: the check itself, and a factorization built afresh
    /// (as the count of iterations since the last check was set to 0 by both). The small pivot
    /// is the constant it was, now in `SimplexConstants`.
    @Test func aDueCheckIsLoweredByACheckAndByAFactorization() async throws {
        var engine = Self.strategy(.dual, scaling: .none).makeEngine(for: Self.aColumnForEachRow(3), context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let before = engine.residualChecks
        #expect(outcome.status == .optimal && before > 0)
        engine.residualCheckDue = true
        let recomputed = try engine.checkResidual()
        let afterTheCheck = engine.residualCheckDue
        #expect(!recomputed && !afterTheCheck && engine.residualChecks == before + 1)
        engine.residualCheckDue = true
        try engine.refactorize()
        let afterTheFactorization = engine.residualCheckDue
        #expect(!afterTheFactorization && engine.residualChecks == before + 1)
        #expect(SimplexEngine.smallPivot == 1e-7)
    }

    // MARK: - SPX-01.7: the primal loop: the engine's buffers, the same residual rule

    /// minimize −Σ x_k with x_k ≥ 0 and row k: x_k ≤ 1, for k < rows. From the all-logical
    /// basis, which is primal feasible, the primal loop makes one pivot of size 1 a column.
    static func aRowBoundForEachColumn(_ rows: Int) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows, cols: rows, (0..<rows).map { (row: $0, col: $0, value: 1) }),
            c: [Double](repeating: -1, count: rows), xl: [Double](repeating: 0, count: rows),
            xu: [Double](repeating: .infinity, count: rows), rl: [Double](repeating: -.infinity, count: rows),
            ru: [Double](repeating: 1, count: rows))
    }

    /// Row SPX-01.7, the same residual rule: the primal loop no longer checks every 50
    /// iterations either. 60 pivots of size 1 on one factorization make the checks of 40,
    /// where they made one more.
    @Test func thePrimalLoopChecksTheResidualOnlyWhenACheckIsDue() async throws {
        let short = try await Self.traced(Self.aRowBoundForEachColumn(40), .primal, scaling: .none)
        let long = try await Self.traced(Self.aRowBoundForEachColumn(60), .primal, scaling: .none)
        let record: Comment =
            "\(long.checks) checks in \(long.outcome.iterations) iterations and \(long.outcome.refactorizations) factorizations, \(short.checks) in \(short.outcome.iterations) and \(short.outcome.refactorizations)"
        print("SPX-01.7 primal: \(record)")
        #expect(short.outcome.status == .optimal && long.outcome.status == .optimal, record)
        #expect(short.outcome.iterations == 40 && long.outcome.iterations == 60, record)
        #expect(short.outcome.refactorizations == long.outcome.refactorizations, record)
        #expect(long.checks == short.checks && long.checks > 0, record)
    }

    /// Row SPX-01.7, the buffer of the primal loop: the breakpoints of the long-step ratio
    /// test of phase 1 are the engine's. On degen2 (444 rows; the primal method's run takes
    /// 1,011 iterations, 567 of them in phase 1) the buffer has room for two breakpoints a
    /// row from the first ratio test on, the same at iteration 100, read on an engine its
    /// iteration limit stops there, at the end, and after a second run.
    ///
    /// A buffer released and reserved again at every ratio test has that capacity each time
    /// (group review of SPX-01, plant 5), so the storage itself is watched as well: the one the
    /// first run leaves is alive after the second, so no ratio test of that run gave it up.
    @Test func thePrimalBreakpointBufferIsReused() async throws {
        let lp = try NetlibFixtures.load("degen2")
        var gate = WorkGate(deadline: .none)
        var stopped = Self.strategy(.primal).makeEngine(for: lp, context: SolveContext())
        let early = try await stopped.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: 100, gate: &gate)
        var whole = Self.strategy(.primal).makeEngine(for: lp, context: SolveContext())
        let late = try await whole.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let at100 = stopped.primalBreakpoints.capacity, atEnd = whole.primalBreakpoints.capacity
        let record: Comment =
            "degen2, primal: capacity \(at100) after \(early.iterations) iterations (\(early.phase1Iterations) in phase 1), \(atEnd) after \(late.iterations) (\(late.phase1Iterations) in phase 1, \(late.status))"
        print("SPX-01.7 \(record)")
        #expect(early.iterations == 100 && early.phase1Iterations > 0 && late.status == .optimal && late.iterations > 100, record)
        #expect(at100 >= 2 * lp.m && at100 == atEnd, record)
        let left = StorageWatch(whole.primalBreakpoints)
        let second = try await whole.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let again = whole.primalBreakpoints.capacity
        #expect(again == atEnd, "a second run: \(again), the first \(atEnd)")
        #expect(second.phase1Iterations > 0, "\(second.phase1Iterations) iterations of the second run in phase 1")
        #expect(left.isAlive, "a ratio test of the second run gave the buffer up and reserved another")
    }

    /// Whether the storage an array had is still held by someone. The reference is weak: it
    /// keeps nothing alive and does not count when the array asks whether its storage is its
    /// own, so watching a buffer changes nothing about it. Neither the capacity nor the address
    /// tells a buffer that is kept from one made anew: the allocator gives the same block back.
    final class StorageWatch {
        private weak var storage: AnyObject?
        init<Element>(_ array: [Element]) { storage = unsafeBitCast(array, to: AnyObject.self) }
        var isAlive: Bool { storage != nil }
    }

    /// The watch itself: it sees a buffer made anew at the same size, and does not take a
    /// buffer filled again for one.
    @Test func theStorageWatchTellsAKeptBufferFromOneMadeAnew() {
        var buffer: [Double] = []
        buffer.reserveCapacity(888)
        let first = StorageWatch(buffer)
        for round in 0..<3 {
            buffer.removeAll(keepingCapacity: true)
            for k in 0..<888 { buffer.append(Double(round + k)) }
        }
        let afterFilling = first.isAlive
        buffer = []
        buffer.reserveCapacity(888)
        #expect(afterFilling && !first.isAlive && buffer.capacity >= 888)
    }

    /// The other arrays the primal loop made in an iteration, on the path where a candidate
    /// kernel scans for the entering column: the eligibility codes, the costs and the weights
    /// it hands to the kernel. They are the engine's, n entries each, filled in place at each
    /// scan. With the honest kernel of `KernelSeamTests` forced on share2b the run scans, ends
    /// at the published optimum, and leaves the three buffers at their size.
    ///
    /// Sizes and optimum are the same when the buffers hold the wrong thing, as the engine looks
    /// at every candidate again, and when they are made anew (group review of SPX-01, plants 2, 3
    /// and 6). So the test also reads what they hold after the last scan, which no pivot
    /// follows: the code of every column for the basis the run ends on, "none" for a basic one,
    /// and the costs and weights of phase 2; in a run stopped in phase 1, costs of 0; and it
    /// watches the storages through a second run.
    @Test func theKernelScanFillsTheEnginesBuffers() async throws {
        let lp = try NetlibFixtures.load("share2b")
        let log = ScanLog()
        var context = SolveContext()
        context.metal = .forced
        context.accelerator = StubProvider(honest: true, log: log)
        var engine = Simplex(.primal).makeEngine(for: lp, context: context)
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let sizes = [engine.scanEligibility.count, engine.scanCosts.count, engine.scanWeights.count]
        let scans = await log.scans
        let published = ReferenceValues.netlib.first { $0.name == "share2b" }?.optimalObjective
        #expect(outcome.status == .optimal && scans > 0, "\(outcome.status), \(scans) scans")
        #expect(published.map { abs(outcome.objective - $0) <= 1e-6 * max(1, abs($0)) } == true, "\(outcome.objective)")
        #expect(sizes == [lp.n, lp.n, lp.n], "\(sizes) for \(lp.n) columns after \(scans) scans")

        // A second run on the same engine, with an iteration limit it does not reach: without one
        // a solve ends with a refinement, which may pivot after the last scan.
        let left = [StorageWatch(engine.scanEligibility), StorageWatch(engine.scanCosts), StorageWatch(engine.scanWeights)]
        let second = try await engine.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: 10_000, gate: &gate)
        let more = await log.scans - scans
        #expect(second.status == .optimal && more > 0, "\(second.status), \(more) scans")
        let kept = left.map(\.isAlive)
        #expect(kept == [true, true, true], "the buffers of codes, costs and weights kept: \(kept)")
        var codes = [UInt8](repeating: PricingEligibility.none, count: lp.n)
        for j in 0..<lp.n where engine.pos[j] < 0 {
            switch engine.status[j] {
            case .atLower: codes[j] = PricingEligibility.increase
            case .atUpper: codes[j] = PricingEligibility.decrease
            case .free: codes[j] = PricingEligibility.either
            default: break
            }
        }
        let basic = (0..<lp.n).count { engine.pos[$0] >= 0 }
        let wrongCodes = (0..<lp.n).count { engine.scanEligibility[$0] != codes[$0] }
        #expect(basic > 0 && wrongCodes == 0, "\(wrongCodes) of \(lp.n) codes are not those of the last basis, \(basic) columns are basic")
        let costs = engine.scanCosts == Array(engine.cost.prefix(lp.n)), weights = engine.scanWeights == Array(engine.devex.prefix(lp.n))
        #expect(costs && weights, "handed over as they are in phase 2: costs \(costs), weights \(weights)")

        var stopped = Simplex(.primal).makeEngine(for: lp, context: context)
        let early = try await stopped.run(
            method: .primal, warmStart: .none, cutoff: nil, iterationLimit: outcome.phase1Iterations / 2, gate: &gate)
        let costly = stopped.scanCosts.count { $0 != 0 }
        #expect(early.iterations > 0 && early.phase1Iterations == early.iterations, "\(early.iterations), \(early.phase1Iterations) in phase 1")
        #expect(stopped.scanCosts.count == lp.n && costly == 0, "\(costly) costs other than 0 handed over in phase 1")
    }
}
