
// MARK: - CUT-22.1: the separator

extension MIRCutTests {
    /// Three rows to start from, of which the first gives no cut. Columns: x₀ and x₁ binary,
    /// x₂ and x₃ integers in [0, 5]. Row 0: `x₀ − x₁ ≤ 0`; row 1: `2x₂ ≤ 3`; row 2: `4x₃ ≤ 5`.
    /// At (0.5, 0.5, 1.5, 1.25) every row is tight and holds a fractional integer column:
    /// the distances are 0.5, 0.5 and 0.25, so the order is row 0, row 1 (a tie, the lower
    /// row first), row 2.
    /// - Row 0 has whole data: every rounding of it has f = 0, and it holds no continuous
    ///   column to cancel. No cut.
    /// - Row 1: δ = 2 gives β = 1.5, f = 0.5, ā = 1: `x₂ ≤ 1`, violated by 0.5.
    /// - Row 2: δ = 4 gives β = 1.25, f = 0.25, ā = 1: `x₃ ≤ 1`, violated by 0.25.
    static func threeStartRows() -> (lp: CompiledLP, point: [Double]) {
        (
            denseMIP(
                c: [0, 0, 1, 1], rows: [[1, -1, 0, 0], [0, 0, 2, 0], [0, 0, 0, 4]], rl: [-inf, -inf, -inf],
                ru: [0, 3, 5], xu: [1, 1, 5, 5], integer: [0, 1, 2, 3], sense: .maximize),
            [0.5, 0.5, 1.5, 1.25]
        )
    }

    /// Whether two cuts are the same, number for number, efficacy included.
    static func same(_ a: Cut, _ b: Cut) -> Bool {
        a.columns == b.columns && a.coefficients == b.coefficients && a.lower == b.lower && a.family == b.family
            && a.efficacy == b.efficacy
    }

    /// What `clean` makes of the side `−1` of a cut `−x ≥ −1`: relaxed by 1e-9·(1 + 1).
    static let relaxedOne = -1 - Cut.gomoryRelaxation * 2

    /// Row CUT-22.1. `limit` counts the start rows tried, not the cuts: with 1 the row that
    /// gives nothing is the one tried, though two others have a cut; with 2 the cut of row 1
    /// comes back, with 3 and with more both, in the order of the start rows. A limit of 0
    /// or less tries nothing. An integral point has no start row and gives `[]`. The
    /// fixed-charge model of CUT-20.6 gives its cover: no row holds a fractional binary and
    /// the three production columns together, so the cover is the cut of an aggregation,
    /// `x_i ≤ 2y_i` with the demand row added, and each of the three start rows finds it.
    @Test func theMIRSeparatorRespectsItsLimit() throws {
        let (lp, x) = Self.threeStartRows()
        #expect(MIRCuts.startRows(lp: lp, x: x).map(\.row) == [0, 1, 2])
        #expect(MIRCuts.mirCuts(lp: lp, x: x, limit: 1, minEfficacy: 1e-5).isEmpty)
        let two = MIRCuts.mirCuts(lp: lp, x: x, limit: 2, minEfficacy: 1e-5)
        #expect(two.count == 1)
        if let cut = two.first {
            #expect(cut.columns == [2] && cut.coefficients == [-1] && cut.lower == Self.relaxedOne && cut.family == .mir)
        }
        for limit in [3, 4, 100, Int.max] {
            let all = MIRCuts.mirCuts(lp: lp, x: x, limit: limit, minEfficacy: 1e-5)
            #expect(all.map(\.columns) == [[2], [3]] && all.map(\.coefficients) == [[-1], [-1]], "limit \(limit)")
            #expect(all.map(\.lower) == [Self.relaxedOne, Self.relaxedOne], "limit \(limit)")
        }
        for limit in [0, -1, Int.min] {
            #expect(MIRCuts.mirCuts(lp: lp, x: x, limit: limit, minEfficacy: 1e-5).isEmpty, "limit \(limit)")
        }

        // An integral point: of this model and of the fixed-charge one.
        #expect(MIRCuts.mirCuts(lp: lp, x: [1, 1, 1, 1], limit: 100, minEfficacy: 1e-5).isEmpty)
        let fixedCharge = Self.fixedChargeModel()
        #expect(MIRCuts.mirCuts(lp: fixedCharge, x: [2, 2, 1, 1, 1, 1], limit: 100, minEfficacy: 1e-5).isEmpty)

        // The cover `y₁ + y₂ + y₃ ≥ 3` at y* = 5/6, its side relaxed by 1e-9·(1 + 3).
        let point = [Double](repeating: 5.0 / 3, count: 3) + [Double](repeating: 5.0 / 6, count: 3)
        #expect(MIRCuts.startRows(lp: fixedCharge, x: point).map(\.row) == [1, 2, 3])
        let covers = MIRCuts.mirCuts(lp: fixedCharge, x: point, limit: 100, minEfficacy: 1e-5)
        #expect(covers.count >= 3, "\(covers.count) cuts")
        for cut in covers {
            #expect(cut.columns == [3, 4, 5] && cut.coefficients == [1, 1, 1] && cut.family == .mir)
            #expect(cut.lower == 3 - Cut.gomoryRelaxation * 4, "\(cut.lower)")
        }
        // One start row is enough for it.
        #expect(MIRCuts.mirCuts(lp: fixedCharge, x: point, limit: 1, minEfficacy: 1e-5).count >= 1)
    }

