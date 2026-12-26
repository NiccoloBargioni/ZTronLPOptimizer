import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Review of step TRE-02.4 (`DualProofPool` and its place in `SearchTree`), 2026-12-22.

/// What does not hold: each test here is red on the step as it stands.
@Suite struct ReviewTRE02Step4FindingTests {
    static let inf = Double.infinity

    /// `BranchAndBoundConstants.dualProofDuplicateTolerance` says the pool is protected "from
    /// one slot for every node that finds the same combination of rows again, with multipliers
    /// that differ in their last digits or by a factor". The rows the pool is given are cleaned
    /// ones, and `cleaned` lowers the constant by 1e-9·(1 + |constant|): the 1 does not scale
    /// with the row. Divided by the largest coefficient L it is 1e-9 / L, so the copies of one
    /// ray whose L is small are apart by more than the 1e-9 that `equal` allows.
    /// Here: the ray (1, 1, 1)·s of `DualProofTests.cycle`, the row −6s·x ≥ −3s, cleaned.
    @Test func oneRayAtDifferentScalesIsHeldOnce() {
        let lp = DualProofTests.cycle()
        var pool = DualProofPool()
        for s in [1, 0.1, 0.01, 0.001] {
            guard let row = DualProofRow.fromRay([s, s, s], lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
            else { continue }
            pool.add(row, node: 1)
        }
        #expect(pool.rows.count == 1, "x ≤ \(pool.rows.map { $0.constant / $0.coefficients[0] })")
    }

    /// A coefficient is compared against the row's LARGEST one, and a cleaned row may span
    /// 1e8: a coefficient of 1e-8 of the largest may differ by a tenth of itself and count as
    /// equal. On a column with a range of 1e8 that is 0.1 of activity. Here the refused row
    /// closes the box x = 0, 0 ≤ z ≤ 1e8 (activity at most 1.02 < 1.05) and the stored one
    /// does not (1.10). Both pass `cleaned`. No point is lost: a node is left open.
    @Test func aRowThatClosesABoxIsNotRefusedForOneThatDoesNot() {
        let rows = [1.10e-8, 1.02e-8].compactMap {
            DualProofTests.row([1, $0], atLeast: 1.05).cleaned(globalLower: [0, 0], globalUpper: [10, 1e8], n: 2)
        }
        var pool = DualProofPool()
        for row in rows { pool.add(row, node: 1) }
        func closes(_ row: DualProofRow) -> Bool { row.largestActivity(lower: [0, 0], upper: [0, 1e8]) < row.constant }
        #expect(pool.rows.contains(where: closes) == rows.contains(where: closes), "held: \(pool.rows)")
    }

    /// `equal` is not reflexive when the constant divided by the largest coefficient is above
    /// the largest double: ∞ − ∞ is no number, and the pool takes the very same row again and
    /// again. (Such a row is finite and passes the guard of `add`. No search is known to make
    /// one.)
    @Test func aRowIsEqualToItselfWhateverItsNumbers() {
        let row = DualProofTests.row([1e-300, 1e-300], atLeast: 1e10)
        #expect(DualProofPool.equal(row, row))
    }
}

/// What holds.
@Suite struct ReviewTRE02Step4ConfirmationTests {
    static let inf = Double.infinity

    static func row(_ coefficients: [Double], atLeast constant: Double) -> DualProofRow {
        DualProofTests.row(coefficients, atLeast: constant)
    }

    /// `terms` terms on columns drawn from 0..<columns, coefficients in ±[0.01, 10].
    static func drawn(_ rng: inout SeededGenerator, terms: Int, columns: Int) -> DualProofRow {
        var chosen = Set<Int32>()
        while chosen.count < terms { chosen.insert(Int32(rng.integer(in: 0...(columns - 1)))) }
        func number() -> Double { Double(rng.integer(in: 10...10_000)) / 1000 * (rng.chance(0.5) ? 1 : -1) }
        let coefficients = (0..<terms).map { _ in number() }
        return DualProofRow(
            columns: chosen.sorted(), coefficients: coefficients, constant: number(), usesCutoff: false, lastActive: 0)
    }

