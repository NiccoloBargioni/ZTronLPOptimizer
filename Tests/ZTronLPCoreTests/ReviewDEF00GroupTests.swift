import Testing
@testable import ZTronLPCore

// Review of group DEF-00 (specification v0.2 §13.0): the log and the record.

private func reviewDEF00Log(_ range: Range<Int>, _ kind: DefenseEvent.Kind = .governorLimit) -> DefenseLog {
    var log = DefenseLog()
    for i in range { log.record(kind, "\(i)") }
    return log
}

@Suite struct ReviewDEF00GroupConfirmationTests {
    /// Two full logs of distinct events: the first 32 are held in their order, the other 32
    /// are counted, and there is one line per event held.
    @Test func twoFullLogsMergeIntoTheFirstAndCountTheSecond() {
        var log = reviewDEF00Log(0..<32)
        #expect(log.dropped == 0)
        log.merge(reviewDEF00Log(32..<64))
        #expect(log.events.map(\.detail) == (0..<32).map(String.init))
        #expect(log.dropped == 32)
        #expect(log.warnings.count == log.events.count)
    }

    /// The capacity boundary, one recording at a time.
    @Test func theWarningsMatchTheEventsAtAndBeyondTheCap() {
        var log = DefenseLog()
        for i in 0..<40 {
            log.record(.fillFallback, "\(i)")
            #expect(log.events.count == min(i + 1, 32))
            #expect(log.dropped == max(0, i - 31))
            #expect(log.warnings.count == log.events.count)
        }
    }

    /// After a merge the order is that of the first firing: own events first, then the other
    /// log's new ones in its order.
    @Test func aMergeKeepsTheOrderOfFirstFiring() {
        var log = DefenseLog()
        log.record(.invalidCut, "a")
        log.record(.governorLimit, "b")
        var other = DefenseLog()
        other.record(.updateDemoted, "c")
        other.record(.invalidCut, "a")
        other.record(.invalidCut, "d")
        log.merge(other)
        #expect(log.events.map(\.detail) == ["a", "b", "c", "d"])
        #expect(log.dropped == 0)
    }

    /// Equality is kind and detail together: a detail with a number makes every firing distinct.
    @Test func eventsAreEqualByKindAndDetail() {
        var log = DefenseLog()
        log.record(.invalidCut, "row 1")
        log.record(.proofContradiction, "row 1")
        log.record(.invalidCut, "row 2")
        log.record(.invalidCut, "row 1")
        #expect(log.events.count == 3)
        #expect(Set(log.events).count == 3)
    }

    /// The thirteen kinds are those of the group's note, in its order.
    @Test func theThirteenKindsAreTheNotes() {
        let kinds: [DefenseEvent.Kind] = [
            .postsolveRepaired, .invalidCut, .hotStartDisagreed, .finalCheckFailed, .presolveLostTheOptimum,
            .escapeCheckContradiction, .governorLimit, .fillFallback, .updateDemoted, .memoryUnaccounted,
            .pruneNotConfirmed, .symmetryRowsInvalid, .proofContradiction,
            // Not in the note, the fourteenth, since 2026-12-23: a point that only one of the rule for
            // incumbents and the checker of §13.4 passes (third repair pass of the search).
            .pointRulesDisagreed,
        ]
        #expect(DefenseEvent.Kind.allCases == kinds)
    }

    /// An erasure of an erasure still reaches the events.
    @Test func aRepeatedErasureKeepsTheEvents() {
        let events = [DefenseEvent(kind: .invalidCut, detail: "a")]
        let once = AnySolutionAnalysis(SolveRecord(status: .infeasible, defenses: events), engine: "x")
        #expect(AnySolutionAnalysis(once, engine: "y").defenses == events)
    }
}
