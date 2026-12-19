
    // MARK: CUT-20.6: the cut

    /// Row CUT-20.6 (`U3_same_violation`): on 100 random rows, each on both sides, a rounded
    /// row and its cut on the structural columns are violated by the same amount, to 1e-9.
    /// Each side is taken twice: as it is, at the case's point, which is up to 5 inside it
    /// with its continuous columns anywhere; and at that point with every continuous column
    /// put on a bound (its variable bound, else its lower bound, else its upper bound), with
    /// the right-hand side moved to the activity there, as at a vertex of the relaxation, so
    /// that roundings are violated. Every rounding that the choice of the divisor tries is
    /// compared, whether the point violates it or not: each divisor of the list and its
    /// parts. And where the whole process gives a cut, the cut is violated at the point by
    /// what its row is violated by in the substituted space, which is above 0.
    @Test func theCutIsEquallyViolatedInBothSpaces() {
        var (compared, violated, cuts, onBinaries) = (0, 0, 0, 0)
        for k in 0..<100 {
            let (lp, inside) = Self.substitutionCase(k)
            let vubs = MIRCuts.variableUpperBounds(of: lp)
            let isInteger = lp.integerMask()
            var vertex = inside
            for j in 0..<lp.n where !isInteger[j] {
                if let vub = vubs[Int32(j)] {
                    vertex[j] = vub.bound * inside[Int(vub.binary)]
                } else {
                    vertex[j] = lp.xl[j].isFinite ? lp.xl[j] : lp.xu[j]
                }
            }
            for (side, given) in MIRCuts.mirBases(row: 0, lp: lp).enumerated() {
                var tight = given
                tight.rhs = 0
                for (t, column) in given.columns.enumerated() { tight.rhs += given.coefficients[t] * vertex[Int(column)] }
                for (moved, (base, x)) in [(given, inside), (tight, vertex)].enumerated() {
                    let name = "case \(k), side \(side)\(moved == 1 ? ", at the vertex" : "")"
                    guard let row = Self.substituted(base, at: x, lp: lp, vubs: vubs) else {
                        Issue.record("\(name): the row has no substituted form")
                        continue
                    }
                    let relaxed = MIRCuts.relaxed(row)
                    let point = MIRCuts.point(of: relaxed, x: x, lp: lp)
                    for divisor in MIRCuts.divisors(relaxed, at: point) {
                        for part in [1.0, 2, 4, 8] {
                            guard let rounded = MIRCuts.mirRow(relaxed, delta: divisor / part) else { continue }
                            guard let cut = MIRCuts.cut(of: rounded, lp: lp) else {
                                Issue.record("\(name), δ = \(divisor / part): a row without a cut")
                                continue
                            }
                            compared += 1
                            #expect(cut.family == .mir && cut.isFinite && cut.efficacy == 0)
                            let (inRow, inCut) = (rounded.violation(at: point), cut.violation(at: x))
                            #expect(abs(inRow - inCut) <= 1e-9, "\(name), δ = \(divisor / part): \(inRow) and \(inCut)")
                            if inRow > 0 { violated += 1 }
                            if rounded.slackTerms.contains(where: { $0.weight != 0 && $0.kind != .lowerBound && $0.kind != .upperBound }) {
                                onBinaries += 1
                            }
                        }
                    }
                    let passed = MIRCuts.complementationPass(relaxed, at: point)
                    let cut = MIRCuts.mirCut(base: base, x: x, lp: lp, vubs: vubs)
                    #expect((cut == nil) == (passed.best == nil), "\(name)")
                    if let cut, let best = passed.best {
                        cuts += 1
                        let inRow = best.row.violation(at: passed.point)
                        #expect(inRow > 0 && abs(cut.violation(at: x) - inRow) <= 1e-9, "\(name)")
                        let direct = MIRCuts.cut(of: best.row, lp: lp)
                        #expect(cut.columns == direct?.columns && cut.coefficients == direct?.coefficients && cut.lower == direct?.lower)
                    }
                }
            }
        }
        // Measured: 4,932 roundings compared, 1,258 of them violated at their point and 1,602
        // with a slack on a variable bound; 185 cuts of the whole process on the 400 rows.
        #expect(compared >= 2000 && violated >= 100 && cuts >= 40 && onBinaries >= 200, "\(compared), \(violated), \(cuts), \(onBinaries)")
    }

    /// The fixed-charge model of row CUT-20.6: x₁, x₂, x₃ ≥ 0 continuous with
    /// `x₁ + x₂ + x₃ ≥ 5` and `x_i ≤ 2y_i` for binaries y₁, y₂, y₃ (columns 3 to 5).
    static func fixedChargeModel() -> CompiledLP {
        denseMIP(
            c: [0, 0, 0, 1, 1, 1],
            rows: [[1, 1, 1, 0, 0, 0], [1, 0, 0, -2, 0, 0], [0, 1, 0, 0, -2, 0], [0, 0, 1, 0, 0, -2]],
            rl: [5, -inf, -inf, -inf], ru: [inf, 0, 0, 0], xu: [inf, inf, inf, 1, 1, 1], integer: [3, 4, 5])
    }

    /// Row CUT-20.6 (`U5a_direct` to `U5d_violation`). At y* = 5/6 and x* = 5/3 the base is
    /// `−x₁ − x₂ − x₃ ≤ −5`. Each x_i is on its variable bound: `x_i = 2y_i − t_i` gives
    /// `−2y₁ − 2y₂ − 2y₃ + t₁ + t₂ + t₃ ≤ −5`. Each y_i is nearer to 1: `y_i = 1 − ȳ_i` gives
    /// `2ȳ₁ + 2ȳ₂ + 2ȳ₃ + t₁ + t₂ + t₃ ≤ 1`. The t have coefficients above 0 and are dropped.
    /// δ = 2: β = 0.5, f = 0.5, ā = 1: `ȳ₁ + ȳ₂ + ȳ₃ ≤ 0`, violated by 3·(1/6) at the point.
    /// Back: `3 − y₁ − y₂ − y₃ ≤ 0`, which is `y₁ + y₂ + y₃ ≥ 3`: two of the three cannot
    /// carry 5. Every number is exact.
    @Test func theFixedChargeRowGivesItsCover() throws {
        let lp = Self.fixedChargeModel()
        let x = [Double](repeating: 5.0 / 3, count: 3) + [Double](repeating: 5.0 / 6, count: 3)
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        #expect(vubs.count == 3 && vubs[0]?.binary == 3 && vubs[0]?.bound == 2)
        let bases = MIRCuts.mirBases(row: 0, lp: lp)
        #expect(bases == [MIRBase(columns: [0, 1, 2], coefficients: [-1, -1, -1], rhs: -5)])
        let base = try #require(bases.first)
        let cut = try #require(MIRCuts.mirCut(base: base, x: x, lp: lp, vubs: vubs))
        #expect(cut.columns == [3, 4, 5] && cut.coefficients == [1, 1, 1] && cut.lower == 3 && cut.family == .mir)
        #expect(abs(cut.violation(at: x) - 0.5) <= 1e-12)
        // At a point with every y at 1 the row is satisfied and nothing is cut off.
        #expect(MIRCuts.mirCut(base: base, x: [2, 2, 1, 1, 1, 1], lp: lp, vubs: vubs) == nil)
    }

    /// A slack that stays goes back onto its column and, from a variable upper bound, onto
    /// the binary. x ≥ 0 continuous with `x ≤ 3y`, y binary, z an integer in [0, 3], and the
    /// row `x + 2z ≤ 4.5`, at (x, y, z) = (1.5, 0.5, 1.5).
    /// - Substituted: `x = 3y − t` gives `3y + 2z − t ≤ 4.5`; y and z are at the middle of
    ///   their ranges and are shifted: `3ȳ + 2z̄ − t ≤ 4.5` at (0.5, 1.5), t = 0.
    /// - As it is, the best rounding is δ = 1 (the part of the divisor 2): f = 0.5,
    ///   `3ȳ + 2z̄ − 2t ≤ 4`, violated by 0.5 with the norm √17: 0.1213.
    /// - ȳ turned: `−3ȳ′ + 2z̄ − t ≤ 1.5` at ȳ′ = 0.5. δ = 2: β = 0.75, f = 0.75; ā = −1.5 gives
    ///   −2 (0.5 ≤ f), ā = 1 gives 1, t gets 1/(2·0.25) = 2: `−2ȳ′ + z̄ − 2t ≤ 0`, violated by
    ///   −1 + 1.5 = 0.5 with the norm 3: 1/6. Kept.
    /// - z̄ turned as well gives `−2ȳ′ − z̄′ − 2t ≤ −3`, the same 1/6: not kept.
    /// - Back: `−2(1 − y) + z − 2(3y − x) ≤ 0` is `2x − 4y + z ≤ 2`: y gets 2 of its own and
    ///   −6 from the bound. It holds with equality at (0, 0, 2), (3, 1, 0), (2.5, 1, 1).
    @Test func aSlackGoesBackOntoItsColumnAndItsBinary() async throws {
        let lp = denseMIP(
            c: [-2, 1, -1], rows: [[1, 0, 2], [1, -3, 0]], rl: [-inf, -inf], ru: [4.5, 0], xu: [inf, 1, 3],
            integer: [1, 2])
        let x = [1.5, 0.5, 1.5]
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        let base = try #require(MIRCuts.mirBases(row: 0, lp: lp).first)
        let substituted = try #require(Self.substituted(base, at: x, lp: lp, vubs: vubs))
        let relaxed = MIRCuts.relaxed(substituted)
        #expect(relaxed.integerTerms.map(\.coefficient) == [3, 2] && relaxed.slackTerms.map(\.weight) == [1] && relaxed.rhs == 4.5)
        let point = MIRCuts.point(of: relaxed, x: x, lp: lp)
        #expect(point == MIRPoint(integer: [0.5, 1.5], slack: [0]))
        let asItIs = try #require(MIRCuts.bestMIRRow(relaxed, at: point))
        #expect(asItIs.delta == 1 && asItIs.row.efficacy(at: point) == 0.5 / 17.0.squareRoot())
        let passed = MIRCuts.complementationPass(relaxed, at: point)
        #expect(passed.row.integerTerms.map(\.complemented) == [true, false])
        let best = try #require(passed.best)
        #expect(best.delta == 2 && best.row.integerTerms.map(\.coefficient) == [-2, 1])
        #expect(best.row.slackTerms.map(\.weight) == [2] && best.row.rhs == 0)
        #expect(best.row.efficacy(at: passed.point) == 0.5 / 3)
        let cut = try #require(MIRCuts.mirCut(base: base, x: x, lp: lp, vubs: vubs))
        // 2x − 4y + z ≤ 2, stored as −2x + 4y − z ≥ −2.
        #expect(cut.columns == [0, 1, 2] && cut.coefficients == [-2, 4, -1] && cut.lower == -2)
        #expect(cut.violation(at: x) == 0.5)
        let worst = try await IntegerEnumeration.worstCutViolation(
            columns: cut.columns, coefficients: cut.coefficients, atLeast: cut.lower, on: lp, lp: Self.solveLP)
        #expect(worst != nil && abs(worst!) <= 1e-9, "\(String(describing: worst))")
    }

    /// The way back, term by term (`U1_integer`, `U2_slack`), on a row built by hand over
    /// x₀ in [1, 4] and x₁ in [−2, 5] integer, x₂ in [0.5, 6] and x₃ in [−1, 2.5] continuous:
    /// `3x̄₀ − 2x̄₁ − 4t₂ − 0.5t₃ ≤ 7` with x̄₀ = x₀ − 1, x̄₁ = 5 − x₁, t₂ = x₂ − 0.5 and
    /// t₃ = 2.5 − x₃ is `3x₀ + 2x₁ − 4x₂ + 0.5x₃ ≤ 7 + 3 + 10 − 2 + 1.25 = 19.25`. A term with
    /// a coefficient of 0 leaves nothing; a row whose terms are all 0 gives no cut, and so
    /// does a row measured from a bound the problem does not have.
    @Test func theWayBackTermByTerm() throws {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 1, 1, 1]], rl: [-inf], ru: [100], xl: [1, -2, 0.5, -1], xu: [4, 5, 6, 2.5],
            integer: [0, 1])
        var row = MIRRow(
            integerTerms: [
                .init(column: 0, coefficient: 3, complemented: false, upper: 3),
                .init(column: 1, coefficient: -2, complemented: true, upper: 7),
            ],
            slackTerms: [
                .init(column: 2, weight: 4, kind: .lowerBound), .init(column: 3, weight: 0.5, kind: .upperBound),
            ], rhs: 7)
        let cut = try #require(MIRCuts.cut(of: row, lp: lp))
        #expect(cut.columns == [0, 1, 2, 3] && cut.coefficients == [-3, -2, 4, -0.5] && cut.lower == -19.25)
        #expect(cut.family == .mir && cut.efficacy == 0)
        // The same violation at a point: x = (2, 3, 1.5, 2) has x̄ = (1, 2), t = (1, 0.5).
        let x = [2.0, 3, 1.5, 2]
        let point = MIRCuts.point(of: RelaxedRow(integerTerms: row.integerTerms, slackTerms: row.slackTerms, rhs: 7), x: x, lp: lp)
        #expect(point == MIRPoint(integer: [1, 2], slack: [1, 0.5]))
        #expect(row.violation(at: point) == 3 - 4 - 4 - 0.25 - 7 && cut.violation(at: x) == row.violation(at: point))
        row.integerTerms[1].coefficient = 0
        row.slackTerms[0].weight = 0
        let fewer = try #require(MIRCuts.cut(of: row, lp: lp))
        // 3x̄₀ − 0.5t₃ ≤ 7 is 3x₀ + 0.5x₃ ≤ 7 + 3 + 1.25.
        #expect(fewer.columns == [0, 3] && fewer.coefficients == [-3, -0.5] && fewer.lower == -11.25)
        row.integerTerms[0].coefficient = 0
        row.slackTerms[1].weight = 0
        #expect(MIRCuts.cut(of: row, lp: lp) == nil)
        // An integer column without an upper bound cannot be the complemented one.
        let open = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [9], xl: [0], xu: [inf], integer: [0])
        let complemented = MIRRow(
            integerTerms: [.init(column: 0, coefficient: 1, complemented: true, upper: inf)], slackTerms: [], rhs: 2)
        #expect(MIRCuts.cut(of: complemented, lp: open) == nil)
    }

    /// The coefficient of a binary that several terms reach is stored not above their exact
    /// sum (`U4_stored`). y binary with `x₁ ≤ 0.1y` and `x₂ ≤ 0.6y`; the row
    /// `−0.1t₁ − 0.4t₂ ≤ 1` with t_i the distance below the variable bound puts
    /// −0.1·0.1 − 0.4·0.6 on y: in exact fractions of the doubles that is −0.25 − 5.6e-18,
    /// and summed to nearest it is −0.25, above it: a stronger cut. Stored: the double below
    /// −0.25.
    @Test func theCoefficientOfABinaryIsRoundedDownward() throws {
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[1, 0, -0.1], [0, 1, -0.6]], rl: [-inf, -inf], ru: [0, 0], xu: [inf, inf, 1],
            integer: [2])
        let row = MIRRow(
            integerTerms: [],
            slackTerms: [
                .init(column: 0, weight: 0.1, kind: .variableUpperBound(binary: 2, bound: 0.1)),
                .init(column: 1, weight: 0.4, kind: .variableUpperBound(binary: 2, bound: 0.6)),
            ], rhs: 1)
        let cut = try #require(MIRCuts.cut(of: row, lp: lp))
        // 0.1x₁ + 0.4x₂ + g·y ≤ 1, stored as −0.1x₁ − 0.4x₂ − g·y ≥ −1.
        #expect(cut.columns == [0, 1, 2] && cut.coefficients[0] == -0.1 && cut.coefficients[1] == -0.4 && cut.lower == -1)
        #expect(-0.1 * 0.1 + -0.4 * 0.6 == -0.25)
        #expect(-cut.coefficients[2] == (-0.25).nextDown, "\(-cut.coefficients[2])")
        // A column that several terms reach and that can be below 0 has no safe side: no cut.
        let signed = denseMIP(
            c: [0, 0, 0], rows: [[1, 0, -0.1], [0, 1, -0.6]], rl: [-inf, -inf], ru: [0, 0], xl: [0, 0, -1],
            xu: [inf, inf, 1], integer: [2])
        #expect(MIRCuts.cut(of: row, lp: signed) == nil)
    }

    /// What gives no cut: a continuous column without a bound to be measured from; a row
    /// that the point satisfies with room, where no rounding is violated.
    @Test func whatGivesNoCut() throws {
        let free = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-inf], ru: [2.5], xl: [0, -inf], xu: [3, inf], integer: [0])
        let base = try #require(MIRCuts.mirBases(row: 0, lp: free).first)
        #expect(MIRCuts.mirCut(base: base, x: [2.5, 0], lp: free, vubs: [:]) == nil)
        let lp = Self.twoColumnModel()
        let bounded = try #require(MIRCuts.mirBases(row: 0, lp: lp).first)
        #expect(MIRCuts.mirCut(base: bounded, x: [1, 0.5], lp: lp, vubs: [:]) == nil)
        // `x + t ≤ 2.5` at (2.5, 0): t is at its lower bound and stays out (its coefficient is
        // above 0); x is nearer to 3: `−x̄ ≤ −0.5`, δ = 1, f = 0.5: `−x̄ ≤ −1`, which is `x ≤ 2`.
        let cut = try #require(MIRCuts.mirCut(base: bounded, x: [2.5, 0], lp: lp, vubs: [:]))
        #expect(cut.columns == [0] && cut.coefficients == [-1] && cut.lower == -2)
    }

    /// Validity by enumeration (§6.10, last paragraph, with the oracle of CUT-19.2): on the
    /// small mixed models of CUT-19.1 that have a point, every cut `mirCut` gives for a row at
    /// the optimum of the LP relaxation is violated there and by no point of the model: for
    /// every assignment of the integer columns the largest violation over the continuous
    /// columns is at most 1e-7. 12 models in a debug build, 40 in a release build.
    @Test func mirCutsHoldAtEveryPointOfSmallMixedModels() async throws {
        #if DEBUG
            let models = 12
        #else
            let models = 40
        #endif
        var (cuts, tight, worst) = (0, 0, -inf)
        for k in 0..<models where k % 6 != 5 {
            let lp = Self.mixedModel(k)
            let relaxation = try await Self.simplex.solve(lp)
            guard relaxation.status == .optimal, let x = relaxation.primal else {
                Issue.record("model \(k): the relaxation is \(relaxation.status)")
                continue
            }
            let vubs = MIRCuts.variableUpperBounds(of: lp)
            for i in 0..<lp.m {
                for base in MIRCuts.mirBases(row: i, lp: lp) {
                    guard let cut = MIRCuts.mirCut(base: base, x: x, lp: lp, vubs: vubs) else { continue }
                    cuts += 1
                    #expect(cut.violation(at: x) > 0, "model \(k), row \(i)")
                    let violation = try await IntegerEnumeration.worstCutViolation(
                        columns: cut.columns, coefficients: cut.coefficients, atLeast: cut.lower, on: lp, lp: Self.solveLP)
                    guard let violation else {
                        Issue.record("model \(k), row \(i): the oracle gives no number")
                        continue
                    }
                    #expect(violation <= 1e-7, "model \(k), row \(i): violated by \(violation) at a point of the model")
                    worst = max(worst, violation)
                    if violation >= -1e-7 { tight += 1 }
                }
            }
        }
        // Measured: 12 cuts on the 10 models of the first 12 that have a point, 7 of them with
        // equality at a point of the model; 30 and 23 on the 34 of the 40. The largest violation
        // at a point of a model is 8.9e-16.
        #expect(cuts >= models / 2 && tight >= 1, "\(cuts) cuts, \(tight) tight, the worst \(worst)")
    }

    /// `.mir` is a family of its own, switched by `Cuts.mir`, which is off by default (G11
    /// decides) and off in `.none`; the other fields are as they were.
    @Test func mirIsAFamilyThatIsOffByDefault() {
        #expect(CutFamily.allCases == [.gomory, .knapsackCover, .mir])
        #expect(!Cuts.default.mir && !Cuts.default.isOn(.mir) && !Cuts().mir && !Cuts.none.mir && !Cuts.none.isOn(.mir))
        #expect(Cuts(mir: true).mir && Cuts(mir: true).isOn(.mir) && Cuts(mir: true) != .default)
        #expect(Cuts(gomory: false, knapsackCover: false, mir: true).anyFamilyOn && !Cuts.none.anyFamilyOn)
        var options = Cuts.none
        options.mir = true
        #expect(options.isOn(.mir) && !options.isOn(.gomory) && options.normalized.mir)
        // In the order of selection a MIR cut comes after a cover cut of the same efficacy.
        let gomory = Cut(columns: [0], coefficients: [1], atLeast: 1, family: .gomory)
        let cover = Cut(columns: [0], coefficients: [1], atLeast: 1, family: .knapsackCover)
        let mir = Cut(columns: [0], coefficients: [1], atLeast: 1, family: .mir)
        #expect(CutPool.precedes(gomory, mir) && CutPool.precedes(cover, mir) && !CutPool.precedes(mir, cover))
    }

    /// Row CUT-20.6: `clean` relaxes a `.mir` cut as it does a `.gomory` one, by
    /// 1e-9·(1 + |lower|), and leaves a cover cut as it is. `x₀ + x₁ ≥ 3` at (1, 1) on a
    /// model whose columns are in [0, 4]: the relaxed side is 3 − 4e-9.
    @Test func aMIRCutIsRelaxedAsAGomoryCutIs() throws {
        let lp = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [-inf], ru: [8], xu: [4, 4], integer: [0, 1])
        func cleaned(_ family: CutFamily) throws -> Cut {
            let cut = Cut(columns: [0, 1], coefficients: [1, 1], atLeast: 3, family: family)
            return try #require(cut.clean(against: lp, minEfficacy: 1e-5, at: [1, 1]))
        }
        let (gomory, mir, cover) = (try cleaned(.gomory), try cleaned(.mir), try cleaned(.knapsackCover))
        #expect(gomory.lower == 3 - Cut.gomoryRelaxation * 4 && gomory.lower < 3)
        #expect(mir.lower == gomory.lower && mir.efficacy == gomory.efficacy && mir.family == .mir)
        #expect(mir.columns == gomory.columns && mir.coefficients == gomory.coefficients)
        #expect(cover.lower == 3 && cover.efficacy > mir.efficacy)
        // A cut that the relaxation leaves violated by less than the least efficacy is dropped.
        let near = Cut(columns: [0, 1], coefficients: [1, 1], atLeast: 2 + 2e-9, family: .mir)
        #expect(near.clean(against: lp, minEfficacy: 0, at: [1, 1]) == nil)
        #expect(Cut(columns: [0, 1], coefficients: [1, 1], atLeast: 2 + 2e-9, family: .knapsackCover).clean(against: lp, minEfficacy: 0, at: [1, 1]) != nil)
    }