    static func scaled(_ row: DualProofRow, by s: Double) -> DualProofRow {
        var row = row
        row.coefficients = row.coefficients.map { $0 * s }
        row.constant *= s
        return row
    }

    // MARK: - `equal` as a relation

    /// Reflexive, symmetric and blind to a positive factor on 500 drawn rows; the mirrored row
    /// is another, whatever the sign of its largest coefficient.
    @Test func equalIsReflexiveSymmetricAndUpToAPositiveFactor() {
        var rng = SeededGenerator(seed: 41)
        var wrong = 0
        for k in 0..<500 {
            let a = Self.drawn(&rng, terms: 1 + k % 9, columns: 20)
            let b = Self.scaled(a, by: [1e-6, 0.3, 7, 1.0 / 3, 1e6][k % 5])
            var c = a
            c.coefficients[0] *= 1 + [1e-10, 1e-9, 2e-9, 1e-8][k % 4]
            c.constant *= 1 - [1e-10, 1e-9, 3e-9][k % 3]
            let d = Self.scaled(a, by: -1)
            if !DualProofPool.equal(a, a) || !DualProofPool.equal(a, b) || !DualProofPool.equal(b, a) { wrong += 1 }
            if DualProofPool.equal(a, c) != DualProofPool.equal(c, a) { wrong += 1 }
            if DualProofPool.equal(a, d) || DualProofPool.equal(d, a) { wrong += 1 }
        }
        #expect(wrong == 0)
        // Also without a constant to tell them apart, and with one sign only.
        #expect(!DualProofPool.equal(Self.row([1], atLeast: 0), Self.row([-1], atLeast: 0)))
        #expect(!DualProofPool.equal(Self.row([-6], atLeast: -3), Self.row([6], atLeast: 3)))
        #expect(DualProofPool.equal(Self.row([-6, -2], atLeast: -3), Self.row([-12, -4], atLeast: -6)))
        #expect(DualProofPool.equal(Self.row([-6, 2], atLeast: -3), Self.row([-0.6, 0.2], atLeast: -0.3)))
    }

    /// The tolerance is 1e-9: 0.8e-9 is within it and 1.3e-9 is not, for a coefficient, for a
    /// constant below 1 (absolute, after the division) and for a large one (relative).
    @Test func theToleranceIsOneInABillion() {
        for scale in [1.0, 0.01, 300] {
            func pair(_ coefficient: Double, _ constant: Double, _ moved: Double, _ shifted: Double) -> Bool {
                DualProofPool.equal(
                    Self.scaled(Self.row([4, coefficient * 4], atLeast: constant * 4), by: scale),
                    Self.row([1, coefficient + moved], atLeast: constant + shifted))
            }
            #expect(pair(0.25, 0.5, 0.8e-9, 0) && !pair(0.25, 0.5, 1.3e-9, 0), "coefficient, \(scale)")
            #expect(pair(0.25, 0, 0, 0.8e-9) && !pair(0.25, 0, 0, 1.3e-9), "constant 0, \(scale)")
            #expect(pair(0.25, 1000, 0, 0.8e-6) && !pair(0.25, 1000, 0, 1.3e-6), "constant 1000, \(scale)")
        }
    }

    /// Not transitive, and harmless: of a chain of 40 rows, each 0.7e-9 from the next, the
    /// pool holds every second. A refused row does not move the stored one, so no stored row
    /// drifts and any two stored rows are apart by more than the tolerance.
    @Test func aChainOfNearlyEqualRowsNeitherCollapsesNorDrifts() {
        let chain = (0..<40).map { Self.row([1, 0.5 + 0.7e-9 * Double($0)], atLeast: 0.25) }
        #expect(DualProofPool.equal(chain[0], chain[1]) && DualProofPool.equal(chain[1], chain[2]))
        #expect(!DualProofPool.equal(chain[0], chain[2]))
        var pool = DualProofPool()
        for row in chain { pool.add(row, node: 1) }
        #expect(pool.rows.map(\.coefficients) == stride(from: 0, to: 40, by: 2).map { chain[$0].coefficients })
    }

