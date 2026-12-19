
// MARK: - CUT-22.2: the separator in the cut loop

extension MIRCutTests {
    /// The mixed-integer rounding cuts alone.
    static let onlyMIR = Cuts(gomory: false, knapsackCover: false, mir: true)

    /// Whether two lists of cuts are the same, cut for cut and number for number.
    static func same(_ a: [Cut], _ b: [Cut]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { same($0, $1) }
    }

    /// Row CUT-22.2. The fixed-charge model of CUT-20.6 minimizes `y₁ + y₂ + y₃`: its
    /// relaxation has the optimum 2.5 (5 units at 2 a binary), and every integer point has
    /// three binaries at 1. With `mir` alone the loop finds the cover `y₁ + y₂ + y₃ ≥ 3`
    /// (relaxed by 4e-9), the root bound rises from 2.5 to 3 less that relaxation, and the
    /// cuts applied are of the family `.mir` and no other. With every family off the summary
    /// is the empty one, as before the step.
    @Test func mirCutsRaiseTheRootBound() async throws {
        let lp = Self.fixedChargeModel()
        for engine in [Simplex(.primal), Simplex(.dual)] {
            let on = try await BranchAndBound(engine: engine, cuts: Self.onlyMIR).solve(lp)
            let label = "\(engine.method)"
            #expect(on.status == .optimal && abs((on.objectiveValue ?? .nan) - 3) <= 1e-9, "\(label): \(on.status)")
            let (before, after) = (on.cuts.rootBoundBefore ?? .nan, on.cuts.rootBoundAfter ?? .nan)
            #expect(abs(before - 2.5) <= 1e-9 && after > before, "\(label): \(before), \(after)")
            #expect(after <= 3 && after >= 3 - 1e-8, "\(label): \(after)")
            #expect(on.cuts.applied[.mir, default: 0] > 0 && on.cuts.applied.keys.allSatisfy { $0 == .mir }, "\(label)")
            #expect(on.cuts.separated[.mir, default: 0] >= on.cuts.applied[.mir, default: 0], "\(label)")
            #expect(on.cuts.separated.keys.allSatisfy { $0 == .mir } && on.cuts.gomoryRowsRefused.isEmpty, "\(label)")
            #expect(on.cuts.rounds >= 1, "\(label)")
            let off = try await BranchAndBound(engine: engine, cuts: .none).solve(lp)
            #expect(off.cuts == .empty && off.status == .optimal && abs((off.objectiveValue ?? .nan) - 3) <= 1e-9, "\(label)")
        }
    }

    /// With `mir` off the round is what it was; with it on, the same cuts and then those of
    /// `mirCuts`, with the round's limit as the most start rows and its efficacy for the
    /// cleaning. On the fixed-charge model, six lot-sizing models and six mixed models of
    /// CUT-21.6, at the optimum of the relaxation and its basis: `separate` with the default
    /// options returns the Gomory cuts and then the covers, as the two separators give them,
    /// and their refusals; with `mir` switched on as well, those and then the cuts of
    /// `mirCuts`; with `mir` alone, the cuts of `mirCuts` and no refusal.
    @Test func theRoundSeparatesMIRCutsAfterTheOthers() async throws {
        var models: [(name: String, lp: CompiledLP)] = [("fixed charge", Self.fixedChargeModel())]
        for k in 0..<6 {
            let (capacity, demand, cost) = Self.lotSizingModel(k)
            models.append(("lot sizing \(k)", Self.lotSizing(capacity: capacity, demand: demand, cost: cost)))
            models.append(("mixed \(k)", Self.aggregationModel(k)))
        }
        let tolerances = Tolerances()
        var (solved, gomoryCuts, coverCuts, mirCuts) = (0, 0, 0, 0)
        for (name, lp) in models {
            let relaxation = try await Self.simplex.solve(lp)
            guard relaxation.status == .optimal, let x = relaxation.primal else { continue }
            solved += 1
            let basis = relaxation.basis
            for (limit, efficacy) in [(100, 1e-5), (1, 1e-5), (100, 0.05)] {
                let gomory = GomoryCuts.gomoryCuts(
                    lp: lp, basis: basis, x: x, bounds: GomoryCuts.bounds(of: lp, lower: nil, upper: nil), limit: limit,
                    minEfficacy: efficacy)
                let covers = KnapsackCoverCuts.coverCuts(
                    lp: lp, x: x, feasibility: tolerances.primalFeasibility, minEfficacy: efficacy)
                let mir = MIRCuts.mirCuts(lp: lp, x: x, limit: limit, minEfficacy: efficacy)
                func separated(_ options: Cuts) -> CutLoop.Separation {
                    var options = options
                    (options.maxCutsPerRound, options.minEfficacy) = (limit, efficacy)
                    return CutLoop.separate(
                        lp: lp, x: x, basis: basis, propagated: nil, options: options, tolerances: tolerances)
                }
                let label = "\(name), limit \(limit), efficacy \(efficacy)"
                let off = separated(.default)
                #expect(Self.same(off.cuts, gomory.cuts + covers) && off.refused.count == gomory.refused.count, "\(label): mir off")
                #expect(off.cuts.allSatisfy { $0.family != .mir }, "\(label): mir off")
                let on = separated(Cuts(mir: true))
                #expect(Self.same(on.cuts, gomory.cuts + covers + mir) && on.refused.count == gomory.refused.count, "\(label): mir on")
                let alone = separated(Self.onlyMIR)
                #expect(Self.same(alone.cuts, mir) && alone.refused.isEmpty, "\(label): mir alone")
                #expect(separated(.none).cuts.isEmpty, "\(label): none")
                if limit == 100 && efficacy == 1e-5 {
                    gomoryCuts += gomory.cuts.count
                    coverCuts += covers.count
                    mirCuts += mir.count
                }
            }
        }
        print("theRoundSeparatesMIRCutsAfterTheOthers: \(solved) of \(models.count) models, \(gomoryCuts) Gomory cuts, \(coverCuts) covers, \(mirCuts) MIR cuts")
        #expect(solved == models.count && gomoryCuts > 0 && mirCuts > 0, "\(solved), \(gomoryCuts), \(mirCuts)")
    }

