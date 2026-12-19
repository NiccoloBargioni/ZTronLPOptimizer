
    // MARK: The closing review of CUT-20

    /// Finding 1: the side of the way back is not below the exact one. x integer in [3, 8]
    /// and the rounding `0.1x̄ ≤ 2` with x̄ = x − 3: the side is `2 + 3·0.1`, of the doubles
    /// 2.30000000000000001665…; the double 2.3 is 2.29999999999999982…, below it, a stronger
    /// cut than was proved, and it is what the sum gives to nearest. Stored: the next double
    /// above. Two more of the kind. Mutant: `storedDownward` for `storedUpward` at the side of
    /// `cut(of:lp:)`, or the sum to nearest.
    @Test func theSideOfTheWayBackIsStoredUpward() throws {
        let cases: [(g: Double, low: Double, side: Double, stored: Double, nearest: Double)] = [
            (0.1, 3, 2, 2.3000000000000003, 2.3), (0.7, 3, 1, 3.1, 3.0999999999999996), (0.9, 7, 0, 6.300000000000001, 6.3),
        ]
        for (g, low, side, stored, nearest) in cases {
            let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [100], xl: [low], xu: [low + 5], integer: [0])
            let row = MIRRow(
                integerTerms: [.init(column: 0, coefficient: g, complemented: false, upper: 5)], slackTerms: [], rhs: side)
            let cut = try #require(MIRCuts.cut(of: row, lp: lp))
            #expect(cut.columns == [0] && cut.coefficients == [-g] && -cut.lower == stored, "\(g): \(-cut.lower)")
            #expect(side + g * low == nearest && nearest < stored)
        }
    }

    /// Finding 2: validity by enumeration on models with variable upper bounds, which the
    /// models of CUT-19.1 do not have. Model k: x₀, x₁ ≥ 0 continuous with `x_i ≤ u_i·y_i`
    /// for the binaries y₂, y₃, an integer column z₄ in [0, 3] (in [0, 3.5] for odd k: a bound
    /// of an integer column that is no integer), a continuous column w₅ in [0, 2.5]; a demand
    /// row `x₀ + x₁ + a·z + w ≥ d` and a second row with fractional data on every column, met
    /// by the point with everything at its top; the binaries cost, so the relaxation leaves
    /// them at x_i/u_i, on the variable bound.
    static func variableBoundModel(_ k: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(0x20_06_00 + k))
        let u = [rng.uniform(in: 1...4), rng.uniform(in: 1...4)]
        let a = rng.uniform(in: 0.5...2.5)
        let top = [u[0], u[1], 1, 1, 3, 2.5]
        let demand = (u[0] + u[1] + 3 * a + 2.5) * rng.uniform(in: 0.3...0.8)
        let second = (0..<6).map { _ in rng.uniform(in: -3...3) }
        var activity = 0.0
        for j in 0..<6 { activity += second[j] * top[j] }
        let atMost = rng.chance(0.5)
        let room = rng.uniform(in: 0...2)
        let c = [
            rng.uniform(in: 0...0.5), rng.uniform(in: 0...0.5), rng.uniform(in: 1...5), rng.uniform(in: 1...5),
            rng.uniform(in: 0.5...3), rng.uniform(in: 0.5...2),
        ]
        return denseMIP(
            c: c,
            rows: [[1, 1, 0, 0, a, 1], second, [1, 0, -u[0], 0, 0, 0], [0, 1, 0, -u[1], 0, 0]],
            rl: [demand, atMost ? -inf : activity - room, -inf, -inf], ru: [inf, atMost ? activity + room : inf, 0, 0],
            xu: [inf, inf, 1, 1, k % 2 == 1 ? 3.5 : 3, 2.5], integer: [2, 3, 4])
    }

    /// Finding 2, the test: every cut that `mirCut` gives for a row of such a model at the
    /// optimum of its relaxation is violated there and by no point of the model, as
    /// `mirCutsHoldAtEveryPointOfSmallMixedModels` has it, to the 1e-7 of an oracle that
    /// solves LPs. 12 models in a debug build, 40 in a release build.
    @Test func mirCutsHoldAtEveryPointOfModelsWithVariableBounds() async throws {
        #if DEBUG
            let models = 12
        #else
            let models = 40
        #endif
        var (cuts, tight, onBinaries, ofTheSecondRow, worst) = (0, 0, 0, 0, -inf)
        for k in 0..<models {
            let lp = Self.variableBoundModel(k)
            let relaxation = try await Self.simplex.solve(lp)
            guard relaxation.status == .optimal, let x = relaxation.primal else {
                Issue.record("model \(k): the relaxation is \(relaxation.status)")
                continue
            }
            let vubs = MIRCuts.variableUpperBounds(of: lp)
            #expect(vubs.count == 2 && vubs[0]?.binary == 2 && vubs[1]?.binary == 3)
            for i in 0..<lp.m {
                for base in MIRCuts.mirBases(row: i, lp: lp) {
                    guard let cut = MIRCuts.mirCut(base: base, x: x, lp: lp, vubs: vubs) else { continue }
                    cuts += 1
                    // A binary that the base does not hold came in by a variable bound. The
                    // second row holds each binary and its continuous column both.
                    if cut.columns.contains(where: { ($0 == 2 || $0 == 3) && !base.columns.contains($0) }) { onBinaries += 1 }
                    if i == 1 { ofTheSecondRow += 1 }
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
        // Measured: 14 cuts on the 12 models, 10 of them with a binary that came in by its
        // variable bound, 4 of the second row, 13 with equality at a point of the model; 37, 26,
        // 11 and 35 on the 40. The largest violation at a point of a model is 0.
        #expect(
            cuts >= models * 3 / 4 && onBinaries >= models / 2 && ofTheSecondRow >= 1 && tight >= models / 2,
            "\(cuts) cuts, \(onBinaries) on binaries, \(ofTheSecondRow) of the second row, \(tight) tight, the worst \(worst)")
    }

    /// Finding 3: what a point admitted with a tolerance misses a cut by is the tolerance
    /// times the weight over δ·(1 − f), not 20 times the tolerance. z integer in [0, 3], x ≥ 0
    /// continuous, `z − 1000x ≤ 0.5` at (0.5, 0): δ = 1, f = 0.5, and the cut is
    /// `z − 2000x ≤ 0`. The point (0, −1e-9) meets the row with room and misses the cut by
    /// 2e-6. (That it is missed at all is the open finding of review CUT-20.1.)
    @Test func whatAPointOffItsBoundMissesTheCutBy() throws {
        let lp = denseMIP(c: [0, 0], rows: [[1, -1000]], rl: [-inf], ru: [0.5], xu: [3, inf], integer: [0])
        let base = try #require(MIRCuts.mirBases(row: 0, lp: lp).first)
        let cut = try #require(MIRCuts.mirCut(base: base, x: [0.5, 0], lp: lp, vubs: [:]))
        #expect(cut.columns == [0, 1] && cut.coefficients == [-1, 2000] && cut.lower == 0)
        #expect(abs(cut.violation(at: [0, -1e-9]) - 2e-6) <= 1e-18)
    }

    /// Finding 4: with `mir` alone the search enters the cut loop (`anyFamilyOn`), which finds
    /// nothing before CUT-22 and ends without a round; the answer is that of `.none`, and the
    /// time of the loop is in the summary.
    @Test func mirAloneEntersTheLoopAndFindsNothing() async throws {
        let lp = Self.mixedModel(0)
        let off = try await BranchAndBound(cuts: .none).solve(lp)
        let on = try await BranchAndBound(cuts: Cuts(gomory: false, knapsackCover: false, mir: true)).solve(lp)
        #expect(on.status == off.status && on.objectiveValue == off.objectiveValue && off.cuts == .empty)
        #expect(on.cuts.rounds == 0 && on.cuts.separated.isEmpty && on.cuts.applied.isEmpty && on.cuts.kept == 0)
        #expect(on.cuts.seconds > 0 && on.cuts.lpIterations == 0)
    }

    /// Finding 5: a binary that one variable bound reaches, and nothing else, has a product
    /// and no coefficient of a term: `−0.1·0.3`, of the doubles −0.0300000000000000005…,
    /// which is −0.03 to nearest, above it. Stored: the next double below. And where such a
    /// binary can be below 0 there is no cut, though one term reaches it. Mutant: a column
    /// with one part takes the product to nearest and skips the guard.
    @Test func aBinaryReachedByOneProductIsStoredDownward() throws {
        let row = MIRRow(
            integerTerms: [], slackTerms: [.init(column: 0, weight: 0.1, kind: .variableUpperBound(binary: 1, bound: 0.3))],
            rhs: 1)
        let lp = denseMIP(c: [0, 0], rows: [[1, -0.3]], rl: [-inf], ru: [0], xu: [inf, 1], integer: [1])
        let cut = try #require(MIRCuts.cut(of: row, lp: lp))
        // 0.1x − (0.1·0.3)y ≤ 1, stored negated.
        #expect(cut.columns == [0, 1] && cut.coefficients[0] == -0.1 && cut.lower == -1)
        #expect(-0.1 * 0.3 == -0.03 && -cut.coefficients[1] == (-0.03).nextDown, "\(-cut.coefficients[1])")
        let signed = denseMIP(c: [0, 0], rows: [[1, -0.3]], rl: [-inf], ru: [0], xl: [0, -1], xu: [inf, 1], integer: [1])
        #expect(MIRCuts.cut(of: row, lp: signed) == nil)
    }

    /// Finding 6: the flags handed to `mirCut` reach the substitution. `x + t ≤ 2.5` with x in
    /// [0, 3] and t in [0, 1], both integer columns of the problem, at (1.75, 0.75). By the
    /// problem's mask: `−x̄ − t̄ ≤ −1.5` rounds to `−x̄ − t̄ ≤ −2`, which is `x + t ≤ 2`. With
    /// t flagged continuous it is a distance with the weight 1, which the rounding doubles
    /// (f = 0.5): `−x̄ − 2t̄ ≤ −2`, which is `x + 2t ≤ 3`: valid, and weaker.
    /// Mutant: `mirCut` calls the substitution without its `integer:`.
    @Test func theFlagsOfMirCutReachTheSubstitution() throws {
        let lp = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [-inf], ru: [2.5], xu: [3, 1], integer: [0, 1])
        let base = try #require(MIRCuts.mirBases(row: 0, lp: lp).first)
        let byMask = try #require(MIRCuts.mirCut(base: base, x: [1.75, 0.75], lp: lp, vubs: [:]))
        #expect(byMask.columns == [0, 1] && byMask.coefficients == [-1, -1] && byMask.lower == -2)
        let flagged = try #require(MIRCuts.mirCut(base: base, x: [1.75, 0.75], lp: lp, vubs: [:], integer: [true, false]))
        #expect(flagged.columns == [0, 1] && flagged.coefficients == [-1, -2] && flagged.lower == -3)
    }

    /// Finding 7: on the way back an integer column is measured from the integers its bounds
    /// round outward to, as the substitution measured it. x integer in [0, 3.5], `x ≤ 2.5` at
    /// 2.75: x̄ = 4 − x, `−x̄ ≤ −1.5` rounds to `−x̄ ≤ −2`, which is `x ≤ 2`; read from 3.5 on
    /// the way back it would be `x ≤ 1.5`, which removes x = 2. And from below: x in
    /// [−0.5, 3], `x ≥ 0.5` at 0.25: x̄ = x + 1, `−x̄ ≤ −2`, which is `x ≥ 1`, not `x ≥ 1.5`.
    /// Mutant: `lp.xu[j]` for `lp.xu[j].rounded(.up)` (and `lp.xl[j]` for its floor) in
    /// `point(of:x:lp:)` and in `cut(of:lp:)` both, which the comparison of the two with
    /// each other cannot see.
    @Test func anIntegerColumnGoesBackFromItsRoundedBound() throws {
        let above = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [2.5], xl: [0], xu: [3.5], integer: [0])
        let upper = try #require(MIRCuts.mirBases(row: 0, lp: above).first)
        let cut = try #require(MIRCuts.mirCut(base: upper, x: [2.75], lp: above, vubs: [:]))
        #expect(cut.columns == [0] && cut.coefficients == [-1] && cut.lower == -2, "\(cut)")
        let below = denseMIP(c: [0], rows: [[1]], rl: [0.5], ru: [inf], xl: [-0.5], xu: [3], integer: [0])
        let lower = try #require(MIRCuts.mirBases(row: 0, lp: below).first)
        let other = try #require(MIRCuts.mirCut(base: lower, x: [0.25], lp: below, vubs: [:]))
        #expect(other.columns == [0] && other.coefficients == [1] && other.lower == 1, "\(other)")
    }

    /// Finding 8: `mirCut` returns its cut uncleaned (the row's signature has no least
    /// efficacy); cleaned as the loop will clean it (§6.10 step 5), the cut of the fixed-charge
    /// row is the same row relaxed by 1e-9·(1 + |lower|), with its efficacy, still violated.
    @Test func aCutOfTheChainCleanedAsTheLoopWill() throws {
        let lp = Self.fixedChargeModel()
        let x = [Double](repeating: 5.0 / 3, count: 3) + [Double](repeating: 5.0 / 6, count: 3)
        let base = try #require(MIRCuts.mirBases(row: 0, lp: lp).first)
        let cut = try #require(MIRCuts.mirCut(base: base, x: x, lp: lp, vubs: MIRCuts.variableUpperBounds(of: lp)))
        #expect(cut.efficacy == 0 && cut.lower == 3)
        let cleaned = try #require(cut.clean(against: lp, minEfficacy: 1e-5, at: x))
        #expect(cleaned.family == .mir && cleaned.columns == cut.columns && cleaned.coefficients == cut.coefficients)
        #expect(cleaned.lower == 3 - Cut.gomoryRelaxation * 4 && cleaned.violation(at: x) > 0.49)
        #expect(abs(cleaned.efficacy - 0.5 / 3.0.squareRoot()) <= 1e-8, "\(cleaned.efficacy)")
    }
}