    /// The same left side with a stronger constant is another row: both stay, in either order
    /// (the weaker one costs a slot and is never dropped for the stronger). A row with one
    /// more tiny term and a row read below the cutoff are other rows too.
    @Test func theStrongerRowIsNeverLostToTheWeaker() {
        let (weak, strong) = (Self.row([1, 1], atLeast: 1), Self.row([2, 2], atLeast: 3))
        for order in [[weak, strong], [strong, weak]] {
            var pool = DualProofPool()
            for row in order { pool.add(row, node: 1) }
            #expect(pool.rows.count == 2 && pool.rows.contains { $0.constant == 3 })
        }
        var tiny = weak
        tiny.columns.append(2)
        tiny.coefficients.append(1e-11)
        var below = weak
        below.usesCutoff = true
        #expect(!DualProofPool.equal(weak, tiny) && !DualProofPool.equal(tiny, weak))
        #expect(!DualProofPool.equal(weak, below) && !DualProofPool.equal(below, weak))
    }

    // MARK: - Capacity

    /// 1,500 rows at ascending nodes into a pool of 1,000: the last 1,000 are held, each bit
    /// for bit as it was offered but for `lastActive`, and the version counts all 1,500, the
    /// 500 that made a row leave among them.
    @Test func atItsCapacityThePoolHoldsTheLastThousandRowsAsOffered() {
        var pool = DualProofPool()
        let rows = (0..<1500).map { Self.row([1, Double($0 + 1) / 7], atLeast: 1.0 / 3) }
        for (k, row) in rows.enumerated() { pool.add(row, node: k) }
        #expect(pool.rows.count == 1000 && pool.version == 1500)
        var wrong = 0
        for held in pool.rows {
            var offered = rows[held.lastActive]
            offered.lastActive = held.lastActive
            if offered != held { wrong += 1 }
        }
        #expect(wrong == 0)
        #expect(Set(pool.rows.map(\.lastActive)) == Set(500..<1500))
    }

    /// An eviction reaches a worker: the version rises though the count stays, and the pool
    /// handed out holds the new row and not the one that left. A copy taken before it is as it
    /// was, with the row that left, which still holds wherever it held.
    @Test func anEvictionIsHandedOutAndLeavesAnOlderCopyAsItWas() async throws {
        let rig = try await NodePropagationTests.rig(DualProofTests.cycle(), options: SearchOptions(dualProofs: true))
        let tree = rig.tree
        for k in 0..<1000 { await tree.addProof(Self.row([1, Double(k + 1)], atLeast: 1), node: 10 + k) }
        let held = await tree.proofs(ifNewerThan: 0)
        #expect(held?.version == 1000 && held?.rows.count == 1000)
        #expect(await tree.addProof(Self.row([1, -1], atLeast: 1), node: 5000))
        let newer = await tree.proofs(ifNewerThan: 1000)
        #expect(newer?.version == 1001 && newer?.rows.count == 1000)
        #expect(newer?.rows[0].coefficients == [1, -1] && held?.rows[0].coefficients == [1, 1])
        #expect(newer?.rows.dropFirst() == held?.rows.dropFirst())
        #expect(await tree.proofs(ifNewerThan: 1001) == nil)
        #expect(await tree.proofs(ifNewerThan: 9999) == nil)
    }

    // MARK: - The actor