    /// A stop that the gate reports before the family's turn leaves it untried: with `mir`
    /// alone and a gate that has stopped, the round finds nothing, where a gate that runs
    /// finds the cover.
    @Test func aStoppedGateLeavesTheMIRFamilyUntried() async throws {
        let lp = Self.fixedChargeModel()
        let relaxation = try await Self.simplex.solve(lp)
        let x = try #require(relaxation.primal)
        let flag = StopFlag()
        var stopped = WorkGate(deadline: .none)
        stopped.stopFlag = flag
        flag.set()
        let none = CutLoop.separate(
            lp: lp, x: x, basis: relaxation.basis, propagated: nil, options: Self.onlyMIR, tolerances: Tolerances(),
            gate: &stopped)
        #expect(none.cuts.isEmpty)
        var running = WorkGate(deadline: .none)
        let some = CutLoop.separate(
            lp: lp, x: x, basis: relaxation.basis, propagated: nil, options: Self.onlyMIR, tolerances: Tolerances(),
            gate: &running)
        #expect(!some.cuts.isEmpty && some.cuts.allSatisfy { $0.family == .mir && $0.columns == [3, 4, 5] })
    }

    /// The loop itself, on the fixed-charge model from the optimum of its relaxation, with
    /// `mir` alone and every cut kept: one round or more, every cut of the family `.mir`,
    /// the bound at 3 less the relaxation of the cover, and the summary's counts those of
    /// the result. With the default options, which have `mir` off, no cut of the result is
    /// of the family and the summary has no count for it.
    @Test func theLoopAppliesMIRCuts() async throws {
        let lp = Self.fixedChargeModel()
        var context = SolveContext()
        context.threads = 1
        let relaxation = try await Self.simplex.solve(lp, context: context)
        let x = try #require(relaxation.primal)
        let objective = try #require(relaxation.objectiveValue)
        func loop(_ options: Cuts) async throws -> CutLoopResult {
            var gate = WorkGate(deadline: .none)
            return try await CutLoop.runCutLoop(
                lp: lp, x: x, basis: relaxation.basis, objective: objective, options: options, tolerances: Tolerances(),
                context: context, keepingSlackCuts: true, gate: &gate)
        }
        let on = try await loop(Self.onlyMIR)
        #expect(on.summary.rounds >= 1 && !on.infeasible && !on.cuts.isEmpty)
        #expect(on.cuts.allSatisfy { $0.family == .mir })
        #expect(on.summary.applied == [.mir: on.cuts.count] && on.summary.kept == on.cuts.count)
        #expect(on.bound > 2.5 + 0.4 && on.bound <= 3, "\(on.bound)")
        #expect(on.lp.m == lp.m + on.cuts.count)
        let off = try await loop(.default)
        #expect(off.cuts.allSatisfy { $0.family != .mir })
        #expect(off.summary.separated[.mir] == nil && off.summary.applied[.mir] == nil)
    }
}
