
// MARK: - PRP-02: the closing review of the group
//
// Report: verification/implementation/handoff/review-prp02/report.md. These pass: they close
// the gaps the review found in the group's tests (finding 6) and show, as measured, two things
// it found in the design (findings 3 and 5). The findings that are open fail on purpose in
// `PropagationReviewFindingTests`.

extension PropagationTests {
    /// Whether everything a later call can read is the same in two propagators, bit for bit:
    /// the bounds, the eight arrays of the activities, the height of the trail. The queue
    /// and the work are the caller's to compare.
    private static func sameState(_ a: LinearPropagator, _ b: LinearPropagator) -> Bool {
        sameBits(a.lower, b.lower) && sameBits(a.upper, b.upper) && a.activity == b.activity
            && sameBits(a.activity.minFinite, b.activity.minFinite)
            && sameBits(a.activity.maxFinite, b.activity.maxFinite)
            && sameBits(a.activity.minFiniteLow, b.activity.minFiniteLow)
            && sameBits(a.activity.maxFiniteLow, b.activity.maxFiniteLow)
            && sameBits(a.activity.minFiniteError, b.activity.minFiniteError)
            && sameBits(a.activity.maxFiniteError, b.activity.maxFiniteError) && a.trail.count == b.trail.count
    }

    /// Finding 6 of the review: no test undid twice to a mark that had rows queued, so an
    /// undo that used its saved queue up passed them all. The chain after a propagation that
    /// the limit ended: rows 1 and 2 are queued at the mark. Two probes, each undone: after
    /// each the two rows are queued again, and the propagation that follows ends where one
    /// without the probes ends.
    @Test func aMarkWithRowsQueuedCanBeUndoneToTwice() {
        var full = LinearPropagator(Self.chain())
        #expect(full.propagate(workLimit: .max) == .consistent)

        var propagator = LinearPropagator(Self.chain())
        #expect(propagator.propagate(workLimit: 1) == .limit)
        let mark = propagator.mark()
        #expect(propagator.queue.rows == [1, 2])
        for value in [2.0, 3.0, 4.0] {
            propagator.fix(column: 2, value: value)
            #expect(propagator.propagate(workLimit: .max) == .consistent)
            #expect(propagator.trail.count > mark + 1)
            propagator.undo(to: mark)
            #expect(propagator.queue.rows == [1, 2], "after the probe at \(value)")
            #expect(propagator.lower == [0, 0, 0] && propagator.upper == [100, 100, 100])
        }
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.sameBits(propagator.upper, full.upper) && Self.sameBits(propagator.lower, full.lower))
    }

    /// Finding 6 of the review: in `nestedMarksUnwindInOrder` every mark is taken with an
    /// empty queue, so its "new `propagate`" has nothing to do. Here 300 random models, marks
    /// five deep, propagations with random limits (so marks with rows queued), levels that
    /// end `.infeasible` at any depth, and at each mark a copy of the whole propagator: the
    /// propagator that never made what comes after. Undone in reverse order, with a probe
    /// that is undone again at every level (a second undo to the same mark): after each undo
    /// the bounds, the activities with their allowances and the height are those of the
    /// copy, bit for bit, and a propagation gives the same result and the same state on
    /// both. The queue is the copy's, with two exceptions that the test names: where an
    /// outer mark has the same height the outer mark's longer queue comes back, and the
    /// copy's is its end; and once a propagation has ended `.consistent` at the height of the
    /// mark, the rows that were queued there have been looked at and the queue is empty.
    @Test func nestedMarksWithRowsQueuedUnwindInOrder() {
        var rng = SeededGenerator(seed: 0x5052_5004)
        var (withRowsQueued, infeasibleLevels, sameHeight, changedLevels, emptiedQueues) = (0, 0, 0, 0, 0)
        for sequence in 0..<300 {
            let lp = Self.undoModel(&rng)
            var propagator = LinearPropagator(lp)
            // The heights at which a propagation has ended `.consistent`.
            var lookedAt: Set<Int> = []
            func limit(_ rng: inout SeededGenerator) -> Int {
                Self.pick(&rng, 0...2) == 0 ? Self.pick(&rng, 0...8) : .max
            }
            func decide(_ propagator: inout LinearPropagator, _ rng: inout SeededGenerator) -> LinearPropagator.Result {
                let j = Self.pick(&rng, 0...(lp.n - 1))
                let low = propagator.lower[j].isFinite ? propagator.lower[j] : -5
                let high = propagator.upper[j].isFinite ? propagator.upper[j] : low + 10
                let at = low + (high - low) * Double(Self.pick(&rng, 0...4)) / 4
                if Self.pick(&rng, 0...1) == 0 {
                    propagator.fix(column: j, value: at)
                } else {
                    propagator.setBounds(column: j, lower: at, upper: high)
                }
                let result = propagator.propagate(workLimit: limit(&rng))
                if result == .consistent { lookedAt.insert(propagator.trail.count) }
                return result
            }
            _ = propagator.propagate(workLimit: limit(&rng))
            var marks: [Int] = []
            var copies: [LinearPropagator] = []
            for _ in 0..<5 {
                marks.append(propagator.mark())
                copies.append(propagator)
                if !propagator.queue.isEmpty { withRowsQueued += 1 }
                if case .infeasible = decide(&propagator, &rng) { infeasibleLevels += 1 }
                if propagator.trail.count > marks[marks.count - 1] { changedLevels += 1 }
            }
            for level in stride(from: 4, through: 0, by: -1) {
                let copy = copies[level]
                for visit in 0..<2 {
                    propagator.undo(to: marks[level])
                    let label = "sequence \(sequence), mark \(level + 1), undo \(visit + 1)"
                    #expect(Self.sameState(propagator, copy), "\(label): the state")
                    let queued = propagator.queue.rows
                    let expected = copy.queue.rows
                    let outerAtThisHeight = level > 0 && marks[level - 1] == marks[level]
                    if lookedAt.contains(marks[level]) {
                        #expect(queued.isEmpty, "\(label): the queue after a `.consistent` at this height")
                        if !expected.isEmpty { emptiedQueues += 1 }
                    } else if outerAtThisHeight {
                        #expect(Array(queued.suffix(expected.count)) == expected, "\(label): the end of the queue")
                    } else {
                        #expect(queued == expected, "\(label): the queue")
                    }
                    var here = propagator
                    var there = copy
                    let hereResult = here.propagate(workLimit: .max)
                    #expect(hereResult == there.propagate(workLimit: .max), "\(label): the result of a propagation")
                    #expect(Self.sameState(here, there), "\(label): the state after a propagation")
                    // A probe, undone by the second visit.
                    if visit == 0 { _ = decide(&propagator, &rng) }
                }
                if level > 0 && marks[level - 1] == marks[level] { sameHeight += 1 }
            }
            #expect(propagator.trail.count == marks[0])
        }
        print(
            "nestedMarksWithRowsQueuedUnwindInOrder: 300 sequences of 5 marks, \(withRowsQueued) marks with rows queued, \(changedLevels) levels with a change, \(infeasibleLevels) levels ended infeasible, \(sameHeight) marks at the height of the mark outside them, \(emptiedQueues) undos to a mark whose queued rows a propagation had looked at since"
        )
        #expect(withRowsQueued >= 200 && changedLevels >= 800 && infeasibleLevels >= 100 && sameHeight >= 20)
        #expect(emptiedQueues >= 20)
    }

    /// Finding 3 of the review, as it is: a mark taken with rows queued puts those rows
    /// ahead of every probe. Six rows x_i + y_i ≤ 1 over binaries; on a new propagator all
    /// six are queued. A probe of x_5 with room for two rows looks at rows 0 and 1 and ends
    /// `.limit` without having come to row 5, and so does every probe after it, because the
    /// undo queues the six again. A base propagated to `.consistent` before its mark has an
    /// empty queue, and the same probe finds y_5 = 0. What a caller should do (PRB-01.2,
    /// HEU-02.1): propagate the base to `.consistent`, then mark.
    @Test func aMarkTakenWithRowsQueuedPutsThemAheadOfEveryProbe() {
        var rows: [[Double]] = []
        for i in 0..<6 {
            var row = [Double](repeating: 0, count: 12)
            row[2 * i] = 1
            row[2 * i + 1] = 1
            rows.append(row)
        }
        let lp = Self.problem(
            rows, rl: [Double](repeating: -.infinity, count: 6), ru: [Double](repeating: 1, count: 6),
            xl: [Double](repeating: 0, count: 12), xu: [Double](repeating: 1, count: 12),
            integerColumns: (0..<12).map { Int32($0) })

        var unpropagated = LinearPropagator(lp)
        let early = unpropagated.mark()
        #expect(unpropagated.queue.rows == [0, 1, 2, 3, 4, 5])
        for _ in 0..<3 {
            unpropagated.fix(column: 10, value: 1)
            #expect(unpropagated.propagate(workLimit: 3) == .limit)
            #expect(unpropagated.upper[11] == 1)
            unpropagated.undo(to: early)
            #expect(unpropagated.queue.rows == [0, 1, 2, 3, 4, 5])
        }

        var propagated = LinearPropagator(lp)
        #expect(propagated.propagate(workLimit: .max) == .consistent)
        let late = propagated.mark()
        propagated.fix(column: 10, value: 1)
        #expect(propagated.propagate(workLimit: 3) == .consistent)
        #expect(propagated.upper[11] == 0)
        propagated.undo(to: late)
        #expect(propagated.queue.isEmpty && propagated.upper[11] == 1)
    }

    /// Finding 5 of the review, as it is: of two marks at one height the queue of the first
    /// comes back, also at an undo to the second. The chain: a mark with the three rows
    /// queued, a propagation that looks at row 0 and finds nothing (the height stays 0), a
    /// second mark with rows 1 and 2 queued. After the undo to the second mark row 0 is
    /// queued again, though it has been looked at with these bounds. Nothing is lost by it:
    /// the propagation that follows ends in the state of a copy taken at the second mark,
    /// and costs the work of looking at row 0 once more.
    @Test func ofTwoMarksAtOneHeightTheQueueOfTheFirstComesBack() {
        var propagator = LinearPropagator(Self.chain())
        let outer = propagator.mark()
        #expect(propagator.propagate(workLimit: 0) == .limit)
        let inner = propagator.mark()
        #expect(outer == 0 && inner == 0 && propagator.queue.rows == [1, 2])
        var copy = propagator
        propagator.fix(column: 2, value: 1)
        _ = propagator.propagate(workLimit: .max)
        propagator.undo(to: inner)
        #expect(propagator.queue.rows == [0, 1, 2])
        let (workHere, workThere) = (propagator.work, copy.work)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(copy.propagate(workLimit: .max) == .consistent)
        #expect(Self.sameState(propagator, copy))
        #expect(propagator.work - workHere == copy.work - workThere + 2)
    }
}
