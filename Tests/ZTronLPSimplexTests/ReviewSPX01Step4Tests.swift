import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// Shared by the review suites of step SPX-01.4 (the heap over the candidate buffer).
enum ReviewSPX01Step4 {
    static func engine() -> SimplexEngine {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(0, 0, 1)]), c: [1], xl: [0], xu: [Double.infinity],
            rl: [1], ru: [Double.infinity])
        return Simplex(
            .dual, pricing: .devex, factorization: .denseLU, perturbation: .onStall, scaling: .none,
            conclusion: .onKeptFactors
        ).makeEngine(for: lp, context: SolveContext())
    }

    /// Fills the engine's own storage, as the loop does: emptied and appended to.
    static func fill(_ engine: inout SimplexEngine, _ items: [DualCandidate]) {
        engine.candidateBuffer.removeAll(keepingCapacity: true)
        for item in items { engine.candidateBuffer.append(item) }
    }

    static func precedes(_ a: DualCandidate, _ b: DualCandidate) -> Bool {
        SimplexEngine.breakpointPrecedes(a.ratio, a.column, b.ratio, b.column)
    }

    static func same(_ a: DualCandidate, _ b: DualCandidate) -> Bool {
        a.column == b.column && a.ratio.bitPattern == b.ratio.bitPattern && a.entry.bitPattern == b.entry.bitPattern
    }

    static func isHeap(_ items: [DualCandidate]) -> Bool {
        var k = 1
        while k < items.count {
            if precedes(items[k], items[(k - 1) / 2]) { return false }
            k += 1
        }
        return true
    }

    /// Whether heapify and pops give `sorted`, entry for entry, and leave nothing.
    static func pops(_ engine: inout SimplexEngine, _ items: [DualCandidate], give sorted: [DualCandidate]) -> Bool {
        fill(&engine, items)
        engine.heapifyCandidates()
        for k in 0..<sorted.count where !same(engine.popMinCandidate(), sorted[k]) { return false }
        return engine.candidateBuffer.isEmpty
    }

    static func permutations(_ n: Int) -> [[Int]] {
        if n == 0 { return [[]] }
        return permutations(n - 1).flatMap { shorter in
            (0..<n).map { place in
                var longer = shorter
                longer.insert(n - 1, at: place)
                return longer
            }
        }
    }
}

/// Empty: the review found no behaviour of this step that is wrong in the tree.
@Suite struct ReviewSPX01Step4FindingTests {}

@Suite struct ReviewSPX01Step4ConfirmationTests {
    typealias Kit = ReviewSPX01Step4

    /// Every buffer of up to 5 entries over 3 ratios (all assignments of a ratio to a column,
    /// all orders of arrival), and for 6 and 7 entries every multiset of the 3 ratios in every
    /// order of arrival, the columns dealt so that a class of equal ratios is not a run of
    /// consecutive columns.
    @Test func everySmallBufferPopsInTheSortedOrder() {
        var engine = Kit.engine()
        let ratios: [Double] = [0, 0.5, 2]
        var wrong = 0
        var cases = 0
        func run(_ classes: [Int], _ orders: [[Int]]) {
            let byColumn = classes.enumerated().map {
                DualCandidate(column: Int32($0.offset), entry: Double($0.offset) + 1, ratio: ratios[$0.element])
            }
            let sorted = byColumn.sorted(by: Kit.precedes)
            for order in orders {
                cases += 1
                if !Kit.pops(&engine, order.map { byColumn[$0] }, give: sorted) { wrong += 1 }
            }
        }
        for n in 0...5 {
            let orders = Kit.permutations(n)
            var codes = 1
            for _ in 0..<n { codes *= 3 }
            for code in 0..<codes {
                var rest = code
                run((0..<n).map { _ in defer { rest /= 3 }; return rest % 3 }, orders)
            }
        }
        for n in 6...7 {
            let orders = Kit.permutations(n)
            for a in 0...n {
                for b in 0...(n - a) {
                    // Deal the classes round the columns: 0, 1, 2, 0, 1, 2, ... while any is left.
                    var left = [a, b, n - a - b]
                    var classes: [Int] = []
                    var next = 0
                    while classes.count < n {
                        if left[next] > 0 {
                            left[next] -= 1
                            classes.append(next)
                        }
                        next = (next + 1) % 3
                    }
                    run(classes, orders)
                }
            }
        }
        #expect(cases == 1 + 3 + 9 * 2 + 27 * 6 + 81 * 24 + 243 * 120 + 28 * 720 + 36 * 5040, "\(cases)")
        #expect(wrong == 0, "\(wrong) of \(cases)")
        print("REVIEW SPX-01.4 exhaustive: \(cases) buffers, \(wrong) wrong")
    }

    /// 20,000 random buffers of 1 to 400 entries on 1 to 12 ratios, columns not consecutive.
    @Test func randomBuffersWithHeavyTiesPopInTheSortedOrder() {
        var engine = Kit.engine()
        var generator = SeededGenerator(seed: 41)
        let trials = 20_000
        let pool: [Double] = [0, -0.0, 1e-9, 0.25, 0.5, 1, 1.0.nextUp, 3, 1e300, .infinity, .nan, -.nan]
        var wrong = 0
        var largest = 0
        for _ in 0..<trials {
            let count = Int.random(in: 1...400, using: &generator)
            let distinct = Int.random(in: 1...pool.count, using: &generator)
            let stride = Int.random(in: 1...1_000, using: &generator)
            var items = (0..<count).map {
                DualCandidate(
                    column: Int32($0 * stride), entry: Double($0) - 7,
                    ratio: pool[Int.random(in: 0..<distinct, using: &generator)])
            }
            items.shuffle(using: &generator)
            largest = max(largest, count)
            if !Kit.pops(&engine, items, give: items.sorted(by: Kit.precedes)) { wrong += 1 }
        }
        #expect(wrong == 0 && largest > 390, "\(wrong) of \(trials)")
        print("REVIEW SPX-01.4 random: \(trials) buffers up to \(largest), \(wrong) wrong")
    }

