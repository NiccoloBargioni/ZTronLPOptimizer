import Testing
import ZTronLPOptimizer

// Integer columns whose bounds are as large as a timestamp, through the strategies an app
// calls. The optimum of "min x" or "max x" over an integer box is the bound itself, so the
// expected values need no solver.

/// Epoch seconds: an integer start not before 1,700,000,000 and a finish at least 3,600 later.
private enum Slot: LPVariable {
    case start, finish

    var domain: VariableDomain {
        switch self {
        case .start: return .integer(.atLeast(1_700_000_000))
        case .finish: return .continuous(.free)
        }
    }
}

@Suite struct LargeIntegerBoundsTests {
    /// min x (or max x) over an integer x in [low, low + 100], solved by `BranchAndBound()` and
    /// by `Automatic()`; returns a line for every answer that is not the bound itself.
    private static func wrongAnswers(low: Double) async throws -> [String] {
        var context = SolveContext()
        context.timeLimit = 30
        var lines: [String] = []
        for maximize in [false, true] {
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 0, cols: 1, []), c: [maximize ? -1 : 1],
                sense: maximize ? .maximize : .minimize, xl: [low], xu: [low + 100], rl: [], ru: [],
                integerColumns: [0])
            let expected = maximize ? low + 100 : low
            let search = try await BranchAndBound().solve(lp, context: context)
            let automatic = try await Automatic().solve(lp, context: context)
            for (name, status, primal) in [
                ("BranchAndBound", search.status, search.primal), ("Automatic", automatic.status, automatic.primal),
            ] where status != .optimal || primal != [expected] {
                lines.append("\(name), \(maximize ? "max" : "min") x in [\(low), \(low + 100)]: \(status) \(primal ?? [])")
            }
        }
        return lines
    }

    @Test func anOptimalPointStaysInsideLargeIntegerBounds() async throws {
        var wrong: [String] = []
        for low in [999_999_999, 1e9, 1.7e9, 1e10, 1e12] { wrong += try await Self.wrongAnswers(low: low) }
        withKnownIssue("B1-01: optimal points outside integer bounds of 1e9 and more") {
            #expect(wrong.isEmpty, "\(wrong)")
        }
    }

    @Test func aStartTimeIsNotMovedBeforeItsBound() async throws {
        let model = LPModel<Slot>().minimizing(Slot.finish).subjectTo { Slot.finish >= Slot.start + 3600 }
        var context = SolveContext()
        context.timeLimit = 30
        let automatic = try await Automatic().solve(model, context: context)
        let search = try await BranchAndBound().solve(model, context: context)
        let answers = [
            [automatic.value(of: .start), automatic.value(of: .finish)],
            [search.value(of: .start), search.value(of: .finish)],
        ]
        #expect(automatic.status == .optimal && search.status == .optimal)
        withKnownIssue("B1-01: the start comes back 11 seconds before its bound") {
            #expect(answers == [[1_700_000_000, 1_700_003_600], [1_700_000_000, 1_700_003_600]], "\(answers)")
        }
    }

    /// Control: bounds of ordinary size, where nothing changes.
    @Test func ordinaryIntegerBoundsAreUnaffected() async throws {
        var wrong: [String] = []
        for low in [-50, 0, 1_000, 1e6] { wrong += try await Self.wrongAnswers(low: low) }
        #expect(wrong.isEmpty, "\(wrong)")
    }
}