    /// The separator is the cleaning of what its two calls give, in their order: on the
    /// lot-sizing models of CUT-21.5, at the optimum of the relaxation, `mirCuts` with a
    /// limit of k returns `aggregatedMIRCuts` of the first k start rows, each cut through
    /// `clean`, for every k from none to more than there are. The cuts that the aggregation
    /// returns twice come back twice.
    @Test func theSeparatorIsTheCleanedCutsOfItsStartRows() async throws {
        var (models, cuts, repeated) = (0, 0, 0)
        for k in 0..<20 {
            let (capacity, demand, cost) = Self.lotSizingModel(k)
            let lp = Self.lotSizing(capacity: capacity, demand: demand, cost: cost)
            let relaxation = try await Self.simplex.solve(lp)
            guard relaxation.status == .optimal, let x = relaxation.primal else {
                Issue.record("model \(k): the relaxation is \(relaxation.status)")
                continue
            }
            models += 1
            let starts = MIRCuts.startRows(lp: lp, x: x)
            let vubs = MIRCuts.variableUpperBounds(of: lp)
            for limit in Set([0, 1, 2, starts.count, starts.count + 3]).sorted() {
                let expected = starts.prefix(limit).flatMap { start in
                    MIRCuts.aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: vubs).compactMap {
                        $0.clean(against: lp, minEfficacy: 1e-5, at: x)
                    }
                }
                let found = MIRCuts.mirCuts(lp: lp, x: x, limit: limit, minEfficacy: 1e-5)
                #expect(found.count == expected.count, "model \(k), limit \(limit): \(found.count), \(expected.count)")
                #expect(zip(found, expected).allSatisfy { Self.same($0, $1) }, "model \(k), limit \(limit)")
                guard limit == starts.count else { continue }
                cuts += found.count
                for (i, cut) in found.enumerated() where found[..<i].contains(where: { CutPool.areIdentical($0, cut) }) {
                    repeated += 1
                }
            }
        }
        print("theSeparatorIsTheCleanedCutsOfItsStartRows: \(models) models, \(cuts) cuts, \(repeated) of them a cut returned before")
        #expect(models == 20 && cuts >= 20, "\(models) models, \(cuts) cuts")
    }

    /// Every cut returned went through `clean` with the efficacy handed in: the side is the
    /// relaxed one, the stored efficacy is that of the cut at the point, and a cut below
    /// `minEfficacy` is not returned. On `threeStartRows` the cuts `x₂ ≤ 1` and `x₃ ≤ 1` have
    /// the efficacies 0.5 − 2e-9 and 0.25 − 2e-9.
    @Test func theSeparatorCleansWithTheEfficacyHandedIn() throws {
        let (lp, x) = Self.threeStartRows()
        let all = MIRCuts.mirCuts(lp: lp, x: x, limit: 3, minEfficacy: 0)
        #expect(all.count == 2)
        for (cut, violation) in zip(all, [0.5, 0.25]) {
            var again = cut
            again.setEfficacy(at: x)
            #expect(cut.efficacy == again.efficacy && abs(cut.efficacy - (violation - 2e-9)) <= 1e-15, "\(cut.efficacy)")
        }
        #expect(MIRCuts.mirCuts(lp: lp, x: x, limit: 3, minEfficacy: 0.3).map(\.columns) == [[2]])
        #expect(MIRCuts.mirCuts(lp: lp, x: x, limit: 3, minEfficacy: 0.5).isEmpty)
    }

    /// Under a gate that has stopped, the separation ends after the start row it is at: on
    /// the rows 1 and 2 of `threeStartRows` alone, one cut of two. A gate that does not stop
    /// gives the whole answer.
    @Test func aStopEndsTheMIRSeparationAfterAStartRow() throws {
        let lp = denseMIP(
            c: [1, 1], rows: [[2, 0], [0, 4]], rl: [-inf, -inf], ru: [3, 5], xu: [5, 5], integer: [0, 1],
            sense: .maximize)
        let x = [1.5, 1.25]
        let flag = StopFlag()
        var stopped = WorkGate(deadline: .none)
        stopped.stopFlag = flag
        flag.set()
        #expect(MIRCuts.mirCuts(lp: lp, x: x, limit: 10, minEfficacy: 0, gate: &stopped).map(\.columns) == [[0]])
        var running = WorkGate(deadline: .none)
        #expect(MIRCuts.mirCuts(lp: lp, x: x, limit: 10, minEfficacy: 0, gate: &running).map(\.columns) == [[0], [1]])
        #expect(MIRCuts.mirCuts(lp: lp, x: x, limit: 10, minEfficacy: 0).map(\.columns) == [[0], [1]])
    }
}