    /// Heapify leaves a heap and the first pop is the least breakpoint, for every size up to 65
    /// and the least at every place of the buffer: by its ratio, and by its column alone. The
    /// last place of an even size is the only child of the last parent, count/2 − 1.
    @Test func theFirstPopIsTheLeastWhereverItStandsInTheBuffer() {
        var engine = Kit.engine()
        var wrong: [String] = []
        for count in 1...65 {
            for place in 0..<count {
                // All of one ratio but the least: then the least by the column alone.
                for byColumn in [false, true] {
                    let items = (0..<count).map { k in
                        DualCandidate(
                            column: Int32(k == place ? (byColumn ? 0 : 99) : k + 1), entry: 1,
                            ratio: k == place && !byColumn ? 0.5 : 1)
                    }
                    Kit.fill(&engine, items)
                    engine.heapifyCandidates()
                    if !Kit.isHeap(engine.candidateBuffer) { wrong.append("\(count)/\(place) no heap") }
                    if engine.popMinCandidate().column != items[place].column { wrong.append("\(count)/\(place)") }
                }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(5))")
    }

    /// After heapify and after every pop the buffer is a heap of what is left, all of it at the
    /// indices 0 ..< count: nothing popped stays in it and nothing else goes.
    @Test func afterEveryPopTheBufferIsAHeapOfExactlyTheRest() {
        var engine = Kit.engine()
        var generator = SeededGenerator(seed: 43)
        var wrong = 0
        for count in 1...48 {
            var items = (0..<count).map {
                DualCandidate(column: Int32($0), entry: 1, ratio: Double(Int.random(in: 0..<4, using: &generator)))
            }
            items.shuffle(using: &generator)
            let sorted = items.sorted(by: Kit.precedes)
            Kit.fill(&engine, items)
            engine.heapifyCandidates()
            for k in 0...count {
                let rest = engine.candidateBuffer
                let isRest = rest.map(\.column).sorted() == sorted[k...].map(\.column).sorted()
                if !isRest || !Kit.isHeap(rest) { wrong += 1 }
                if k < count { _ = engine.popMinCandidate() }
            }
        }
        #expect(wrong == 0)
    }

    /// Heapify and pop work in the storage the buffer has: the same address and capacity from
    /// the fill to the last pop, for an empty buffer too.
    @Test func theHeapStaysInTheStorageOfTheBuffer() {
        var engine = Kit.engine()
        engine.candidateBuffer.reserveCapacity(500)
        func place(_ engine: inout SimplexEngine) -> [Int] {
            let capacity = engine.candidateBuffer.capacity
            return engine.candidateBuffer.withUnsafeMutableBufferPointer { [Int(bitPattern: $0.baseAddress), capacity] }
        }
        let empty = place(&engine)
        engine.heapifyCandidates()
        #expect(place(&engine) == empty && engine.candidateBuffer.isEmpty)
        for k in 0..<500 {
            engine.candidateBuffer.append(DualCandidate(column: Int32(k), entry: 1, ratio: Double((500 - k) / 7)))
        }
        // Read while the filled storage is alive: a copy made by heapify cannot have its address.
        let before = place(&engine)
        engine.heapifyCandidates()
        var moved = place(&engine) == before ? 0 : 1
        for _ in 0..<500 {
            _ = engine.popMinCandidate()
            if place(&engine) != before { moved += 1 }
        }
        #expect(moved == 0 && before[1] >= 500)
    }

    /// −0 is a tie with 0 (the loop makes it: min(d, 0)/entry with d ≥ 0 and a negative entry),
    /// +∞ comes after every finite ratio, and a ratio that is no number after +∞; ties by column
    /// in each. The popped ratio keeps its sign and its bits.
    @Test func zerosInfinityAndNoNumberPopAsTheSortPutsThem() {
        var engine = Kit.engine()
        #expect((Swift.min(0.25, 0) / -2.0).sign == .minus)
        let items = [
            DualCandidate(column: 0, entry: 1, ratio: .nan), DualCandidate(column: 1, entry: 1, ratio: .infinity),
            DualCandidate(column: 2, entry: 1, ratio: 0), DualCandidate(column: 3, entry: 1, ratio: -0.0),
            DualCandidate(column: 4, entry: 1, ratio: 1e300), DualCandidate(column: 5, entry: 1, ratio: 0),
            DualCandidate(column: 6, entry: 1, ratio: .infinity), DualCandidate(column: 7, entry: 1, ratio: -.nan),
        ]
        let columns: [Int] = [2, 3, 5, 4, 1, 6, 0, 7]
        let expected = columns.map { items[$0] }
        var generator = SeededGenerator(seed: 47)
        var wrong = 0
        for _ in 0..<2_000 where !Kit.pops(&engine, items.shuffled(using: &generator), give: expected) { wrong += 1 }
        #expect(wrong == 0)
    }

    /// A pop of an empty buffer stops the process; it does not return a value.
    @Test func aPopOfAnEmptyBufferTraps() async {
        await #expect(processExitsWith: .failure) {
            var engine = ReviewSPX01Step4.engine()
            _ = engine.popMinCandidate()
        }
    }
}
