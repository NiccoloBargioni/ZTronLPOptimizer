import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Group TRE-02 (specification v0.2 §8.9): dual proofs from infeasible nodes, behind
/// `SearchOptions.dualProofs`, which is off by default. The proofs the steps stand on are
/// `verification/lean/DualProofs.lean` (R1 to R9).
@Suite struct DualProofTests {
    static let inf = Double.infinity

    // MARK: - Models

    /// x (column 0) and w (column 1) binary, u, v and t (columns 2 to 4) integer in [0, 1000]:
    ///
    ///     u − v − 2x ≥ −1,   v − t − 2x ≥ −1,   t − u − 2x ≥ −1,
    ///
    /// each row multiplied by its entry of `scale`. The three rows add up to −6x ≥ −3: the LP
    /// has x ≤ 0.5, and the branch x ≥ 1 is infeasible by all three rows together and by no
    /// two of them. Row by row a propagation only moves the bounds of u, v and t by a unit a
    /// pass, over a range of 1000. The costs push x and w up; w is in no row.
    static func cycle(scale: [Double] = [1, 1, 1]) -> CompiledLP {
        let (p, q, r) = (scale[0], scale[1], scale[2])
        return NodePropagationTests.problem(
            c: [-1, -1, 0, 0, 0], xl: [0, 0, 0, 0, 0], xu: [1, 1, 1000, 1000, 1000], integers: [0, 1, 2, 3, 4],
            rows: [
                ([(2, p), (3, -p), (0, -2 * p)], -p, inf), ([(3, q), (4, -q), (0, -2 * q)], -q, inf),
                ([(4, r), (2, -r), (0, -2 * r)], -r, inf),
            ])
    }

