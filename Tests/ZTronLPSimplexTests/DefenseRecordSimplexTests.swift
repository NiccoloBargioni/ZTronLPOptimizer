import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

// Row DEF-00.5 (specification v0.2 §13.0): an event of the engine reaches the analysis.

@Suite struct DefenseRecordSimplexTests {
    static func defenseWarnings(_ analysis: SimplexAnalysis) -> [String] {
        analysis.warnings.filter { $0.hasPrefix("defense: ") }
    }

    static func planted() -> Simplex {
        var strategy = Simplex()
        strategy.faults.plantedDefense = true
        return strategy
    }

    @Test func aPlantedEventReachesTheAnalysis() async throws {
        #expect(ReferenceValues.netlib.count == 13)
        for instance in ReferenceValues.netlib {
            let lp = try NetlibFixtures.load(instance.name)
            let analysis = try await Self.planted().solve(lp)
            #expect(analysis.status == .optimal, "\(instance.name)")
            #expect(analysis.defenses.count == 1, "\(instance.name): \(analysis.defenses)")
            let named = analysis.defenses.first.map { event in
                analysis.warnings.filter { $0.contains(event.kind.description) }.count
            }
            #expect(named == 1, "\(instance.name): \(analysis.warnings)")

            let clean = try await Simplex().solve(lp)
            #expect(clean.defenses.isEmpty, "\(instance.name)")
            #expect(Self.defenseWarnings(clean).isEmpty, "\(instance.name): \(clean.warnings)")
        }
    }

    /// The event of the first engine survives the second, unscaled, run (§4.2).
    @Test func aPlantedEventSurvivesTheSecondRun() async throws {
        let lp = mixedRowLP(k: 20, c1: 1).lp
        let analysis = try await Self.planted().solve(lp)
        #expect(analysis.warnings.contains { !$0.hasPrefix("defense: ") }, "no second run: \(analysis.warnings)")
        #expect(analysis.defenses.count == 1, "\(analysis.defenses)")
        #expect(Self.defenseWarnings(analysis).count == 1)
    }
}