    /// Eight tasks offer 600 rows each, half of them the same in every task: the version is
    /// the number of rows taken, the pool holds each row once and never more than its capacity.
    @Test func rowsOfferedFromManyTasksAreCountedOnce() async throws {
        let rig = try await NodePropagationTests.rig(DualProofTests.cycle(), options: SearchOptions(dualProofs: true))
        let tree = rig.tree
        let taken = await withTaskGroup(of: Int.self) { group in
            for task in 0..<8 {
                group.addTask {
                    var count = 0
                    for k in 0..<100 {
                        let own = Self.row([1, Double(k + 1), Double(task + 1)], atLeast: 1)
                        if await tree.addProof(own, node: k) { count += 1 }
                        if await tree.addProof(Self.row([1, Double(k + 1)], atLeast: 2), node: k) { count += 1 }
                    }
                    return count
                }
            }
            return await group.reduce(0, +)
        }
        let pool = await tree.proofs(ifNewerThan: -1)
        #expect(taken == 900 && pool?.version == 900 && pool?.rows.count == 900)
    }

    /// With the option off a search leaves the pool as it was made.
    @Test func aSearchWithoutTheOptionLeavesThePoolAlone() async throws {
        let lp = DualProofTests.cycle()
        let rig = try await NodePropagationTests.rig(lp, options: .none)
        guard case .optimal(let objective, let x, let d) = rig.root.outcome else { return }
        let engine = Simplex(.dual)
        let bound = rig.root.dualBound.map { min(objective, $0) } ?? objective
        let root = Node<Simplex.State>(
            id: 0, changes: [], bound: bound, depth: 0, estimate: objective, parentState: nil, branch: nil, attempt: 0)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let expansion = try await rig.search.expand(
            node: root, changes: [], objective: objective, bound: bound, x: Array(x.prefix(lp.n)),
            reducedCosts: Array(d.prefix(lp.n)), state: rig.root.state, worker: &worker, gate: &gate, scratch: &scratch)
        let first = await rig.tree.begin(
            root: root, children: expansion.children, iterations: expansion.iterations, pruned: expansion.pruned)
        await rig.search.workerLoop(&worker, first: first)
        let nodes = await rig.tree.summary().nodesProcessed
        #expect(nodes >= 2)
        #expect(await rig.tree.proofPool.version == 0)
        #expect(await rig.tree.proofs(ifNewerThan: 0) == nil)
    }

    // MARK: - Cost

    /// The time of `add` in a full pool of 50-term rows, and of the copy: printed, with a
    /// generous limit. `drawn`: 5,000 rows on columns of their own. `same columns`: rows on
    /// one set of columns that differ in the constant alone, the longest comparison there is.
    @Test func theCostOfAFullPool() async throws {
        let clock = ContinuousClock()
        var rng = SeededGenerator(seed: 5)
        let drawn = (0..<6000).map { _ in Self.drawn(&rng, terms: 50, columns: 500) }
        var pool = DualProofPool()
        for (k, row) in drawn.prefix(1000).enumerated() { pool.add(row, node: k) }
        var taken = 0
        let apart = clock.measure { for (k, row) in drawn.dropFirst(1000).enumerated() where pool.add(row, node: k) { taken += 1 } }
        #expect(taken == 5000 && pool.rows.count == 1000)

        let base = drawn[0]
        var same = DualProofPool()
        let alike = (0..<1060).map { k in
            var row = base
            row.constant += Double(k)
            return row
        }
        for (k, row) in alike.suffix(1000).enumerated() where k < 200 { same.add(row, node: k) }
        let fewer = same.rows.count
        let together = clock.measure { for (k, row) in alike.prefix(20).enumerated() { same.add(row, node: k) } }
        print("REVIEW|5,000 adds at capacity, own columns: \(apart)")
        print("REVIEW|20 adds against \(fewer) rows, same columns: \(together)")

        let rig = try await NodePropagationTests.rig(DualProofTests.cycle(), options: SearchOptions(dualProofs: true))
        for (k, row) in drawn.prefix(1000).enumerated() { await rig.tree.addProof(row, node: k) }
        var version = 0
        let copies = await clock.measure {
            for _ in 0..<1000 { version = await rig.tree.proofs(ifNewerThan: 0)?.version ?? -1 }
        }
        #expect(version == 1000)
        print("REVIEW|1,000 copies of a full pool: \(copies)")
        #expect(apart < .seconds(60) && copies < .seconds(5))
    }
}
