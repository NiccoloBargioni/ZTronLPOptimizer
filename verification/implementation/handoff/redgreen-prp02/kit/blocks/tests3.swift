    /// A whole number in `range`, from the generator.
    private static func pick(_ rng: inout SeededGenerator, _ range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(rng.next() % UInt64(range.count))
    }

    /// A small model whose numbers do not sum exactly: 2 to 5 rows over 3 to 6 columns,
    /// coefficients in tenths, bounds in sevenths with one in eight of them infinite, a
    /// column in three an integer, and row sides around the activity of a point of the box.
    private static func undoModel(_ rng: inout SeededGenerator) -> CompiledLP {
        let inf = Double.infinity
        let n = pick(&rng, 3...6)
        let m = pick(&rng, 2...5)
        var xl: [Double] = []
        var xu: [Double] = []
        var point: [Double] = []
        var integers: [Int32] = []
        for j in 0..<n {
            let low = Double(pick(&rng, -35...35)) / 7
            let width = Double(pick(&rng, 1...70)) / 7
            point.append(low + width * Double(pick(&rng, 0...8)) / 8)
            xl.append(pick(&rng, 0...7) == 0 ? -inf : low)
            xu.append(pick(&rng, 0...7) == 0 ? inf : low + width)
            if pick(&rng, 0...2) == 0 { integers.append(Int32(j)) }
        }
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        for _ in 0..<m {
            var row = [Double](repeating: 0, count: n)
            var activity = 0.0
            for j in 0..<n where pick(&rng, 0...2) > 0 {
                row[j] = Double(pick(&rng, 1...99)) / 10 * (pick(&rng, 0...1) == 0 ? 1 : -1)
                activity += row[j] * point[j]
            }
            rows.append(row)
            rl.append(pick(&rng, 0...2) == 0 ? -inf : activity - Double(pick(&rng, 0...30)) / 10)
            ru.append(pick(&rng, 0...2) == 0 ? inf : activity + Double(pick(&rng, 0...30)) / 10)
        }
        return problem(rows, rl: rl, ru: ru, xl: xl, xu: xu, integerColumns: integers)
    }

    /// Whether two activities are the same bit for bit: the eight arrays of each row, the
    /// error allowances among them, which `==` of `RowActivity` leaves out.
    private static func sameActivity(_ a: RowActivity, _ b: RowActivity) -> Bool {
        a == b && sameBits(a.minFinite, b.minFinite) && sameBits(a.maxFinite, b.maxFinite)
            && sameBits(a.minFiniteLow, b.minFiniteLow) && sameBits(a.maxFiniteLow, b.maxFiniteLow)
            && sameErrors(a, b)
    }

    /// The comparison of the error allowances alone.
    private static func sameErrors(_ a: RowActivity, _ b: RowActivity) -> Bool {
        sameBits(a.minFiniteError, b.minFiniteError) && sameBits(a.maxFiniteError, b.maxFiniteError)
    }

    /// Row PRP-02.3: after 1,000 random sequences of `fix`, `propagate` and `undo` the
    /// activity arrays equal their saved copies with `==`, and the error allowances, which
    /// `==` leaves out, equal theirs bit for bit in a comparison of their own. The bounds and
    /// the queue are those of the mark as well. The mark is taken after a propagation with a
    /// random limit, so that some marks have rows queued; one to three columns are fixed,
    /// each followed by a propagation with a random limit. The counts at the end keep the
    /// test from passing on sequences that change nothing.
    @Test func undoRestoresActivitiesBitForBit() {
        var rng = SeededGenerator(seed: 0x5052_5002)
        var (changed, withRowsQueued, endedInfeasible, deepest) = (0, 0, 0, 0)
        for sequence in 0..<1_000 {
            let lp = Self.undoModel(&rng)
            var propagator = LinearPropagator(lp)
            _ = propagator.propagate(workLimit: Self.pick(&rng, 0...3) == 0 ? Self.pick(&rng, 0...6) : .max)
            let activity = propagator.activity
            let lower = propagator.lower
            let upper = propagator.upper
            let queued = propagator.queue.rows
            if !queued.isEmpty { withRowsQueued += 1 }
            let mark = propagator.mark()
            var lookedAt = false
            for _ in 0..<Self.pick(&rng, 1...3) {
                let j = Self.pick(&rng, 0...(lp.n - 1))
                let low = propagator.lower[j].isFinite ? propagator.lower[j] : -5
                let high = propagator.upper[j].isFinite ? propagator.upper[j] : low + 10
                propagator.fix(column: j, value: low + (high - low) * Double(Self.pick(&rng, 0...4)) / 4)
                let result = propagator.propagate(workLimit: Self.pick(&rng, 0...3) == 0 ? Self.pick(&rng, 0...6) : .max)
                if case .infeasible = result { endedInfeasible += 1 }
                // A propagation that ends `.consistent` at the height of the mark has looked
                // at the rows that were queued there: they are not queued again.
                if result == .consistent && propagator.trail.count == mark { lookedAt = true }
            }
            let height = propagator.trail.count - mark
            if height > 0 { changed += 1 }
            deepest = max(deepest, height)
            propagator.undo(to: mark)
            #expect(propagator.activity == activity, "sequence \(sequence): the activity arrays")
            #expect(Self.sameErrors(propagator.activity, activity), "sequence \(sequence): the error allowances")
            #expect(Self.sameActivity(propagator.activity, activity), "sequence \(sequence): the arrays bit for bit")
            #expect(
                Self.sameBits(propagator.lower, lower) && Self.sameBits(propagator.upper, upper),
                "sequence \(sequence): the bounds")
            #expect(propagator.queue.rows == (lookedAt ? [] : queued), "sequence \(sequence): the queue")
            #expect(propagator.trail.count == mark, "sequence \(sequence): the height")
        }
        print(
            "undoRestoresActivitiesBitForBit: 1000 sequences, \(changed) with a change above the mark (the deepest \(deepest)), \(withRowsQueued) marks with rows queued, \(endedInfeasible) propagations ended infeasible"
        )
        #expect(changed >= 900 && withRowsQueued >= 100 && endedInfeasible >= 50 && deepest >= 5)
    }

    /// What the saved rows are for, on one column: `0.1·x + 0.7·y ≤ 5` with x fixed at 0.3
    /// and undone. Written back, the row is what it was; derived again by an update there
    /// and back it would carry an error allowance that it did not have, or other low parts.
    @Test func anUndoneFixLeavesTheActivityAsItWas() {
        let lp = Self.problem([[0.1, 0.7]], rl: [-.infinity], ru: [5], xl: [0.2, 0.1], xu: [3.3, 2.9])
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let activity = propagator.activity
        let mark = propagator.mark()
        propagator.fix(column: 0, value: 0.3)
        #expect(propagator.trail.count == mark + 1)
        #expect(!Self.sameActivity(propagator.activity, activity))
        propagator.undo(to: mark)
        #expect(Self.sameActivity(propagator.activity, activity))
        // The same from a new propagator: what `init` measured is what is there again.
        var fresh = LinearPropagator(lp)
        let measured = fresh.activity
        let start = fresh.mark()
        fresh.fix(column: 1, value: 1.7)
        _ = fresh.propagate(workLimit: .max)
        fresh.undo(to: start)
        #expect(Self.sameActivity(fresh.activity, measured))
        #expect(fresh.activity == RowActivity(lp: lp, lower: fresh.lower, upper: fresh.upper))
    }

