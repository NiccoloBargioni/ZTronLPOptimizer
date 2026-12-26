import Testing
@testable import ZTronLPCore

// Group DEF-00 (specification v0.2 §13.0): the audit switch and the defense record.

@Suite struct DefenseRecordTests {
    @Test func theContextCarriesTheAuditSwitch() {
        var context = SolveContext()
        #expect(context.audit == [])
        #expect(context.referenceSolution == nil)

        context.audit = [.cuts, .prunes]
        context.referenceSolution = [1, 2]
        context.progress = { _ in }
        for copy in [context.nested(), context.silenced()] {
            #expect(copy.audit == [.cuts, .prunes])
            #expect(copy.referenceSolution == [1, 2])
        }

        let four: [AuditOptions] = [.presolve, .cuts, .hotStart, .prunes]
        var union: AuditOptions = []
        for option in four {
            #expect(!option.isEmpty)
            #expect(union.isDisjoint(with: option))
            #expect(AuditOptions.all.contains(option))
            union.formUnion(option)
        }
        #expect(union == .all)
    }
}

extension DefenseRecordTests {
    @Test func everyDefenseKindHasAName() {
        // 13 until 2026-12-23: `.pointRulesDisagreed` came with the third repair pass of the search.
        #expect(DefenseEvent.Kind.allCases.count == 14)
        let names = DefenseEvent.Kind.allCases.map(\.description)
        #expect(names.allSatisfy { !$0.isEmpty })
        #expect(Set(names).count == 14)
    }
}

private struct Wrapper: AnalysisDecorator {
    let base: SolveRecord
}

extension DefenseRecordTests {
    @Test func recordsCarryDefenses() {
        let events = [DefenseEvent(kind: .invalidCut, detail: "a"), DefenseEvent(kind: .governorLimit, detail: "b")]
        let record = SolveRecord(status: .infeasible, defenses: events)
        #expect(record.defenses == events)
        let decorated = Wrapper(base: record)
        #expect(decorated.defenses == events)
        let erased = AnySolutionAnalysis(record, engine: "x")
        #expect(erased.defenses == events)
        #expect(AnySolutionAnalysis(decorated, engine: "y").defenses == events)
        let through: any SolutionAnalysis = decorated
        #expect(through.defenses == events)
        #expect(SolveRecord(status: .infeasible).defenses == [])
    }
}

extension DefenseRecordTests {
    @Test func theLogDeduplicatesAndCaps() {
        var log = DefenseLog()
        for _ in 0..<5 { log.record(.invalidCut, "row 3") }
        #expect(log.events == [DefenseEvent(kind: .invalidCut, detail: "row 3")])
        #expect(log.dropped == 0)
        #expect(log.warnings.count == 1)

        var full = DefenseLog()
        for i in 0..<40 { full.record(.governorLimit, "\(i)") }
        #expect(full.events.count == 32)
        #expect(full.events.map(\.detail) == (0..<32).map(String.init))
        #expect(full.dropped == 8)
        #expect(full.warnings.count == full.events.count)
        // A repeat of a held event is not counted as dropped.
        full.record(.governorLimit, "0")
        #expect(full.dropped == 8)

        // One line per event, naming the kind and the detail.
        #expect(log.warnings.allSatisfy { $0.contains(DefenseEvent.Kind.invalidCut.description) && $0.contains("row 3") })

        var merged = log
        merged.merge(log)
        #expect(merged.events == log.events)
        merged.merge(full)
        #expect(merged.events.count == 32)
        #expect(merged.dropped == 8 + 1)
    }
}