    /// Model `seed` of the group's family: 7 integer columns in [0, 3] and 5 rows with whole
    /// coefficients of both signs around a planted point, which keeps the model feasible: two
    /// equations, one ≥ row and two ≤ rows, the last three with a slack of 0 to 2 at the
    /// planted point. Whole costs of both signs, a minimization. 4⁷ = 16,384 points in the box.
    static func model(_ seed: Int) -> CompiledLP {
        let n = 7
        var rng = SeededGenerator(seed: UInt64(7_000 + seed))
        let planted = (0..<n).map { _ in Double(rng.integer(in: 0...3)) }
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        for i in 0..<5 {
            var entries: [(Int, Double)] = []
            var activity = 0.0
            for j in 0..<n where rng.chance(0.6) {
                let drawn = rng.integer(in: -4...5)
                let a = Double(drawn == 0 ? 1 : drawn)
                entries.append((j, a))
                activity += a * planted[j]
            }
            if entries.count < 2 {
                entries = [(i, 1), (i + 1, 1)]
                activity = planted[i] + planted[i + 1]
            }
            switch i {
            case 0, 1: rows.append((entries, activity, activity))
            case 2: rows.append((entries, activity - Double(rng.integer(in: 0...2)), inf))
            default: rows.append((entries, -inf, activity + Double(rng.integer(in: 0...2))))
            }
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: -5...5)) }
        return NodePropagationTests.problem(
            c: c, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 3, count: n),
            integers: (0..<n).map { Int32($0) }, rows: rows)
    }

    /// Model `seed` of the second family of row TRE-02.8, in which a node's LP is infeasible
    /// by several rows together and by no row alone, so that the propagation of the node does
    /// not close it first: 10 binary columns, 14 rows x_i + x_j ≤ 1 between pairs that a
    /// planted set of four columns does not both hold, and three rows Σ x ≥ 2 over five
    /// columns each, two of them planted. The planted set keeps the model feasible. Whole
    /// costs of both signs, a minimization. 2¹⁰ = 1,024 points in the box.
    static func packing(_ seed: Int) -> CompiledLP {
        let n = 10
        var rng = SeededGenerator(seed: UInt64(9_000 + seed))
        func shuffled(_ items: [Int], _ rng: inout SeededGenerator) -> [Int] {
            var items = items
            for i in stride(from: items.count - 1, to: 0, by: -1) { items.swapAt(i, rng.integer(in: 0...i)) }
            return items
        }
        let order = shuffled(Array(0..<n), &rng)
        let (planted, others) = (Array(order.prefix(4)), Array(order.suffix(6)))
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        var pairs = Set<[Int]>()
        while pairs.count < 14 {
            let (i, j) = (rng.integer(in: 0...(n - 1)), rng.integer(in: 0...(n - 1)))
            guard i < j, !(planted.contains(i) && planted.contains(j)), pairs.insert([i, j]).inserted else { continue }
            rows.append(([(i, 1), (j, 1)], -inf, 1))
        }
        for _ in 0..<3 {
            let members = (shuffled(planted, &rng).prefix(2) + shuffled(others, &rng).prefix(3)).sorted()
            rows.append((members.map { ($0, 1) }, 2, inf))
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: -5...5)) }
        return NodePropagationTests.problem(
            c: c, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            integers: (0..<n).map { Int32($0) }, rows: rows)
    }

    /// Model `seed` of the third family of row TRE-02.8, `cycle` with drawn numbers: three
    /// binary columns b_i and three integer columns z_i in [0, 25], and the rows
    ///
    ///     z_i − z_(i+1) − a_i·b_i ≥ −c_i,   a_i in {2, 3}, c_i in {1, 2},
    ///
    /// which add up to Σ a_i·b_i ≤ Σ c_i. A node with too many b_i at 1 is infeasible by the
    /// three rows together; its propagation moves the z_i by a unit a pass and ends at its
    /// work limit. b = 0 with equal z_i is a point. The costs push the b_i up and the z_i
    /// down. 8·26³ = 140,608 points in the box.
    static func cycles(_ seed: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(11_000 + seed))
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        for i in 0..<3 {
            let a = Double(rng.integer(in: 2...3))
            let c = Double(rng.integer(in: 1...2))
            rows.append(([(3 + i, 1), (3 + (i + 1) % 3, -1), (i, -a)], -c, inf))
        }
        let c = (0..<3).map { _ in -Double(rng.integer(in: 1...5)) } + (0..<3).map { _ in Double(rng.integer(in: 0...2)) }
        return NodePropagationTests.problem(
            c: c, xl: [Double](repeating: 0, count: 6), xu: [1, 1, 1, 25, 25, 25], integers: [0, 1, 2, 3, 4, 5],
            rows: rows)
    }

    // MARK: - With the option off nothing changes

    /// One deterministic search of `lp` with everything but `options` at its default, as one
    /// line: the status (its name), the bits of the objective and of the bound, the nodes,
    /// the node LPs (the nodes less those closed by propagation) and the LP iterations.
    static func fingerprintLine(_ name: String, _ lp: CompiledLP, _ options: SearchOptions) async throws -> String {
        let analysis = try await BranchAndBound(search: options, deterministic: true).solve(lp, context: SolveContext())
        func bits(_ value: Double?) -> String { value.map { String($0.bitPattern, radix: 16) } ?? "nil" }
        let status = "\(analysis.status)".split(separator: "(").first.map(String.init) ?? ""
        return "\(name): \(status) objective \(bits(analysis.objectiveValue)) bound \(bits(analysis.bound)) "
            + "nodes \(analysis.nodesProcessed) node LPs \(analysis.nodesProcessed - analysis.nodesClosedByPropagation) "
            + "LP iterations \(analysis.lpIterations)"
    }

    /// The searches of `DualProofFingerprint.recorded`: 42 models (the first 30 of the family
    /// of row TRE-01.7, 20 pure integer and 10 mixed, and the first 12 of `model`), each
    /// searched without any option and with `nodePropagation` alone. `dualProofs` is off in all.
    static func fingerprint() async throws -> [String] {
        var lines: [String] = []
        for (name, options) in [("none", SearchOptions.none), ("nodePropagation", SearchOptions(nodePropagation: true))] {
            for k in 1...30 {
                lines.append(try await fingerprintLine("\(name), small \(k)", NodePropagationTests.smallMILP(k).lp, options))
            }
            for seed in 1...12 {
                lines.append(try await fingerprintLine("\(name), family \(seed)", model(seed), options))
            }
        }
        return lines
    }

    /// Row TRE-02.6, "with `dualProofs` off … the deterministic results equal those recorded
    /// before this step": 84 deterministic searches report what they reported on the tree
    /// before the group (`DualProofFingerprint`), to the bit of the objective and of the
    /// bound and to the node, the node LP and the LP iteration.
    @Test func withDualProofsOffNothingChangesByOneBit() async throws {
        let lines = try await Self.fingerprint()
        #expect(lines.count == 84)
        #expect(DualProofFingerprint.recorded.count == 84)
        var differing = 0
        for (index, line) in lines.enumerated()
        where index >= DualProofFingerprint.recorded.count || DualProofFingerprint.recorded[index] != line {
            differing += 1
            print("FP|\(line)")
        }
        #expect(differing == 0)
    }

    // MARK: - TRE-02.1: the ray of an infeasible node LP

    /// The branch x ≥ 1 of column 0.
    static let up = [BoundChange(column: 0, lower: 1, upper: 1)]

    /// Row TRE-02.1. After `solveNode` on an infeasible node the engine's ray has one entry
    /// for each row of the worker's problem and passes `farkasCheck` on `lp.applying(changes)`,
    /// the problem before scaling under the node's bounds: with both methods, on rows of one
    /// scale and on rows a factor of a million apart, and on a second infeasible node of the
    /// same worker. The ray is that of the last run: after a node with an optimum there is
    /// none, and a node whose bounds cross is infeasible without a ray.
    @Test func anInfeasibleNodeLPReportsItsRay() async throws {
        for method in [Simplex.Method.dual, .primal] {
            for lp in [Self.cycle(), Self.cycle(scale: [1000, 1, 0.001])] {
                let engine = Simplex(method)
                var worker = engine.makeWorker(lp: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                let root = try await engine.solveRoot(&worker, gate: &gate)
                guard case .optimal = root.outcome else {
                    Issue.record("\(method): the root is \(root.outcome)")
                    continue
                }
                #expect(engine.infeasibilityRay(worker) == nil, "\(method): a ray after an optimal root")

                let both = Self.up + [BoundChange(column: 1, lower: 1, upper: 1)]
                for changes in [Self.up, both] {
                    let node = try await engine.solveNode(
                        &worker, changes: changes, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                    guard case .infeasible = node.outcome else {
                        Issue.record("\(method): the node \(changes) is \(node.outcome)")
                        continue
                    }
                    let ray = engine.infeasibilityRay(worker)
                    #expect(ray?.count == lp.m, "\(method): \(String(describing: ray))")
                    #expect(lp.applying(changes).farkasCheck(ray ?? []).certifies, "\(method): \(String(describing: ray))")
                    // The problem without the node's bound has a point: no ray certifies there.
                    #expect(lp.farkasCheck(ray ?? []).certifies == false)
                }

                let down = [BoundChange(column: 0, lower: 0, upper: 0)]
                let open = try await engine.solveNode(
                    &worker, changes: down, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                guard case .optimal = open.outcome else {
                    Issue.record("\(method): the node x = 0 is \(open.outcome)")
                    continue
                }
                #expect(engine.infeasibilityRay(worker) == nil, "\(method): the ray of an earlier node")

                // Bounds that cross: infeasible before any pivot, and no row combination says so.
                let crossed = [BoundChange(column: 2, lower: 5, upper: 4)]
                let none = try await engine.solveNode(
                    &worker, changes: crossed, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                guard case .infeasible = none.outcome else {
                    Issue.record("\(method): the node with crossed bounds is \(none.outcome)")
                    continue
                }
                #expect(engine.infeasibilityRay(worker) == nil, "\(method): a ray for crossed bounds")
            }
        }
    }

    /// Row TRE-02.1, "a stub engine returns `nil`": an engine that does not say otherwise has
    /// no ray, also after an infeasible node of the simplex underneath it.
    @Test func anEngineWithoutARayReportsNone() async throws {
        let lp = Self.cycle()
        let stub = NodePropagationTests.RecordingEngine()
        var worker = stub.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await stub.solveRoot(&worker, gate: &gate)
        let node = try await stub.solveNode(
            &worker, changes: Self.up, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
        guard case .infeasible = node.outcome else {
            Issue.record("the node is \(node.outcome)")
            return
        }
        #expect(stub.infeasibilityRay(worker) == nil)
    }

    // MARK: - TRE-02.2: the row of a ray

    /// x + y ≥ 3 and x − y ≤ 1 over two integer columns in [0, 4]: the row's example.
    static func twoRows() -> CompiledLP {
        NodePropagationTests.problem(
            c: [0, 0], xl: [0, 0], xu: [4, 4], integers: [0, 1],
            rows: [([(0, 1), (1, 1)], 3, inf), ([(0, 1), (1, -1)], -inf, 1)])
    }

    /// Whether `values` is `expected`, entry for entry, within `tolerance`.
    static func near(_ values: [Double]?, _ expected: [Double], within tolerance: Double) -> Bool {
        guard let values, values.count == expected.count else { return false }
        return zip(values, expected).allSatisfy { abs($0 - $1) <= tolerance }
    }

    /// Row TRE-02.2. For `x + y ≥ 3` and `x − y ≤ 1` with the ray (1, −0.5) the row is
    /// `0.5x + 1.5y ≥ 2.5` to 1e-12: the positive multiplier takes its row's lower bound, the
    /// negative one its row's upper bound. A row of a ray does not read the cutoff.
    @Test func theRowOfARayIsTheAggregatedRow() {
        let row = DualProofRow.fromRay([1, -0.5], lp: Self.twoRows())
        #expect(row?.columns == [0, 1])
        #expect(Self.near(row?.coefficients, [0.5, 1.5], within: 1e-12), "\(String(describing: row))")
        #expect(Self.near(row.map { [$0.constant] }, [2.5], within: 1e-12), "\(String(describing: row))")
        #expect(row?.usesCutoff == false)
        // A column whose terms cancel is not stored: (1, −1) gives 2y ≥ 2.
        let cancelled = DualProofRow.fromRay([1, -1], lp: Self.twoRows())
        #expect(cancelled?.columns == [1])
        #expect(cancelled?.coefficients == [2] && cancelled?.constant == 2, "\(String(describing: cancelled))")
    }

    /// `DualProofs.lean`, `R1_row`: for any multipliers whose constant exists the row holds at
    /// every point that satisfies the rows; no box and no certificate enter. On six models of
    /// the family, twenty random multiplier vectors each (either sign on an equation, the sign
    /// of its one side on an inequality): the row holds at every enumerated feasible point.
    @Test func theRowOfAnyMultipliersHoldsAtEveryFeasiblePoint() {
        for seed in 1...6 {
            let lp = Self.model(seed)
            guard let points = IntegerEnumeration.feasiblePoints(of: lp), !points.isEmpty else {
                Issue.record("model \(seed) has no list of points")
                continue
            }
            var rng = SeededGenerator(seed: UInt64(seed))
            for _ in 0..<20 {
                let y = (0..<lp.m).map { i -> Double in
                    let size = rng.uniform(in: 0...3)
                    if lp.rl[i] == lp.ru[i] { return rng.chance(0.5) ? size : -size }
                    return lp.rl[i].isFinite ? size : -size
                }
                guard let row = DualProofRow.fromRay(y, lp: lp) else {
                    Issue.record("model \(seed): no row for \(y)")
                    continue
                }
                var worst = -Self.inf
                for point in points { worst = max(worst, row.constant - row.activity(at: point)) }
                #expect(worst <= 1e-9, "model \(seed), y = \(y): missed by \(worst)")
            }
        }
    }

    /// `DualProofs.lean`, `R1d_missing_bound` and `R3b_with_cuts` (the report's points 2 and
    /// 3): a multiplier that leans on a row bound the problem has not is set to zero when it
    /// is negligible (`CompiledLP.farkasNegligible` of the largest), in the coefficients and in
    /// the constant alike, and refuses the row otherwise; a vector that has not one entry for
    /// each row of the problem, or one that is not finite, gives no row.
    @Test func aMultiplierOnAMissingBoundIsZeroedOrRefusesTheRow() {
        // The two rows, and 10⁶·x ≤ 7·10⁶ as a third, which has no lower bound.
        let lp = NodePropagationTests.problem(
            c: [0, 0], xl: [0, 0], xu: [4, 4], integers: [0, 1],
            rows: [([(0, 1), (1, 1)], 3, Self.inf), ([(0, 1), (1, -1)], -Self.inf, 1), ([(0, 1e6)], -Self.inf, 7e6)])
        let plain = DualProofRow.fromRay([1, -0.5, 0], lp: lp)
        #expect(plain?.coefficients == [0.5, 1.5] && plain?.constant == 2.5, "\(String(describing: plain))")
        // 1e-10 of the largest on the missing lower bound: as if it were 0, bit for bit. Left
        // in the coefficients it would add 1e-4 to that of x.
        #expect(DualProofRow.fromRay([1, -0.5, 1e-10], lp: lp) == plain)
        #expect(plain != nil)
        // 1e-6 of the largest is no rounding: the row leans on a bound that is not there.
        #expect(DualProofRow.fromRay([1, -0.5, 1e-6], lp: lp) == nil)
        // The same size on the upper bound, which exists, is a term like any other.
        let leaning = DualProofRow.fromRay([1, -0.5, -1e-6], lp: lp)
        #expect(Self.near(leaning?.coefficients, [-0.5, 1.5], within: 1e-12), "\(String(describing: leaning))")
        #expect(Self.near(leaning.map { [$0.constant] }, [-4.5], within: 1e-12), "\(String(describing: leaning))")
        // A ray of the problem without its last row is not a ray of this problem.
        #expect(DualProofRow.fromRay([1, -0.5], lp: lp) == nil)
        #expect(DualProofRow.fromRay([1, -0.5, 0, 0], lp: lp) == nil)
        #expect(DualProofRow.fromRay([1, .nan, 0], lp: lp) == nil)
        #expect(DualProofRow.fromRay([.infinity, -0.5, 0], lp: lp) == nil)
    }

    /// `DualProofs.lean`, `R9a_flipped_sign_passes_the_check` (the report's point 10: test the
    /// row, not only the ray): the constant of the row less its largest activity over the
    /// node's box is the value of `farkasCheck` for the ray, and positive. On the node x ≥ 1 of
    /// `cycle` with the ray of either method, and on the row's example over [0, 1]².
    @Test func theGapOfTheRowIsTheValueOfTheCheck() async throws {
        let example = Self.twoRows().withColumnBounds(xl: [0, 0], xu: [1, 1])
        let byHand = DualProofRow.fromRay([1, -0.5], lp: example)
        let gap = (byHand?.constant ?? .nan) - (byHand?.largestActivity(lower: example.xl, upper: example.xu) ?? .nan)
        #expect(abs(gap - 0.5) <= 1e-12 && abs(example.farkasCheck([1, -0.5]).value - 0.5) <= 1e-12, "\(gap)")

        for method in [Simplex.Method.dual, .primal] {
            let lp = Self.cycle()
            let engine = Simplex(method)
            var worker = engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let root = try await engine.solveRoot(&worker, gate: &gate)
            _ = try await engine.solveNode(
                &worker, changes: Self.up, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
            guard let ray = engine.infeasibilityRay(worker) else {
                Issue.record("\(method): no ray")
                continue
            }
            let node = lp.applying(Self.up)
            let check = node.farkasCheck(ray)
            let row = DualProofRow.fromRay(ray, lp: lp)
            let own = (row?.constant ?? .nan) - (row?.largestActivity(lower: node.xl, upper: node.xu) ?? .nan)
            #expect(check.certifies && own > 0, "\(method): \(own), check \(check.value)")
            #expect(abs(own - check.value) <= 1e-9 * max(1, abs(check.value)), "\(method): \(own), check \(check.value)")
            // The row says x ≤ 0.5 and holds at the points with x = 0.
            for point in [[0.0, 0, 0, 0, 0], [0, 1, 7, 7, 7], [0, 1, 1000, 999, 1000]] {
                #expect((row?.activity(at: point) ?? -Self.inf) >= (row?.constant ?? Self.inf) - 1e-9, "\(point)")
            }
        }
    }

    // MARK: - TRE-02.3: cleaning

    /// A row over the first columns, not from a ray: `coefficients[t]` on column `t`.
    static func row(_ coefficients: [Double], atLeast constant: Double) -> DualProofRow {
        DualProofRow(
            columns: coefficients.indices.map { Int32($0) }, coefficients: coefficients, constant: constant,
            usesCutoff: false, lastActive: 0)
    }

    /// What `cleaned` takes from a constant after the dropped terms: 1e-9·(1 + |constant|).
    static func relaxed(_ constant: Double) -> Double { constant - 1e-9 * (1 + abs(constant)) }

    /// Row TRE-02.3. A coefficient below 1e-12 of the largest leaves the row, and the constant
    /// falls by the largest value the term takes over the bounds: `a·upper` for a positive
    /// coefficient, `a·lower` for a negative one (a fall by a negative value is a rise). Then
    /// the constant falls by 1e-9·(1 + |constant|). Every point of the box that satisfies the
    /// row satisfies the cleaned row.
    @Test func smallTermsWeakenTheRow() {
        let (lower, upper) = ([0.0, 0, -5], [4.0, 4, 7])
        let plain = Self.row([1, 2], atLeast: 3).cleaned(globalLower: lower, globalUpper: upper, n: 3)
        // Nothing to drop: the row as it was, less the relaxation.
        #expect(plain?.columns == [0, 1] && plain?.coefficients == [1, 2])
        #expect(plain?.constant == Self.relaxed(3), "\(String(describing: plain))")
        #expect(plain?.usesCutoff == false)
        for (constant, expected) in [(0.0, -1e-9), (-2e6, -2e6 - 1e-9 * 2_000_001), (2e6, 2e6 - 1e-9 * 2_000_001)] {
            let cleaned = Self.row([1, 2], atLeast: constant).cleaned(globalLower: lower, globalUpper: upper, n: 3)
            #expect(abs((cleaned?.constant ?? .nan) - expected) <= 1e-9, "\(constant): \(String(describing: cleaned))")
            #expect((cleaned?.constant ?? .nan) < constant)
        }

        // 1e-13 of the largest on a column in [−5, 7], with either sign, and on a column
        // whose upper bound is negative.
        let cases: [(a: Double, lower: Double, upper: Double, fall: Double)] = [
            (2e-13, -5, 7, 14e-13), (-2e-13, -5, 7, 10e-13), (2e-13, -9, -7, -14e-13), (-2e-13, 5, 7, -10e-13),
        ]
        for (a, low, high, fall) in cases {
            let row = Self.row([1, 2, a], atLeast: 3)
            let cleaned = row.cleaned(globalLower: [0, 0, low], globalUpper: [4, 4, high], n: 3)
            #expect(cleaned?.columns == [0, 1] && cleaned?.coefficients == [1, 2], "\(a): \(String(describing: cleaned))")
            let constant = cleaned?.constant ?? .nan
            #expect(abs(constant - Self.relaxed(3 - fall)) <= 2e-15, "\(a) in [\(low), \(high)]: \(constant)")
            // Not above the exact value: the dropped term is moved downward.
            #expect(constant <= Self.relaxed(3 - fall) + 1e-15)
            // Every whole point of the box that satisfies the row satisfies the cleaned row.
            var lost = 0
            for x in 0...4 {
                for y in 0...4 {
                    for z in Int(low)...Int(high) {
                        let point = [Double(x), Double(y), Double(z)]
                        guard row.activity(at: point) >= row.constant, let cleaned else { continue }
                        if cleaned.activity(at: point) < cleaned.constant { lost += 1 }
                    }
                }
            }
            #expect(lost == 0, "\(a) in [\(low), \(high)]")
        }
        // A coefficient at the threshold stays: 2e-12 is 1e-12 of the largest, 2.
        let atTheThreshold = Self.row([1, 2, 2e-12], atLeast: 3).cleaned(globalLower: lower, globalUpper: upper, n: 3)
        #expect(atTheThreshold == nil, "a span of 1e12 is too wide: \(String(describing: atTheThreshold))")
        // A stored zero is no term: it leaves without a bound being read.
        let zero = Self.row([1, 2, 0], atLeast: 3).cleaned(globalLower: [0, 0, -Self.inf], globalUpper: [4, 4, Self.inf], n: 3)
        #expect(zero?.columns == [0, 1] && zero?.constant == Self.relaxed(3), "\(String(describing: zero))")
    }

    /// Row TRE-02.3. A row with more terms than max(50, n/5), or whose largest coefficient is
    /// more than 1e8 times its smallest, is not kept; at the limits it is. Dropped terms do
    /// not count.
    @Test func wideOrDenseRowsAreRejected() {
        func dense(_ terms: Int, n: Int, extra: [Double] = []) -> DualProofRow? {
            let coefficients = [Double](repeating: 1, count: terms) + extra
            return Self.row(coefficients, atLeast: 1).cleaned(
                globalLower: [Double](repeating: 0, count: coefficients.count),
                globalUpper: [Double](repeating: 1, count: coefficients.count), n: n)
        }
        #expect(dense(50, n: 100)?.columns.count == 50)
        #expect(dense(51, n: 100) == nil)
        #expect(dense(50, n: 10)?.columns.count == 50)
        #expect(dense(51, n: 254) == nil)
        #expect(dense(51, n: 255)?.columns.count == 51)
        #expect(dense(60, n: 300)?.columns.count == 60)
        #expect(dense(61, n: 300) == nil)
        // 51 stored terms of which one is dropped: 50 count.
        #expect(dense(50, n: 100, extra: [1e-13])?.columns.count == 50)

        let (lower, upper) = ([0.0, 0], [1.0, 1])
        #expect(Self.row([1e8, 1], atLeast: 1).cleaned(globalLower: lower, globalUpper: upper, n: 2)?.columns == [0, 1])
        #expect(Self.row([100_000_001, 1], atLeast: 1).cleaned(globalLower: lower, globalUpper: upper, n: 2) == nil)
        #expect(Self.row([-1, 1e8], atLeast: 1).cleaned(globalLower: lower, globalUpper: upper, n: 2)?.columns == [0, 1])
        #expect(Self.row([-1, -100_000_001], atLeast: 1).cleaned(globalLower: lower, globalUpper: upper, n: 2) == nil)
        #expect(Self.row([1, 1e-10], atLeast: 1).cleaned(globalLower: lower, globalUpper: upper, n: 2) == nil)
    }

    /// Row TRE-02.3, and `DualProofs.lean`, `R4b_missing_bound` and `R4c_wrong_end`: a dropped
    /// term whose largest value has no bound rejects the row, whatever the other end is. A row
    /// that is not a row of finite numbers, a row without a term and bounds that do not reach
    /// a dropped column give no row.
    @Test func aDroppedTermOnAnUnboundedColumnRejectsTheRow() {
        let small = 1e-13
        func cleaned(_ a: Double, _ low: Double, _ high: Double) -> DualProofRow? {
            Self.row([1, 2, a], atLeast: 3).cleaned(globalLower: [0, 0, low], globalUpper: [4, 4, high], n: 3)
        }
        #expect(cleaned(small, 0, Self.inf) == nil)
        #expect(cleaned(-small, -Self.inf, 0) == nil)
        #expect(cleaned(small, -Self.inf, Self.inf) == nil)
        // The end the term does not read may be missing.
        #expect(cleaned(small, -Self.inf, 7)?.columns == [0, 1])
        #expect(cleaned(-small, -5, Self.inf)?.columns == [0, 1])
        // A kept term reads no bound at all.
        let free = Self.row([1, 2], atLeast: 3).cleaned(
            globalLower: [-Self.inf, -Self.inf], globalUpper: [Self.inf, Self.inf], n: 2)
        #expect(free?.columns == [0, 1])

        #expect(Self.row([1, .nan], atLeast: 3).cleaned(globalLower: [0, 0], globalUpper: [4, 4], n: 2) == nil)
        #expect(Self.row([1, Self.inf], atLeast: 3).cleaned(globalLower: [0, 0], globalUpper: [4, 4], n: 2) == nil)
        #expect(Self.row([1, 2], atLeast: .nan).cleaned(globalLower: [0, 0], globalUpper: [4, 4], n: 2) == nil)
        #expect(Self.row([1, 2], atLeast: -Self.inf).cleaned(globalLower: [0, 0], globalUpper: [4, 4], n: 2) == nil)
        #expect(Self.row([], atLeast: 1).cleaned(globalLower: [0, 0], globalUpper: [4, 4], n: 2) == nil)
        #expect(Self.row([0, 0], atLeast: 1).cleaned(globalLower: [0, 0], globalUpper: [4, 4], n: 2) == nil)
        #expect(Self.row([1, 2, small], atLeast: 3).cleaned(globalLower: [0, 0], globalUpper: [4, 4], n: 3) == nil)
    }

    /// `DualProofs.lean`, `R4h_cleaned_may_not_close` (the report's point 6): the cleaned row
    /// of a ray is valid and weaker, and may no longer close the node the ray closed. The row
    /// x ≥ 1 + 1e-10 closes the box x ≤ 1; cleaned, it asks for less than 1.
    @Test func aCleanedRowMayNoLongerCloseItsNode() {
        let row = Self.row([1], atLeast: 1 + 1e-10)
        #expect(row.constant - row.largestActivity(lower: [0], upper: [1]) > 0)
        let cleaned = row.cleaned(globalLower: [0], globalUpper: [4], n: 1)
        #expect(cleaned != nil)
        #expect((cleaned?.constant ?? .nan) - (cleaned?.largestActivity(lower: [0], upper: [1]) ?? .nan) <= 0)
    }

    // MARK: - TRE-02.4: the pool

    /// Row TRE-02.4. The pool refuses a row equal to a stored one to 1e-9 relative: the row
    /// itself, the row with a coefficient or the constant 1e-12 away, and the row times a
    /// positive factor, which is the same set of points. A refusal changes nothing. A row
    /// that differs by more, the mirrored row, a row on other columns and the row read below
    /// the cutoff are other rows, each held once.
    @Test func thePoolHoldsEachRowOnce() {
        var pool = DualProofPool()
        #expect(pool.capacity == 1_000 && pool.rows.isEmpty && pool.version == 0)
        let row = Self.row([0.5, 1.5, -3], atLeast: 2.5)
        let added = pool.add(row, node: 7)
        #expect(added)
        #expect(pool.rows.count == 1 && pool.version == 1)
        #expect(pool.rows.first?.lastActive == 7, "the node of the row is where it was last of use")
        #expect(pool.rows.first?.columns == [0, 1, 2] && pool.rows.first?.coefficients == [0.5, 1.5, -3])
        #expect(pool.rows.first?.constant == 2.5 && pool.rows.first?.usesCutoff == false)

        var close = row
        close.coefficients[1] *= 1 + 1e-12
        var shifted = row
        shifted.constant *= 1 - 1e-12
        let doubled = Self.row([1, 3, -6], atLeast: 5)
        for (name, again) in [("same", row), ("close", close), ("shifted", shifted), ("doubled", doubled)] {
            let addedAgain = pool.add(again, node: 9)
            #expect(addedAgain == false, "\(name)")
        }
        #expect(pool.rows.count == 1 && pool.version == 1 && pool.rows.first?.lastActive == 7)
        #expect(pool.rows.first?.coefficients == [0.5, 1.5, -3] && pool.rows.first?.constant == 2.5)

        var other = row
        other.coefficients[1] *= 1 + 1e-6
        var weaker = row
        weaker.constant = 2.4
        let mirrored = Self.row([-0.5, -1.5, 3], atLeast: -2.5)
        var onOtherColumns = row
        onOtherColumns.columns = [0, 1, 3]
        var belowTheCutoff = row
        belowTheCutoff.usesCutoff = true
        let shorter = Self.row([0.5, 1.5], atLeast: 2.5)
        let others = [other, weaker, mirrored, onOtherColumns, belowTheCutoff, shorter]
        for (k, another) in others.enumerated() {
            let addedOther = pool.add(another, node: 10 + k)
            #expect(addedOther, "row \(k)")
            #expect(pool.rows.count == k + 2 && pool.version == k + 2, "row \(k)")
        }
        for (k, another) in others.enumerated() {
            let addedAgain = pool.add(another, node: 30)
            #expect(addedAgain == false, "row \(k)")
        }
        #expect(pool.rows.count == 7 && pool.version == 7)
        #expect(pool.rows.map(\.lastActive) == [7, 10, 11, 12, 13, 14, 15])

        // What is no row is not held.
        var uneven = row
        uneven.coefficients = [0.5, 1.5]
        for (name, broken) in [("nan", Self.row([1, .nan], atLeast: 1)), ("infinite", Self.row([1, 2], atLeast: Self.inf)), ("uneven", uneven)] {
            let addedBroken = pool.add(broken, node: 40)
            #expect(addedBroken == false, "\(name)")
        }
        #expect(pool.rows.count == 7 && pool.version == 7)
    }

    /// Row TRE-02.4. At its capacity (3 here) the pool lets the row leave that has been idle
    /// longest, the one with the smallest `lastActive` (of several, the first), and the new
    /// row takes its place: the other rows keep theirs. A refused row makes no row leave.
    @Test func aFullPoolDropsItsOldestIdleRow() {
        var pool = DualProofPool(capacity: 3)
        let rows = (1...6).map { Self.row([1, Double($0)], atLeast: 1) }
        for (k, node) in [10, 5, 7].enumerated() {
            let added = pool.add(rows[k], node: node)
            #expect(added)
        }
        #expect(pool.rows.map(\.lastActive) == [10, 5, 7] && pool.version == 3)

        let refused = pool.add(rows[1], node: 50)
        #expect(refused == false)
        #expect(pool.rows.map(\.lastActive) == [10, 5, 7] && pool.version == 3)

        let fourth = pool.add(rows[3], node: 20)
        #expect(fourth)
        #expect(pool.rows.map(\.coefficients) == [[1, 1], [1, 4], [1, 3]], "\(pool.rows)")
        #expect(pool.rows.map(\.lastActive) == [10, 20, 7] && pool.version == 4)

        let fifth = pool.add(rows[4], node: 21)
        #expect(fifth)
        #expect(pool.rows.map(\.coefficients) == [[1, 1], [1, 4], [1, 5]], "\(pool.rows)")
        #expect(pool.rows.map(\.lastActive) == [10, 20, 21] && pool.version == 5)

        // The row that left is not held any more: it may come back.
        let back = pool.add(rows[1], node: 22)
        #expect(back)
        #expect(pool.rows.map(\.coefficients) == [[1, 2], [1, 4], [1, 5]], "\(pool.rows)")
        #expect(pool.rows.map(\.lastActive) == [22, 20, 21] && pool.version == 6)

        var tied = DualProofPool(capacity: 2)
        _ = tied.add(rows[0], node: 3)
        _ = tied.add(rows[1], node: 3)
        let third = tied.add(rows[2], node: 4)
        #expect(third)
        #expect(tied.rows.map(\.coefficients) == [[1, 3], [1, 2]], "\(tied.rows)")

        var none = DualProofPool(capacity: 0)
        let never = none.add(rows[0], node: 1)
        #expect(never == false && none.rows.isEmpty && none.version == 0)
    }

    /// Row TRE-02.4, "`SearchTree` owns one" and "the version rises on every change": the
    /// tree's pool starts empty at version 0; a row added raises the version by one and a
    /// refused row leaves it; `proofs(ifNewerThan:)` hands the pool out to a worker whose
    /// copy is older and `nil` to one whose copy is current. A copy handed out does not
    /// change when the tree's pool does.
    @Test func theTreeOwnsThePoolAndItsVersionRisesOnEveryChange() async throws {
        let rig = try await NodePropagationTests.rig(Self.cycle(), options: SearchOptions(dualProofs: true))
        let tree = rig.tree
        #expect(await tree.proofs(ifNewerThan: -1)?.rows.isEmpty == true)
        #expect(await tree.proofs(ifNewerThan: -1)?.version == 0)
        #expect(await tree.proofs(ifNewerThan: 0) == nil)

        let first = Self.row([-6], atLeast: -3)
        #expect(await tree.addProof(first, node: 4))
        let snapshot = await tree.proofs(ifNewerThan: 0)
        #expect(snapshot?.version == 1 && snapshot?.rows.count == 1 && snapshot?.rows.first?.lastActive == 4)
        #expect(await tree.proofs(ifNewerThan: 1) == nil)

        #expect(await tree.addProof(first, node: 5) == false)
        #expect(await tree.proofs(ifNewerThan: 1) == nil)

        #expect(await tree.addProof(Self.row([1, 1], atLeast: 1), node: 6))
        #expect(await tree.proofs(ifNewerThan: 1)?.version == 2)
        #expect(await tree.proofs(ifNewerThan: 1)?.rows.count == 2)
        #expect(await tree.proofs(ifNewerThan: 2) == nil)
        #expect(snapshot?.version == 1 && snapshot?.rows.count == 1)
    }

    // MARK: - TRE-02.6: an infeasible node feeds the pool

    /// The dual simplex as node engine, but for the ray it reports: `reported` is given the
    /// engine's own.
    struct RayEngine: NodeLPStrategy {
        typealias State = Basis
        typealias Worker = SimplexEngine

        let inner = Simplex(.dual)
        /// The bounds of every node LP asked for, in order.
        let log = NodePropagationTests.RecordingEngine.Log()
        let reported: @Sendable ([Double]?) -> [Double]?

        func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
            try await inner.solve(problem, context: context)
        }

        func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
            inner.makeWorker(lp: lp, context: context)
        }

        func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
            try await inner.solveRoot(&w, gate: &gate)
        }

        func solveNode(
            _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
            gate: inout WorkGate
        ) async throws -> NodeLPResult<Basis> {
            await log.add(changes)
            return try await inner.solveNode(
                &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
        }

        func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
            inner.rootAnalysis(result, worker: worker)
        }

        func infeasibilityRay(_ w: borrowing SimplexEngine) -> [Double]? {
            reported(inner.infeasibilityRay(w))
        }
    }

    /// The search of `lp` from its root's one child x ≥ 1 (column 0), with one worker: the
    /// tree's summary, its pool, and the LPs the worker started.
    static func fromTheUpChild<Engine: NodeLPStrategy>(
        _ lp: CompiledLP, engine: Engine, options: SearchOptions
    ) async throws -> (summary: TreeSummary, pool: DualProofPool) {
        let rig = try await NodePropagationTests.rig(lp, engine: engine, options: options)
        let child = NodeDraft<Engine.State>(changes: up, bound: -inf, depth: 1, estimate: 0)
        let root = Node<Engine.State>(
            id: 0, changes: [], bound: -inf, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)
        let first = await rig.tree.begin(root: root, children: [child], iterations: 0)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        await rig.search.workerLoop(&worker, first: first)
        return (await rig.tree.summary(), await rig.tree.proofs(ifNewerThan: -1) ?? DualProofPool())
    }

    /// A whole search of `lp` with one worker, as `BranchAndBound.runSearch` starts it: the
    /// root's expansion, then the worker loop. Most-fractional branching and no heuristics
    /// (`NodePropagationTests.rig`).
    static func searched<Engine: NodeLPStrategy>(
        _ lp: CompiledLP, engine: Engine, options: SearchOptions
    ) async throws -> (summary: TreeSummary, pool: DualProofPool) {
        let rig = try await NodePropagationTests.rig(lp, engine: engine, options: options)
        guard case .optimal(let objective, let x, let d) = rig.root.outcome else {
            throw NodePropagationTests.RootNotOptimal()
        }
        let bound = rig.root.dualBound.map { min(objective, $0) } ?? objective
        let root = Node<Engine.State>(
            id: 0, changes: [], bound: bound, depth: 0, estimate: objective, parentState: nil, branch: nil,
            attempt: 0)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let expansion = try await rig.search.expand(
            node: root, changes: [], objective: objective, bound: bound, x: Array(x.prefix(lp.n)),
            reducedCosts: Array(d.prefix(lp.n)), state: rig.root.state, worker: &worker, gate: &gate,
            scratch: &scratch)
        let first = await rig.tree.begin(
            root: root, children: expansion.children, iterations: expansion.iterations, pruned: expansion.pruned)
        await rig.search.workerLoop(&worker, first: first)
        return (await rig.tree.summary(), await rig.tree.proofs(ifNewerThan: -1) ?? DualProofPool())
    }

    /// Row TRE-02.6. With `dualProofs`, the node x ≥ 1 of `cycle`, whose LP is infeasible,
    /// leaves one row in the tree's pool: the three rows added up, −6x ≥ −3 up to a factor,
    /// cleaned, so x ≤ 0.5 and a little more; found at node 1; not a row below the cutoff.
    /// Without the option, alone or beside `nodePropagation`, the counter is 0 and the pool
    /// is as it was made.
    @Test func anInfeasibleNodeFeedsThePool() async throws {
        let on = try await Self.fromTheUpChild(Self.cycle(), engine: Simplex(.dual), options: SearchOptions(dualProofs: true))
        #expect(on.summary.closeReason == .complete && on.summary.nodesProcessed == 2)
        #expect(on.summary.proofsAdded == 1)
        #expect(on.summary.proofRaysRejected == 0)
        #expect(on.pool.rows.count == 1 && on.pool.version == 1)
        let row = on.pool.rows.first
        #expect(row?.columns == [0] && row?.usesCutoff == false && row?.lastActive == 1, "\(String(describing: row))")
        #expect((row?.coefficients.first ?? 0) < 0, "\(String(describing: row))")
        let most = (row?.constant ?? .nan) / (row?.coefficients.first ?? .nan)
        #expect(most >= 0.5 && most <= 0.5 + 1e-8, "x ≤ \(most)")

        // Beside the propagation of the node, which creeps on this model and closes nothing:
        // a row all the same, and one that holds at feasible points.
        let both = try await Self.fromTheUpChild(
            Self.cycle(), engine: Simplex(.dual), options: SearchOptions(nodePropagation: true, dualProofs: true))
        #expect(both.summary.proofsAdded == 1 && both.pool.rows.count == 1)
        for point in [[0.0, 0, 0, 0, 0], [0, 1, 7, 7, 7], [0, 1, 5, 5, 4], [0, 0, 999, 1000, 1000]] {
            for row in both.pool.rows + on.pool.rows {
                #expect(row.activity(at: point) >= row.constant, "\(row) at \(point)")
            }
        }

        for options in [SearchOptions.none, SearchOptions(nodePropagation: true)] {
            let off = try await Self.fromTheUpChild(Self.cycle(), engine: Simplex(.dual), options: options)
            #expect(off.summary.closeReason == .complete && off.summary.nodesProcessed == 2)
            #expect(off.summary.proofsAdded == 0 && off.summary.proofRaysRejected == 0)
            #expect(off.pool.rows.isEmpty && off.pool.version == 0)
        }
    }

    /// Row TRE-02.6, "a failing ray is counted only": a ray that does not pass `farkasCheck`
    /// on the node's problem (the engine's ray with its signs turned, which leans on row
    /// bounds the problem has not; a ray of another length) is counted and leaves no row. An
    /// engine without a ray leaves no row and no count.
    @Test func aRayThatFailsTheCheckIsCountedAndNothingIsKept() async throws {
        let options = SearchOptions(dualProofs: true)
        let turned = try await Self.fromTheUpChild(
            Self.cycle(), engine: RayEngine(reported: { $0.map { ray in ray.map { -$0 } } }), options: options)
        #expect(turned.summary.proofRaysRejected == 1)
        #expect(turned.summary.proofsAdded == 0 && turned.pool.rows.isEmpty && turned.pool.version == 0)

        let short = try await Self.fromTheUpChild(Self.cycle(), engine: RayEngine(reported: { _ in [1] }), options: options)
        #expect(short.summary.proofRaysRejected == 1)
        #expect(short.summary.proofsAdded == 0 && short.pool.rows.isEmpty)

        let none = try await Self.fromTheUpChild(Self.cycle(), engine: RayEngine(reported: { _ in nil }), options: options)
        #expect(none.summary.proofRaysRejected == 0 && none.summary.proofsAdded == 0 && none.pool.rows.isEmpty)
        let stub = try await Self.fromTheUpChild(
            Self.cycle(), engine: NodePropagationTests.RecordingEngine(), options: options)
        #expect(stub.summary.proofRaysRejected == 0 && stub.summary.proofsAdded == 0 && stub.pool.rows.isEmpty)

        // The engine's own ray through the same wrapper: the row.
        let own = try await Self.fromTheUpChild(Self.cycle(), engine: RayEngine(reported: { $0 }), options: options)
        #expect(own.summary.proofsAdded == 1 && own.summary.proofRaysRejected == 0)
    }

    /// Whether the search ran to its end: every node processed or pruned, or the gap closed
    /// (the rig's tree has the default gap, and a root that is integral closes it at once).
    static func ended(_ summary: TreeSummary) -> Bool {
        summary.closeReason == .complete || summary.closeReason == .gapReached
    }

    /// Whole searches of the first 12 models of the family with `dualProofs`, alone and beside
    /// `nodePropagation`: the search runs to its end with the objective of the search without
    /// any option, which is the enumeration's optimum, and rows are added on some model.
    @Test func aSearchWithDualProofsReachesTheSameOptimum() async throws {
        var added = 0
        for seed in 1...12 {
            let lp = Self.model(seed)
            let plain = try await Self.searched(lp, engine: Simplex(.dual), options: .none)
            #expect(Self.ended(plain.summary) && plain.summary.proofsAdded == 0 && plain.pool.rows.isEmpty)
            let optimum = IntegerEnumeration.optimum(of: lp)?.objective ?? .nan
            #expect(abs(plain.summary.incumbent.objective - optimum) <= 1e-9, "model \(seed): \(optimum)")
            for options in [SearchOptions(dualProofs: true), SearchOptions(nodePropagation: true, dualProofs: true)] {
                let proofs = try await Self.searched(lp, engine: Simplex(.dual), options: options)
                #expect(Self.ended(proofs.summary), "model \(seed): \(proofs.summary.closeReason)")
                #expect(
                    proofs.summary.incumbent.objective == plain.summary.incumbent.objective,
                    "model \(seed): \(String(describing: proofs.summary.incumbent.objective))")
                #expect(proofs.summary.proofsAdded >= proofs.pool.rows.count)
                added += proofs.summary.proofsAdded
            }
        }
        #expect(added > 0)
    }

    // MARK: - TRE-02.7: the pool's rows at the nodes

    static func fix(_ column: Int32, _ value: Double) -> BoundChange {
        BoundChange(column: column, lower: value, upper: value)
    }

    /// The two searches of the row: `dualProofs` alone, and beside `nodePropagation`.
    static let withProofs = [SearchOptions(dualProofs: true), SearchOptions(nodePropagation: true, dualProofs: true)]

    /// Row TRE-02.7. On `cycle` the subtree x = 1 is infeasible whatever w is. The node x = 1,
    /// w = 0 finds it by its LP and leaves the row x ≤ 0.5 in the pool; the sibling subtree
    /// x = 1, w = 1 is then closed by that row before any LP is started, hands the tree
    /// nothing (the bounds hold for every point: no cutoff to hand over), and the row's
    /// `lastActive` is the node it closed. The node x = 0 is not closed, goes to its LP, and
    /// leaves the row's mark where it was. With `dualProofs` alone the LP of a node is given
    /// the node's bounds and nothing else.
    @Test func aPooledRowClosesTheSiblingSubtree() async throws {
        for options in Self.withProofs {
            let name = options.nodePropagation ? "both" : "dualProofs alone"
            let lp = Self.cycle()
            // The dual simplex with its own ray, and a log of the LPs asked for.
            let engine = RayEngine(reported: { $0 })
            let rig = try await NodePropagationTests.rig(lp, engine: engine, options: options)
            var worker = engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()

            let first = [Self.fix(0, 1), Self.fix(1, 0)]
            let a = try await rig.search.process(
                NodePropagationTests.node(first, id: 5), worker: &worker, gate: &gate, scratch: &scratch)
            #expect(a.children.isEmpty && a.closedByPropagation == false, "\(name)")
            var pool = await rig.tree.proofs(ifNewerThan: -1)
            #expect(pool?.rows.count == 1 && pool?.rows.first?.lastActive == 5, "\(name): \(String(describing: pool?.rows))")
            #expect(worker.hotStarts + worker.coldStarts == 1, "\(name)")

            let sibling = [Self.fix(0, 1), Self.fix(1, 1)]
            let b = try await rig.search.process(
                NodePropagationTests.node(sibling, id: 9), worker: &worker, gate: &gate, scratch: &scratch)
            #expect(b.closedByPropagation && b.children.isEmpty && b.iterations == 0, "\(name)")
            #expect(b.pruned == .infinity, "\(name): \(b.pruned)")
            #expect(worker.hotStarts + worker.coldStarts == 1, "\(name): an LP was started for the sibling")
            pool = await rig.tree.proofs(ifNewerThan: -1)
            #expect(pool?.rows.count == 1 && pool?.version == 1, "\(name)")
            #expect(pool?.rows.first?.lastActive == 9, "\(name): \(String(describing: pool?.rows.first?.lastActive))")

            let down = [Self.fix(0, 0)]
            let c = try await rig.search.process(
                NodePropagationTests.node(down, id: 12), worker: &worker, gate: &gate, scratch: &scratch)
            #expect(c.closedByPropagation == false, "\(name)")
            #expect(worker.hotStarts + worker.coldStarts == 2, "\(name)")
            pool = await rig.tree.proofs(ifNewerThan: -1)
            #expect(pool?.rows.first?.lastActive == 9, "\(name)")

            let calls = await engine.log.calls
            #expect(calls.count == 2, "\(name): \(calls)")
            if !options.nodePropagation { #expect(calls == [first, down], "\(calls)") }
        }
    }

    /// Row TRE-02.7 through the worker loop: of the two children x = 1, w = 0 and x = 1,
    /// w = 1, whichever comes first is closed by its LP and the other by the pooled row. One
    /// LP for three nodes, one node closed before its LP, one row.
    @Test func aSearchClosesTheSiblingWithoutItsLP() async throws {
        for options in Self.withProofs {
            let name = options.nodePropagation ? "both" : "dualProofs alone"
            let lp = Self.cycle()
            let rig = try await NodePropagationTests.rig(lp, options: options)
            let drafts = [[Self.fix(0, 1), Self.fix(1, 0)], [Self.fix(0, 1), Self.fix(1, 1)]].map {
                NodeDraft<Basis>(changes: $0, bound: -Self.inf, depth: 1, estimate: 0)
            }
            let first = await rig.tree.begin(root: NodePropagationTests.node([], id: 0), children: drafts, iterations: 0)
            var worker = rig.search.engine.makeWorker(lp: lp, context: SolveContext())
            await rig.search.workerLoop(&worker, first: first)
            let summary = await rig.tree.summary()
            #expect(summary.closeReason == .complete && summary.nodesProcessed == 3, "\(name): \(summary.closeReason)")
            #expect(summary.nodesClosedByPropagation == 1, "\(name): \(summary.nodesClosedByPropagation)")
            #expect(worker.hotStarts + worker.coldStarts == 1, "\(name)")
            #expect(summary.proofsAdded == 1 && summary.proofRaysRejected == 0, "\(name)")
            #expect(summary.incumbent.x == nil, "\(name)")
        }
    }

    /// The brief's requirement on the undo of TRE-01, extended to nodes that used extra rows:
    /// after every node the worker's propagator stands at its base level bit for bit (bounds,
    /// activities, queue and trail of a propagator brought to that level afresh), after a
    /// node at which a pooled row tightened bounds and the LP ran, after nodes a pooled row
    /// closed, and after nodes at which the rows said nothing. No bound of one node reaches
    /// the next: the nodes with x = 0 after the closed ones are not closed.
    ///
    /// The first row of the pool is a row of the problem, u − v − 2x ≥ −1, put in by hand: at
    /// x = 1 it moves u to 1 and v to 999 and closes nothing. The second is the row of node 5.
    ///
    /// The base level itself moves beside `nodePropagation`: the incumbent of node 12 fixes w
    /// in the tree's global bounds, below its cutoff. The reference is therefore a second
    /// propagator that is taken through the base-level steps of `propagateNode` before each
    /// node (the tree's global bounds when they are newer, then the propagation of the rows
    /// of the matrix with the same limit) and through no node.
    @Test func aNodeThatUsedExtraRowsLeavesNoBoundBehind() async throws {
        for options in Self.withProofs {
            let name = options.nodePropagation ? "both" : "dualProofs alone"
            let lp = Self.cycle()
            let rig = try await NodePropagationTests.rig(lp, options: options)
            guard let moving = DualProofRow.fromRay([1, 0, 0], lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
            else {
                Issue.record("\(name): no row")
                continue
            }
            #expect(await rig.tree.addProof(moving, node: 0))
            var worker = rig.search.engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            var fresh = LinearPropagator(lp, tolerances: rig.search.engine.searchTolerances)
            var freshVersion = -1

            let nodes: [(id: Int, changes: [BoundChange], closed: Bool)] = [
                (5, [Self.fix(0, 1), Self.fix(1, 0)], false), (9, [Self.fix(0, 1), Self.fix(1, 1)], true),
                (12, [Self.fix(0, 0)], false), (14, [Self.fix(0, 1)], true), (15, [Self.fix(0, 0), Self.fix(1, 1)], false),
            ]
            for (id, changes, closed) in nodes {
                if let global = await rig.tree.globalBounds(ifNewerThan: freshVersion) {
                    for j in 0..<lp.n { fresh.setBounds(column: j, lower: global.lower[j], upper: global.upper[j]) }
                    freshVersion = global.version
                }
                _ = fresh.propagate(workLimit: options.nodePropagation ? 10 * lp.nnz : -1)
                let expansion = try await rig.search.process(
                    NodePropagationTests.node(changes, id: id), worker: &worker, gate: &gate, scratch: &scratch)
                #expect(expansion.closedByPropagation == closed, "\(name), node \(id)")
                guard let held = scratch.propagator else {
                    Issue.record("\(name): no propagator after node \(id)")
                    continue
                }
                #expect(held.lower.map(\.bitPattern) == fresh.lower.map(\.bitPattern), "\(name), node \(id): \(held.lower)")
                #expect(held.upper.map(\.bitPattern) == fresh.upper.map(\.bitPattern), "\(name), node \(id): \(held.upper)")
                #expect(held.activity == fresh.activity, "\(name), node \(id)")
                #expect(held.queue.rows == fresh.queue.rows, "\(name), node \(id): \(held.queue.rows)")
                #expect(held.trail.count == fresh.trail.count, "\(name), node \(id): \(held.trail.count)")
            }
            // The row put in by hand moved bounds at nodes 5, 9 and 14; the row of node 5
            // closed nodes 9 and 14. Neither was of use at nodes 12 and 15. (Since group TRE-03
            // the pool also holds the rows of nodes closed by their bound, which read the
            // cutoff: they are not counted here.)
            let pool = await rig.tree.proofs(ifNewerThan: -1)?.rows.filter { !$0.usesCutoff }
            #expect(pool?.count == 2, "\(name): \(String(describing: pool))")
            #expect(pool?.map(\.lastActive) == [14, 14], "\(name): \(String(describing: pool?.map(\.lastActive)))")
        }
    }

    /// The model of `NodePropagationTests.theFlagsWithoutCodeBehindThemChangeNothing`, which
    /// until row TRE-02.7 held `dualProofs` among the flags that change nothing: through
    /// `BranchAndBound`, deterministic, the search with `dualProofs` ends optimal with the
    /// objective and the bound of the search without, bit for bit, and is another search (the
    /// pooled rows close nodes: fewer node LPs).
    @Test func dualProofsOnTheModelOfTheFlagsTest() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: 3, upper: 2)
        let plain = try await BranchAndBound(deterministic: true).solve(lp, context: SolveContext())
        let proofs = try await BranchAndBound(search: SearchOptions(dualProofs: true), deterministic: true)
            .solve(lp, context: SolveContext())
        #expect("\(plain.status)" == "optimal" && "\(proofs.status)" == "optimal", "\(plain.status), \(proofs.status)")
        #expect(proofs.objectiveValue?.bitPattern == plain.objectiveValue?.bitPattern)
        #expect(proofs.bound?.bitPattern == plain.bound?.bitPattern)
        #expect(proofs.nodesClosedByPropagation > 0 && plain.nodesClosedByPropagation == 0)
        let (plainLPs, proofLPs) = (plain.nodesProcessed, proofs.nodesProcessed - proofs.nodesClosedByPropagation)
        #expect(proofLPs < plainLPs, "node LPs \(proofLPs) with dualProofs, \(plainLPs) without")
    }

    // MARK: - TRE-02.8: the rows hold at every feasible point

    /// By how much `row` is missed at the point of `points` that misses it most: its constant
    /// less its activity there. Positive when a point violates the row.
    static func worstMiss(of row: DualProofRow, at points: [[Double]]) -> Double {
        points.reduce(-inf) { max($0, row.constant - row.activity(at: $1)) }
    }

    /// Row TRE-02.8. 100 small pure-integer models (25 in a debug build): a fifth of the
    /// family `model` (seeds 101 on, none among the models of the steps above), two fifths of
    /// `cycles` and two fifths of `packing`, each searched with both options on, as the row has it,
    /// and with `dualProofs` alone: every row left in the pool that does not read the cutoff
    /// holds to 1e-7 at every feasible point the enumeration lists, and the search's optimum
    /// is the enumeration's. The check sees a row that cuts a feasible point.
    ///
    /// **With both options on the pools of these models are empty** (measured: 0 rows on the
    /// 25 models of a debug build): the propagation of the node closes every infeasible node
    /// before its LP, so no ray is asked for, and for that setting this test checks the
    /// optimum and no row. The rows are found, and checked, with `dualProofs` alone (32 rows
    /// on 15 of the 25 models), where their number is asserted.
    @Test func rayRowsHoldAtEveryFeasiblePoint() async throws {
        #if DEBUG
        let count = 25
        #else
        let count = 100
        #endif
        for options in Self.withProofs.reversed() {
            let name = options.nodePropagation ? "both" : "dualProofs alone"
            var (rows, modelsWithRows, closed, points, worst) = (0, 0, 0, 0, -Self.inf)
            for seed in 101...(100 + count) {
                let lp = seed % 5 == 0 ? Self.model(seed) : seed % 5 <= 2 ? Self.cycles(seed) : Self.packing(seed)
                guard let feasible = IntegerEnumeration.feasiblePoints(of: lp), !feasible.isEmpty else {
                    Issue.record("model \(seed): no list of feasible points")
                    continue
                }
                points += feasible.count
                let searched = try await Self.searched(lp, engine: Simplex(.dual), options: options)
                #expect(Self.ended(searched.summary), "\(name), model \(seed): \(searched.summary.closeReason)")
                let optimum = feasible.reduce(Self.inf) { min($0, lp.objective(at: $1)) }
                #expect(
                    abs(searched.summary.incumbent.objective - optimum) <= 1e-9,
                    "\(name), model \(seed): \(searched.summary.incumbent.objective), enumeration \(optimum)")
                // The rows that read the cutoff (group TRE-03) are checked by
                // `DualProofCutoffTests.cutoffRowsHoldAtEveryBetterPoint`.
                let kept = searched.pool.rows.filter { !$0.usesCutoff }
                for row in kept {
                    let miss = Self.worstMiss(of: row, at: feasible)
                    worst = max(worst, miss)
                    #expect(miss <= 1e-7, "\(name), model \(seed): missed by \(miss): \(row)")
                }
                rows += kept.count
                if !kept.isEmpty { modelsWithRows += 1 }
                closed += searched.summary.nodesClosedByPropagation

                // The check has teeth: a row that cuts the first feasible point is seen.
                let cutting = Self.row([1], atLeast: feasible[0][0] + 1)
                #expect(Self.worstMiss(of: cutting, at: feasible) >= 1, "model \(seed)")
            }
            print("TRE-02.8|\(name): \(count) models, \(points) feasible points, \(rows) rows on \(modelsWithRows) models, "
                + "\(closed) nodes closed before their LP, worst miss \(worst)")
            if !options.nodePropagation {
                #expect(rows >= count / 5 && modelsWithRows >= count / 10, "\(name): \(rows) rows on \(modelsWithRows) models")
            }
            #expect(closed > 0, "\(name)")
        }
    }
}
